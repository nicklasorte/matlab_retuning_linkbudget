function [mag_db, lookup, info] = mag_type_pairs_rev1(app, pairs, tables, opts)
%mag_type_pairs_rev1  Mutual antenna gain for every pair, one call per radar-type pair.
%
%   [mag_db, lookup, info] = mag_type_pairs_rev1(app, pairs, tables) groups
%   the pairs by transmitter type, receiver type, and percentile, and runs
%   mag_pair_cdf_rev1 (mutual_antenna_gain) once per group on that group's
%   unique takeoff-angle pairs. Pairs with the same types and angles share
%   one result.
%
%   pairs   table: tx_type, rx_type, elev_tx_deg (takeoff angle at the
%           transmitter), elev_rx_deg, pct (percentile, for example 99.99)
%   tables  table: type, T (cell; gain table from gain_dist_table_rev1)
%
%   mag_db  mutual antenna gain at each pair's percentile (dBi), one per
%           row of pairs
%   lookup  one row per unique (types, angles, percentile): tx_type,
%           rx_type, elev_tx_deg, elev_rx_deg, pct, mag_dbi, bias_db
%   info    one row per group: tx_type, rx_type, pct, n_pairs, n_unique,
%           warning (last mutual_antenna_gain warning id, "" if none;
%           mag_pair:equalRates marks equal rotation rates), el_min_deg,
%           el_max_deg
%
%   Name-value options:
%     el_range_deg   [min max] takeoff angles (deg) the gain tables cover,
%                    for example the range found in the path loss output
%                    ([-90 90]); any pair outside it stops with
%                    retune:magAngles, and info records the range
%     el_round_deg   angle cell (0.05); every pair in a cell gets the
%                    upper envelope of the cell (never below the exact
%                    angles; see mag_pair_cdf_rev1)
%     parallel_flag  passed to mag_pair_cdf_rev1 (0)
%     mag_fn         gain function for tests (@mag_pair_cdf_rev1)
%
%   Built-ins: findgroups, unique (rows), lastwarn.

arguments (Input)
    app
    pairs table
    tables table
    opts.el_range_deg (1, 2) double = [-90 90]
    opts.el_round_deg (1, 1) double {mustBeNonnegative} = 0.05
    opts.parallel_flag (1, 1) double = 0
    opts.mag_fn = @mag_pair_cdf_rev1
end
arguments (Output)
    mag_db {mustBeNumeric, mustBeReal, mustBeFinite}    % dBi; a NaN gain would hide the pair
    lookup
    info
end

el = [pairs.elev_tx_deg, pairs.elev_rx_deg];
if any(~isfinite(el), "all")
    error("retune:magAngles", "%d pairs have no takeoff angle.", sum(any(~isfinite(el), 2)));
end
lo = opts.el_range_deg(1);
hi = opts.el_range_deg(2);
if lo > hi
    error("retune:magAngles", "el_range_deg must be [min max].");
end
out = el < lo | el > hi;
if any(out, "all")
    error("retune:magAngles", "%d takeoff angles fall outside el_range_deg [%g, %g] deg (found %.3f to %.3f deg).", ...
        nnz(out), lo, hi, min(el, [], "all"), max(el, [], "all"));
end
need = unique([pairs.tx_type; pairs.rx_type]);
missing = setdiff(need, tables.type);
if ~isempty(missing)
    error("retune:magTable", "No gain table for: %s", strjoin(missing, ", "));
end

[g, gt, gr, gp] = findgroups(pairs.tx_type, pairs.rx_type, pairs.pct);
n_g = max(g);
mag_db = NaN(height(pairs), 1);
parts = cell(n_g, 1);
n_pairs = zeros(n_g, 1);
n_unique = zeros(n_g, 1);
warn = strings(n_g, 1);
prog = parfor_progress_rev1(app, "Mutual antenna gain", n_g);
for k = 1:n_g
    rows = find(g == k);
    [u, ~, back] = unique(el(rows, :), "rows");
    Ttx = tables.T{tables.type == gt(k)};
    Trx = tables.T{tables.type == gr(k)};
    lastwarn("");
    R = feval(opts.mag_fn, Ttx, Trx, u(:, 1), u(:, 2), ...
        struct("pct", gp(k), "el_round_deg", opts.el_round_deg, "parallel_flag", opts.parallel_flag));
    [~, wid] = lastwarn;
    warn(k) = string(wid);
    vn = "p" + replace(compose("%.10g", gp(k)), ".", "_");
    v = R.pct.(vn);
    mag_db(rows) = v(back);
    n_pairs(k) = numel(rows);
    n_unique(k) = size(u, 1);
    parts{k} = table(repmat(gt(k), n_unique(k), 1), repmat(gr(k), n_unique(k), 1), u(:, 1), u(:, 2), ...
        repmat(gp(k), n_unique(k), 1), v, repmat(R.bias_dB, n_unique(k), 1), ...
        VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "pct", "mag_dbi", "bias_db"]);
    lb_log_rev1(app, sprintf("Mutual antenna gain: %s -> %s at %g%%: %d pairs, %d unique angle pairs%s", ...
        gt(k), gr(k), gp(k), n_pairs(k), n_unique(k), ...
        string(ifelse(warn(k) == "", "", "; warning " + warn(k)))));
    prog.step();
end
prog.finish();
lookup = vertcat(parts{:});
info = table(gt, gr, gp, n_pairs, n_unique, warn, repmat(lo, n_g, 1), repmat(hi, n_g, 1), ...
    VariableNames=["tx_type", "rx_type", "pct", "n_pairs", "n_unique", "warning", "el_min_deg", "el_max_deg"]);
end

function out = ifelse(c, a, b)
if c
    out = a;
else
    out = b;
end
end
