function [pieces, map] = build_rx_pieces_rev1(app, screen, radars, opts)
%build_rx_pieces_rev1  Group the ITM pairs into one path loss piece per receiver.
%
%   [pieces, map] = build_rx_pieces_rev1(app, screen, radars) takes the
%   classified screen (classify_pairs_rev1) and keeps the itm pairs that
%   are inside the smooth-earth limit, plus the dropped pairs whose
%   smooth-earth loss is within dropped_margin_db of their required path
%   loss (the dropped-pair terrain check). Pairs are grouped by receiver
%   location and antenna height.
%
%   pieces  one row per receiver key: rx_key, rx ([lat lon h]), n_tx, tx
%           (cell of n_tx-by-3 [lat lon h], unique transmitter keys)
%   map     one row per kept pair: screen_row, piece (row in pieces),
%           tx_index (row in that piece's tx), dropped_check
%
%   Name-value options:
%     states             only pairs with both ends in these states ([] all)
%     dropped_margin_db  margin for the dropped-pair check (50)
%
%   Built-ins: unique (keys), ismember, accumarray.

arguments
    app
    screen table
    radars table
    opts.states string = string.empty
    opts.dropped_margin_db (1, 1) double {mustBeNonnegative} = 50
end

within = logical(screen.within_se);
dropped_check = ~within & (screen.se_loss_db - screen.rpl_db) < opts.dropped_margin_db;
keep = screen.category == "itm" & (within | dropped_check);
if ~isempty(opts.states)
    keep = keep & ismember(radars.state(screen.tx), opts.states) & ismember(radars.state(screen.rx), opts.states);
end
rows = find(keep);

% One key per radar, then indexed: building it per pair with compose took
% minutes for a hundred thousand pairs (the same text either way).
radar_keys = fast_compose_rev1("%.10g,%.10g,%.6g", [radars.lat_deg, radars.lon_deg, radars.ant_height_m]);
rx_keys = radar_keys(screen.rx(rows));
tx_keys = radar_keys(screen.tx(rows));
[u_rx, first_rx, piece_of] = unique(rx_keys, "stable");

n = numel(u_rx);
tx_cell = cell(n, 1);
n_tx = zeros(n, 1);
tx_index = zeros(numel(rows), 1);
for p = 1:n
    in_p = find(piece_of == p);
    [~, first_tx, idx] = unique(tx_keys(in_p), "stable");
    t = screen.tx(rows(in_p(first_tx)));
    tx_cell{p} = [radars.lat_deg(t), radars.lon_deg(t), radars.ant_height_m(t)];
    n_tx(p) = numel(first_tx);
    tx_index(in_p) = idx;
end
r = screen.rx(rows(first_rx));
pieces = table(u_rx, [radars.lat_deg(r), radars.lon_deg(r), radars.ant_height_m(r)], n_tx, tx_cell, ...
    VariableNames=["rx_key", "rx", "n_tx", "tx"]);
map = table(rows, piece_of, tx_index, dropped_check(rows), ...
    VariableNames=["screen_row", "piece", "tx_index", "dropped_check"]);
lb_log_rev1(app, sprintf("Pieces: %d receivers, %d pairs (%d for the dropped-pair check), %d unique paths", ...
    n, numel(rows), sum(map.dropped_check), sum(n_tx)));
end
