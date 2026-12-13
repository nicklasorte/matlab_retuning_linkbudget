function [radars, conflicts, dropped] = apply_site_rules_rev1(app, radars, equip_map, shared_keys, together_keys)
%apply_site_rules_rev1  One NEXRAD frequency per site; one ASR site per airport.
%
%   [radars, conflicts, dropped] = apply_site_rules_rev1(app, radars,
%   equip_map, shared_keys) applies the study's site rules to the
%   table from build_radar_table_rev1:
%
%   1. Radar types whose freq_rule in equip_map is one_operating (WSR-88D)
%      keep one record per site:
%      a. records whose SUP notes a standby frequency are dropped; a site
%         whose records are all standby goes to conflicts (rule
%         nexrad_all_standby) instead (red team RT-01);
%      b. of the records left, the first in GMF file order (gmf_row) is
%         kept. This is the rev2 driver's rule: after merging a site's rows
%         it kept only the first element (init_start_retuning_2dot7ghz_
%         rev2_linkbudget.m in nicklasorte/2.7GHz_retuning, lines 336 to
%         340).
%   1c. Other types keep at most n_frequencies records per site (the
%      equip_map column), the first n in GMF file order; the rest are
%      dropped with reason more_than_n_frequencies. Sites at a shared
%      location are exempt.
%   2. One site per location_key: an airport has one ASR, of any type.
%      Every site at a location_key with more than one site is a conflict,
%      unless the key is in shared_keys: a location with several radars
%      that never operate at the same time (a training site, for
%      example), or in together_keys: a location kept with more than one
%      site that may operate at the same time. together_keys records get
%      no group, so the link budget pairs them like any other records.
%
%   3. One location per radar: the records of one radar type at a site
%      take the latitude and longitude of the first record in GMF file
%      order; the GMF values stay in gmf_lat_deg and gmf_lon_deg. Shared
%      locations are exempt.
%
%   Outputs:
%     radars     records kept, with not_simultaneous_group added (the
%                location_key at a shared location, "" otherwise)
%     conflicts  records of all-standby sites (rule 1a) and records that
%                break rule 2, with a rule column; the analyst picks
%                which to keep (exclusion CSV). Not resolved here.
%     dropped    records removed by rule 1, with a reason column
%
%   Built-ins: findgroups, splitapply, ismember, setdiff.

arguments
    app
    radars table
    equip_map table
    shared_keys (:,1) string = strings(0, 1)
    together_keys (:,1) string = strings(0, 1)
end

unknown = setdiff([shared_keys; together_keys], radars.location_key);
if ~isempty(unknown)
    error("retune:sharedLocation", "Shared location keys not in the radar table: %s", ...
        strjoin(unknown, ", "));
end
radars.not_simultaneous_group = strings(height(radars), 1);
is_shared = ismember(radars.location_key, shared_keys);
radars.not_simultaneous_group(is_shared) = radars.location_key(is_shared);

one_types = string(equip_map.radar_type(equip_map.freq_rule == "one_operating"));
is_one = ismember(radars.radar_type, one_types);

% Rule 1a: standby records. A site whose records are all standby has no
% operating record: it goes to conflicts instead of vanishing (RT-01).
all_sb = false(height(radars), 1);
if any(is_one)
    [g, ~] = findgroups(radars.site_id(is_one));
    site_all_sb = splitapply(@all, radars.is_standby(is_one), g);
    all_sb(is_one) = site_all_sb(g);
end
drop_sb = is_one & radars.is_standby & ~all_sb;

% Rule 1b: first record in GMF file order among those left at each site.
cand = find(is_one & ~drop_sb & ~all_sb);
drop_order = false(height(radars), 1);
if ~isempty(cand)
    [g, ~] = findgroups(radars.site_id(cand));
    first_row = splitapply(@min, radars.gmf_row(cand), g);
    drop_order(cand) = radars.gmf_row(cand) ~= first_row(g);
end

