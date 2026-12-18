function pairs = near_agency_pairs_rev1(app, radars, max_km)
%near_agency_pairs_rev1  Records of one family from different agencies closer than a distance.
%
%   Superseded by near_agency_pairs_rev2 (all_agencies option); kept for
%   reproducibility.
%
%   pairs = near_agency_pairs_rev1(app, radars, max_km) returns every pair
%   of records in radars with the same family and different agencies
%   whose distance on the WGS84 ellipsoid is below max_km. Such a pair
%   may be one radar filed twice (one record per agency), so step 1 stops
%   on it until one record is excluded or the pair is accepted (red team
%   RT-07, December 16, 2026).
%
%   radars  table with gmf_serial, agency, family, lat_deg, lon_deg
%   pairs   table: serial_a, serial_b, agency_a, agency_b, family,
%           distance_km (one row per unordered pair)
%
%   Built-ins: distance with wgs84Ellipsoid (Mapping Toolbox), nchoosek
%   considered for the pair list; the pairs come from find on the
%   upper triangle of the same-family, different-agency mask.
arguments
    app %#ok<INUSA> headless-first signature
    radars table
    max_km (1, 1) double {mustBeNonnegative}
end
n = height(radars);
fam = string(radars.family);
ag = string(radars.agency);
mask = triu(fam == fam' & ag ~= ag', 1);
[i, j] = find(mask);
d = distance(radars.lat_deg(i), radars.lon_deg(i), radars.lat_deg(j), radars.lon_deg(j), wgs84Ellipsoid("km"));
keep = d < max_km;
i = i(keep); j = j(keep); d = d(keep);
pairs = table(string(radars.gmf_serial(i)), string(radars.gmf_serial(j)), ag(i), ag(j), fam(i), d, ...
    VariableNames=["serial_a", "serial_b", "agency_a", "agency_b", "family", "distance_km"]);
if n == 0
    pairs = pairs([], :);
end
end
