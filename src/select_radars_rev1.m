function sel = select_radars_rev1(app, gmf, equip_map, exclude_serials)
%select_radars_rev1  Keep the FAA ASR and NOAA WSR-88D records from named GMF data.
%
%   sel = select_radars_rev1(app, gmf, equip_map, exclude_serials) returns
%   the rows of gmf (from name_systems_rev1) that match a row of equip_map
%   (gmf_equipment_map_rev1.csv), with two added variables:
%     RadarType  radar type from equip_map (ASR-8, ASR-9, ASR-11, WSR-88D)
%     Family     ATC or NEXRAD
%
%   A record is in scope for a map row when Service contains
%   service_contains and AgencyShort contains agency_short (the rev2
%   driver's contains tests). It is kept when its SystemName equals the
%   row's radar_type. Records whose SER contains NG or CAN, and records in
%   exclude_serials, are dropped first.
%
%   Errors:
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
keep = ~contains(ser, ["NG", "CAN"]) & ~ismember(ser, strtrim(exclude_serials));

n_map = height(equip_map);
in_scope = false(height(gmf), n_map);
hit = false(height(gmf), n_map);
for k = 1:n_map
    in_scope(:, k) = keep ...
        & contains(gmf.Service, string(equip_map.service_contains(k)), IgnoreCase=true) ...
        & contains(gmf.AgencyShort, string(equip_map.agency_short(k)));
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
[~, map_idx] = max(hit(rows, :), [], 2);
sel = gmf(rows, :);
sel.RadarType = string(equip_map.radar_type(map_idx));
sel.Family = string(equip_map.family(map_idx));

lb_log_rev1(app, sprintf("Selected %d of %d GMF records (%d excluded by serial; %d in scope but another system)", ...
    height(sel), height(gmf), sum(ismember(ser, strtrim(exclude_serials))), ...
    sum(any(in_scope, 2) & ~rows)));
end
