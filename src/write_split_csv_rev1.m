function info = write_split_csv_rev1(app, T, file, opts)
%write_split_csv_rev1  Write a table as a main CSV plus companion CSVs that list repeated values once.
%
%   info = write_split_csv_rev1(app, T, file) writes T to file.
%   With groups, columns that repeat move to companion CSVs beside it
%   (Nick, December 14, 2026: slim the large step 2 files):
%     group with keys      <name>_<group>.csv, one row per key value
%                          (no keys: one row for values the same on every row)
%     group with roles     one records table for several roles, for example
%                          roles ["tx" "rx"], cols ["serial" "type"]: the
%                          columns tx_serial, tx_type, rx_serial, rx_type move
%                          to <name>_<group>.csv with columns index, serial,
%                          type, keyed by the tx and rx index columns
%   With parent_file, columns that T shares with that file (read with
%   read_split_csv_rev1) are dropped after checking that they match it
%   row for row on parent_keys; reading joins them back.
%   A manifest <name>_split.csv beside the file records the column order,
%   the groups, and the parent. read_split_csv_rev1 rebuilds T. Keyed
%   groups are split first, then role groups, then the parent's columns,
%   so a keyed group can use a column that a later piece moves.
%
%   groups  struct array: name, keys (string row), cols (string row),
%           roles (string row; empty for a keyed group)
%
%   Checks before anything is written: every moved column is constant
%   within its key, roles agree (one serial per index), parent columns
%   match, and the pieces rebuild T exactly (isequaln).
%
%   info: main_columns, total_columns, files (all files written).
%
%   Errors: retune:splitCsv.
%
%   Built-ins: ismember (table rows), unique, isequaln. Files are written
%   with write_table_atomic_rev1.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    T table
    file (1, 1) string
    opts.groups struct = struct(name={}, keys={}, cols={}, roles={})
    opts.parent_file (1, 1) string = ""
    opts.parent_keys (1, :) string = strings(1, 0)
end

[folder, name, ext] = fileparts(file);
names = string(T.Properties.VariableNames);
M = T;
man = table("order", "", "", strjoin(names, "|"), "", VariableNames=["kind", "name", "keys", "cols", "roles"]);
parts = struct(lookups={{}}, parent=table());
% Keyed groups first, then records by role, then the parent's columns, so
% a keyed group can use columns (like tx_type) that later pieces move;
% read_split_csv_rev1 rebuilds in the reverse order.
grp = opts.groups(:)';
if ~isempty(grp)
    has_roles = arrayfun(@(x) ~isempty(x.roles), grp);
    grp = [grp(~has_roles), grp(has_roles)];
end
for g = grp    % a few groups; built-ins considered: split_constant_columns_rev1 does each
    try
        if isempty(g.roles)
            [M, L] = split_constant_columns_rev1([], M, g.keys, g.cols);
        else
            Ls = cell(1, numel(g.roles));
            for k = 1:numel(g.roles)
                r = g.roles(k);
                [M, Lr] = split_constant_columns_rev1([], M, r, r + "_" + g.cols);
                Ls{k} = renamevars(Lr, [r, r + "_" + g.cols], ["index", g.cols]);
            end
            L = unique(vertcat(Ls{:}), "rows");
            if numel(unique(L.index)) ~= height(L)
                error("retune:splitCsv", "Roles disagree in group %s: an index has more than one value.", g.name);
            end
        end
    catch err
        if err.identifier == "retune:splitColumns"
            error("retune:splitCsv", "Group %s: %s", g.name, err.message);
        end
        rethrow(err);
    end
    parts.lookups{end + 1} = L;
    man = [man; table(string(ternary(isempty(g.roles), "group", "roles")), string(g.name), strjoin(g.keys, "|"), ...
        strjoin(g.cols, "|"), strjoin(g.roles, "|"), VariableNames=man.Properties.VariableNames)]; %#ok<AGROW> a few groups
end
if opts.parent_file ~= ""
    P = read_split_csv_rev1([], opts.parent_file);
    pk = opts.parent_keys;
    shared = setdiff(intersect(string(M.Properties.VariableNames), string(P.Properties.VariableNames), "stable"), pk, "stable");
    [ok, i] = ismember(T(:, pk), P(:, pk), "rows");
    if ~all(ok)
        error("retune:splitCsv", "%d rows have no row in the parent file %s.", nnz(~ok), opts.parent_file);
    end
    differs = shared(arrayfun(@(c) ~isequaln(T.(c), P.(c)(i)), shared));
    if ~isempty(differs)
        error("retune:splitCsv", "Columns differ from the parent file: %s", strjoin(differs, ", "));
    end
    M = removevars(M, shared);
    [~, pn, pe] = fileparts(opts.parent_file);
    man = [man; table("parent", pn + pe, strjoin(pk, "|"), strjoin(shared, "|"), "", VariableNames=man.Properties.VariableNames)];
    parts.parent = P;
end
parts.main = M;
parts.manifest = man;
B = read_split_csv_rev1([], file, parts=parts);
if ~isequaln(B, T)
    error("retune:splitCsv", "The pieces don't rebuild the table exactly.");
end

files = strings(0, 1);
kinds = man.kind;
gi = 0;
for k = find(kinds == "group" | kinds == "roles")'
    gi = gi + 1;
    f = fullfile(folder, name + "_" + man.name(k) + ext);
    write_table_atomic_rev1(parts.lookups{gi}, f);
    files(end + 1, 1) = f; %#ok<AGROW>
end
write_table_atomic_rev1(M, file);
mf = fullfile(folder, name + "_split" + ext);
write_table_atomic_rev1(man, mf);
files = [file; files; mf];
info = struct(main_columns=width(M), total_columns=width(T), files=files);
end

function out = ternary(c, a, b)
if c
    out = a;
else
    out = b;
end
end
