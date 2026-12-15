classdef test_progress_time_text_rev1 < matlab.unittest.TestCase
    %TEST_PROGRESS_TIME_TEXT_REV1 Wait bar time text: the largest unit
    %   under its limit (Secs under 60 s, Mins under 60 min, Hours under
    %   24 h, else Days), rounded. Expected values worked out by hand.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Test)
        function units(testCase)
            testCase.verifyEqual(progress_time_text_rev1(0), "0 Secs");
            testCase.verifyEqual(progress_time_text_rev1(59), "59 Secs");
            testCase.verifyEqual(progress_time_text_rev1(60), "1 Mins");          % 60 s = 1 min
            testCase.verifyEqual(progress_time_text_rev1(90), "2 Mins");          % 1.5 min rounds to 2
            testCase.verifyEqual(progress_time_text_rev1(7200), "2 Hours");       % 7200 s = 2 h
            testCase.verifyEqual(progress_time_text_rev1(3*86400), "3 Days");     % 259200 s = 3 days
        end

        function unknownIsDashes(testCase)
            % Before the first item finishes the remaining time is unknown
            testCase.verifyEqual(progress_time_text_rev1(NaN), "--");
            testCase.verifyEqual(progress_time_text_rev1(Inf), "--");
        end
    end
end
