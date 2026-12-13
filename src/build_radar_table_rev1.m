function radars = build_radar_table_rev1(app, sel)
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
%                      rounding forms the key only)
%     n_records_at_site  records sharing site_id
%     num_ant_heights  distinct heights in the GMF XAH field
%     dup_location     more than one site shares location_key (two ASRs at
%                      one airport, or two NEXRAD sites under one name)
%
%   Errors with retune:radarTable when a record lacks a location, a
%   frequency, or an antenna height.
%
%   Built-ins: findgroups, accumarray, regexprep, table.

arguments
    app
    sel table
end

bad_loc = ~isfinite(sel.XLatDD) | ~isfinite(sel.XLonDD);
bad_freq = ~isfinite(sel.FRQMHz);
bad_h = ~isfinite(sel.AntHeightM);
if any(bad_loc | bad_freq | bad_h)
    error("retune:radarTable", ...
        "%d records lack a location, %d a frequency, %d an antenna height (first serial: %s).", ...
        sum(bad_loc), sum(bad_freq), sum(bad_h), sel.SER(find(bad_loc | bad_freq | bad_h, 1)));
end

n = height(sel);
radars = table( ...
    strtrim(sel.SER), sel.AgencyShort, sel.XALClean, sel.XSCClean, ...
    sel.RadarType, sel.Family, sel.EquipName, ...
    sel.XLatDD, sel.XLonDD, sel.AntHeightM, sel.FRQMHz, sel.IsStandby, sel.GmfRow, ...
    VariableNames=["gmf_serial", "agency", "city", "state", "radar_type", "family", ...
    "equip_name", "lat_deg", "lon_deg", "ant_height_m", "gmf_freq_mhz", "is_standby", "gmf_row"]);
radars.location_key = radars.family + "|" + radars.state + "|" + normalize_city(radars.city);

if n == 0
    radars.site_id = zeros(0, 1);
    radars.n_records_at_site = zeros(0, 1);
    radars.num_ant_heights = zeros(0, 1);
    radars.dup_location = false(0, 1);
    lb_log_rev1(app, "Radar table is empty");
    return
end

% Site key: rev2 grouped by type, city, state, and lat/lon rounded to 2 decimals.
site_id = findgroups(radars.radar_type, radars.city, radars.state, ...
    round(radars.lat_deg, 2), round(radars.lon_deg, 2));
counts = accumarray(site_id, 1);
radars.site_id = site_id;
radars.n_records_at_site = counts(site_id);
radars.num_ant_heights = sel.NumAntHeights;

% More than one site at one location key.
loc = findgroups(radars.location_key);
sites_per_loc = accumarray(loc, site_id, [], @(s) numel(unique(s)));
radars.dup_location = sites_per_loc(loc) > 1;

radars = sortrows(radars, ["family", "radar_type", "site_id", "gmf_freq_mhz"]);

lb_log_rev1(app, sprintf("Radar table: %d records at %d sites (%d records share a location with another site)", ...
    n, max(site_id), sum(radars.dup_location)));
end

function c = normalize_city(c)
% Spell out FT and ST and collapse spaces so DALLAS FT WORTH matches
% DALLAS FORT WORTH. Built-ins considered: regexprep (used); replace
% would also change FT inside words.
c = upper(strtrim(c));
c = regexprep(c, "\<FT\>\.?", "FORT");
c = regexprep(c, "\<ST\>\.?", "SAINT");
c = regexprep(c, "\s+", " ");
end
