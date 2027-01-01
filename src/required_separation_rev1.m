function [rows, evaluated] = required_separation_rev1(app, p, cfg, curves, otr)
%required_separation_rev1  Required frequency separation for every directed record pair.
%
%   [rows, evaluated] = required_separation_rev1(app, p, cfg, curves, otr)
%   computes step C of the link budget for each pair in p.
%
%   p columns: pair_id, tx_type, rx_type, category (colocated, cosited,
%   free_space, itm), within_se, dropped_check, pathloss_db, mag_dbi
%   (mutual antenna gain at the pair's percentile), tx_gmf_freq_mhz,
%   rx_gmf_freq_mhz.
%   cfg: load_link_budget_config_rev1 output (systems, pairs, tx_mask,
%   rx_sel, settings). curves and otr: fdr_type_pairs_rev1 output.
%
%   I/N is single-entry, from peak transmit power with average FDR:
%     I/N(df) = Pt - Lt + MAG - L - Lr - N - FDR(df)            (dB)
%   compared with the pair's criterion in_db (pair_inputs_rev1.csv).
%
%   Basis of each pair's required separation (evaluated.basis):
%     colocated               the radar's pair_offset_mhz
%     cosited                 run setting cosite_rfs_mhz
%     on_tune_ok              I/N on tune (FDR = OTR) at or below the
%                             criterion: 0 MHz
%     icm                     the smallest offset on the FDR grid (1 MHz
%                             steps up to rfs_max_mhz) at and above which
%                             I/N stays at or below the criterion on every
%                             grid point (conservative if FDR isn't
%                             monotone)
%     icm_unsolvable          no offset on the grid clears: NaN, flagged
%     outside_screen          beyond the smooth-earth limit and not
%                             checked with terrain: 0 MHz
%     dropped_check_terrain   beyond the smooth-earth limit; terrain loss
%                             passed the check at main-beam gain and 0 dB
%                             FDR (check_dropped_pairs_rev1): 0 MHz
%
%   rows       pairs above 0 MHz (and icm_unsolvable pairs), with the
%              link budget columns: i_n_no_fdr_db, otr_db, icm_on_tune_db,
%              delta_f_required_mhz, fdr_at_rfs_db, i_n_at_rfs_db,
%              margin_at_rfs_db, delta_f_current_mhz, fdr_current_db,
%              i_n_current_db, icm_current_db, current_exceeds (for
%              colocated and cosited pairs: today's offset below the rule),
%              delta_f_calculated_mhz (the link budget result),
%              capped_at_gmf (optional run setting cap_skips_pair_rules
%              exempts colocated rows whose type's pair_offset_rule it
%              lists; true when run setting cap_at_gmf_separation
%              replaced it with today's smaller GMF separation; then
%              delta_f_required_mhz is today's separation),
%              current_meets_calculated (today's GMF separation at or above
%              the calculated separation; false when unsolvable),
%              shortfall_mhz (calculated minus today's separation, 0 when
%              it meets, NaN when unsolvable), in_db,
%              mac_percentile_pct, pair_offset_mhz, and the inputs
%   evaluated  every pair: pair_id, category, basis, delta_f_calculated_mhz,
%              delta_f_required_mhz, capped_at_gmf, and tx, rx,
%              tx_serial, rx_serial, tx_type, rx_type when p has them;
%              today's state: tx_gmf_freq_mhz, rx_gmf_freq_mhz,
%              delta_f_current_mhz, in_db, i_n_no_fdr_db, fdr_current_db,
%              i_n_current_db, icm_current_db (NaN outside the screen and
%              for colocated and cosited pairs), current_exceeds
%
%   FDR at the current GMF offset comes from a direct fdr_sm337_vec_rev1
%   call at that exact offset (GMF frequencies need not be whole MHz).
%
%   Built-ins: ismember (lookups), find (grid search), unique.

arguments (Input)
    app
    p table
    cfg struct
    curves table
    otr table
end
arguments (Output)
    rows {must_be_separations(rows)}
    evaluated {must_be_separations(evaluated)}
end

n = height(p);
sys = cfg.systems;
[ok_t, it] = ismember(p.tx_type, sys.radar_type);
[ok_r, ir] = ismember(p.rx_type, sys.radar_type);
if ~all(ok_t & ok_r)
    error("retune:linkBudgetConfig", "A radar type has no radar_systems row.");
end
pk = cfg.pairs.tx_type + "|" + cfg.pairs.rx_type;
key = p.tx_type + "|" + p.rx_type;
[ok_p, ip] = ismember(key, pk);
if ~all(ok_p)
    error("retune:linkBudgetConfig", "A type pair has no pair_inputs row.");
end

in_db = cfg.pairs.in_db(ip);
% Two-level I/N (Link Budget Analysis Rev 5, Section 4.5): the on-tune
% threshold applies at offsets below the boundary, the off-tune threshold
% at and above it. Single mode: in_db at every offset, boundary NaN.
two_level = isfield(cfg.settings, "in_mode") && string(cfg.settings.in_mode) == "two_level";
if two_level
    in_on = cfg.pairs.in_on_tune_db(ip);
    in_off = cfg.pairs.in_off_tune_db(ip);
    in_bnd = cfg.pairs.in_boundary_mhz(ip);
else
    in_on = in_db;
    in_off = in_db;
    in_bnd = NaN(n, 1);
end
th = @(q, df) in_on(q) .* (df < in_bnd(q)) + in_off(q) .* ~(df < in_bnd(q));    % NaN boundary: off (= in_db)
mac_pct = cfg.pairs.mac_percentile_pct(ip);
basis = strings(n, 1);
req = NaN(n, 1);
i_n0 = NaN(n, 1);
otr_v = NaN(n, 1);
icm_on = NaN(n, 1);
fdr_rfs = NaN(n, 1);
i_n_rfs = NaN(n, 1);
pair_off = NaN(n, 1);

% Pairs the screen settled.
within = logical(p.within_se);
dropped = logical(p.dropped_check) & ~within;
outside = ~within & ~dropped & ~ismember(p.category, ["colocated", "cosited"]);
basis(outside) = "outside_screen";
req(outside) = 0;
basis(dropped & ~ismember(p.category, ["colocated", "cosited"])) = "dropped_check_terrain";
req(basis == "dropped_check_terrain") = 0;

% Colocated: the radar's pair offset.
co = p.category == "colocated";
pair_off(co) = sys.pair_offset_mhz(it(co));
if any(co & ~isfinite(pair_off))
    error("retune:pairOffset", "A colocated pair's radar type has no pair_offset_mhz.");
end
req(co) = pair_off(co);
basis(co) = "colocated";

% Cosited: the cosite separation setting.
cs = p.category == "cosited";
if any(cs)
    if ~isfield(cfg.settings, "cosite_rfs_mhz") || ~isnumeric(cfg.settings.cosite_rfs_mhz)
        error("retune:linkBudgetConfig", "Cosited pairs need run setting cosite_rfs_mhz.");
    end
    req(cs) = cfg.settings.cosite_rfs_mhz;
    basis(cs) = "cosited";
end

% Link budget pairs.
lb = within & ismember(p.category, ["itm", "free_space"]);
if any(lb & ~(isfinite(p.pathloss_db) & isfinite(p.mag_dbi)))
    error("retune:linkBudgetInput", "%d link budget pairs lack path loss or mutual antenna gain.", ...
        sum(lb & ~(isfinite(p.pathloss_db) & isfinite(p.mag_dbi))));
end
i_n0(lb) = sys.tx_peak_power_dbm(it(lb)) - sys.tx_loss_db(it(lb)) + p.mag_dbi(lb) - p.pathloss_db(lb) ...
    - sys.rx_loss_db(ir(lb)) - sys.rx_noise_dbm(ir(lb));
[ok_o, io] = ismember(key, otr.tx_type + "|" + otr.rx_type);
if any(lb & ~ok_o)
    error("retune:linkBudgetConfig", "A type pair has no OTR row.");
end
otr_v(lb) = otr.otr_db(io(lb));
lbi = find(lb);
icm_on(lb) = i_n0(lb) - otr_v(lb) - th(lbi, zeros(numel(lbi), 1));
in_rfs = NaN(n, 1);
if two_level
    % An on-tune pass doesn't clear the off-tune offsets: search every pair.
    search = find(lb);
else
    ok_on = lb & icm_on <= 0;
    req(ok_on) = 0;
    basis(ok_on) = "on_tune_ok";
    search = find(lb & icm_on > 0);
end
ck = curves.tx_type + "|" + curves.rx_type;
% Each type pair's curve, sorted once (it was filtered and sorted again for
% every pair: same curves, same search).
[cu, ~, ci] = unique(ck);
c_df = cell(numel(cu), 1);
c_fdr = cell(numel(cu), 1);
for j = 1:numel(cu)
    c = sortrows(curves(ci == j & curves.delta_f_mhz >= 1, :), "delta_f_mhz");
    c_df{j} = c.delta_f_mhz;
    c_fdr{j} = c.fdr_db;
end
[~, q_curve] = ismember(key, cu);
prog = parfor_progress_rev1(app, "Separation search", numel(search));
for q = search'
    j = q_curve(q);    % grid search; built-ins considered: interp1 and fzero assume a monotone curve
    if j == 0 || isempty(c_df{j})
        error("retune:linkBudgetConfig", "No FDR curve for %s.", key(q));
    end
    c = struct(delta_f_mhz=c_df{j}, fdr_db=c_fdr{j});
    margin = i_n0(q) - c.fdr_db - th(q, c.delta_f_mhz);
    bad = find(margin > 0, 1, "last");
    if isempty(bad) && icm_on(q) <= 0
        basis(q) = "on_tune_ok";    % two-level only: passes on tune and at every offset
        req(q) = 0;
        prog.step();
        continue
    elseif isempty(bad)
        k = 1;
    elseif bad == numel(c.delta_f_mhz)
        k = [];
    else
        k = bad + 1;
    end
    if isempty(k)
        basis(q) = "icm_unsolvable";
        req(q) = NaN;
    else
        basis(q) = "icm";
        req(q) = c.delta_f_mhz(k);
        fdr_rfs(q) = c.fdr_db(k);
        i_n_rfs(q) = i_n0(q) - c.fdr_db(k);
        in_rfs(q) = th(q, c.delta_f_mhz(k));
    end
    prog.step();
end
prog.finish();

if any(basis == "")
    error("retune:linkBudgetCoverage", "%d pairs got no basis.", sum(basis == ""));
end

% Current state at the exact GMF offset.
df_cur = abs(p.tx_gmf_freq_mhz - p.rx_gmf_freq_mhz);
fdr_cur = NaN(n, 1);
% Every pair inside the screen gets today's FDR and I/N (a baseline
% reads them from the evaluated list), not only the pairs with a row.
need_cur = find(lb);
need_cur = need_cur(:);
if isempty(need_cur)    % findgroups rejects an empty selection (one pair, no row)
    gk = strings(0, 1);
    g = zeros(0, 1);
else
    [g, gk] = findgroups(key(need_cur));
end
for k = 1:numel(gk)
    m = need_cur(g == k);
    t = cfg.tx_mask([cfg.tx_mask.radar_type] == p.tx_type(m(1)));
    r = cfg.rx_sel([cfg.rx_sel.radar_type] == p.rx_type(m(1)));
    [u, ~, b] = unique(df_cur(m));
    f = fdr_sm337_vec_rev1(t.off_mhz, t.att_db, r.off_mhz, r.att_db, struct(delta_f_mhz=u));
    fdr_cur(m) = f(b);
end
i_n_cur = i_n0 - fdr_cur;
icm_cur = i_n_cur - th((1:n)', df_cur);
exceeds = icm_cur > 0;
% Colocated and cosited pairs have no I/N: today's offset against the rule.
rule = co | cs;
exceeds(rule) = df_cur(rule) < req(rule);
% Today's GMF separation against the calculated separation.
unsolv = basis == "icm_unsolvable";
calc = req;
meets = df_cur >= calc & ~unsolv;
shortfall = max(0, calc - df_cur);
shortfall(unsolv) = NaN;
% Run setting cap_at_gmf_separation (Nick, December 13, 2026): when today's
% GMF separation is smaller than the calculated one (or the pair can't be
% solved by separation), today's GMF separation is the requirement.
% Optional run setting cap_skips_pair_rules (rules separated by ";"): a
% colocated row whose transmitter type's pair_offset_rule is listed keeps
% its pair offset instead of today's GMF separation.
capped = false(n, 1);
if isfield(cfg.settings, "cap_at_gmf_separation") && setting_true(cfg.settings.cap_at_gmf_separation)
    capped = (calc > 0 | unsolv) & (unsolv | df_cur < calc) & isfinite(df_cur);
    if isfield(cfg.settings, "cap_skips_pair_rules") && strlength(string(cfg.settings.cap_skips_pair_rules)) > 0
        skip_rules = strtrim(split(string(cfg.settings.cap_skips_pair_rules), ";"));
        if ~ismember("pair_offset_rule", string(sys.Properties.VariableNames))
            error("retune:linkBudgetConfig", "cap_skips_pair_rules needs a pair_offset_rule for each radar type.");
        end
        keep_offset = p.category == "colocated" & ismember(string(sys.pair_offset_rule(it)), skip_rules);
        capped = capped & ~keep_offset;
    end
    req(capped) = df_cur(capped);
end

evaluated = table(p.pair_id, p.category, basis, calc, req, capped, ...
    VariableNames=["pair_id", "category", "basis", "delta_f_calculated_mhz", "delta_f_required_mhz", "capped_at_gmf"]);
% Identity columns so the evaluated list stands on its own (red team RT-18).
for v = ["tx", "rx", "tx_serial", "rx_serial", "tx_type", "rx_type"]
    if ismember(v, string(p.Properties.VariableNames))
        evaluated.(v) = p.(v);
    end
end
% Today's state for every pair (a baseline at today's frequencies): I/N at today's GMF
% separation for pairs inside the screen (NaN elsewhere; colocated and
% cosited pairs have no I/N and exceed when today's offset is below the
% rule).
evaluated = [evaluated, table(p.tx_gmf_freq_mhz, p.rx_gmf_freq_mhz, df_cur, in_db, i_n0, fdr_cur, i_n_cur, ...
    icm_cur, exceeds, VariableNames=["tx_gmf_freq_mhz", "rx_gmf_freq_mhz", "delta_f_current_mhz", "in_db", ...
    "i_n_no_fdr_db", "fdr_current_db", "i_n_current_db", "icm_current_db", "current_exceeds"])];
cat_out = p.category;
cat_out(lb) = basis(lb);
all_cols = [p, table(cat_out, basis, in_db, mac_pct, i_n0, otr_v, icm_on, req, fdr_rfs, i_n_rfs, in_rfs - i_n_rfs, ...
    df_cur, fdr_cur, i_n_cur, icm_cur, exceeds, calc, capped, meets, shortfall, pair_off, ...
    VariableNames=["category_out", "basis", "in_db", "mac_percentile_pct", "i_n_no_fdr_db", "otr_db", ...
    "icm_on_tune_db", "delta_f_required_mhz", "fdr_at_rfs_db", "i_n_at_rfs_db", "margin_at_rfs_db", ...
    "delta_f_current_mhz", "fdr_current_db", "i_n_current_db", "icm_current_db", "current_exceeds", ...
    "delta_f_calculated_mhz", "capped_at_gmf", "current_meets_calculated", "shortfall_mhz", "pair_offset_mhz"]), ...
    table(in_rfs, in_on, in_off, in_bnd, VariableNames=["in_at_rfs_db", "in_on_tune_db", "in_off_tune_db", "in_boundary_mhz"])];
rows = all_cols(req > 0 | (unsolv & ~capped), :);
rows.category = rows.category_out;
rows.category_out = [];
lb_log_rev1(app, sprintf("Required separation: %d pairs; %d rows above 0 MHz (%d colocated, %d ICM, %d unsolvable); %d on tune OK, %d outside the screen, %d dropped-pair checked", ...
    n, height(rows), sum(basis == "colocated"), sum(basis == "icm"), sum(basis == "icm_unsolvable"), ...
    sum(basis == "on_tune_ok"), sum(basis == "outside_screen"), sum(basis == "dropped_check_terrain")));
if any(capped)
    lb_log_rev1(app, sprintf("Capped at today's GMF separation: %d pairs (%d of them to 0 MHz, so no row)", ...
        sum(capped), sum(capped & req == 0)));
end
end

% -------------------------------------------------------------------------
function tf = setting_true(v)
% Run settings come from CSV as text ("true") or numbers (1).
if isstring(v) || ischar(v)
    tf = any(lower(strtrim(string(v))) == ["true", "1", "yes"]);
elseif islogical(v) || isnumeric(v)
    tf = isscalar(v) && v == 1;
else
    error("retune:linkBudgetConfig", "cap_at_gmf_separation must be true or false.");
end
end

function must_be_separations(T)
% Separations at or above 0 MHz; NaN means that no separation solves the pair.
must_have_numbers_rev1(T, ["delta_f_calculated_mhz", "delta_f_required_mhz"], 0, Inf, allow_nan=true)
end
