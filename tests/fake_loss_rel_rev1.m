function [loss_db, elev_deg, mode_code] = fake_loss_rel_rev1(tx, rx, rel)
%fake_loss_rel_rev1  Stand-in for ITM with a reliability array, for tests:
%   column k of loss = 100 + h_tx + 2 h_rx + rel(k), one column per
%   reliability (as itm_pathloss_rev1 returns N-by-K).
loss_db = 100 + tx(:, 3) + 2*rx(:, 3) + reshape(rel, 1, []);
elev_deg = [tx(:, 3), rx(:, 3)]/100;
mode_code = ones(size(tx, 1), 1);
end
