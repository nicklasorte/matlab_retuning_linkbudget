function info = plot_radar_sites_conus_rev1(app, sites, out_file, opts)
%plot_radar_sites_conus_rev1  Map radar sites in the lower 48 states and save it.
%
%   info = plot_radar_sites_conus_rev1(app, sites, out_file) draws the sites
%   in the table from build_radar_sites_rev1 (or any table with lat_deg,
%   lon_deg, radar_type, and state) on a map of the contiguous United
%   States, one marker style per radar type, and saves it to out_file
%   (PNG or PDF, by extension).
%
%   Lower 48: sites in a state other than AK, HI, PR, GU, VI, AS, MP, or UM,
%   and inside 24 to 50 deg N, 125 to 66 deg W. Sites outside are counted,
%   not drawn.
%
%   Name-value options:
%     title_text   figure title (default "Radar sites, lower 48 states")
%     resolution   output resolution, dpi (default 200)
%
%   info fields: n_sites, n_plotted, n_outside, counts (table of radar
%   type and number of sites drawn), out_file.
%
%   Built-ins: usamap and geoshow (Mapping Toolbox axesm map with state
%   outlines from usastatelo.shp via readgeotable), exportgraphics.
%   Considered geoplot/geobasemap: its basemaps need tiles from the
%   internet, so the map wouldn't reproduce offline.

arguments
    app
    sites table
    out_file (1,1) string
    opts.title_text (1,1) string = "Radar sites, lower 48 states"
    opts.resolution (1,1) double {mustBePositive} = 200
end

need = ["lat_deg", "lon_deg", "radar_type", "state"];
missing = setdiff(need, string(sites.Properties.VariableNames));
if ~isempty(missing)
    error("retune:siteMap", "sites table is missing: %s", strjoin(missing, ", "));
end

not_conus = ["AK", "HI", "PR", "GU", "VI", "AS", "MP", "UM"];
in48 = ~ismember(upper(string(sites.state)), not_conus) ...
    & sites.lat_deg >= 24 & sites.lat_deg <= 50 ...
    & sites.lon_deg >= -125 & sites.lon_deg <= -66;
s = sites(in48, :);

% Light theme so the saved map looks the same on any desktop theme.
fig = figure(Visible="off", Theme="light", Color="w", Position=[100 100 1400 900]);
cleanup = onCleanup(@() close(fig));
ax = usamap("conus");
setm(ax, FFaceColor=[0.96 0.97 0.99], MLabelParallel="south", ...
    PLabelLocation=[], MLabelLocation=[]);
states = readgeotable("usastatelo.shp");
states = states(~ismember(states.Name, ["Alaska", "Hawaii"]), :);
geoshow(ax, states, FaceColor=[0.93 0.93 0.91], EdgeColor=[0.6 0.6 0.6]);

types = unique(string(s.radar_type), "stable");
types = sort(types);
markers = ["o", "s", "^", "d", "v", "p", "h", ">"];
colors = lines(max(numel(types), 1));
h = gobjects(numel(types), 1);
counts = table(types, zeros(numel(types), 1), VariableNames=["radar_type", "n_sites"]);
for k = 1:numel(types)
    m = string(s.radar_type) == types(k);
    counts.n_sites(k) = sum(m);
    h(k) = geoshow(ax, s.lat_deg(m), s.lon_deg(m), DisplayType="point", ...
        Marker=markers(mod(k - 1, numel(markers)) + 1), MarkerSize=6, ...
        MarkerEdgeColor="k", MarkerFaceColor=colors(k, :), LineStyle="none");
end
if ~isempty(h)
    legend(h, compose("%s (%d)", counts.radar_type, counts.n_sites), Location="southwest", ...
        FontSize=11, Interpreter="none");
end
title(sprintf("%s: %d sites", opts.title_text, height(s)), FontSize=14, Interpreter="none");
tightmap

out_dir = fileparts(out_file);
if strlength(out_dir) > 0 && ~isfolder(out_dir)
    mkdir(out_dir);
end
exportgraphics(fig, out_file, Resolution=opts.resolution);

info = struct(n_sites=height(sites), n_plotted=height(s), n_outside=sum(~in48), ...
    counts=counts, out_file=out_file);
lb_log_rev1(app, sprintf("Site map: %d of %d sites drawn (%d outside the lower 48) -> %s", ...
    height(s), height(sites), sum(~in48), out_file));
end
