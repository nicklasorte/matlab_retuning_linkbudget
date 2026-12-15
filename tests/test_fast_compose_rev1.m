classdef test_fast_compose_rev1 < matlab.unittest.TestCase
    %TEST_FAST_COMPOSE_REV1 fast_compose_rev1 gives the same text as
    %   compose, row for row (cache keys and file names depend on it).

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Test)
        function byHand(testCase)
            % 38.5, -77.25, 10 -> "38.5,-77.25,10"; 1e-7 at %.10g -> "1e-07"
            s = fast_compose_rev1("%.10g,%.10g,%.6g", [38.5, -77.25, 10; 1e-7, 0, 12.3456789]);
            testCase.verifyEqual(s, ["38.5,-77.25,10"; "1e-07,0,12.3457"]);
        end

        function sameAsCompose(testCase)
            rs = RandStream("mrg32k3a", "Seed", 7);
            M = [20 + 30*rand(rs, 500, 1), -125 + 60*rand(rs, 500, 1), 5 + 40*rand(rs, 500, 1)];
            M = [M; M(1:100, :)];                            % repeats
            M(5, :) = [45, -100, 30];                        % integers
            f = "%.10g,%.10g,%.6g>%.10g,%.10g,%.6g";
            MM = [M, flipud(M)];
            expected = compose(f, MM(:, 1), MM(:, 2), MM(:, 3), MM(:, 4), MM(:, 5), MM(:, 6));
            testCase.verifyEqual(fast_compose_rev1(f, MM), expected);
        end

        function wrongColumnCountStops(testCase)
            % Red team RT-04: compose errors when the matrix has a different
            % number of columns than the format has fields; so does this.
            testCase.verifyError(@() fast_compose_rev1("%g,%g", [1 2 3]), "retune:fastCompose");
            testCase.verifyError(@() fast_compose_rev1("%g,%g,%g", [1 2]), "retune:fastCompose");
            testCase.verifyEqual(fast_compose_rev1("%g%%,%g", [1 2]), "1%,2");   % %% is a literal, not a field
        end

        function noRows(testCase)
            testCase.verifyEqual(fast_compose_rev1("%g,%g", zeros(0, 2)), strings(0, 1));
        end
    end
end
