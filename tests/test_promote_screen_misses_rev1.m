classdef test_promote_screen_misses_rev1 < matlab.unittest.TestCase
    %TEST_PROMOTE_SCREEN_MISSES_REV1 Dropped pairs whose terrain loss is
    %   below their required path loss join the link budget. Made-up pairs;
    %   expected values worked out by hand.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Test)
        function missesJoinAndOthersDont(testCase)
            % Row 1 inside already; row 2 checked, terrain 140 < required 141.7
            % (missed by 1.7 dB): joins; row 3 checked, 150 > 141: stays out;
            % row 4 not checked: stays out; row 5 checked, loss NaN (not ITM):
            % stays out.
            t = table([1; 0; 0; 0; 0], [false; true; true; false; true], ...
                [120; 140; 150; NaN; NaN], [130; 141.7; 141; 141; 141], ...
                VariableNames=["within_se", "dropped_check", "pathloss_db", "rpl_db"]);
            [u, n] = promote_screen_misses_rev1([], t);
            testCase.verifyEqual(n, 1);
            testCase.verifyEqual(logical(u.within_se), [true; true; false; false; false]);
            testCase.verifyEqual(u.screen_promoted, [false; true; false; false; false]);
            % Promoted pairs no longer count as dropped, so the check passes
            % with the smallest margin among the rest: 150 - 141 = 9 dB
            m = check_dropped_pairs_rev1([], u(u.dropped_check, :));
            testCase.verifyEqual(m, 9, AbsTol=1e-12);
        end

        function noMissesChangesNothing(testCase)
            t = table([1; 0], [false; true], [120; 150], [130; 141], ...
                VariableNames=["within_se", "dropped_check", "pathloss_db", "rpl_db"]);
            [u, n] = promote_screen_misses_rev1([], t);
            testCase.verifyEqual(n, 0);
            testCase.verifyEqual(u.within_se, t.within_se);
            testCase.verifyEqual(u.screen_promoted, [false; false]);
        end

        function equalLossAndInsidePairsAreNotPromoted(testCase)
            % Red team RT-02: terrain loss equal to the required path loss
            % isn't a miss (row 1), and a pair already inside the screen
            % isn't marked promoted (row 2, loss 140 below 141.7).
            t = table([0; 1], [true; true], [141; 140], [141; 141.7], ...
                VariableNames=["within_se", "dropped_check", "pathloss_db", "rpl_db"]);
            [u, n] = promote_screen_misses_rev1([], t);
            testCase.verifyEqual(n, 0);
            testCase.verifyEqual(u.screen_promoted, [false; false]);
        end

        function runningTwiceKeepsTheFlags(testCase)
            % Red team RT-03: a second call on its own output keeps the
            % pairs it promoted the first time (they are inside by then).
            t = table([0; 0], [true; true], [140; 150], [141.7; 141], ...
                VariableNames=["within_se", "dropped_check", "pathloss_db", "rpl_db"]);
            u = promote_screen_misses_rev1([], t);
            [v, n] = promote_screen_misses_rev1([], u);
            testCase.verifyEqual(n, 0);                          % nothing new
            testCase.verifyEqual(v.screen_promoted, [true; false]);
            testCase.verifyEqual(logical(v.within_se), [true; false]);
        end

        function logsThePairs(testCase)
            % One log line naming how many joined and the worst miss (1.7 dB)
            t = table(0, true, 140, 141.7, VariableNames=["within_se", "dropped_check", "pathloss_db", "rpl_db"]); %#ok<NASGU> used inside evalc
            txt = evalc("promote_screen_misses_rev1([], t);");
            testCase.verifySubstring(string(txt), "1 dropped pairs join the link budget");
            testCase.verifySubstring(string(txt), "1.7 dB");
        end
    end
end
