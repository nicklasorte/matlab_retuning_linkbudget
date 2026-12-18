classdef test_lb_log_rev1 < matlab.unittest.TestCase
    %TEST_LB_LOG_REV1 Tests for lb_log_rev1: headless lines go to the command window
    %   with a time stamp; an app object goes to disp_progress.
    %   Expected values worked out by hand.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Test)
        function headlessPrintsStampAndMessage(testCase)
            out = evalc("lb_log_rev1([], ""made-up step done"")");
            % Format "%s  %s\n": HH:mm:ss, two spaces, the message, newline
            testCase.verifyMatches(out, "^\d{2}:\d{2}:\d{2}  made-up step done\n$");
        end

        function charMessageIsAccepted(testCase)
            out = evalc("lb_log_rev1([], 'abc')");
            % A char vector converts to the scalar string "abc"
            testCase.verifyMatches(out, "^\d{2}:\d{2}:\d{2}  abc\n$");
        end

        function nonObjectAppPrints(testCase)
            s = struct(box="not an app"); %#ok<NASGU> used in the evalc string
            out = evalc("lb_log_rev1(s, ""to window"")");
            % A struct isn't an object, so the line is printed, not sent
            testCase.verifyMatches(out, "^\d{2}:\d{2}:\d{2}  to window\n$");
        end

        function appObjectGoesToDispProgress(testCase)
            % A made-up disp_progress, first on the path, stores what it gets
            % in a handle object (containers.Map) so the test can read it.
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            writelines(["function disp_progress(app, msg)"; "app(""last"") = msg;"; ...
                "app(""class"") = class(msg);"; "end"], fullfile(tmp.Folder, "disp_progress.m"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(tmp.Folder));
            app = containers.Map(KeyType="char", ValueType="any");
            app("init") = 0;   % one key: an empty Map counts as isempty
            out = evalc("lb_log_rev1(app, ""sent to the box"")");
            testCase.verifyEqual(out, '');                       % nothing printed
            testCase.verifyEqual(app("last"), 'sent to the box'); % message passed on
            testCase.verifyEqual(app("class"), 'char');           % as char, per the code
        end

        function nonScalarMessageErrors(testCase)
            % msg is (1,1) string: a 1-by-2 string array fails validation
            testCase.verifyError(@() lb_log_rev1([], ["a", "b"]), "MATLAB:validation:IncompatibleSize");
        end
    end
end
