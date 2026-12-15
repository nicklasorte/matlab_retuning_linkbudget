function s = fast_compose_rev1(fmt, M)
%fast_compose_rev1  compose(fmt, M(:,1), M(:,2), ...) for a numeric matrix, fast.
%
%   s = fast_compose_rev1(fmt, M) returns one string per row of M, the
%   same text compose gives (same sprintf rules), as a column.
%
%   Built-ins considered: compose (same output, but about 2 ms a row on
%   long inputs: 300 s for 157,000 three-column keys in the nationwide
%   run); sprintf on M.' with splitlines is used instead.

arguments
    fmt (1, 1) string
    M double
end

if isempty(M)
    s = strings(0, 1);
    return
end
s = splitlines(string(sprintf(fmt + "\n", M.')));
s = s(1:end - 1);          % the text ends with a newline
end
