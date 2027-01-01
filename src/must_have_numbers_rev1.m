function must_have_numbers_rev1(T, columns, lo, hi, opts)
%must_have_numbers_rev1  Output check: table columns whose numbers are all between two limits.
%
%   must_have_numbers_rev1(T, columns, lo, hi) stops unless T is a table
%   that has every named column, and every value in those columns is a real,
%   finite number from lo to hi. An empty table with the columns passes.
%
%   must_have_numbers_rev1(..., allow_nan=true) also passes NaN, for columns
%   where NaN has a meaning, such as a pair that no separation solves.
%
%   Errors: retune:outputNumbers.
%
%   Built-ins: isfinite, isnan. mustBeBetween considered, but it rejects NaN
%   and can't name the column or the first bad row.
arguments
    T
    columns (1, :) string
    lo (1, 1) double
    hi (1, 1) double
    opts.allow_nan (1, 1) logical = false
end
if ~istable(T)
    error("retune:outputNumbers", "Expected a table, got %s.", class(T));
end
for c = columns
    if ~ismember(c, string(T.Properties.VariableNames))
        error("retune:outputNumbers", "The table has no column %s.", c);
    end
    v = T.(c);
    if ~isnumeric(v) || ~isreal(v)
        error("retune:outputNumbers", "Column %s must hold real numbers, got %s.", c, class(v));
    end
    ok = (isfinite(v) & v >= lo & v <= hi) | (opts.allow_nan & isnan(v));
    bad = find(~all(ok, 2), 1);
    if ~isempty(bad)
        error("retune:outputNumbers", "Column %s must be from %g to %g; row %d is %s.", c, lo, hi, bad, strjoin(compose("%g", v(bad, :)), ", "));
    end
end
end
