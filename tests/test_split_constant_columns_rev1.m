classdef test_split_constant_columns_rev1 < matlab.unittest.TestCase
    %TEST_SPLIT_CONSTANT_COLUMNS_REV1 Columns that are constant within a
    %   key move to a lookup table listed once (Nick, December 14, 2026:
    %   one tab for run values, one per system, one for I/N parameters).
    %   Made-up rows.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Static)
        function T = rows()
            % 4 rows: run_id the same everywhere; tx_ant_model set by
            % tx_type; in_db set by (tx_type, rx_type); loss varies.
            T = table(["r1"; "r1"; "r1"; "r1"], ["A"; "A"; "B"; "B"], ["A"; "B"; "A"; "B"], ...
                ["antA"; "antA"; "antB"; "antB"], [10; 6; 6; 10], [120.5; 130.25; 110; 140], ...
                VariableNames=["run_id", "tx_type", "rx_type", "tx_ant_model", "in_db", "pathloss_db"]);
        end
    end

    methods (Test)
        function oneRunRow(testCase)
            % No key: one row holding run_id; main loses the column.
            T = test_split_constant_columns_rev1.rows();
            [M, L] = split_constant_columns_rev1([], T, strings(1, 0), "run_id");
            testCase.verifyEqual(height(L), 1);
            testCase.verifyEqual(L.run_id, "r1");
            testCase.verifyFalse(ismember("run_id", M.Properties.VariableNames));
            testCase.verifyEqual(height(M), 4);
        end

        function perKeyLookup(testCase)
            % Keyed by tx_type: 2 rows (A antA, B antB); main keeps tx_type.
            T = test_split_constant_columns_rev1.rows();
            [M, L] = split_constant_columns_rev1([], T, "tx_type", "tx_ant_model");
            testCase.verifyEqual(L.tx_type, ["A"; "B"]);
            testCase.verifyEqual(L.tx_ant_model, ["antA"; "antB"]);
            testCase.verifyTrue(ismember("tx_type", M.Properties.VariableNames));
        end

        function roundTrip(testCase)
            % Joining the lookups back gives the original rows, in order.
            T = test_split_constant_columns_rev1.rows();
            [M, L1] = split_constant_columns_rev1([], T, strings(1, 0), "run_id");
            [M, L2] = split_constant_columns_rev1([], M, "tx_type", "tx_ant_model");
            [M, L3] = split_constant_columns_rev1([], M, ["tx_type", "rx_type"], "in_db");
            B = join_constant_columns_rev1([], M, {L1, L2, L3});
            testCase.verifyEqual(B(:, T.Properties.VariableNames), T);
        end

        function notConstantFails(testCase)
            % in_db differs within tx_type A (10 and 6): error, nothing moved.
            T = test_split_constant_columns_rev1.rows();
            testCase.verifyError(@() split_constant_columns_rev1([], T, "tx_type", "in_db"), "retune:splitColumns");
            % pathloss_db differs across rows: not a run value.
            testCase.verifyError(@() split_constant_columns_rev1([], T, strings(1, 0), "pathloss_db"), "retune:splitColumns");
        end

        function missingColumnFails(testCase)
            T = test_split_constant_columns_rev1.rows();
            testCase.verifyError(@() split_constant_columns_rev1([], T, "tx_type", "no_such"), "retune:splitColumns");
        end
    end
end
