function r = collect_rx_pieces_pathloss_rev1(app, pieces, map, sig, cache_dir)
%collect_rx_pieces_pathloss_rev1  Read every piece's path loss back to its pairs.
%
%   r = collect_rx_pieces_pathloss_rev1(app, pieces, map, sig, cache_dir)
%   reads each receiver piece's cache file (run_rx_pieces_rev1) and returns
%   one row per pair in map: screen_row, piece, pathloss_db (one column
%   per value of sig.reliability), elev_tx_deg, elev_rx_deg. Nothing is computed: a piece missing any of its paths
%   stops with retune:pieceIncomplete.
%
%   Built-ins: none beyond table indexing; reads through pathloss_cache_rev1.

arguments (Input)
    app
    pieces table
    map table
    sig (1, 1) struct
    cache_dir (1, 1) string
end
arguments (Output)
    r {must_be_path_losses(r)}
end

names = "rx_" + piece_file_key_rev1(pieces.rx_key);
n_rel = 1;    % one path loss column per reliability
if isfield(sig, "reliability")
    n_rel = numel(sig.reliability);
end
loss = NaN(height(map), n_rel);
el_tx = NaN(height(map), 1);
el_rx = NaN(height(map), 1);
prog = parfor_progress_rev1(app, "Collecting path loss", height(pieces));
for p = 1:height(pieces)
    tx = pieces.tx{p};
    res = pathloss_cache_rev1([], tx, repmat(pieces.rx(p, :), size(tx, 1), 1), sig, cache_dir, ...
        compute_fn=@refuse, cache_name=names(p));
    in_p = find(map.piece == p);
    loss(in_p, :) = res.loss_db(map.tx_index(in_p), :);
    el_tx(in_p) = res.elev_tx_deg(map.tx_index(in_p));
    el_rx(in_p) = res.elev_rx_deg(map.tx_index(in_p));
    prog.step();
end
prog.finish();
r = table(map.screen_row, map.piece, loss, el_tx, el_rx, ...
    VariableNames=["screen_row", "piece", "pathloss_db", "elev_tx_deg", "elev_rx_deg"]);
lb_log_rev1(app, sprintf("Collected path loss for %d pairs from %d pieces", height(r), height(pieces)));
end

% -------------------------------------------------------------------------
function [loss_db, elev_deg, mode_code] = refuse(tx, ~) %#ok<STOUT> errors before returning
error("retune:pieceIncomplete", "A piece is missing %d paths; run run_rx_pieces_rev1 first.", size(tx, 1));
end

function must_be_path_losses(T)
% Every pair has a path loss and both takeoff angles.
must_have_numbers_rev1(T, ["pathloss_db", "elev_tx_deg", "elev_rx_deg"], -Inf, Inf)
end