% Rule 1c: other types keep at most n_frequencies records per site (from
% equip_map), the first in GMF file order. Sites at a shared location
% (radars that never operate at the same time) are exempt.
n_freq = zeros(height(radars), 1);
[tf, loc_map] = ismember(radars.radar_type, string(equip_map.radar_type));
n_freq(tf) = equip_map.n_frequencies(loc_map(tf));
cand = find(~is_one & radars.not_simultaneous_group == "" & n_freq > 0);
drop_extra = false(height(radars), 1);
if ~isempty(cand)
    sub = radars(cand, ["site_id", "gmf_row"]);
    sub.idx = cand;
    sub = sortrows(sub, ["site_id", "gmf_row"]);
    [g, ~] = findgroups(sub.site_id);
    pos = zeros(height(sub), 1);
    for k = 1:max(g)       % rank within each site; built-ins considered: splitapply returns per-group, not per-row
        m = find(g == k);
        pos(m) = (1:numel(m))';
    end
    drop_extra(sub.idx) = pos > n_freq(sub.idx);
end

drop_any = drop_sb | drop_order | drop_extra;
radars_all_site = radars.site_id;
dropped = radars(drop_any, :);
dropped.reason = repmat("nexrad_standby", height(dropped), 1);
dropped.reason(drop_order(drop_any)) = "nexrad_not_first_in_gmf";
dropped.reason(drop_extra(drop_any)) = "more_than_n_frequencies";

standby_only = radars(all_sb, :);
standby_only.rule = repmat("nexrad_all_standby", height(standby_only), 1);
radars = radars(~(drop_any | all_sb), :);

% Rule 2: more than one site at a location that isn't shared. The
% duplicate flag is recomputed from the records left after rule 1 (RT-03).
radars.dup_location = false(height(radars), 1);
if height(radars) > 0
    loc = findgroups(radars.location_key);
    sites_per_loc = accumarray(loc, radars.site_id, [], @(x) numel(unique(x)));
    radars.dup_location = sites_per_loc(loc) > 1;
end
dup = radars.dup_location & radars.not_simultaneous_group == "" ...
    & ~ismember(radars.location_key, together_keys);
conflicts = radars(dup, :);
conflicts.rule = repmat("one_site_per_location", height(conflicts), 1);
conflicts = sortrows([standby_only; conflicts], ["rule", "location_key", "site_id", "gmf_serial"]);

% Recount records per site after the drops.
if height(radars) > 0
    [g, ~] = findgroups(radars.site_id);
    counts = splitapply(@numel, radars.gmf_serial, g);
    radars.n_records_at_site = counts(g);
end

% Rule 3: one location per radar. The records of one radar type at a site
% (a two-frequency radar) take the location of the first record in GMF
% file order (Nick, December 13, 2026), so the radar is one point in the
% link budget. The GMF coordinates stay in gmf_lat_deg and gmf_lon_deg.
% Shared locations are exempt: their records can be different radars.
radars.gmf_lat_deg = radars.lat_deg;
radars.gmf_lon_deg = radars.lon_deg;
n_moved = 0;
cand = find(radars.not_simultaneous_group == "");
if ~isempty(cand)
    [g, ~] = findgroups(radars.site_id(cand), radars.radar_type(cand));
    for k = 1:max(g)       % built-ins considered: splitapply returns per-group values; a loop sets per-row values
        m = cand(g == k);
        [~, f] = min(radars.gmf_row(m));
        moved = radars.lat_deg(m) ~= radars.lat_deg(m(f)) | radars.lon_deg(m) ~= radars.lon_deg(m(f));
        n_moved = n_moved + sum(moved);
        radars.lat_deg(m) = radars.lat_deg(m(f));
        radars.lon_deg(m) = radars.lon_deg(m(f));
    end
end

lb_log_rev1(app, sprintf("Site rules: %d records moved to their radar's first GMF location", n_moved));
lb_log_rev1(app, sprintf("Site rules: dropped %d records over n_frequencies at %d sites", ...
    sum(drop_extra), numel(unique(radars_all_site(drop_extra)))));
lb_log_rev1(app, sprintf("Site rules: dropped %d standby and %d later NEXRAD records; " + ...
    "%d all-standby NEXRAD sites; %d locations with more than one site; %d records at shared locations", ...
    sum(drop_sb), sum(drop_order), numel(unique(standby_only.site_id)), numel(unique(radars.location_key(dup))), ...
    sum(radars.not_simultaneous_group ~= "")));
end
