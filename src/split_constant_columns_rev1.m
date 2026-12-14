function [main, lookup] = split_constant_columns_rev1(app, T, keys, cols)
%split_constant_columns_rev1  Move columns that are constant within a key to a lookup table.
%
%   [main, lookup] = split_constant_columns_rev1(app, T, keys, cols) lists
%   the values of cols once per value of keys instead of on every row
%   (Nick, December 14, 2026: run values, system parameters, and I/N
%   parameters each on their own tab). With no keys (strings(1, 0)), the
%   lookup has one row: values that are the same on every row.
%
%   main    T without cols (keys stay, so the lookup joins back)
%   lookup  one row per key value: keys then cols, sorted by keys
%
%   join_constant_columns_rev1 rebuilds T exactly.
%
%   Errors: retune:splitColumns (a column that isn't in T, or a column
%   that isn't constant within a key value, so listing it once would lose
%   data).
%
%   Built-ins: unique (rows of a table), height.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    T table
    keys (1, :) string
    cols (1, :) string
end

names = string(T.Properties.VariableNames);
missing = setdiff([keys, cols], names);
if ~isempty(missing)
    error("retune:splitColumns", "Not in the table: %s", strjoin(missing, ", "));
end
lookup = unique(T(:, [keys, cols]), "rows");
if isempty(keys)
    n_keys = double(height(T) > 0);
else
    n_keys = height(unique(T(:, keys), "rows"));
end
if height(lookup) ~= n_keys
    % Find the columns that break it, for the message.
    bad = strings(1, 0);
    for c = cols    % a few columns; built-ins considered: unique per column gives the culprit
        if height(unique(T(:, [keys, c]), "rows")) ~= n_keys
            bad(end + 1) = c; %#ok<AGROW> message only
        end
    end
    error("retune:splitColumns", "Not constant within %s: %s", ...
        strjoin([keys, "the whole table"], ", "), strjoin(bad, ", "));
end
main = removevars(T, cols);
end
