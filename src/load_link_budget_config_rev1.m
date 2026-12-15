function cfg = load_link_budget_config_rev1(app, config_folder, radar_types)
%load_link_budget_config_rev1  Read and check the step 2 input CSV files.
%
%   cfg = load_link_budget_config_rev1(app, config_folder, radar_types)
%   reads these files from config_folder and checks them for radar_types
%   (default: the types in gmf_equipment_map_rev1.csv):
%     radar_systems_rev1.csv      one row per type and parameter
%     tx_emission_masks_rev1.csv  two-sided emission curves
%     rx_selectivity_rev1.csv     two-sided IF selectivity curves
%     pair_inputs_rev1.csv        one row per directed type pair
%     run_settings_rev1.csv       one row per setting
%
%   cfg has fields:
%     systems   table, one row per type, one variable per numeric parameter
%               plus antenna_model, emission_designator, pair_offset_rule
%     tx_mask   struct array (radar_type, off_mhz, att_db) one-sided,
%               offsets strictly descending to 0, the form fdr_sm337_vec_rev1
%               takes
%     rx_sel    same for receiver selectivity
%     pairs     pair_inputs table
%     settings  struct of settings (numbers where the value is numeric)
%     todo      string list of every TODO value, for the run log
%
%   A two-sided curve whose sides differ is
%   made one-sided by taking, at each offset, the smaller attenuation of
%   the two sides: the conservative envelope.
%
%   Errors (retune:linkBudgetConfig) on a missing file, type, pair, or
%   parameter; a curve that isn't 0 dB at 0 MHz or whose attenuation falls
%   as the offset grows; an I/N below the -6 dB floor in run settings; a
%   percentile outside (0, 100]; or a receiver noise that disagrees with
%   kTBF (-198.6 dBm/Hz + 10log10(290 K) + 10log10(BW) + NF) by more than
%   0.1 dB.
%
%   Built-ins: readtable, unstack, interp1, unique, str2double.

arguments
    app
    config_folder (1,1) string {mustBeFolder}
    radar_types (:,1) string = strings(0, 1)
end

read_csv = @(f) read_config_csv(fullfile(config_folder, f));
files = ["radar_systems_rev1.csv", "tx_emission_masks_rev1.csv", "rx_selectivity_rev1.csv", ...
    "pair_inputs_rev1.csv", "run_settings_rev1.csv"];
for f = files
    if ~isfile(fullfile(config_folder, f))
        error("retune:linkBudgetConfig", "Missing input file %s in %s", f, config_folder);
    end
end
if isempty(radar_types)
    map = read_csv("gmf_equipment_map_rev1.csv");
    radar_types = string(map.radar_type);
end

todo = strings(0, 1);

% --- Settings.
st = read_csv("run_settings_rev1.csv");
settings = struct();
for k = 1:height(st)
    v = string(st.value(k));
    num = str2double(v);
    if ~isnan(num)
        settings.(st.setting(k)) = num;
    else
        settings.(st.setting(k)) = v;
    end
    if v == "TODO"
        todo(end+1, 1) = "run_settings: " + st.setting(k); %#ok<AGROW> few TODO rows
    end
end
floor_db = settings.in_floor_db;

% --- Radar systems: long -> wide.
sys = read_csv("radar_systems_rev1.csv");
sys.value = string(sys.value);
miss_t = setdiff(radar_types, sys.radar_type);
if ~isempty(miss_t)
    error("retune:linkBudgetConfig", "radar_systems has no rows for: %s", strjoin(miss_t, ", "));
end
need_p = ["tx_peak_power_dbm", "tx_loss_db", "rx_loss_db", "rx_bw_mhz", "rx_nf_db", ...
    "rx_noise_dbm", "mainbeam_gain_dbi", "scan_rate_rpm", "n_frequencies", "pair_offset_mhz"];
