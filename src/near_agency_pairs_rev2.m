function pairs = near_agency_pairs_rev2(app, radars, max_km, opts)
%near_agency_pairs_rev2  Records of one family closer than a distance (any agency with all_agencies).
%
%   pairs = near_agency_pairs_rev2(app, radars, max_km) returns every pair
%   of records in radars with the same family and different agencies
%   whose distance on the WGS84 ellipsoid is below max_km, as
%   near_agency_pairs_rev1 does.
%
%   pairs = near_agency_pairs_rev2(..., all_agencies=true) also returns
%   pairs from one agency at different sites (site_id differs), so two
%   radars of one family under max_km apart are caught whatever their
%   agencies. Records at one site are one radar and aren't paired.
%
%   radars  table with gmf_serial, agency, family, lat_deg, lon_deg, and
%           site_id when all_agencies is true
%   pairs   table: serial_a, serial_b, agency_a, agency_b, family,
%           distance_km (one row per unordered pair)
%
%   Built-ins: distance with wgs84Ellipsoid (Mapping Toolbox); nchoosek
%   considered for the pair list; the pairs come from find on the upper
%   triangle of the family and agency or site mask.
arguments
    app %#ok<INUSA> headless-first signature
    radars table
    max_km (1, 1) double {mustBeNonnegative}
    opts.all_agencies (1, 1) logical = false
end
fam = string(radars.family);
ag = string(radars.agency);
other = ag ~= ag';
if opts.all_agencies
    if ~ismember("site_id", string(radars.Properties.VariableNames))
        error("retune:nearPairsInput", "all_agencies needs a site_id column to tell records of one radar apart.");
    end
    sid = string(radars.site_id);
    other = other | sid ~= sid';
end
mask = triu(fam == fam' & other, 1);
[i, j] = find(mask);
i = i(:); j = j(:);
d = distance(radars.lat_deg(i), radars.lon_deg(i), radars.lat_deg(j), radars.lon_deg(j), wgs84Ellipsoid("km"));
keep = d < max_km;
i = i(keep); j = j(keep); d = d(keep);
pairs = table(string(radars.gmf_serial(i)), ag(i), ag(j), fam(i), d, ...
    VariableNames=["serial_a", "agency_a", "agency_b", "family", "distance_km"]);
pairs = addvars(pairs, string(radars.gmf_serial(j)), After="serial_a", NewVariableNames="serial_b");
end
