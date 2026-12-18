function [radars, sites, out_csv] = run_inventory_rev1(app, xlsx_file, equip_map_csv, out_folder, opts)
%run_inventory_rev1  GMF Excel pull -> link budget radar table CSV.
%
%   [radars, sites, out_csv] = run_inventory_rev1(app, xlsx_file,
%   equip_map_csv, out_folder) reads the GMF pull, cleans it, keeps the FAA
%   ASR and NOAA WSR-88D records, combines records by site, and writes
%   clean_gmf_<run_id>.csv (one row per record: the radar
%   parameters the link budget reads) and
%   clean_gmf_sites_<run_id>.csv (one row per site) to out_folder. out_csv
%   holds both paths.
%   out_folder must be under data/ (gitignored); the table holds GMF data.
%
%   Name-value options:
%     exclusion_csv  CSV with a gmf_serial column of records to drop
%                    (kept in data/; the committed template has no rows)
%     run_id         text in the output file name (default: timestamp)
%     system_names_csv  exact equipment name -> system name table (default:
%                    config/gmf_system_names_rev1.csv in matlab_gmf_functions,
%                    found from the location of name_systems_rev1)
%     shared_locations_csv  CSV with location_key and simultaneous columns:
%                    locations allowed more than one radar site. simultaneous
%                    false: the radars never operate at the same time
%                    (training center), so they get a not_simultaneous_group;
%                    true: they may, and are paired like any others (kept in
%                    data/; committed template has no rows)
%     allowed_root   folder the outputs must be under (for example the
%                    analysis repo's data/ folder); "" skips the check
%                    (red team RT-08)
%     height_override_csv  CSV with gmf_serial, ant_height_m, reason and
%                    source columns: GMF antenna heights to replace
%                    (apply_height_overrides_rev1); "" (default) uses the
%                    GMF heights
%                    A record with no GMF height passes step 1 only
%                    when this list gives it a height.
%     max_ant_height_m  upper bound on antenna height after overrides; a
%                    record above it stops the run with
%                    retune:antennaHeight (add it to the override list).
%                    Inf (default): no bound
%     merge_pair_mhz, merge_pair_types  above 0: two records of a listed
%                    radar type at one site filed merge_pair_mhz apart count
%                    as one channel, the lower one kept naming its partner
%                    in merged_serials (merge_channel_pairs_rev1); partners
%                    go to clean_gmf_channel_pairs_<run_id>.csv. Off (0) by
%                    default.
%     merge_half_mhz_pairs  true: records filed at f-0.5 and f+0.5 MHz at
%                    one site count as one channel at f, before the site
%                    rules (merge_half_mhz_pairs_rev1); the partners
%                    dropped go to clean_gmf_half_mhz_<run_id>.csv;
%                    false (default)
%     near_agency_km  two kept records of one family from different
%                    agencies closer than this (km) stop the run with
%                    retune:nearAgencyPair after writing
%                    clean_gmf_near_agency_<run_id>.csv; they may be one
%                    radar filed twice, so exclude one record of each
%                    pair. 0 (default): no check
%     near_all_agencies  true: the near_agency_km check also pairs
%                    records of one agency at different sites
%                    (near_agency_pairs_rev2 all_agencies); false (default)
%     allow_conflicts  false (default) stops with retune:siteConflicts after
%                    writing clean_gmf_conflicts_<run_id>.csv when a
%                    location has more than one site; true writes the
%                    files anyway (for review runs only)
%
%   NEXRAD records removed by the site rules are listed in
%   clean_gmf_dropped_<run_id>.csv with the reason. Counts of named
%   radars outside the service and agency filter go to
%   clean_gmf_outside_scope_<run_id>.csv.
%
%   Built-ins: readtable, writetable, iskeyword, fullfile, datetime.

arguments
    app
    xlsx_file (1,1) string {mustBeFile}
    equip_map_csv (1,1) string {mustBeFile}
    out_folder (1,1) string
    opts.exclusion_csv (1,1) string = ""
    opts.run_id (1,1) string = string(datetime("now", Format="yyyyMMdd_HHmmss"))
    opts.system_names_csv (1,1) string = ""
    opts.shared_locations_csv (1,1) string = ""
    opts.allow_conflicts (1,1) logical = false
    opts.allowed_root (1,1) string = ""
    opts.height_override_csv (1,1) string = ""
    opts.max_ant_height_m (1,1) double = Inf
    opts.merge_half_mhz_pairs (1,1) logical = false
    opts.merge_pair_mhz (1,1) double {mustBeNonnegative} = 0
    opts.merge_pair_types (1,:) string = string.empty
    opts.near_agency_km (1,1) double {mustBeNonnegative} = 0
    opts.near_all_agencies (1,1) logical = false
end

if strlength(opts.allowed_root) > 0
    under = @(p, root) startsWith(string(fullfile(p)) + filesep, string(fullfile(root)) + filesep);
    if ~under(out_folder, opts.allowed_root)
        error("retune:outFolder", "Outputs hold GMF data; out_folder %s must be under %s.", ...
            out_folder, opts.allowed_root);
    end
end

% Header on line 1 always: readtable guesses wrong when every column is text.
read_csv = @(f) readtable(f, TextType="string", Delimiter=",", ReadVariableNames=true, ...
    NumHeaderLines=0, VariableNamingRule="preserve");
equip_map = read_csv(equip_map_csv);
if strlength(opts.system_names_csv) == 0
    fn = which("name_systems_rev1");
    if isempty(fn)
        error("retune:gmfFunctions", "matlab_gmf_functions isn't on the path (external/matlab_gmf_functions/src).");
    end
    opts.system_names_csv = fullfile(fileparts(fn), "..", "config", "gmf_system_names_rev1.csv");
end
system_names = read_csv(opts.system_names_csv);

exclude = strings(0, 1);
if strlength(opts.exclusion_csv) > 0
    if ~isfile(opts.exclusion_csv)
        error("retune:exclusionFile", "Exclusion file not found: %s", opts.exclusion_csv);
    end
    ex = read_csv(opts.exclusion_csv);
    if ~ismember("gmf_serial", string(ex.Properties.VariableNames))
        error("retune:exclusionFile", "Exclusion file %s needs a gmf_serial column.", opts.exclusion_csv);
    end
    exclude = ex.gmf_serial;
end

gmf = read_gmf_excel_rev1(app, xlsx_file, extra_text=["AGN", "NOT"]);   % blanking notes
gmf = clean_gmf_rev1(app, gmf);
gmf = name_systems_rev1(app, gmf, system_names);
[sel, outside] = select_radars_rev1(app, gmf, equip_map, exclude);
% Records with no GMF height may pass when the override list gives one.
listed = strings(0, 1);
if strlength(opts.height_override_csv) > 0 && isfile(opts.height_override_csv)
    io = detectImportOptions(opts.height_override_csv, Delimiter=",");
    io = setvartype(io, "string");
    io.SelectedVariableNames = intersect("gmf_serial", io.VariableNames);
    if ~isempty(io.SelectedVariableNames)
        listed = strtrim(readtable(opts.height_override_csv, io).gmf_serial);
    end
end
radars = build_radar_table_rev1(app, sel, missing_height_ok=listed);
if strlength(opts.height_override_csv) > 0
    radars = apply_height_overrides_rev1(app, radars, opts.height_override_csv, max_height_m=opts.max_ant_height_m);
end
if any(~isfinite(radars.ant_height_m))
    error("retune:radarTable", "%d records have no antenna height after the overrides (first serial: %s).", ...
        nnz(~isfinite(radars.ant_height_m)), radars.gmf_serial(find(~isfinite(radars.ant_height_m), 1)));
end
tall = radars.ant_height_m > opts.max_ant_height_m;
if any(tall)
    error("retune:antennaHeight", "%d records have an antenna height above %g m; list them in the height override CSV: %s.", ...
        nnz(tall), opts.max_ant_height_m, strjoin(compose("%s %g m", strtrim(radars.gmf_serial(tall)), radars.ant_height_m(tall)), "; "));
end
dropped_half = radars([], :);
if opts.merge_half_mhz_pairs
    [radars, dropped_half] = merge_half_mhz_pairs_rev1(app, radars);
end
dropped_pair = radars([], :);
if opts.merge_pair_mhz > 0
    if isempty(opts.merge_pair_types)
        error("retune:channelPairs", "merge_pair_mhz needs merge_pair_types (the radar types it applies to).");
    end
    [radars, dropped_pair] = merge_channel_pairs_rev1(app, radars, opts.merge_pair_mhz, opts.merge_pair_types);
end
shared = strings(0, 1);
together = strings(0, 1);
if strlength(opts.shared_locations_csv) > 0
    if ~isfile(opts.shared_locations_csv)
        error("retune:sharedLocation", "Shared locations file not found: %s", opts.shared_locations_csv);
    end
    sh = read_csv(opts.shared_locations_csv);
    if ~all(ismember(["location_key", "simultaneous"], string(sh.Properties.VariableNames)))
        error("retune:sharedLocation", "File %s needs location_key and simultaneous columns.", opts.shared_locations_csv);
    end
    sim = lower(string(sh.simultaneous));
    if ~all(ismember(sim, ["true", "false"]))
        error("retune:sharedLocation", "simultaneous must be true or false in %s.", opts.shared_locations_csv);
    end
    shared = sh.location_key(sim == "false");
    together = sh.location_key(sim == "true");
end
[radars, conflicts, dropped] = apply_site_rules_rev1(app, radars, equip_map, shared, together);

if ~isfolder(out_folder)
    mkdir(out_folder);
end
writetable(outside, fullfile(out_folder, "clean_gmf_outside_scope_" + opts.run_id + ".csv"));
if height(dropped) > 0
    writetable(dropped, fullfile(out_folder, "clean_gmf_dropped_" + opts.run_id + ".csv"));
end
if height(dropped_pair) > 0
    writetable(dropped_pair, fullfile(out_folder, "clean_gmf_channel_pairs_" + opts.run_id + ".csv"));
end
if height(dropped_half) > 0
    writetable(dropped_half, fullfile(out_folder, "clean_gmf_half_mhz_" + opts.run_id + ".csv"));
end
if height(conflicts) > 0
    conflict_csv = fullfile(out_folder, "clean_gmf_conflicts_" + opts.run_id + ".csv");
    writetable(conflicts, conflict_csv);
    if ~opts.allow_conflicts
        error("retune:siteConflicts", ...
            "%d records break a site rule; review %s and add the records not used to the exclusion CSV.", ...
            height(conflicts), conflict_csv);
    end
    lb_log_rev1(app, "Conflicts allowed for this run; see " + conflict_csv);
end
if opts.near_agency_km > 0
    near = near_agency_pairs_rev2(app, radars, opts.near_agency_km, all_agencies=opts.near_all_agencies);
    if height(near) > 0
        near_csv = fullfile(out_folder, "clean_gmf_near_agency_" + opts.run_id + ".csv");
        writetable(near, near_csv);
        error("retune:nearAgencyPair", ...
            "%d record pairs of one family at different sites or agencies are under %g km apart (may be one radar); exclude one record of each: %s", ...
            height(near), opts.near_agency_km, near_csv);
    end
end
sites = build_radar_sites_rev1(app, radars);

names = [string(radars.Properties.VariableNames), string(sites.Properties.VariableNames)];
if any(iskeyword(names))
    error("retune:keywordColumn", "Column name is a MATLAB keyword: %s", ...
        strjoin(names(iskeyword(names)), ", "));
end

out_csv = [fullfile(out_folder, "clean_gmf_" + opts.run_id + ".csv"); ...
    fullfile(out_folder, "clean_gmf_sites_" + opts.run_id + ".csv")];
writetable(radars, out_csv(1));
writetable(sites, out_csv(2));

summary = groupcounts(radars, "radar_type");
for k = 1:height(summary)
    lb_log_rev1(app, sprintf("  %s: %d records at %d sites", summary.radar_type(k), ...
        summary.GroupCount(k), sum(sites.radar_type == summary.radar_type(k))));
end
lb_log_rev1(app, "Wrote " + strjoin(out_csv, " and "));
end
