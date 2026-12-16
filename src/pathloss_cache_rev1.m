function [result, info] = pathloss_cache_rev1(app, tx, rx, sig, cache_dir, opts)
%pathloss_cache_rev1  ITM point-to-point path loss, computed once per directed path.
%
%   [result, info] = pathloss_cache_rev1(app, tx, rx, sig, cache_dir) returns
%   the path loss for each row of tx and rx ([lat_deg, lon_deg, height_m],
%   N-by-3). Each directed path (tx point and height, rx point and height)
%   is computed once and kept in a cache file in cache_dir; later calls
%   with the same settings reuse it, and only paths not in the cache are
%   computed. Rows with the same end points and heights (for example the
%   two records of a two-frequency site) share one computation. Paths
%   are directed: ITM is not exactly reciprocal (up to 0.09 dB found on
%   real paths), so a to b and b to a are separate entries.
%
%   sig is a struct of every setting that changes the loss (frequency,
%   reliability, confidence, profile spacing, climate, ground constants,
%   mode of variability, polarization, matlab_itm commit, terrain source).
%   The cache file is named by a SHA-256 hash of sig (pathloss_<hash>.mat),
%   so any change to a setting starts a new cache and never mixes results.
%
%   result  table, one row per input row: loss_db, elev_tx_deg, elev_rx_deg
%           (takeoff angles), mode_code, from_cache. loss_db has one
%           column per value of sig.reliability (ITM takes the array and
%           reads each terrain profile once); one column for a scalar
%           reliability or a sig without one.
%   info    n_rows, n_unique, n_cached, n_computed, cache_file
%
%   Name-value options:
%     compute_fn  function handle [loss_db, elev_deg (N-by-2), mode_code] =
%                 fn(tx, rx); default calls itm_pathloss_rev1 with sig. A
%                 function that takes a third argument, fn(tx, rx,
%                 progress), calls progress(1) after each path itself
%     progress    function handle progress(n) called as paths finish: once
%                 for the paths found in the cache, then after each path
%                 (a compute_fn that takes progress) or each chunk (one
%                 that doesn't). Nick, December 15, 2026: the wait bar
%                 moves for each path calculated, not each chunk
%     parallel    true to compute chunks on the current pool (false)
%     chunk       paths per chunk (200); the cache is saved after every
%                 chunk, so an interrupted run resumes where it stopped
%     cache_name  file name without extension (for example one receiver
%                 piece, rx_<key>); the file goes in a folder
%                 pathloss_<hash> under cache_dir. Default: one file,
%                 pathloss_<hash>.mat, in cache_dir
%
%   Built-ins: unique (rows to paths), containers.Map not needed (ismember
%   on string keys), jsonencode and java.security.MessageDigest (hash),
%   java.nio.file.Files.move with ATOMIC_MOVE (cache writes), parfeval.

arguments
    app
    tx (:, 3) double {mustBeFinite}
    rx (:, 3) double {mustBeFinite}
    sig (1, 1) struct
    cache_dir (1, 1) string
    opts.compute_fn = []
    opts.parallel (1, 1) logical = false
    opts.chunk (1, 1) double {mustBeInteger, mustBePositive} = 200
    opts.cache_name (1, 1) string = ""
    opts.progress = []
end

if size(tx, 1) ~= size(rx, 1)
    error("retune:pathlossInput", "tx and rx must have the same number of rows.");
end
fn = opts.compute_fn;
if isempty(fn)
    fn = @(t, r) itm_from_sig(t, r, sig);
end
if ~isfolder(cache_dir)
    mkdir(cache_dir);
end

sig_json = string(jsonencode(sig));
n_rel = 1;    % loss columns: one per reliability
if isfield(sig, "reliability")
    n_rel = numel(sig.reliability);
end
if opts.cache_name == ""
    cache_file = fullfile(cache_dir, "pathloss_" + extractBefore(sha256_hex(sig_json), 13) + ".mat");
else
    % One file per piece, in a folder named by the settings hash.
    folder = fullfile(cache_dir, "pathloss_" + extractBefore(sha256_hex(sig_json), 13));
    if ~isfolder(folder)
        mkdir(folder);
    end
    cache_file = fullfile(folder, opts.cache_name + ".mat");
end

% Directed path keys, full input precision.
keys = fast_compose_rev1("%.10g,%.10g,%.6g>%.10g,%.10g,%.6g", [tx, rx]);   % same text as compose, faster
[ukeys, first, row_to_u] = unique(keys, "stable");

cache = load_cache(cache_file, sig_json, n_rel);
have = ismember(ukeys, cache.key);
todo = find(~have);
n_cached = sum(have);
lb_log_rev1(app, sprintf("Path loss: %d rows, %d unique directed paths, %d in cache, %d to compute", ...
    size(tx, 1), numel(ukeys), n_cached, numel(todo)));
progress = opts.progress;
if isempty(progress)
    progress = @(n) [];
end
if n_cached > 0
    progress(n_cached);
end
per_path = nargin(fn) >= 3 || nargin(fn) < 0;   % the function reports each path itself (varargin counts)
if per_path
    call = @(t, r) fn(t, r, progress);
else
    call = fn;
end

% Compute the missing paths in chunks; save after each chunk.
chunks = cell(ceil(numel(todo)/opts.chunk), 1);
for c = 1:numel(chunks)
    chunks{c} = todo((c - 1)*opts.chunk + 1 : min(c*opts.chunk, numel(todo)));
end
if opts.parallel && ~isempty(chunks)
    futures = parallel.FevalFuture.empty;
    for c = 1:numel(chunks)
        i = first(chunks{c});
        if per_path
            futures(c) = parfeval(@(t, r) fn(t, r, @(n) []), 3, tx(i, :), rx(i, :));   % counted per chunk below
        else
            futures(c) = parfeval(fn, 3, tx(i, :), rx(i, :));
        end
    end
    for c = 1:numel(chunks)
        [ci, L, E, M] = fetchNext(futures);
        cache = add_rows(cache, ukeys(chunks{ci}), loss_columns(L, numel(chunks{ci}), n_rel), E, M);
        save_cache(cache_file, cache);
        progress(numel(chunks{ci}));
        lb_log_rev1(app, sprintf("Path loss: chunk %d of %d done", c, numel(chunks)));
    end
else
    for c = 1:numel(chunks)
        i = first(chunks{c});
        [L, E, M] = call(tx(i, :), rx(i, :));
        cache = add_rows(cache, ukeys(chunks{c}), loss_columns(L, numel(chunks{c}), n_rel), E, M);
        save_cache(cache_file, cache);
        if ~per_path
            progress(numel(chunks{c}));
        end
        lb_log_rev1(app, sprintf("Path loss: chunk %d of %d done", c, numel(chunks)));
    end
end

[ok, loc] = ismember(ukeys, cache.key);
if ~all(ok)
    error("retune:pathlossMissing", "%d paths missing from the cache after computing.", sum(~ok));
end
loc = loc(row_to_u);
result = table(cache.loss_db(loc, :), cache.elev_deg(loc, 1), cache.elev_deg(loc, 2), cache.mode_code(loc), ...
    have(row_to_u), VariableNames=["loss_db", "elev_tx_deg", "elev_rx_deg", "mode_code", "from_cache"]);
info = struct(n_rows=size(tx, 1), n_unique=numel(ukeys), n_cached=n_cached, n_computed=numel(todo), ...
    cache_file=cache_file);
end

% -------------------------------------------------------------------------
function [loss_db, elev_deg, mode_code] = itm_from_sig(tx, rx, sig)
[loss_db, ~, elev_deg, mode_code] = itm_pathloss_rev1(tx, rx, sig.f_mhz, sig.reliability, ...
    confidence=sig.confidence, spacing_m=sig.spacing_m, climate=sig.climate, epsilon=sig.epsilon, ...
    sigma=sig.sigma, mdvar=sig.mdvar, polarization=sig.polarization, terrain_source=sig.terrain_source, ...
    download=sig.download, validity="off");
loss_db = reshape(loss_db, size(tx, 1), []);    % N-by-K, one column per reliability
mode_code = double(mode_code(:));
end

function L = loss_columns(L, n, k)
% One row per path and one column per reliability; anything else would
% mix settings in the cache, so it stops.
if k == 1 && numel(L) == n
    L = L(:);
elseif ~isequal(size(L), [n k])
    error("retune:pathlossInput", "The loss function returned %d-by-%d loss for %d paths and %d reliabilities.", ...
        size(L, 1), size(L, 2), n, k);
end
end

function cache = load_cache(file, sig_json, n_rel)
cache = struct(key=strings(0, 1), loss_db=zeros(0, n_rel), elev_deg=zeros(0, 2), mode_code=zeros(0, 1), sig_json=sig_json);
if isfile(file)
    s = load(file, "cache");
    if s.cache.sig_json ~= sig_json
        error("retune:pathlossCache", "Cache %s was made with other settings.", file);
    end
    cache = s.cache;
end
end

function cache = add_rows(cache, k, L, E, M)
cache.key = [cache.key; k(:)];
cache.loss_db = [cache.loss_db; L];    % one column per reliability (loss_columns checked)
cache.elev_deg = [cache.elev_deg; reshape(E, [], 2)];
cache.mode_code = [cache.mode_code; M(:)];
end

function save_cache(file, cache)
[folder, name] = fileparts(file);
tmp = fullfile(folder, name + ".part_" + string(feature("getpid")) + "_" + string(randi(1e9)) + ".mat");
save(tmp, "cache", "-v7.3");
% movefile is not atomic; a reader could see a missing or partial file.
copt = javaArray("java.nio.file.CopyOption", 2);
copt(1) = java.nio.file.StandardCopyOption.REPLACE_EXISTING;
copt(2) = java.nio.file.StandardCopyOption.ATOMIC_MOVE;
java.nio.file.Files.move(java.io.File(char(tmp)).toPath(), java.io.File(char(file)).toPath(), copt);
end

function h = sha256_hex(s)
md = java.security.MessageDigest.getInstance("SHA-256");
d = typecast(md.digest(unicode2native(char(s), "UTF-8")), "uint8");
h = lower(string(reshape(dec2hex(d, 2)', 1, [])));
end
