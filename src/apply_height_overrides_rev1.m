function radars = apply_height_overrides_rev1(app, radars, override_csv, opts)
%apply_height_overrides_rev1  Replace GMF antenna heights listed in an override CSV.
%
%   radars = apply_height_overrides_rev1(app, radars, override_csv) reads
%   override_csv (columns gmf_serial, ant_height_m, reason, source; one row
%   per record) and sets radars.ant_height_m for each listed record. Use it
%   for GMF heights that are wrong, for example a site elevation filed as
%   the antenna height.
%
%   With at least one row, two variables are added:
%     gmf_ant_height_m  the height as the GMF gives it
%     height_override   true for records whose height was replaced
%   A list with no rows returns radars unchanged (no added variables), so a
%   run without overrides writes the same table as before.
%
%   Serials match after strtrim; inner spaces must match as written.
%
%   apply_height_overrides_rev1(..., max_height_m=m) also rejects a listed
%   height above m (default Inf: no bound).
%
%   Errors (retune:heightOverride): file not found, a missing column, a
%   serial listed twice, a serial with no record in radars, a height that
%   isn't a finite number above 0 m, or a height above max_height_m.
%
%   Built-ins: readlines, delimitedTextImportOptions, readtable, str2double,
%   ismember.

arguments
    app
    radars table
    override_csv (1, 1) string
    opts.max_height_m (1, 1) double = Inf
end

if ~isfile(override_csv)
    error("retune:heightOverride", "Height override file not found: %s", override_csv);
end
% Header from the first line, so a file with no rows still reads its
% columns (detectImportOptions guesses names from data rows).
first = readlines(override_csv, EmptyLineRule="skip");
if isempty(first)
    error("retune:heightOverride", "Height override file %s is empty.", override_csv);
end
names = strtrim(split(first(1), ","))';
need = ["gmf_serial", "ant_height_m", "reason", "source"];
missing = setdiff(need, names);
if ~isempty(missing)
    error("retune:heightOverride", "Height override file %s lacks: %s.", override_csv, strjoin(missing, ", "));
end
io = delimitedTextImportOptions(VariableNames=names, VariableTypes=repmat("string", 1, numel(names)), ...
    DataLines=[2, Inf], Delimiter=",", EmptyLineRule="skip");
T = readtable(override_csv, io);
if height(T) == 0
    return
end

ser = strtrim(T.gmf_serial);
if numel(unique(ser)) ~= numel(ser)
    [u, ~, j] = unique(ser);
    error("retune:heightOverride", "Serial listed twice in %s: %s.", override_csv, strjoin(u(accumarray(j, 1) > 1), "; "));
end
h = str2double(T.ant_height_m);
bad = ~(isfinite(h) & h > 0);
if any(bad)
    error("retune:heightOverride", "Heights must be finite numbers above 0 m in %s (serial %s: ""%s"").", ...
        override_csv, ser(find(bad, 1)), T.ant_height_m(find(bad, 1)));
end
if any(h > opts.max_height_m)
    error("retune:heightOverride", "Override heights above %g m in %s: %s.", opts.max_height_m, override_csv, ...
        strjoin(compose("%s %g m", ser(h > opts.max_height_m), h(h > opts.max_height_m)), "; "));
end
[found, loc] = ismember(ser, strtrim(radars.gmf_serial));
if ~all(found)
    error("retune:heightOverride", "%d override serials match no record: %s.", sum(~found), strjoin(ser(~found), "; "));
end

radars.gmf_ant_height_m = radars.ant_height_m;
radars.height_override = false(height(radars), 1);
radars.ant_height_m(loc) = h;
radars.height_override(loc) = true;
detail = compose("%s %g m (GMF %g m)", ser, h, radars.gmf_ant_height_m(loc));
lb_log_rev1(app, sprintf("Height overrides: %d records: %s", numel(ser), strjoin(detail, "; ")));
end
