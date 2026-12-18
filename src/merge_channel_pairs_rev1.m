function [radars, dropped] = merge_channel_pairs_rev1(app, radars, spacing_mhz, types)
%merge_channel_pairs_rev1  Count two records filed a set spacing apart at one site as one channel.
%
%   [radars, dropped] = merge_channel_pairs_rev1(app, radars, spacing_mhz,
%   types) finds, at each site (site_id) and for each radar type in types,
%   two records whose frequencies are spacing_mhz apart, and keeps them as
%   one record: the lower-frequency one, at its own frequency. Pairs form
%   in GMF order (gmf_row), each record in at most one pair; a record with
%   no partner stays as filed. The kept record names its partner in
%   merged_serials; the partner goes to dropped with reason
%   "channel_pair" and the kept record's serial in kept_serial.
%   n_records_at_site is counted again when the table has it.
%
%   Some radars file each channel twice, one spacing apart (two records
%   at f and f + 1 MHz); use this before the site rules so the radar keeps
%   its channels, not two records of one channel.
%
%   radars always gains merged_serials ("" where nothing merged).
%
%   Built-ins: findgroups, accumarray, ismembertol; the pairing is a short
%   loop per site (ismembertol can't pair each record only once).

arguments
    app
    radars table
    spacing_mhz (1,1) double
    types (1,:) string
end
if ~(spacing_mhz > 0)
    error("retune:channelPairs", "spacing_mhz must be above 0 (got %g).", spacing_mhz);
end
n = height(radars);
f = radars.gmf_freq_mhz;
ser = string(radars.gmf_serial);
drop = false(n, 1);
partner = strings(n, 1);
kept_of = strings(n, 1);
in_type = ismember(string(radars.radar_type), types);
key = string(radars.site_id) + "|" + string(radars.radar_type);
for k = unique(key(in_type))'
    idx = find(key == k & in_type);
    [~, o] = sort(radars.gmf_row(idx));
    idx = idx(o);
    used = false(numel(idx), 1);
    for a = 1:numel(idx)
        if used(a), continue, end
        for b = a + 1:numel(idx)
            if ~used(b) && abs(abs(f(idx(b)) - f(idx(a))) - spacing_mhz) < 1e-9
                used([a b]) = true;
                pr = [idx(a) idx(b)];
                [~, lo] = min(f(pr));
                keep = pr(lo);
                gone = pr(3 - lo);
                partner(keep) = ser(gone);
                kept_of(gone) = ser(keep);
                drop(gone) = true;
                break
            end
        end
    end
end
radars.merged_serials = partner;
dropped = radars(drop, :);
dropped.merged_serials = [];
dropped.reason = repmat("channel_pair", height(dropped), 1);
dropped.kept_serial = kept_of(drop);
radars = radars(~drop, :);
if any(drop) && ismember("n_records_at_site", string(radars.Properties.VariableNames))
    [g, ~] = findgroups(radars.site_id);
    c = accumarray(g, 1);
    radars.n_records_at_site = c(g);
end
lb_log_rev1(app, sprintf("Channel pairs %g MHz apart (%s): %d pairs counted as one channel each", ...
    spacing_mhz, strjoin(types, ", "), nnz(drop)));
end
