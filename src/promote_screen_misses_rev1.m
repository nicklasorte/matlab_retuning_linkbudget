function [t, n] = promote_screen_misses_rev1(app, t)
%promote_screen_misses_rev1  Put pairs the screen missed into the link budget.
%
%   [t, n] = promote_screen_misses_rev1(app, t) takes pairs with within_se,
%   dropped_check, pathloss_db (terrain ITM), and rpl_db. A checked pair
%   outside the smooth-earth limit whose terrain loss is below its required
%   path loss could interfere: terrain gave less loss than smooth earth
%   (for example an elevated site). It gets within_se = true, so the gain
%   and link budget steps treat it like any pair inside the screen, using
%   its terrain path loss. screen_promoted marks these pairs; n counts them.
%
%   Built-ins: logical indexing.

arguments (Input)
    app
    t table
end
arguments (Output)
    t table
    n (1, 1) {mustBeInteger, mustBeNonnegative}
end
miss = logical(t.dropped_check) & ~logical(t.within_se) & t.pathloss_db < t.rpl_db;
n = sum(miss);
before = false(height(t), 1);
if any(string(t.Properties.VariableNames) == "screen_promoted")
    before = logical(t.screen_promoted);     % run twice: keep the pairs promoted the first time (red team RT-03)
end
t.screen_promoted = before | miss;
if n > 0
    t.within_se(miss) = 1;
    lb_log_rev1(app, sprintf("Screen misses: %d dropped pairs join the link budget (terrain loss below the required path loss, worst by %.1f dB)", ...
        n, max(t.rpl_db(miss) - t.pathloss_db(miss))));
end
end
