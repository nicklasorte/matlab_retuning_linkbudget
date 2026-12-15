function info = run_rx_pieces_rev1(app, pieces, sig, cache_dir, opts)
%run_rx_pieces_rev1  Compute ITM path loss for every receiver piece, once.
%
%   info = run_rx_pieces_rev1(app, pieces, sig, cache_dir) runs
%   pathloss_cache_rev1 for each piece from build_rx_pieces_rev1, with one
%   cache file per piece (rx_<key>.mat in a folder named by the hash of
%   sig). Paths already in a piece's file are not computed again.
%
%   info  one row per piece: rx_key, status ("done" or
%         "claimed_elsewhere"), n_computed, n_cached
%
%   Name-value options:
%     compute_fn       loss function for tests (default ITM from sig)
%     parallel         true: parfor over pieces on the current pool (false)
%     claim_dir        folder for claim files when several servers share
%                      cache_dir ("" for no claims). A server claims a
%                      piece by creating <key>.claim atomically, works the
%                      pieces in random order (seed logged), and deletes
%                      its claim when the piece is saved.
%     claim_timeout_s  a claim older than this is taken over (86400)
%
%   Progress: a wait bar and a log line every 5 percent
%   (parfor_progress_rev1).
%
%   Built-ins: java.nio.file.Files.createFile (atomic claim), RandStream
%   (random order), parfor, dir (claim age).

arguments
    app
    pieces table
    sig (1, 1) struct
    cache_dir (1, 1) string
    opts.compute_fn = []
    opts.parallel (1, 1) logical = false
    opts.claim_dir (1, 1) string = ""
    opts.claim_timeout_s (1, 1) double {mustBeNonnegative} = 86400
end

n = height(pieces);
names = "rx_" + piece_file_key_rev1(pieces.rx_key);
order = 1:n;
if opts.claim_dir ~= ""
    if ~isfolder(opts.claim_dir)
        mkdir(opts.claim_dir);
    end
    seed = mod(floor(now*86400*1000) + sum(double(char(getenv("HOSTNAME")))), 2^31 - 1); %#ok<TNOW1> seed only
    rs = RandStream("mrg32k3a", Seed=seed);
    order = randperm(rs, n);
    lb_log_rev1(app, sprintf("Pieces: random order, seed %d", seed));
end

status = strings(n, 1);
n_comp = zeros(n, 1);
n_cach = zeros(n, 1);
fn = opts.compute_fn;
claim_dir = opts.claim_dir;
timeout = opts.claim_timeout_s;
% Put the pieces in run order first so parfor slices them.
rx_o = pieces.rx(order, :);
tx_o = pieces.tx(order);
names_o = names(order);
% Progress counts paths, not pieces: the wait bar moves as each path is
% calculated (Nick, December 15, 2026), or each chunk for a batched loss
% function (pathloss_cache_rev1, progress). A piece claimed by another
% server counts all its paths at once.
n_paths = cellfun(@(t) size(t, 1), tx_o);
prog = parfor_progress_rev1(app, "Path loss paths", sum(n_paths));
q = prog.queue;
if opts.parallel
    parfor j = 1:n
        tick = @(k) send(q, k);
        [status(j), n_comp(j), n_cach(j)] = run_one(rx_o(j, :), tx_o{j}, names_o(j), sig, cache_dir, fn, claim_dir, timeout, tick);
        if status(j) ~= "done"
            send(q, n_paths(j));
        end
    end
else
    tick = @(k) prog.step(k);
    for j = 1:n
        [status(j), n_comp(j), n_cach(j)] = run_one(rx_o(j, :), tx_o{j}, names_o(j), sig, cache_dir, fn, claim_dir, timeout, tick);
        if status(j) ~= "done"
            prog.step(n_paths(j));
        end
    end
end
prog.finish();
info = table(pieces.rx_key(order(:)), status, n_comp, n_cach, ...
    VariableNames=["rx_key", "status", "n_computed", "n_cached"]);
lb_log_rev1(app, sprintf("Pieces: %d done, %d claimed by another server; %d paths computed, %d from cache", ...
    sum(status == "done"), sum(status == "claimed_elsewhere"), sum(n_comp), sum(n_cach)));
end

% -------------------------------------------------------------------------
function [st, nc, nk] = run_one(rx, tx, name, sig, cache_dir, fn, claim_dir, timeout, tick)
st = "done";
nc = 0;
nk = 0;
claim = "";
if claim_dir ~= ""
    claim = fullfile(claim_dir, extractAfter(name, "rx_") + ".claim");
    if ~take_claim(claim, timeout)
        st = "claimed_elsewhere";
        return
    end
end
cleaner = onCleanup(@() drop_claim(claim));
[~, info] = pathloss_cache_rev1([], tx, repmat(rx, size(tx, 1), 1), sig, cache_dir, ...
    compute_fn=fn, cache_name=name, progress=tick);
nc = info.n_computed;
nk = info.n_cached;
clear cleaner
end

function ok = take_claim(file, timeout)
% Files.createFile fails if the file exists, so only one server wins.
ok = try_create(file);
if ~ok
    d = dir(file);
    if ~isempty(d) && (now - d.datenum)*86400 > timeout %#ok<TNOW1> age of the claim
        delete(file);
        ok = try_create(file);
    end
end
end

function ok = try_create(file)
try
    java.nio.file.Files.createFile(java.io.File(char(file)).toPath(), ...
        javaArray("java.nio.file.attribute.FileAttribute", 0));
    ok = true;
catch
    ok = false;
end
end

function drop_claim(file)
if file ~= "" && isfile(file)
    delete(file);
end
end
