function T = join_constant_columns_rev1(app, main, lookups)
%join_constant_columns_rev1  Put the columns of lookup tables back on every row.
%
%   T = join_constant_columns_rev1(app, main, lookups) undoes
%   split_constant_columns_rev1. For each lookup table (a cell array), its
%   key columns are the ones main also has; a lookup with no key columns
%   has one row, copied to every row. Rows keep main's order.
%
%   Errors: retune:splitColumns (a main row with no lookup row, or a
%   one-row lookup with more than one row).
%
%   Built-ins: ismember (rows of a table), repmat.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    main table
    lookups cell
end

T = main;
for k = 1:numel(lookups)    % a few lookups; built-ins considered: join reorders rows, ismember keeps main's order
    L = lookups{k};
    keys = intersect(string(L.Properties.VariableNames), string(T.Properties.VariableNames), "stable");
    vals = setdiff(string(L.Properties.VariableNames), keys, "stable");
    if isempty(keys)
        if height(L) ~= 1
            error("retune:splitColumns", "A lookup with no key columns must have one row; it has %d.", height(L));
        end
        T = [T, repmat(L(:, vals), height(T), 1)]; %#ok<AGROW> one join per lookup
    else
        [ok, i] = ismember(T(:, keys), L(:, keys), "rows");
        if ~all(ok)
            error("retune:splitColumns", "%d rows have no row in the lookup keyed by %s.", nnz(~ok), strjoin(keys, ", "));
        end
        T = [T, L(i, vals)]; %#ok<AGROW>
    end
end
end
