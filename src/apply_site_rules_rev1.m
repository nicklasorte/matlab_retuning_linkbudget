function [radars, conflicts, dropped] = apply_site_rules_rev1(app, radars, equip_map, shared_keys, together_keys)
%apply_site_rules_rev1  One NEXRAD frequency per site; one ASR site per airport.
%
%   [radars, conflicts, dropped] = apply_site_rules_rev1(app, radars,
%   equip_map, shared_keys) applies the study's site rules to the
%   table from build_radar_table_rev1:
%
%   1. Radar types whose freq_rule in equip_map is one_operating (WSR-88D)
%      keep one record per site:
%      a. records whose SUP notes a standby frequency are dropped;
%      b. of the records left, the first in GMF file order (gmf_row) is
%         kept. This is the rev2 driver's rule: after merging a site's rows
%         it kept only the first element (init_start_retuning_2dot7ghz_
%         rev2_linkbudget.m in nicklasorte/2.7GHz_retuning, lines 336 to
%         340).
%   2. One site per location_key: an airport has one ASR, of any type.
%      Every site at a location_key with more than one site is a conflict,
%      unless the key is in shared_keys: a location with several radars
%      that never operate at the same time (a training site, for
%      example), or in together_keys: a location kept with more than one
%      site that may operate at the same time. together_keys records get
%      no group, so the link budget pairs them like any other records.
%
%   Outputs:
%     radars     records kept, with not_simultaneous_group added (the
%                location_key at a shared location, "" otherwise)
%     conflicts  records that break rule 2, with a rule column; the analyst picks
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

% Rule 1a: standby records.
drop_sb = is_one & radars.is_standby;

% Rule 1b: first record in GMF file order among those left at each site.
cand = find(is_one & ~drop_sb);
drop_order = false(height(radars), 1);
if ~isempty(cand)
    [g, ~] = findgroups(radars.site_id(cand));
    first_row = splitapply(@min, radars.gmf_row(cand), g);
    drop_order(cand) = radars.gmf_row(cand) ~= first_row(g);
end

dropped = radars(drop_sb | drop_order, :);
dropped.reason = repmat("nexrad_standby", height(dropped), 1);
dropped.reason(drop_order(drop_sb | drop_order)) = "nexrad_not_first_in_gmf";
radars = radars(~(drop_sb | drop_order), :);

% Rule 2: more than one site at a location that isn't shared.
dup = radars.dup_location & radars.not_simultaneous_group == "" ...
    & ~ismember(radars.location_key, together_keys);
conflicts = radars(dup, :);
conflicts.rule = repmat("one_site_per_location", height(conflicts), 1);
conflicts = sortrows(conflicts, ["location_key", "site_id", "gmf_serial"]);

% Recount records per site after the drops.
if height(radars) > 0
    [g, ~] = findgroups(radars.site_id);
    counts = splitapply(@numel, radars.gmf_serial, g);
    radars.n_records_at_site = counts(g);
end

lb_log_rev1(app, sprintf("Site rules: dropped %d standby and %d later NEXRAD records; " + ...
    "%d locations with more than one site; %d records at shared locations", ...
    sum(drop_sb), sum(drop_order), numel(unique(radars.location_key(dup))), ...
    sum(radars.not_simultaneous_group ~= "")));
end
