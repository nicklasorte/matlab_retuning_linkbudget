classdef test_parfor_progress_rev1 < matlab.unittest.TestCase
    %TEST_PARFOR_PROGRESS_REV1 Tests for the parfor progress reporter.
    %   No wait bar in tests (waitbar=false); the log lines are checked.
    %   Expected values are worked out by hand in the comments.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Test)
        function logsAtEachStepOfPercent(testCase)
            % n = 4, a line every 50 percent: steps 1..4 are 25, 50, 75,
            % 100 percent; floor(pct/50) is 0, 1, 1, 2, so lines at steps 2
            % and 4 only. finish adds no line (100 percent already logged).
            txt = evalc("run_steps(4, 50)");
            lines = splitlines(strtrim(string(txt)));
            testCase.verifyNumElements(lines, 2);
            testCase.verifySubstring(lines(1), "Test pieces: 2 of 4 (50%)");
            testCase.verifySubstring(lines(2), "Test pieces: 4 of 4 (100%)");
            testCase.verifySubstring(lines(1), "left");
        end

        function finishLogsWhenNotAtTheEnd(testCase)
            % n = 10, a line every 100 percent; only 3 steps run, so no
            % line until finish, which logs 3 of 10 (30%).
            txt = evalc("run_steps(10, 100, 3)");
            lines = splitlines(strtrim(string(txt)));
            testCase.verifyNumElements(lines, 1);
            testCase.verifySubstring(lines(1), "Test pieces: 3 of 10 (30%)");
        end

        function quickLoopIsQuiet(testCase)
            % Default settings: a loop that ends within 30 s writes no
            % progress lines at all (4 steps take milliseconds).
            txt = evalc("p = parfor_progress_rev1([], ""Quick"", 4, waitbar=false); for k = 1:4, p.step(); end, p.finish();");
            testCase.verifyEqual(strtrim(string(txt)), "");
        end

        function zeroItemsIsQuiet(testCase)
            txt = evalc("run_steps(0, 5)");
            testCase.verifyEqual(strtrim(string(txt)), "");
        end

        function waitBarShowsPercentAndTimes(testCase)
            % Needs a display. After 2 of 4 steps: window name "50%", message
            % "<label>: Elapsed: ... - Remaining: ..." (no lost spaces).
            % Closing the window mid-run must not break later steps.
            testCase.assumeTrue(feature("ShowFigureWindows") && ~batchStartupOptionUsed, "No display");
            p = parfor_progress_rev1([], "Test bar", 4, waitbar=true, quiet_s=0, bar_after_s=0, log_every_pct=100, log_every_s=1e6);
            p.step(); p.step();
            h = findall(groot, "Type", "figure", "Name", "50%");
            testCase.assertNotEmpty(h);
            msg = string(get(get(findall(h(1), "Type", "axes"), "Title"), "String"));
            testCase.verifySubstring(msg, "Test bar: Elapsed: ");
            testCase.verifySubstring(msg, " - Remaining: ");
            delete(h);
            evalc("p.step(); p.step(); p.finish();");         % window closed: no error
        end

        function blocksAddUp(testCase)
            % n = 10, block 3: parfor-style sends at k = 3, 6, 9 add 3 each
            % (9), and the remainder step adds 1: last line 10 of 10 (100%).
            p = parfor_progress_rev1([], "Blocks", 10, waitbar=false, quiet_s=0, log_every_pct=100, log_every_s=1e6);
            testCase.verifyEqual(p.block(10, 3), 3);
            txt = evalc("for k = 1:10, if mod(k, 3) == 0, p.step(3); end, end, p.step(10 - 3*floor(10/3)); p.finish();");
            lines = splitlines(strtrim(string(txt)));
            testCase.verifySubstring(lines(end), "Blocks: 10 of 10 (100%)");
        end

        function blockSizeIsHalfAPercent(testCase)
            % 313,684 items: ceil(313684/200) = 1569 per send; 357 items: 2
            p = parfor_progress_rev1([], "B", 1, waitbar=false);
            testCase.verifyEqual(p.block(313684), 1569);
            testCase.verifyEqual(p.block(357), 2);
            testCase.verifyEqual(p.block(0), 1);
        end

        function workersReachTheClient(testCase)
            testCase.assumeTrue(canUseParallelPool, "No parallel pool available");
            % 8 sends from parfor; after finish the count is 8 (last line
            % 8 of 8 at 100 percent).
            txt = evalc("run_parfor(8)");
            lines = splitlines(strtrim(string(txt)));
            testCase.verifySubstring(lines(end), "Test pieces: 8 of 8 (100%)");
        end
    end
end

function run_steps(n, every, n_run)
if nargin < 3
    n_run = n;
end
p = parfor_progress_rev1([], "Test pieces", n, waitbar=false, quiet_s=0, log_every_pct=every, log_every_s=1e6);
for k = 1:n_run
    p.step();
end
p.finish();
end

function run_parfor(n)
p = parfor_progress_rev1([], "Test pieces", n, waitbar=false, quiet_s=0, log_every_pct=100, log_every_s=1e6);
q = p.queue;
parfor k = 1:n
    send(q, k);
end
p.finish();
end
