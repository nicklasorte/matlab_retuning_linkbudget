function min_margin_db = check_dropped_pairs_rev1(app, t)
%check_dropped_pairs_rev1  Stop if terrain shows the screen dropped a pair it shouldn't have.
%
%   min_margin_db = check_dropped_pairs_rev1(app, t) takes pairs with
%   within_se, rpl_db, pathloss_db (terrain ITM), and dropped_check. For
%   every pair outside the smooth-earth limit that was checked, terrain loss
%   below the required path loss stops the run with retune:screenMissed.
%   Otherwise it returns the smallest margin (terrain loss minus required
%   path loss, dB) among the checked pairs, or NaN when none were checked.
%
%   Built-ins: logical indexing, min.

arguments
    app
    t table
end
c = logical(t.dropped_check) & ~logical(t.within_se);
miss = c & t.pathloss_db < t.rpl_db;
if any(miss)
    error("retune:screenMissed", "%d dropped pairs have terrain loss below their required path loss (worst by %.1f dB).", ...
        sum(miss), max(t.rpl_db(miss) - t.pathloss_db(miss)));
end
if any(c)
    min_margin_db = min(t.pathloss_db(c) - t.rpl_db(c));
else
    min_margin_db = NaN;
end
lb_log_rev1(app, sprintf("Dropped-pair check: %d pairs checked, smallest margin %.1f dB", sum(c), min_margin_db));
end
