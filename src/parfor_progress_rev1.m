function p = parfor_progress_rev1(app, label, n_total, opts)
%parfor_progress_rev1  Progress for a parfor loop: a wait bar and log lines.
%
%   p = parfor_progress_rev1(app, label, n_total) makes a progress reporter
%   for a loop of n_total items. In parfor, with b = p.block(n_total),
%   items with mod(k, b) == 0 call send(p.queue, b), and after the loop
%   p.step(n_total - b*floor(n_total/b)) adds the rest; a serial loop calls
%   p.step() per item (or p.step(n) for n items). Call p.finish() after the
%   loop: it waits briefly for sends still in flight, writes the last line,
%   and closes the wait bar.
%
%   Each update moves the wait bar (window name: percent done; message:
%   "<label>: Elapsed: 12 Mins - Remaining: 30 Mins") and,
%   every log_every_pct percent or log_every_s seconds, writes a line
%   through lb_log_rev1, for example
%     "Path loss pieces: 120 of 381 (31%), 00:12:40 elapsed, about 00:27:35 left"
%   so headless and server runs show progress in their log too.
%
%   Name-value options:
%     waitbar         show a wait bar (default: when figures can be shown,
%                     not in a -batch session or a worker)
%     log_every_pct   log a line each time this many percent more is done (5)
%     log_every_s     log a line at least this often while items finish (300)
%     quiet_s         no lines until the loop has run this long, so short
%                     loops stay quiet (30)
%     bar_after_s     open the wait bar only after this long (2)
%
%   Built-ins: parallel.pool.DataQueue with afterEach (worker-to-client
%   messages), waitbar, duration (log time text), tic/toc (not clock and
%   etime, which jump when the system clock changes). The look follows the
%   DataQueue wait bar the older retuning code used, with its fixes: the
%   count goes up before drawing (no 0% first update or stop short of
%   100%), string concatenation keeps spaces (strcat drops them), a closed
%   window stops updates instead of erroring, and no display means log
%   lines only.

arguments
    app
    label (1, 1) string
    n_total (1, 1) double {mustBeInteger, mustBeNonnegative}
    opts.waitbar (1, 1) logical = can_show_figures()
    opts.log_every_pct (1, 1) double {mustBePositive} = 5
    opts.log_every_s (1, 1) double {mustBePositive} = 300
    opts.quiet_s (1, 1) double {mustBeNonnegative} = 30
    opts.bar_after_s (1, 1) double {mustBeNonnegative} = 2
end

done = 0;
last_bin = 0;
logged_done = 0;
t0 = tic;
t_log = 0;
h = [];
bar_tried = false;

q = parallel.pool.DataQueue;
t_bar = -Inf;
afterEach(q, @(x) step(x));
p = struct(queue=q, step=@step, finish=@finish, block=@block);

    function step(n_add)
        % n_add items finished (1 by default); workers send counts.
        if nargin < 1
            n_add = 1;
        end
        done = done + n_add;
        el = toc(t0);
        pct = 100*done/max(n_total, 1);
        bin = floor(pct/opts.log_every_pct);
        if ~bar_tried && opts.waitbar && el >= opts.bar_after_s
            bar_tried = true;          % short loops never open a window
            try
                h = waitbar(0, char(label + ": starting"), Name="0%");
            catch
                h = [];    % no display: log lines only
            end
        end
        if ~isempty(h) && isvalid(h) && (el - t_bar >= 0.25 || done >= n_total)
            t_bar = el;            % redraw at most 4 times a second
            % Same look as the older ParForWaitbarCreateMH_time bar: window
            % name is the percent, message has elapsed and remaining time.
            waitbar(min(done/n_total, 1), h, char(label + ": Elapsed: " + progress_time_text_rev1(el) + ...
                " - Remaining: " + progress_time_text_rev1(left(el))));
            h.Name = sprintf("%.0f%%", 100*min(done/n_total, 1));
        end
        if el >= opts.quiet_s && (bin > last_bin || el - t_log >= opts.log_every_s)
            write_line(el);
            last_bin = bin;
        end
    end

    function finish()
        % Sends from workers can still be queued when parfor returns.
        for k = 1:100
            if done >= n_total
                break
            end
            pause(0.05);
        end
        if n_total > 0 && logged_done ~= done && toc(t0) >= opts.quiet_s
            write_line(toc(t0));
        end
        if ~isempty(h) && isvalid(h)
            delete(h);
        end
        delete(q);
    end

    function b = block(n, b_fixed)
        % Items per send from parfor: about 0.5 percent of n, so a big loop
        % sends about 200 messages, not one per item.
        if nargin >= 2
            b = b_fixed;
        else
            b = max(1, ceil(n/200));
        end
    end

    function write_line(el)
        lb_log_rev1(app, sprintf("%s: %d of %d (%.0f%%), %s elapsed, about %s left", ...
            label, done, n_total, 100*done/max(n_total, 1), fmt(el), fmt(left(el))));
        logged_done = done;
        t_log = el;
    end

    function s = left(el)
        if done == 0
            s = NaN;
        else
            s = el*(n_total/done - 1);
        end
    end
end

function s = fmt(sec)
if isnan(sec)
    s = "--:--:--";
else
    s = string(duration(0, 0, sec, Format="hh:mm:ss"));
end
end

function tf = can_show_figures()
tf = feature("ShowFigureWindows") && ~batchStartupOptionUsed && isempty(getCurrentTask());
end
