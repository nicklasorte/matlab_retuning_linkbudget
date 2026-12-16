function [radars, dropped] = merge_half_mhz_pairs_rev1(app, radars)
%merge_half_mhz_pairs_rev1  Count records filed at f-0.5 and f+0.5 MHz at one site as one channel at f.
%
%   [radars, dropped] = merge_half_mhz_pairs_rev1(app, radars) finds, at
%   each site (site_id) and radar type, two records whose frequencies are
%   both half a MHz off the 1 MHz grid and 1 MHz apart, and keeps them as
%   one record: the one first in GMF order (gmf_row), at the midpoint
%   frequency. The other goes to dropped with reason "half_mhz_pair". Pairs
%   form in GMF order, each record in at most one pair; a record with no
%   partner stays as filed. n_records_at_site is counted again when the
%   table has it.
%
%   When at least one pair merges, radars gains half_mhz_merged (true on the
%   kept record of each pair). When none does, radars comes back unchanged
%   and dropped has no rows.
%
%   Use it before the site rules, so a site filing each channel as two
%   half-MHz records keeps its channels, not two halves of one.
%
%   Built-ins: mod, findgroups, accumarray; the pairing is a short loop per
%   site (built-ins considered: ismembertol, which can't pair each record
%   only once).

arguments
    app
    radars table
end
n = height(radars);
f = radars.gmf_freq_mhz;
half = abs(mod(f, 1) - 0.5) < 1e-9;
drop = false(n, 1);
merged = false(n, 1);
newf = f;
key = string(radars.site_id) + "|" + string(radars.radar_type);
for k = unique(key(half))'
    idx = find(key == k & half);
    [~, o] = sort(radars.gmf_row(idx));
    idx = idx(o);
    used = false(numel(idx), 1);
    for a = 1:numel(idx)
        if used(a), continue, end
        for b = a + 1:numel(idx)
            if ~used(b) && abs(abs(f(idx(b)) - f(idx(a))) - 1) < 1e-9
                used([a b]) = true;
                newf(idx(a)) = (f(idx(a)) + f(idx(b)))/2;
                merged(idx(a)) = true;
                drop(idx(b)) = true;
                break
            end
        end
    end
end
dropped = radars(drop, :);
dropped.reason = repmat("half_mhz_pair", height(dropped), 1);
if ~any(drop)
    return
end
radars.gmf_freq_mhz = newf;
radars.half_mhz_merged = merged;
radars = radars(~drop, :);
if ismember("n_records_at_site", string(radars.Properties.VariableNames))
    [g, ~] = findgroups(radars.site_id);
    c = accumarray(g, 1);
    radars.n_records_at_site = c(g);
end
lb_log_rev1(app, sprintf("Half-MHz pairs: %d pairs counted as one channel each (%s)", nnz(drop), ...
    strjoin(compose("%s %.1f MHz", strtrim(radars.gmf_serial(radars.half_mhz_merged)), radars.gmf_freq_mhz(radars.half_mhz_merged)), "; ")));
end