text_p = ["antenna_model", "emission_designator", "modulation", "pair_offset_rule", "polarization"];
n = numel(radar_types);
systems = table(radar_types, VariableNames="radar_type");
for p = need_p
    systems.(p) = NaN(n, 1);
end
for p = text_p
    systems.(p) = strings(n, 1);
end
for i = 1:n
    rows = sys(sys.radar_type == radar_types(i), :);
    for p = [need_p, text_p]
        r = rows(rows.parameter == p, :);
        if height(r) ~= 1
            error("retune:linkBudgetConfig", "%s: parameter %s appears %d times (need 1)", ...
                radar_types(i), p, height(r));
        end
        if r.value == "TODO"
            todo(end+1, 1) = radar_types(i) + ": " + p; %#ok<AGROW> few TODO rows
        end
        if ismember(p, need_p)
            systems.(p)(i) = str2double(r.value);   % TODO becomes NaN
        else
            systems.(p)(i) = r.value;
        end
    end
end

% Receiver noise check: kTBF with T = 290 K plus the noise figure.
noise_eq2 = -198.6 + 10*log10(290) + 10*log10(systems.rx_bw_mhz * 1e6) + systems.rx_nf_db;
bad = abs(noise_eq2 - systems.rx_noise_dbm) > 0.1;
if any(bad)
    error("retune:linkBudgetConfig", "rx_noise_dbm disagrees with kTBF + NF (290 K) for: %s", ...
        strjoin(radar_types(bad), ", "));
end

% --- Curves.
tx_mask = one_sided_curves(read_csv("tx_emission_masks_rev1.csv"), radar_types, "tx_emission_masks", app);
rx_sel = one_sided_curves(read_csv("rx_selectivity_rev1.csv"), radar_types, "rx_selectivity", app);

% --- Pairs.
pairs = read_csv("pair_inputs_rev1.csv");
[a, b] = ndgrid(radar_types, radar_types);
want = a(:) + "|" + b(:);
have = pairs.tx_type + "|" + pairs.rx_type;
if numel(unique(have)) < numel(have)
    error("retune:linkBudgetConfig", "pair_inputs has a repeated transmitter-receiver pair.");
end
miss = setdiff(want, have);
if ~isempty(miss)
    error("retune:linkBudgetConfig", "pair_inputs is missing %d pairs (first: %s)", numel(miss), miss(1));
end
pairs = pairs(ismember(have, want), :);
if any(pairs.in_db < floor_db)
    error("retune:linkBudgetConfig", "pair_inputs has an I/N below the %g dB floor.", floor_db);
end
if any(pairs.mac_percentile_pct <= 0 | pairs.mac_percentile_pct > 100)
    error("retune:linkBudgetConfig", "mac_percentile_pct must be in (0, 100].");
end
% Two-level I/N (run setting in_mode = two_level): an on-tune threshold
% below in_boundary_mhz and an off-tune threshold at and above it, per pair.
if isfield(settings, "in_mode") && string(settings.in_mode) == "two_level"
    need = ["in_on_tune_db", "in_off_tune_db", "in_boundary_mhz"];
    miss = setdiff(need, string(pairs.Properties.VariableNames));
    if ~isempty(miss)
        error("retune:linkBudgetConfig", "in_mode two_level needs pair_inputs column %s.", strjoin(miss, ", "));
    end
    v = [pairs.in_on_tune_db, pairs.in_off_tune_db, pairs.in_boundary_mhz];
    if ~isnumeric(v) || any(~isfinite(v), "all")
        error("retune:linkBudgetConfig", "Two-level I/N columns must be numbers on every pair row.");
    end
    if any(v(:, 1:2) < floor_db, "all")
        error("retune:linkBudgetConfig", "pair_inputs has a two-level I/N below the %g dB floor.", floor_db);
    end
    if any(v(:, 3) < 0)
        error("retune:linkBudgetConfig", "in_boundary_mhz must be 0 or more.");
    end
elseif isfield(settings, "in_mode") && string(settings.in_mode) ~= "single"
    error("retune:linkBudgetConfig", "in_mode must be single or two_level.");
