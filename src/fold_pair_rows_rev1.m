function F = fold_pair_rows_rev1(app, T, opts)
%fold_pair_rows_rev1  One link budget row per pair: the larger direction governs.
%
%   F = fold_pair_rows_rev1(app, T) folds directed link budget rows
%   (tx -> rx and rx -> tx) into one row per unordered pair. The row kept
%   is the direction with the larger delta_f_required_mhz, with all its
%   columns, so the calculation behind the governing number can still be
%   recreated. A direction with no row needs 0 MHz. An unsolvable
%   direction (NaN) governs any number. On a tie the row with the lower tx
%   is kept.
%
%   Why one number per pair is enough: the separation test uses
%   |f_a - f_b|, which is the same in both directions, and the any-order
%   check tests new against new and each end's new frequency against the
%   other's current one. So |f_a - f_b| >= max(a -> b, b -> a) is the same
%   test as checking both directed rows.
%
%   T  table with tx, rx (record keys; names set by tx_var, rx_var) and
%      delta_f_required_mhz
%
%   F  T's columns for the governing row of each pair, sorted by the
%      pair's lower then higher key, plus:
%        reverse_delta_f_required_mhz  the other direction (0 if no row)
%        n_directions                  directed rows the pair had (1 or 2)
%
%   Name-value options: tx_var ("tx"), rx_var ("rx").
%
%   Errors: retune:foldPairs (a directed pair listed twice, a row from a
%   record to itself).
%
%   Built-ins: sortrows, unique (rows), findgroups, splitapply, accumarray.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    T table
    opts.tx_var (1, 1) string = "tx"
    opts.rx_var (1, 1) string = "rx"
end

a = T.(opts.tx_var);
b = T.(opts.rx_var);
if any(a == b)
    error("retune:foldPairs", "%d rows go from a record to itself.", nnz(a == b));
end
[~, ia] = unique([a, b], "rows");
if numel(ia) ~= height(T)
    error("retune:foldPairs", "%d directed pairs appear more than once.", height(T) - numel(ia));
end

lo = min(a, b);
hi = max(a, b);
req = T.delta_f_required_mhz;
key = req;
key(isnan(key)) = Inf;                         % unsolvable governs
% Order within each pair: larger requirement first, then lower tx.
[~, ord] = sortrows([lo, hi, -key, a]);
g = findgroups(lo(ord), hi(ord));
first = [true; diff(g) ~= 0];
keep = ord(first);
n_dir = accumarray(g, 1);
% The other direction's requirement: the second row of a two-row group.
rev = zeros(max(g), 1);
second = find(~first);
rev(g(second)) = req(ord(second));
F = T(keep, :);
F.reverse_delta_f_required_mhz = rev;
F.n_directions = n_dir;
end
