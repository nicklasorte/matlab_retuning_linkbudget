function T = read_split_csv_rev1(app, file, opts)
%read_split_csv_rev1  Read a table written by write_split_csv_rev1, whole.
%
%   T = read_split_csv_rev1(app, file) reads file and, when a manifest
%   <name>_split.csv sits beside it, joins back the parent file's columns
%   and every companion CSV, then restores the original column order. A
%   file without a manifest is read as it is. Text is read as string.
%
%   Built-ins: readtable, ismember (table rows), join by index.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    file (1, 1) string
    opts.parts = []          % in-memory pieces (used by write_split_csv_rev1 to check before writing)
end

[folder, name, ext] = fileparts(file);
if isempty(opts.parts)
    T = read_plain(file);
    mf = fullfile(folder, name + "_split" + ext);
    if ~isfile(mf)
        return
    end
    man = read_plain(mf);
    for v = ["name", "keys", "cols", "roles"]
        man.(v) = string(man.(v));
        man.(v)(ismissing(man.(v))) = "";
    end
    lookups = {};
    P = table();
    for k = 1:height(man)
        if man.kind(k) == "group" || man.kind(k) == "roles"
            lookups{end + 1} = read_plain(fullfile(folder, name + "_" + man.name(k) + ext)); %#ok<AGROW> a few groups
        elseif man.kind(k) == "parent"
            P = read_split_csv_rev1([], fullfile(folder, man.name(k)));
        end
    end
else
    T = opts.parts.main;
    man = opts.parts.manifest;
    lookups = opts.parts.lookups;
    P = opts.parts.parent;
end

order = split_bar(man.cols(man.kind == "order"));
% Pieces were split in manifest order; rebuild in reverse. Lookups are
% numbered in manifest order.
lk = cumsum(man.kind == "group" | man.kind == "roles");
for k = height(man):-1:1    % a few pieces; built-ins considered: ismember on table rows keeps T's order
    gi = lk(k);
    switch man.kind(k)
        case "parent"
            pk = split_bar(man.keys(k));
            add = split_bar(man.cols(k));
            [ok, i] = ismember(T(:, pk), P(:, pk), "rows");
            if ~all(ok)
                error("retune:splitCsv", "%d rows have no row in the parent file.", nnz(~ok));
            end
            T = [T, P(i, add)]; %#ok<AGROW>
        case "group"
            T = join_constant_columns_rev1([], T, lookups(gi));
        case "roles"
            L = lookups{gi};
            cols = split_bar(man.cols(k));
            for r = split_bar(man.roles(k))
                [ok, i] = ismember(T.(r), L.index);
                if ~all(ok)
                    error("retune:splitCsv", "%d %s values have no row in the records file.", nnz(~ok), r);
                end
                V = L(i, cols);
                V.Properties.VariableNames = cellstr(r + "_" + cols);
                T = [T, V]; %#ok<AGROW>
            end
    end
end
T = T(:, order);
end

function T = read_plain(file)
T = readtable(file, TextType="string", Delimiter=",");
end

function s = split_bar(x)
if x == ""
    s = strings(1, 0);
else
    s = split(x, "|")';
end
end
