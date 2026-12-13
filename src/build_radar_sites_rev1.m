function sites = build_radar_sites_rev1(app, radars)
%build_radar_sites_rev1  Combine radar records into one row per site.
%
%   sites = build_radar_sites_rev1(app, radars) merges the records of the
%   table from build_radar_table_rev1 that share a site_id, the way the
%   rev2 driver merged rows with merge_uni_gmf_rows_rev1 (missing from
%   nicklasorte/2.7GHz_retuning. Each site row has:
%     site_id, site_name   site_name is agency letters + site_id + type,
%                          like the commented rev2 label ("FAA12ASR-9")
%     radar_type, family, agency, city, state
%     lat_deg, lon_deg     the site's first record (rev2: "just pick one")
%     loc_spread_km        largest distance from that point to another
%                          record at the site, km (0 for one location)
%     ant_height_m         first record's height; ant_heights_m lists all
%     gmf_serials          record serials, ";"-separated
%     gmf_freqs_mhz        record frequencies, ";"-separated, ascending
%     n_records            records at the site
%     n_frequencies        distinct frequencies at the site
%     dup_location       carried from the record table
%     not_simultaneous_group  carried from apply_site_rules_rev1 ("" if absent)
%
%   The rev2 driver noted that a WSR-88D's second frequency can be a
%   standby frequency; this function keeps every frequency and reports
%   the count so the link budget can decide (open question).
%
%   Built-ins: findgroups, splitapply, distance, wgs84Ellipsoid, strjoin.

arguments
    app
    radars table
end

if height(radars) == 0
    error("retune:radarSites", "Radar table is empty; nothing to combine.");
end

% Keep record order stable within a site so "first record" is reproducible.
if ~ismember("not_simultaneous_group", string(radars.Properties.VariableNames))
    radars.not_simultaneous_group = strings(height(radars), 1);
end
radars = sortrows(radars, ["site_id", "gmf_serial"]);
[g, site_id] = findgroups(radars.site_id);
first = splitapply(@(i) i(1), (1:height(radars))', g);

ellipsoid = wgs84Ellipsoid("km");
spread = splitapply(@(la, lo) max(distance(la(1), lo(1), la, lo, ellipsoid)), ...
    radars.lat_deg, radars.lon_deg, g);

join_text = @(s) {strjoin(unique(s, "stable"), ";")};
join_num = @(x) {strjoin(compose("%.15g", unique(x)), ";")};

agency_letters = regexprep(radars.gmf_serial(first), "[^A-Za-z]", "");
sites = table( ...
    site_id, agency_letters + site_id + radars.radar_type(first), ...
    radars.radar_type(first), radars.family(first), radars.agency(first), ...
    radars.city(first), radars.state(first), ...
    radars.lat_deg(first), radars.lon_deg(first), spread, ...
    radars.ant_height_m(first), string(splitapply(join_num, radars.ant_height_m, g)), ...
    string(splitapply(join_text, radars.gmf_serial, g)), ...
    string(splitapply(join_num, radars.gmf_freq_mhz, g)), ...
    splitapply(@numel, radars.gmf_serial, g), ...
    splitapply(@(f) numel(unique(f)), radars.gmf_freq_mhz, g), ...
    splitapply(@any, radars.dup_location, g), radars.not_simultaneous_group(first), ...
    VariableNames=["site_id", "site_name", "radar_type", "family", "agency", ...
    "city", "state", "lat_deg", "lon_deg", "loc_spread_km", ...
    "ant_height_m", "ant_heights_m", "gmf_serials", "gmf_freqs_mhz", ...
    "n_records", "n_frequencies", "dup_location", "not_simultaneous_group"]);

lb_log_rev1(app, sprintf("Combined %d records into %d sites (%d flagged as possible duplicates)", ...
    height(radars), height(sites), sum(sites.dup_location)));
end
