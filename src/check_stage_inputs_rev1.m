function check_stage_inputs_rev1(app, pl, radars, cfg, deps, opts)
%check_stage_inputs_rev1  Stop if the link budget stage would use stale or misaligned inputs.
%
%   check_stage_inputs_rev1(app, pl, radars, cfg, deps) checks the path
%   loss pair table pl (from the pieces stage) before the link budget:
%
%   - every tx and rx index points at a record, and the record's serial
%     equals tx_serial and rx_serial (both ends), so a reordered or edited
%     step 1 table stops the run (retune:linkBudgetInput)
%   - the screen hash recorded in pl equals screen_hash_rev1 of the current
%     records, systems, pair inputs, run settings, and dependencies, so a
%     changed I/N criterion or system parameter stops the run until the
%     screen reruns (retune:staleStage)
%
%   Name-value options:
%     mag            gain table (tx_type, rx_type, pct): every pct must
%                    equal the current mac_percentile_pct for its type pair
%                    (retune:staleStage)
%     evaluated_ids  pair IDs (row numbers of pl) the link budget
%                    evaluated: must equal 1:height(pl), each once
%                    (retune:linkBudgetCoverage)
%
%   Built-ins: ismember, unique, isequal.

arguments
    app
    pl table
    radars table
    cfg struct
    deps table
    opts.mag table = table()
    opts.evaluated_ids double = []
end

n = height(radars);
if any(pl.tx < 1 | pl.tx > n | pl.rx < 1 | pl.rx > n)
    error("retune:linkBudgetInput", "Pair indexes fall outside the radar table.");
end
bad = radars.gmf_serial(pl.tx) ~= pl.tx_serial | radars.gmf_serial(pl.rx) ~= pl.rx_serial;
if any(bad)
    error("retune:linkBudgetInput", "%d pairs don't match the radar table's serials (first: row %d). Rerun the screen on this step 1 table.", ...
        sum(bad), find(bad, 1));
end

h = unique(string(pl.screen_hash));
now_h = screen_hash_rev1(radars, cfg, deps);
if numel(h) ~= 1 || h ~= now_h
    error("retune:staleStage", "The screen was run on other inputs (records, systems, pair inputs, settings, or dependencies). Rerun the screen and path loss stages.");
end

if ~isempty(opts.mag)
    [ok, ip] = ismember(opts.mag.tx_type + "|" + opts.mag.rx_type, cfg.pairs.tx_type + "|" + cfg.pairs.rx_type);
    if ~all(ok) || any(abs(opts.mag.pct - cfg.pairs.mac_percentile_pct(ip)) > 1e-9)
        error("retune:staleStage", "Mutual antenna gain was computed at another percentile. Rerun the gain stage.");
    end
end

if ~isempty(opts.evaluated_ids)
    ids = opts.evaluated_ids(:);
    if numel(unique(ids)) ~= numel(ids) || ~isequal(sort(ids), (1:height(pl))')
        error("retune:linkBudgetCoverage", "Evaluated pairs (%d) don't match the screened pairs (%d) one to one.", ...
            numel(ids), height(pl));
    end
end
lb_log_rev1(app, sprintf("Stage inputs: %d pairs aligned with the radar table; screen hash current", height(pl)));
end
