function radars = build_radar_table_rev1(app, sel, opts)
%build_radar_table_rev1  Build the link budget radar table, one row per GMF record.
%
%   radars = build_radar_table_rev1(app, sel) takes the table from
%   select_radars_rev1 and returns one row per GMF record (the link budget
%   pairs records, not sites) with these variables:
%     gmf_serial, agency, city, state, radar_type, family, equip_name,
%     lat_deg, lon_deg   unrounded GMF location
%     ant_height_m, gmf_freq_mhz
%     is_standby       SUP notes a standby frequency
%     gmf_row          row in the GMF pull (file order)
%     location_key     family + state + city name, with FT and ST spelled
%                      out and spaces collapsed. All ATC types share one
%                      key per airport: an airport has one ASR.
%     site_id          sites numbered 1..N: same radar type, city, state, and
%                      location rounded to 0.01 deg (rev2 driver grouping;
%                      rounding forms the key only). Rounding cells that
%                      touch (one cell apart in latitude and longitude) are
%                      joined, so a site that straddles a rounding line
%                      stays one site (red team RT-04). Records of one
%                      radar type at the same point (under about 1 m,
%                      5 decimal places of a degree) are one site whatever
%                      the city name: a radar filed twice under two names.
%                      Its records share the location key of the first one
%                      in GMF order.
%     n_records_at_site  records sharing site_id
%     num_ant_heights  distinct heights in the GMF XAH field
%     dup_location     more than one site shares location_key (two ASRs at
%                      one airport, or two NEXRAD sites under one name)
%     blank_note, blank_kind, blank_condition, blank_sectors_deg,
%     blank_half_width_deg, blank_toward_lat_deg, blank_toward_lon_deg,
%     blank_target     blanking notes in the record's SUP (and AGN, NOT when
%                      read) parsed by gmf_blanking_notes_rev1; a record with
%                      no note gets the note of another record of its site
%                      (one radar)
%     blank_source_serial  the record the note came from ("" for none)
%
%   radars = build_radar_table_rev1(app, sel, missing_height_ok=serials)
%   lets the listed records through with no antenna height (NaN), for a
%   height override list to fill.
%
%   Errors with retune:radarTable when a record lacks a location, a
%   frequency, or an antenna height (outside missing_height_ok), and with retune:duplicateSerial when a
%   serial appears twice (red team RT-06).
%
%   Built-ins: findgroups, accumarray, regexprep, graph, conncomp, table.

arguments (Input)
    app
    sel table
    opts.missing_height_ok (:, 1) string = strings(0, 1)
end
arguments (Output)
    radars {must_be_radar_table(radars)}
end

bad_loc = ~isfinite(sel.XLatDD) | ~isfinite(sel.XLonDD);
bad_freq = ~isfinite(sel.FRQMHz);
bad_h = ~isfinite(sel.AntHeightM) & ~ismember(strtrim(sel.SER), strtrim(opts.missing_height_ok));
if any(bad_loc | bad_freq | bad_h)
    error("retune:radarTable", ...
        "%d records lack a location, %d a frequency, %d an antenna height (first serial: %s).", ...
        sum(bad_loc), sum(bad_freq), sum(bad_h), sel.SER(find(bad_loc | bad_freq | bad_h, 1)));
end

[u_ser, ~, i_ser] = unique(strtrim(sel.SER));
n_ser = accumarray(i_ser, 1);
if any(n_ser > 1)
    error("retune:duplicateSerial", "%d serials appear more than once (first: %s).", ...
        sum(n_ser > 1), u_ser(find(n_ser > 1, 1)));
end

n = height(sel);
radars = table( ...
    strtrim(sel.SER), sel.AgencyShort, sel.XALClean, sel.XSCClean, ...
    sel.RadarType, sel.Family, sel.EquipName, ...
    sel.XLatDD, sel.XLonDD, sel.AntHeightM, sel.FRQMHz, sel.IsStandby, sel.GmfRow, ...
    VariableNames=["gmf_serial", "agency", "city", "state", "radar_type", "family", ...
    "equip_name", "lat_deg", "lon_deg", "ant_height_m", "gmf_freq_mhz", "is_standby", "gmf_row"]);
radars.location_key = radars.family + "|" + radars.state + "|" + normalize_city(radars.city);
bl = gmf_blanking_notes_rev1(app, sel);
bcols = ["blank_note", "blank_kind", "blank_condition", "blank_sectors_deg", "blank_half_width_deg", ...
    "blank_toward_lat_deg", "blank_toward_lon_deg", "blank_target"];
radars = [radars, bl(:, bcols)];
radars.blank_source_serial = strings(n, 1);
radars.blank_source_serial(radars.blank_kind ~= "") = radars.gmf_serial(radars.blank_kind ~= "");

