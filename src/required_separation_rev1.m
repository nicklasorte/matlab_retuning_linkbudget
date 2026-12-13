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
%              current_meets_required (today's GMF separation at or above
%              the required separation; false when unsolvable),
%              shortfall_mhz (required minus today's separation, 0 when it
%              meets, NaN when unsolvable), in_db,
%              mac_percentile_pct, pair_offset_mhz, and the inputs
%   evaluated  every pair: pair_id, category, basis, delta_f_required_mhz
%
%   FDR at the current GMF offset comes from a direct fdr_sm337_vec_rev1
%   call at that exact offset (GMF frequencies need not be whole MHz).
%
%   Built-ins: ismember (lookups), find (grid search), unique.

arguments
    app
    p table
    cfg struct
    curves table
    otr table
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
icm_on(lb) = i_n0(lb) - otr_v(lb) - in_db(lb);
ok_on = lb & icm_on <= 0;
req(ok_on) = 0;
basis(ok_on) = "on_tune_ok";

search = find(lb & icm_on > 0);
ck = curves.tx_type + "|" + curves.rx_type;
for q = search'
    c = curves(ck == key(q) & curves.delta_f_mhz >= 1, :);    % grid search; built-ins considered: interp1 and fzero assume a monotone curve
    if isempty(c)
        error("retune:linkBudgetConfig", "No FDR curve for %s.", key(q));
    end
    c = sortrows(c, "delta_f_mhz");
    margin = i_n0(q) - c.fdr_db - in_db(q);
    bad = find(margin > 0, 1, "last");
    if isempty(bad)
        k = 1;
    elseif bad == height(c)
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
    end
end

if any(basis == "")
    error("retune:linkBudgetCoverage", "%d pairs got no basis.", sum(basis == ""));
end

% Current state at the exact GMF offset.
df_cur = abs(p.tx_gmf_freq_mhz - p.rx_gmf_freq_mhz);
fdr_cur = NaN(n, 1);
row_set = (req > 0) | basis == "icm_unsolvable";
need_cur = find(row_set & lb);
[g, gk] = findgroups(key(need_cur));
for k = 1:numel(gk)
    m = need_cur(g == k);
    t = cfg.tx_mask([cfg.tx_mask.radar_type] == p.tx_type(m(1)));
    r = cfg.rx_sel([cfg.rx_sel.radar_type] == p.rx_type(m(1)));
    [u, ~, b] = unique(df_cur(m));
    f = fdr_sm337_vec_rev1(t.off_mhz, t.att_db, r.off_mhz, r.att_db, struct(delta_f_mhz=u));
    fdr_cur(m) = f(b);
end
i_n_cur = i_n0 - fdr_cur;
icm_cur = i_n_cur - in_db;
exceeds = icm_cur > 0;
% Colocated and cosited pairs have no I/N: today's offset against the rule.
rule = co | cs;
exceeds(rule) = df_cur(rule) < req(rule);
% Today's GMF separation against the required separation.
unsolv = basis == "icm_unsolvable";
meets = df_cur >= req & ~unsolv;
shortfall = max(0, req - df_cur);
shortfall(unsolv) = NaN;

evaluated = table(p.pair_id, p.category, basis, req, VariableNames=["pair_id", "category", "basis", "delta_f_required_mhz"]);
cat_out = p.category;
cat_out(lb) = basis(lb);
all_cols = [p, table(cat_out, basis, in_db, mac_pct, i_n0, otr_v, icm_on, req, fdr_rfs, i_n_rfs, i_n_rfs - in_db, ...
    df_cur, fdr_cur, i_n_cur, icm_cur, exceeds, meets, shortfall, pair_off, ...
    VariableNames=["category_out", "basis", "in_db", "mac_percentile_pct", "i_n_no_fdr_db", "otr_db", ...
    "icm_on_tune_db", "delta_f_required_mhz", "fdr_at_rfs_db", "i_n_at_rfs_db", "margin_at_rfs_db", ...
    "delta_f_current_mhz", "fdr_current_db", "i_n_current_db", "icm_current_db", "current_exceeds", ...
    "current_meets_required", "shortfall_mhz", "pair_offset_mhz"])];
rows = all_cols(row_set, :);
rows.category = rows.category_out;
rows.category_out = [];
lb_log_rev1(app, sprintf("Required separation: %d pairs; %d rows above 0 MHz (%d colocated, %d ICM, %d unsolvable); %d on tune OK, %d outside the screen, %d dropped-pair checked", ...
    n, height(rows), sum(basis == "colocated"), sum(basis == "icm"), sum(basis == "icm_unsolvable"), ...
    sum(basis == "on_tune_ok"), sum(basis == "outside_screen"), sum(basis == "dropped_check_terrain")));
end
