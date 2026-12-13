function info = write_link_budget_csv_rev1(app, rows, evaluated, out_csv, opts)
%write_link_budget_csv_rev1  Write the link budget CSV: pairs above 0 MHz only.
%
%   info = write_link_budget_csv_rev1(app, rows, evaluated, out_csv) writes
%   the rows whose delta_f_required_mhz is above 0 MHz, plus pairs flagged
%   icm_unsolvable (NaN), to out_csv, and every evaluated pair to
%   <out_csv name>_evaluated.csv beside it. No row in the CSV means 0 MHz
%   for every pair in the evaluated list.
%
%   Checks before writing: every written pair is in the evaluated list
%   (retune:linkBudgetCoverage); no column is a MATLAB keyword, so the file
%   reads back (retune:columnName); out_csv is under allowed_root when
%   given (retune:outputPath). Each file is written to a temporary name in
%   the same folder and moved into place atomically.
%
%   info: n_rows, n_evaluated, csv, evaluated_csv.
%
%   Built-ins: writetable, iskeyword, ismember, java.nio.file.Files.move
%   (atomic; movefile isn't).

arguments
    app
    rows table
    evaluated table
    out_csv (1, 1) string
    opts.allowed_root (1, 1) string = ""
end

if opts.allowed_root ~= ""
    root = string(java.io.File(char(opts.allowed_root)).getCanonicalPath());
    target = string(java.io.File(char(out_csv)).getCanonicalPath());
    if ~startsWith(target, root + filesep)
        error("retune:outputPath", "Output %s is outside %s.", out_csv, opts.allowed_root);
    end
end
names = string([rows.Properties.VariableNames, evaluated.Properties.VariableNames]);
kw = names(arrayfun(@iskeyword, names));
if ~isempty(kw)
    error("retune:columnName", "Column names are MATLAB keywords: %s", strjoin(unique(kw), ", "));
end

keep = rows.delta_f_required_mhz > 0 | (isnan(rows.delta_f_required_mhz) & rows.basis == "icm_unsolvable");
out = rows(keep, :);
if ~all(ismember(out.pair_id, evaluated.pair_id))
    error("retune:linkBudgetCoverage", "%d written pairs aren't in the evaluated list.", ...
        sum(~ismember(out.pair_id, evaluated.pair_id)));
end

[folder, name] = fileparts(out_csv);
if folder ~= "" && ~isfolder(folder)
    mkdir(folder);
end
ev_csv = fullfile(folder, name + "_evaluated.csv");
atomic_write(out, out_csv);
atomic_write(evaluated, ev_csv);
info = struct(n_rows=height(out), n_evaluated=height(evaluated), csv=out_csv, evaluated_csv=ev_csv);
lb_log_rev1(app, sprintf("Link budget CSV: %d rows above 0 MHz of %d evaluated pairs -> %s", ...
    height(out), height(evaluated), out_csv));
end

function atomic_write(t, file)
[folder, name, ext] = fileparts(file);
tmp = fullfile(folder, name + ".part_" + string(randi(1e9)) + ext);
writetable(t, tmp);
copt = javaArray("java.nio.file.CopyOption", 2);
copt(1) = java.nio.file.StandardCopyOption.REPLACE_EXISTING;
copt(2) = java.nio.file.StandardCopyOption.ATOMIC_MOVE;
java.nio.file.Files.move(java.io.File(char(tmp)).toPath(), java.io.File(char(file)).toPath(), copt);
end