if n == 0
    radars.site_id = zeros(0, 1);
    radars.n_records_at_site = zeros(0, 1);
    radars.num_ant_heights = zeros(0, 1);
    radars.dup_location = false(0, 1);
    lb_log_rev1(app, "Radar table is empty");
    return
end

[site_id, n_joined] = site_ids(radars);
if n_joined > 0
    lb_log_rev1(app, sprintf("Sites: %d records in sites joined at the same point under different city names", n_joined));
end
counts = accumarray(site_id, 1);
radars.site_id = site_id;
radars.n_records_at_site = counts(site_id);
radars.num_ant_heights = sel.NumAntHeights;
% One site, one location key: a radar filed under two names keeps the name of
% its first record in GMF order, so the steps that group records by site,
% type and location key see one radar, not two. Built-ins considered:
% splitapply (needs a cell for text); accumarray finds the first rows.
[~, by_row] = sort(radars.gmf_row);
first_row = accumarray(site_id(by_row), by_row, [], @(r) r(1));
radars.location_key = radars.location_key(first_row(site_id));

% More than one site at one location key.
loc = findgroups(radars.location_key);
sites_per_loc = accumarray(loc, site_id, [], @(s) numel(unique(s)));
radars.dup_location = sites_per_loc(loc) > 1;

% A blanking note binds the radar: records of a site with no note get the
% note of the first record of the site that has one.
for k = find(radars.blank_kind ~= "")'
    to = radars.site_id == radars.site_id(k) & radars.blank_kind == "";
    radars(to, bcols) = repmat(radars(k, bcols), nnz(to), 1);
    radars.blank_source_serial(to) = radars.gmf_serial(k);
end

radars = sortrows(radars, ["family", "radar_type", "site_id", "gmf_freq_mhz"]);

lb_log_rev1(app, sprintf("Radar table: %d records at %d sites (%d records share a location with another site)", ...
    n, max(site_id), sum(radars.dup_location)));
end

function c = normalize_city(c)
% Punctuation to spaces, then spell out FT, ST, and MT, so DALLAS-FT WORTH
% matches DALLAS FORT WORTH (red team RT-05). Built-ins considered:
% regexprep (used); replace would also change FT inside words.
c = upper(c);
c = regexprep(c, "[^A-Z0-9]", " ");
c = regexprep(c, "\<FT\>", "FORT");
c = regexprep(c, "\<ST\>", "SAINT");
c = regexprep(c, "\<MT\>", "MOUNT");
c = strtrim(regexprep(c, "\s+", " "));
end

function [site_id, n_joined] = site_ids(radars)
% Rev2 site key: type, city, state, and lat/lon rounded to 0.01 deg. Cells
% of one key that touch (at most one cell apart in each coordinate) are
% joined. Records of one type at the same point (lat/lon to 5 decimal
% places, about 1 m) are joined too, whatever the city name. n_joined
% counts records whose site that last rule changed. Built-ins considered:
% findgroups (cells and points), graph and conncomp (joining).
key = findgroups(radars.radar_type, radars.city, radars.state);
ilat = round(radars.lat_deg*100);
ilon = round(radars.lon_deg*100);
[cells, ~, cell_of] = unique([key, ilat, ilon], "rows");
nc = size(cells, 1);
[a, b] = find(triu(true(nc), 1) & cells(:, 1) == cells(:, 1)' ...
    & abs(cells(:, 2) - cells(:, 2)') <= 1 & abs(cells(:, 3) - cells(:, 3)') <= 1);
comp_key = conncomp(graph(a, b, [], nc))';
by_key = comp_key(cell_of);
% Same type, same point: join those components.
pt = findgroups(radars.radar_type, round(radars.lat_deg*1e5), round(radars.lon_deg*1e5));
n = height(radars);
first_of_pt = accumarray(pt, (1:n)', [], @min);
nk = max(by_key);
s = by_key;
t = by_key(first_of_pt(pt));
keep = s ~= t;
comp = conncomp(graph(s(keep), t(keep), [], nk))';
[~, ~, site_id] = unique(comp(by_key), "stable");
[~, ~, before] = unique(by_key, "stable");
moved = false(n, 1);
for k = unique(site_id(keep))'    % few joined sites; built-ins considered: none counts records per joined pair directly
    in_site = site_id == k;
    moved(in_site) = numel(unique(before(in_site))) > 1;
end
n_joined = nnz(moved);
end

function must_be_radar_table(T)
% Locations on the globe and frequencies at or above 0 MHz. Antenna heights
% aren't checked here: a listed record may have none until the override list
% fills it.
must_have_numbers_rev1(T, "lat_deg", -90, 90)
must_have_numbers_rev1(T, "lon_deg", -180, 180)
must_have_numbers_rev1(T, "gmf_freq_mhz", 0, Inf)
end
