function [mag_db, curves, info] = mag_type_curves_rev1(app, pairs, tables, pct, opts)
%mag_type_curves_rev1  Mutual antenna gain at several percentiles, one call per radar-type pair, with curves kept.
%
%   [mag_db, curves, info] = mag_type_curves_rev1(app, pairs, tables, pct)
%   groups the pairs by transmitter and receiver type and runs
%   mag_pair_cdf_rev1 (mutual_antenna_gain) once per group on its unique
%   takeoff-angle pairs, with every percentile in pct and return_curve, so
%   each link budget case's percentile comes from the same call and any
%   other percentile can be read later from the kept curve
%   (mag_curve_percentile_rev1). Pairs with the same types and angles
%   share one result.
%
%   pairs   table: tx_type, rx_type, elev_tx_deg, elev_rx_deg
%   tables  table: type, T (cell; gain table from gain_dist_table_rev1)
%   pct     percentiles, for example [99 99.9 99.99]
%
%   mag_db  height(pairs)-by-numel(pct), dBi
%   curves  one row per unique (types, angles): tx_type, rx_type,
%           elev_tx_deg, elev_rx_deg, curve (cell; gain_dBi, exceed_pct)
%   info    one row per type pair: tx_type, rx_type, n_pairs, n_unique,
%           warning, bias_db
%
%   Name-value options: el_range_deg ([-90 90]; a pair outside stops with
%   retune:magAngles), el_round_deg (0.05), parallel_flag (0), mag_fn
%   (@mag_pair_cdf_rev1; for tests).
%
%   Same checks and angle handling as mag_type_pairs_rev1, which takes one
%   percentile per pair. Built-ins: findgroups, unique (rows), lastwarn.
arguments
    app
    pairs table
    tables table
    pct (1, :) double {mustBeNonempty}
    opts.el_range_deg (1, 2) double = [-90 90]
    opts.el_round_deg (1, 1) double {mustBeNonnegative} = 0.05
    opts.parallel_flag (1, 1) double = 0
    opts.mag_fn = @mag_pair_cdf_rev1
end
if numel(unique(pct)) ~= numel(pct)
    error("retune:magPct", "Each percentile once.");
end
el = [pairs.elev_tx_deg, pairs.elev_rx_deg];
if any(~isfinite(el), "all")
    error("retune:magAngles", "%d pairs have no takeoff angle.", sum(any(~isfinite(el), 2)));
end
lo = opts.el_range_deg(1);
hi = opts.el_range_deg(2);
out = el < lo | el > hi;
if any(out, "all")
    error("retune:magAngles", "%d takeoff angles fall outside el_range_deg [%g, %g] deg.", nnz(out), lo, hi);
end
missing = setdiff(unique([pairs.tx_type; pairs.rx_type]), tables.type);
if ~isempty(missing)
    error("retune:magTable", "No gain table for: %s", strjoin(missing, ", "));
end
[g, gt, gr] = findgroups(pairs.tx_type, pairs.rx_type);
n_g = max(g);
mag_db = NaN(height(pairs), numel(pct));
parts = cell(n_g, 1);
n_pairs = zeros(n_g, 1); n_unique = zeros(n_g, 1); warn = strings(n_g, 1); bias = NaN(n_g, 1);
vn = "p" + replace(compose("%.10g", pct), ".", "_");
for k = 1:n_g
    rows = find(g == k);
    [u, ~, back] = unique(el(rows, :), "rows");
    Ttx = tables.T{tables.type == gt(k)};
    Trx = tables.T{tables.type == gr(k)};
    lastwarn("");
    R = feval(opts.mag_fn, Ttx, Trx, u(:, 1), u(:, 2), struct("pct", pct, "return_curve", true, ...
        "el_round_deg", opts.el_round_deg, "parallel_flag", opts.parallel_flag));
    [~, wid] = lastwarn;
    warn(k) = string(wid);
    v = R.pct{:, vn};
    mag_db(rows, :) = v(back, :);
    n_pairs(k) = numel(rows);
    n_unique(k) = size(u, 1);
    bias(k) = R.bias_dB;
    parts{k} = table(repmat(gt(k), n_unique(k), 1), repmat(gr(k), n_unique(k), 1), u(:, 1), u(:, 2), R.curve(:), ...
        VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "curve"]);
    lb_log_rev1(app, sprintf("Mutual antenna gain curves: %s -> %s: %d pairs, %d unique angle pairs, %d percentiles", ...
        gt(k), gr(k), n_pairs(k), n_unique(k), numel(pct)));
end
curves = vertcat(parts{:});
info = table(gt, gr, n_pairs, n_unique, warn, bias, ...
    VariableNames=["tx_type", "rx_type", "n_pairs", "n_unique", "warning", "bias_db"]);
end
