function [pairs, info] = build_pair_list_rev1(app, radars)
%build_pair_list_rev1  Every directed transmitter-receiver pair of radar records.
%
%   [pairs, info] = build_pair_list_rev1(app, radars) takes the record
%   table from step 1 (one row per GMF record, with gmf_serial, radar_type,
%   family, lat_deg, lon_deg, ant_height_m, gmf_freq_mhz, site_id, and
%   not_simultaneous_group) and returns one row per ordered pair (tx, rx),
%   tx ~= rx. Pairs whose records share a nonempty not_simultaneous_group
%   are left out: those radars never transmit at the same time.
%
%   pairs columns: tx, rx (row numbers in radars), tx_serial, rx_serial,
%   tx_type, rx_type, distance_km (WGS-84 geodesic), az_tx_deg (azimuth
%   from tx to rx, deg from north), az_rx_deg (from rx to tx), same_site.
%
%   info fields: n_records, n_possible (n*(n-1)), n_excluded_shared,
%   n_pairs.
%
%   Built-ins: ndgrid, distance and azimuth with wgs84Ellipsoid (Mapping
%   Toolbox).

arguments
    app
    radars table
end

need = ["gmf_serial", "radar_type", "lat_deg", "lon_deg", "site_id", "not_simultaneous_group"];
missing = setdiff(need, string(radars.Properties.VariableNames));
if ~isempty(missing)
    error("retune:pairList", "radars table is missing: %s", strjoin(missing, ", "));
end

n = height(radars);
[tx, rx] = ndgrid(1:n, 1:n);
tx = tx(:);
rx = rx(:);
keep = tx ~= rx;
grp = string(radars.not_simultaneous_group);
shared = grp(tx) ~= "" & grp(tx) == grp(rx) & keep;
keep = keep & ~shared;
tx = tx(keep);
rx = rx(keep);

ell = wgs84Ellipsoid("km");
lat = radars.lat_deg;
lon = radars.lon_deg;
d = distance(lat(tx), lon(tx), lat(rx), lon(rx), ell);
az_t = azimuth(lat(tx), lon(tx), lat(rx), lon(rx), ell);
az_r = azimuth(lat(rx), lon(rx), lat(tx), lon(tx), ell);

pairs = table(tx, rx, string(radars.gmf_serial(tx)), string(radars.gmf_serial(rx)), ...
    string(radars.radar_type(tx)), string(radars.radar_type(rx)), d, az_t, az_r, ...
    radars.site_id(tx) == radars.site_id(rx), ...
    VariableNames=["tx", "rx", "tx_serial", "rx_serial", "tx_type", "rx_type", ...
    "distance_km", "az_tx_deg", "az_rx_deg", "same_site"]);

info = struct(n_records=n, n_possible=n*(n - 1), n_excluded_shared=sum(shared), n_pairs=height(pairs));
if info.n_pairs + info.n_excluded_shared ~= info.n_possible
    error("retune:pairList", "Pair count check failed: %d + %d ~= %d.", ...
        info.n_pairs, info.n_excluded_shared, info.n_possible);
end
lb_log_rev1(app, sprintf("Pair list: %d directed pairs from %d records (%d left out: same shared group)", ...
    info.n_pairs, n, info.n_excluded_shared));
end
