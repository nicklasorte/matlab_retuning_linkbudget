function [sel, outside] = select_radars_rev1(app, gmf, equip_map, exclude_serials)
%select_radars_rev1  Keep the FAA ASR and NOAA WSR-88D records from named GMF data.
%
%   [sel, outside] = select_radars_rev1(app, gmf, equip_map, exclude_serials) returns
%   the rows of gmf (from name_systems_rev1) that match a row of equip_map
%   (gmf_equipment_map_rev1.csv), with two added variables:
%     RadarType  radar type from equip_map (ASR-8, ASR-9, ASR-11, WSR-88D)
%     Family     ATC or NEXRAD
%
%   A record is in scope for a map row when Service contains
%   service_contains and AgencyShort contains agency_short, or any one of
%   several agencies when agency_short lists them separated by ";" (the rev2
%   driver's contains tests). It is kept when its SystemName equals the
%   row's radar_type. Records whose SER contains NG or CAN, and records in
%   exclude_serials, are dropped first.
%
%   outside counts the named records left out by the service and agency
%   filter (not NG or CAN, not excluded, with a system name): columns
%   system_name, agency, service, n_records. It keeps scope decisions
%   visible (red team RT-07).
%
%   Errors:
%     retune:exclusionUnmatched an exclusion serial matches no GMF record
%                               (red team RT-02)
%     retune:unknownSystemName  an in-scope record has no SystemName; add
%                               its equipment name to gmf_system_names
%     retune:ambiguousEquipment a record matches two map rows
%
%   Built-ins: contains, ismember, matches.

arguments
    app
    gmf table
    equip_map table
    exclude_serials (:,1) string = strings(0, 1)
end

need = ["Service", "AgencyShort", "EquipName", "SystemName", "SER"];
missing = setdiff(need, string(gmf.Properties.VariableNames));
if ~isempty(missing)
    error("retune:gmfColumns", "GMF table is missing: %s. Run clean_gmf_rev1 and name_systems_rev1 first.", ...
        strjoin(missing, ", "));
end

ser = strtrim(gmf.SER);
exclude_serials = strtrim(exclude_serials);
unmatched = setdiff(exclude_serials, ser);
if ~isempty(unmatched)
    error("retune:exclusionUnmatched", ...
        "%d exclusion serials match no GMF record (check spacing and digits): %s", ...
        numel(unmatched), strjoin(unmatched, "; "));
end
keep = ~contains(ser, ["NG", "CAN"]) & ~ismember(ser, exclude_serials);

n_map = height(equip_map);
in_scope = false(height(gmf), n_map);
hit = false(height(gmf), n_map);
for k = 1:n_map
    in_scope(:, k) = keep ...
        & contains(gmf.Service, string(equip_map.service_contains(k)), IgnoreCase=true) ...
        & contains(gmf.AgencyShort, strtrim(split(string(equip_map.agency_short(k)), ";")));
    hit(:, k) = in_scope(:, k) & matches(gmf.SystemName, string(equip_map.radar_type(k)));
end

unknown = any(in_scope, 2) & gmf.SystemName == "";
if any(unknown)
    names = unique(gmf.EquipName(unknown));
    error("retune:unknownSystemName", ...
        "%d in-scope records have equipment names not in gmf_system_names: %s", ...
        sum(unknown), strjoin(names, ", "));
end

n_hit = sum(hit, 2);
if any(n_hit > 1)
    bad = ser(n_hit > 1);
    error("retune:ambiguousEquipment", ...
        "%d records match more than one equipment map row (first: %s).", numel(bad), bad(1));
end

rows = n_hit == 1;

% Named records outside the service and agency filter (RT-07).
out_rows = keep & ~any(in_scope, 2) & gmf.SystemName ~= "";
if any(out_rows)
    outside = groupcounts(table(gmf.SystemName(out_rows), gmf.AgencyShort(out_rows), gmf.Service(out_rows), ...
        VariableNames=["system_name", "agency", "service"]), ["system_name", "agency", "service"]);
    outside = renamevars(outside(:, 1:4), "GroupCount", "n_records");
else
    outside = table(strings(0, 1), strings(0, 1), strings(0, 1), zeros(0, 1), ...
        VariableNames=["system_name", "agency", "service", "n_records"]);
end
[~, map_idx] = max(hit(rows, :), [], 2);
sel = gmf(rows, :);
sel.RadarType = string(equip_map.radar_type(map_idx));
sel.Family = string(equip_map.family(map_idx));

lb_log_rev1(app, sprintf("Selected %d of %d GMF records (%d excluded by serial; " + ...
    "%d in scope but another system; %d named records outside the service and agency filter)", ...
    height(sel), height(gmf), sum(ismember(ser, exclude_serials)), ...
    sum(any(in_scope, 2) & ~rows), sum(out_rows)));
end
