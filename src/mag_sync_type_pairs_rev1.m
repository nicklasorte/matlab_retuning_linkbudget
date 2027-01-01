function [mag_db, lookup] = mag_sync_type_pairs_rev1(app, pairs, tables, opts)
%mag_sync_type_pairs_rev1  Worst-case mutual antenna gain when both radars rotate in step.
%
%   [mag_db, lookup] = mag_sync_type_pairs_rev1(app, pairs, tables) returns
%   the mutual antenna gain (MAG) of each pair when the two antennas turn
%   together at a fixed pointing offset: whenever one antenna points at
%   the other, the other points off_axis_deg (90 to 180 deg by default,
%   either side) away from the line between them. So a main beam meets
%   only side or back lobes. The offset is unknown within the range, so
%   the result is the maximum over the sweep and every offset in the range;
%   there is no percentile (Nick, December 14, 2026). The pct column of
%   pairs, if any, is ignored.
%
%   The transmitter boresight sweeps 0 to 360 deg in az_step_deg steps. At
%   sweep angle phi (from the bearing to the receiver) and receiver
%   pointing offset m,
%     MAG = G_tx(off-axis phi, el_tx) + G_rx(off-axis 180 - phi - m, el_rx)
%   and m covers the offsets that put the receiver off_axis_deg off the
%   line when the transmitter points at it (m = 180 - off-axis, both signs).
%
%   pairs   table: tx_type, rx_type, elev_tx_deg (takeoff angle at the
%           transmitter, deg above local horizontal), elev_rx_deg
%   tables  table: type, T (cell; struct with .ant, the antenna model for
%           antenna_prepare_rev1, and .tilt_deg, one beam tilt). A gain
%           table from gain_dist_table_rev1 has both fields.
%
%   mag_db  worst-case MAG (dBi), one per row of pairs
%   lookup  one row per unique (types, angles): tx_type, rx_type,
%           elev_tx_deg, elev_rx_deg, mag_dbi
%
%   Name-value options:
%     off_axis_deg [lo hi] receiver off-axis range when the transmitter
%                  points at it ([90 180]); 180 is back lobe, 0 face to face
%     az_step_deg  sweep and offset step (0.01 deg)
%     el_round_deg angle cell (0.05 deg): each takeoff angle takes the
%                  larger gain of its cell's two edges at every step (an
%                  angle on the grid uses that grid angle); 0 uses the
%                  exact angle
%     gain_fn      gain function (@antenna_gain_rev1, mutual_antenna_gain)
%     prepare_fn   antenna preparation (@antenna_prepare_rev1)
%
%   Errors: retune:magTable (type with no table), retune:magAngles
%   (missing angle), retune:magSync (a table with more than one tilt: a
%   radar that scans in elevation has no single synchronized pointing; or
%   a bad off_axis_deg).
%
%   Built-ins: findgroups, unique (rows), movmax (the receiver gain's
%   upper envelope over the offset window), circshift, max. The
%   independent rotation case is mag_type_pairs_rev1 (mag_pair_cdf_rev1).

arguments (Input)
    app
    pairs table
    tables table
    opts.off_axis_deg (1, 2) double = [90 180]
    opts.az_step_deg (1, 1) double {mustBePositive} = 0.01
    opts.el_round_deg (1, 1) double {mustBeNonnegative} = 0.05
    opts.gain_fn = @antenna_gain_rev1
    opts.prepare_fn = @antenna_prepare_rev1
end
arguments (Output)
    mag_db {mustBeNumeric, mustBeReal, mustBeFinite}    % dBi; a NaN gain would hide the pair
    lookup
end

oa = opts.off_axis_deg;
if oa(1) > oa(2) || oa(1) < 0 || oa(2) > 180
    error("retune:magSync", "off_axis_deg must be [lo hi] with 0 <= lo <= hi <= 180 deg.");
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

[g, gt, gr] = findgroups(pairs.tx_type, pairs.rx_type);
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
    st_rx = struct(mech_az=phi, tilt=Trx.tilt_deg * ones(n, 1), steer_az=zeros(n, 1), steer_el=zeros(n, 1));
    G_tx = opts.gain_fn(opts.prepare_fn(Ttx.ant), 0, e_tx, st_tx);
    G_rx = opts.gain_fn(opts.prepare_fn(Trx.ant), 180, e_rx, st_rx);
    % Receiver mech az = phi + m; offsets m in [180 - hi, 180 - lo] and
    % their negatives (either side), on the sweep grid.
    j1 = round((180 - oa(2)) / opts.az_step_deg);
    j2 = round((180 - oa(1)) / opts.az_step_deg);
    v = zeros(size(u, 1), 1);
    prog = parfor_progress_rev1(app, "Synchronized gain " + gt(k) + " -> " + gr(k), size(u, 1));
    for q = 1:size(u, 1)    % one sweep per unique angle pair; built-ins considered: a 3-D sum is too large for big groups
        a = max(G_tx(:, e_tx == u(q, 1)), G_tx(:, e_tx == u(q, 3)));
        b = max(G_rx(:, e_rx == u(q, 2)), G_rx(:, e_rx == u(q, 4)));
        env = max(window_max(b, j1, j2), window_max(b, -j2, -j1));
        v(q) = max(a + env);
        prog.step();
    end
    prog.finish();
    mag_db(rows) = v(back);
    nu = size(u, 1);
    parts{k} = table(repmat(gt(k), nu, 1), repmat(gr(k), nu, 1), u(:, 5), u(:, 6), v, ...
        VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "mag_dbi"]);
    lb_log_rev1(app, sprintf("Synchronized mutual antenna gain (worst case, off axis %g to %g deg): %s -> %s: %d pairs, %d unique angle pairs", ...
        oa(1), oa(2), gt(k), gr(k), numel(rows), nu));
end
lookup = vertcat(parts{:});
end

function y = window_max(b, j_lo, j_hi)
% y(i) = max of b(i + j) for j = j_lo..j_hi, circular in i.
n = numel(b);
L = j_hi - j_lo;
bp = [b; b(1:min(L, n))];
m = movmax(bp, [0 L], Endpoints="shrink");
y = circshift(m(1:n), -j_lo);
end
