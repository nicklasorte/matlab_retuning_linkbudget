function [mag_db, lookup] = mag_sync_type_pairs_rev1(app, pairs, tables, opts)
%mag_sync_type_pairs_rev1  Mutual antenna gain when both radars rotate in step.
%
%   [mag_db, lookup] = mag_sync_type_pairs_rev1(app, pairs, tables) returns
%   the mutual antenna gain (MAG) of each pair when the two antennas turn
%   together: at every instant both point the same compass direction
%   (plus opts.offset_deg at the receiver). So when the transmitter points
%   at the receiver, the receiver points directly away, and one main beam
%   only meets the other antenna's back or side lobes.
%
%   The transmitter boresight sweeps 0 to 360 deg in az_step_deg steps;
%   each step is equally likely in time. At each step,
%     MAG = G_tx(az 0 - phi, el_tx) + G_rx(az 180 - phi - offset_deg, el_rx)
%   where az 0 is the bearing to the receiver and az 180 the bearing back
%   to the transmitter. mag_db is the pct percentile of MAG over the sweep
%   (prctile); lookup also keeps the maximum.
%
%   pairs   table: tx_type, rx_type, elev_tx_deg (takeoff angle at the
%           transmitter, deg above local horizontal), elev_rx_deg, pct
%   tables  table: type, T (cell; struct with .ant, the antenna model for
%           antenna_prepare_rev1, and .tilt_deg, one beam tilt). A gain
%           table from gain_dist_table_rev1 has both fields.
%
%   mag_db  MAG at each pair's percentile (dBi), one per row of pairs
%   lookup  one row per unique (types, angles, percentile): tx_type,
%           rx_type, elev_tx_deg, elev_rx_deg, pct, mag_dbi, max_dbi
%
%   Name-value options:
%     az_step_deg  sweep step (0.01 deg)
%     el_round_deg angle cell (0.05 deg): each takeoff angle takes the
%                  larger gain of its cell's two edges at every step (an
%                  angle on the grid uses that grid angle); 0 uses the
%                  exact angle
%     offset_deg   receiver pointing offset from synchronized (0); 180 is
%                  face to face
%     gain_fn      gain function (@antenna_gain_rev1, mutual_antenna_gain)
%     prepare_fn   antenna preparation (@antenna_prepare_rev1)
%
%   Errors: retune:magTable (type with no table), retune:magAngles
%   (missing angle), retune:magSync (a table with more than one tilt: a
%   radar that scans in elevation has no single synchronized pointing).
%
%   Built-ins: findgroups, unique (rows), prctile, max. The independent
%   rotation case is mag_type_pairs_rev1 (mag_pair_cdf_rev1); no built-in
%   computes a synchronized sweep.

arguments
    app
    pairs table
    tables table
    opts.az_step_deg (1, 1) double {mustBePositive} = 0.01
    opts.el_round_deg (1, 1) double {mustBeNonnegative} = 0.05
    opts.offset_deg (1, 1) double {mustBeFinite} = 0
    opts.gain_fn = @antenna_gain_rev1
    opts.prepare_fn = @antenna_prepare_rev1
end

el = [pairs.elev_tx_deg, pairs.elev_rx_deg];
if any(~isfinite(el), "all")
    error("retune:magAngles", "%d pairs have no takeoff angle.", sum(any(~isfinite(el), 2)));
end
need = unique([pairs.tx_type; pairs.rx_type]);
missing = setdiff(need, tables.type);
if ~isempty(missing)
    error("retune:magTable", "No gain table for: %s", strjoin(missing, ", "));
end
for k = 1:numel(need)
    T = tables.T{tables.type == need(k)};
    if numel(T.tilt_deg) ~= 1
        error("retune:magSync", "%s has %d beam tilts; synchronized rotation needs one.", need(k), numel(T.tilt_deg));
    end
end

phi = (0:opts.az_step_deg:360 - opts.az_step_deg / 2)';
n = numel(phi);
% Cell edges for every angle (one column per angle; equal edges when exact).
r = opts.el_round_deg;
if r > 0
    lo = r * floor(el / r + 1e-9);
    hi = r * ceil(el / r - 1e-9);        % an angle on the grid is its own edge
else
    lo = el;
    hi = el;
end

[g, gt, gr, gp] = findgroups(pairs.tx_type, pairs.rx_type, pairs.pct);
mag_db = NaN(height(pairs), 1);
parts = cell(max(g), 1);
for k = 1:max(g)
    rows = find(g == k);
    [u, ~, back] = unique([lo(rows, :), hi(rows, :), el(rows, :)], "rows");
    Ttx = tables.T{tables.type == gt(k)};
    Trx = tables.T{tables.type == gr(k)};
    % Gains at every edge angle, one call per end (N-by-P).
    e_tx = unique([u(:, 1); u(:, 3)])';
    e_rx = unique([u(:, 2); u(:, 4)])';
    st_tx = struct(mech_az=phi, tilt=Ttx.tilt_deg * ones(n, 1), steer_az=zeros(n, 1), steer_el=zeros(n, 1));
    st_rx = struct(mech_az=phi + opts.offset_deg, tilt=Trx.tilt_deg * ones(n, 1), steer_az=zeros(n, 1), steer_el=zeros(n, 1));
    G_tx = opts.gain_fn(opts.prepare_fn(Ttx.ant), 0, e_tx, st_tx);
    G_rx = opts.gain_fn(opts.prepare_fn(Trx.ant), 180, e_rx, st_rx);
    v = zeros(size(u, 1), 1);
    mx = zeros(size(u, 1), 1);
    for q = 1:size(u, 1)    % one sweep per unique angle pair; built-ins considered: a 3-D sum is too large for big groups
        a = max(G_tx(:, e_tx == u(q, 1)), G_tx(:, e_tx == u(q, 3)));
        b = max(G_rx(:, e_rx == u(q, 2)), G_rx(:, e_rx == u(q, 4)));
        s = a + b;
        v(q) = prctile(s, gp(k));
        mx(q) = max(s);
    end
    mag_db(rows) = v(back);
    nu = size(u, 1);
    parts{k} = table(repmat(gt(k), nu, 1), repmat(gr(k), nu, 1), u(:, 5), u(:, 6), repmat(gp(k), nu, 1), v, mx, ...
        VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "pct", "mag_dbi", "max_dbi"]);
    lb_log_rev1(app, sprintf("Synchronized mutual antenna gain: %s -> %s at %g%%: %d pairs, %d unique angle pairs", ...
        gt(k), gr(k), gp(k), numel(rows), nu));
end
lookup = vertcat(parts{:});
end
