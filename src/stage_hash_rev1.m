function h = stage_hash_rev1(varargin)
%stage_hash_rev1  SHA-256 hash (64 hex characters) of a stage's inputs.
%
%   h = stage_hash_rev1(a, b, ...) encodes each input as JSON (tables as
%   column structs, so values and column names count) and hashes the
%   ordered list. Any change to any value, column, or field changes the
%   hash. Stages record this hash so a later stage can refuse stale
%   results.
%
%   Built-ins: jsonencode, table2struct, java.security.MessageDigest.

arguments (Repeating)
    varargin    % any value that jsonencode takes, or a table
end

parts = strings(1, nargin);
for k = 1:nargin
    v = varargin{k};
    if istable(v)
        v = table2struct(v, ToScalar=true);
    end
    parts(k) = string(jsonencode(v));
end
md = java.security.MessageDigest.getInstance("SHA-256");
d = typecast(md.digest(unicode2native(char(strjoin(parts, char(30))), "UTF-8")), "uint8");
h = lower(string(reshape(dec2hex(d, 2)', 1, [])));
end
