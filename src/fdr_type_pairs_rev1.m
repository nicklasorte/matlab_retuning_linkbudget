function [otr, curves] = fdr_type_pairs_rev1(app, cfg)
%fdr_type_pairs_rev1  FDR curve and on-tune rejection for every radar-type pair.
%
%   [otr, curves] = fdr_type_pairs_rev1(app, cfg) uses the emission masks
%   (cfg.tx_mask) and selectivity curves (cfg.rx_sel) from
%   load_link_budget_config_rev1 and computes ITU-R SM.337 FDR with
%   fdr_sm337_vec_rev1 (FDR_itu_337) for every transmitter type and
%   receiver type, on the grid 0 : fdr_step_mhz : rfs_max_mhz from the run
%   settings.
%
%   otr     one row per type pair: tx_type, rx_type, otr_db (FDR at 0 MHz)
%   curves  long table: tx_type, rx_type, delta_f_mhz, fdr_db, ofr_db
%           (FDR - OTR)
%
%   The run setting fdr_kind must be "average" (the SM.337 FDR that
%   fdr_sm337_vec_rev1 computes); any other value stops with
%   retune:fdrKind.
%
%   Built-ins: none for FDR itself (FDR_itu_337); table and vertcat.

arguments (Input)
    app
    cfg struct
end
arguments (Output)
    otr {must_be_otr(otr)}
    curves {must_be_curves(curves)}
end

s = cfg.settings;
if ~isfield(s, "fdr_kind") || string(s.fdr_kind) ~= "average"
    error("retune:fdrKind", "fdr_type_pairs_rev1 computes average FDR; run setting fdr_kind must be ""average"".");
end
for f = ["fdr_step_mhz", "rfs_max_mhz"]
    if ~isfield(s, f) || ~isnumeric(s.(f)) || ~isfinite(s.(f)) || s.(f) <= 0
        error("retune:linkBudgetConfig", "Run setting %s must be a positive number.", f);
    end
end
grid = (0:s.fdr_step_mhz:s.rfs_max_mhz)';

tx_types = string({cfg.tx_mask.radar_type});
rx_types = string({cfg.rx_sel.radar_type});
n = numel(tx_types)*numel(rx_types);
otr = table(strings(n, 1), strings(n, 1), zeros(n, 1), VariableNames=["tx_type", "rx_type", "otr_db"]);
parts = cell(n, 1);
k = 0;
for i = 1:numel(tx_types)
    t = cfg.tx_mask(i);
    for j = 1:numel(rx_types)
        r = cfg.rx_sel(j);
        k = k + 1;
        [fdr, df, o] = fdr_sm337_vec_rev1(t.off_mhz, t.att_db, r.off_mhz, r.att_db, struct(delta_f_mhz=grid));
        otr.tx_type(k) = tx_types(i);
        otr.rx_type(k) = rx_types(j);
        otr.otr_db(k) = o;
        parts{k} = table(repmat(tx_types(i), numel(df), 1), repmat(rx_types(j), numel(df), 1), ...
            df, fdr, fdr - o, VariableNames=["tx_type", "rx_type", "delta_f_mhz", "fdr_db", "ofr_db"]);
    end
end
curves = vertcat(parts{:});
lb_log_rev1(app, sprintf("FDR: %d type pairs, %d separations each (0 to %g MHz)", n, numel(grid), s.rfs_max_mhz));
end

function must_be_otr(T)
must_have_numbers_rev1(T, "otr_db", -Inf, Inf)
end

function must_be_curves(T)
must_have_numbers_rev1(T, ["delta_f_mhz", "fdr_db"], -Inf, Inf)
end
