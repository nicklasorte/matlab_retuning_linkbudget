classdef test_must_have_numbers_rev1 < matlab.unittest.TestCase
    % Output checks of the link budget functions. Made-up values only.
    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(here));
        end
    end
    methods (Test)
        function limits(testCase)
            % Limits 0 to 10, both included. By hand: 0 and 10 pass; 11, -1,
            % NaN and Inf stop; NaN passes with allow_nan, Inf doesn't.
            T = @(v) table(v, VariableNames="x");
            ok = @(v, varargin) testCase.verifyWarningFree(@() must_have_numbers_rev1(T(v), "x", 0, 10, varargin{:}));
            no = @(v, varargin) testCase.verifyError(@() must_have_numbers_rev1(T(v), "x", 0, 10, varargin{:}), "retune:outputNumbers");
            ok([0; 10]); ok(zeros(0, 1)); ok([1; NaN], allow_nan=true);
            no([1; 11]); no([1; -1]); no([1; NaN]); no("1"); no(1i);
            testCase.verifyError(@() must_have_numbers_rev1(T([1; Inf]), "x", 0, Inf, allow_nan=true), "retune:outputNumbers");
            testCase.verifyError(@() must_have_numbers_rev1(T(1), ["x", "y"], 0, 10), "retune:outputNumbers");
            testCase.verifyError(@() must_have_numbers_rev1(1, "x", 0, 10), "retune:outputNumbers");
        end

        function matrixColumn(testCase)
            % One path loss column per reliability: a bad value in the
            % second column stops, and the message names its row (2).
            T = table([1 2; 3 NaN], VariableNames="x");
            testCase.verifyError(@() must_have_numbers_rev1(T, "x", 0, 10), "retune:outputNumbers");
            try
                must_have_numbers_rev1(T, "x", 0, 10);
            catch e
                testCase.verifySubstring(e.message, "row 2");
            end
        end

        function missingGainStops(testCase)
            % A gain table with no gain (NaN) used to give the pair a NaN
            % gain. By hand: 30 + 45 is a number; 30 + NaN is not.
            pairs = table("ASR-9", "WSR-88D", 0, 0, 99.99, ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "pct"]);
            tables = @(g) table(["ASR-9"; "WSR-88D"], {struct(g=30); struct(g=g)}, VariableNames=["type", "T"]);
            testCase.verifyEqual(mag_type_pairs_rev1([], pairs, tables(45), mag_fn=@fake_mag_rev1), 75, AbsTol=1e-12);
            testCase.verifyError(@() mag_type_pairs_rev1([], pairs, tables(NaN), mag_fn=@fake_mag_rev1), "MATLAB:validators:mustBeFinite");
        end

        function hashTakesAnyInputs(testCase)
            % The same inputs give the same hash; order counts; none is allowed.
            testCase.verifyEqual(stage_hash_rev1("a", 1), stage_hash_rev1("a", 1));
            testCase.verifyNotEqual(stage_hash_rev1("a", 1), stage_hash_rev1(1, "a"));
            testCase.verifyEqual(strlength(stage_hash_rev1()), 64);
        end
    end
end