end
kinds = string(pairs.in_kind);
if any(kinds == "TODO")
    todo(end+1, 1) = "pair_inputs: in_kind (peak or average, single-entry or aggregate)";
end

cfg = struct(systems=systems, tx_mask=tx_mask, rx_sel=rx_sel, pairs=pairs, ...
    settings=settings, todo=todo);
lb_log_rev1(app, sprintf("Link budget config: %d radar types, %d pairs, %d TODO values", ...
    n, height(pairs), numel(todo)));
end

function T = read_config_csv(file)
% Header on line 1; text columns stay text (readtable would turn a mostly
% numeric "value" column into numbers and lose the text settings).
% Built-ins: detectImportOptions, setvartype, readtable.
opts = detectImportOptions(file, Delimiter=",", VariableNamingRule="preserve", ...
    NumHeaderLines=0, TextType="string");
opts.VariableNamesLine = 1;
opts.DataLines = [2 Inf];
names = string(opts.VariableNames);
text = setdiff(names, ["delta_f_mhz", "attenuation_db", "mac_percentile_pct", "in_db", ...
    "in_on_tune_db", "in_off_tune_db", "in_boundary_mhz"]);
opts = setvartype(opts, cellstr(text), "string");
T = readtable(file, opts);
end

function out = one_sided_curves(T, radar_types, name, app)
% Two-sided curve -> one-sided descending offsets ending at 0.
% Built-ins considered: interp1 (used, linear in dB, clamped outside a side).
out = struct(radar_type=cell(numel(radar_types), 1), off_mhz=[], att_db=[]);
for i = 1:numel(radar_types)
    c = T(T.radar_type == radar_types(i), :);
    if isempty(c)
        error("retune:linkBudgetConfig", "%s has no curve for %s", name, radar_types(i));
    end
    c = sortrows(c, "delta_f_mhz");
    f = c.delta_f_mhz;
    a = c.attenuation_db;
    if numel(unique(f)) < numel(f)
        error("retune:linkBudgetConfig", "%s %s: repeated offset", name, radar_types(i));
    end
    z = f == 0;
    if ~any(z) || a(z) ~= 0
        error("retune:linkBudgetConfig", "%s %s: needs 0 dB at 0 MHz", name, radar_types(i));
    end
    pos = f >= 0;
    neg = f <= 0;
    fp = f(pos); ap = a(pos);
    fn = -flip(f(neg)); an = flip(a(neg));
    if any(diff(ap) < 0) || any(diff(an) < 0)
        error("retune:linkBudgetConfig", "%s %s: attenuation falls as the offset grows", ...
            name, radar_types(i));
    end
    % Offsets that differ by under 0.1 percent of their size are one point
    % (red team RT-01, December 14, 2026): the source rounds offsets
    % (WSR-88D -16.77 and +16.775 MHz), and two outer points 0.005 MHz apart
    % set the slope the FDR code uses past the last point (65 instead of 37
    % dB/decade). Built-ins considered: uniquetol's tolerance is absolute or
    % scaled to the largest value, which would also merge the points near
    % 0 MHz (0, 0.000119, 0.000486 MHz); this merge is relative per point.
    grid = unique([fp; fn]);
    near = [false; diff(grid) <= 1e-3 * grid(2:end)];
    grid = grid(~near);
    att_p = interp1(fp, ap, grid, "linear", ap(end));
    att_n = interp1(fn, an, grid, "linear", an(end));
    if max(abs(att_p - att_n)) > 0.01
        lb_log_rev1(app, sprintf("%s %s: sides differ by up to %.1f dB; using the smaller attenuation", ...
            name, radar_types(i), max(abs(att_p - att_n))));
    end
    att = min(att_p, att_n);
    out(i).radar_type = radar_types(i);
    out(i).off_mhz = flip(grid);
    out(i).att_db = flip(att);
end
end
