classdef test_fold_pair_rows_rev1 < matlab.unittest.TestCase
    %TEST_FOLD_PAIR_ROWS_REV1 One row per pair: the direction with the
    %   larger required separation governs (Nick, December 14, 2026: "We
    %   just need one row per pair"). No row for a direction means 0 MHz.
    %   An unsolvable direction (NaN) governs any number.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Static)
        function T = rows(tx, rx, req, basis)
            T = table(tx(:), rx(:), req(:), string(basis(:)), (1:numel(tx))', ...
                VariableNames=["tx", "rx", "delta_f_required_mhz", "basis", "pair_id"]);
        end
    end

    methods (Test)
        function largerDirectionGoverns(testCase)
            % 1->2 needs 10 MHz, 2->1 needs 25 MHz: one row, 2->1, 25 MHz,
            % reverse 10 MHz, both directions present.
            T = test_fold_pair_rows_rev1.rows([1 2], [2 1], [10 25], ["icm" "icm"]);
            F = fold_pair_rows_rev1([], T);
            testCase.verifyEqual(height(F), 1);
            testCase.verifyEqual([F.tx F.rx], [2 1]);
            testCase.verifyEqual(F.delta_f_required_mhz, 25);
            testCase.verifyEqual(F.reverse_delta_f_required_mhz, 10);
            testCase.verifyEqual(F.n_directions, 2);
            testCase.verifyEqual(F.pair_id, 2);
        end

        function missingDirectionIsZero(testCase)
            % Only 1->2 (7 MHz): the other direction has no row, so 0 MHz.
            T = test_fold_pair_rows_rev1.rows(1, 2, 7, "icm");
            F = fold_pair_rows_rev1([], T);
            testCase.verifyEqual([F.tx F.rx F.delta_f_required_mhz F.reverse_delta_f_required_mhz F.n_directions], [1 2 7 0 1]);
        end

        function tieKeepsLowerTx(testCase)
            % 5 MHz both ways: keep the row with the lower tx (3->4).
            T = test_fold_pair_rows_rev1.rows([4 3], [3 4], [5 5], ["icm" "icm"]);
            F = fold_pair_rows_rev1([], T);
            testCase.verifyEqual([F.tx F.rx], [3 4]);
            testCase.verifyEqual(F.reverse_delta_f_required_mhz, 5);
        end

        function unsolvableGoverns(testCase)
            % 1->2 unsolvable (NaN), 2->1 40 MHz: NaN row governs, reverse 40.
            T = test_fold_pair_rows_rev1.rows([1 2], [2 1], [NaN 40], ["icm_unsolvable" "icm"]);
            F = fold_pair_rows_rev1([], T);
            testCase.verifyEqual([F.tx F.rx], [1 2]);
            testCase.verifyTrue(isnan(F.delta_f_required_mhz));
            testCase.verifyEqual(F.basis, "icm_unsolvable");
            testCase.verifyEqual(F.reverse_delta_f_required_mhz, 40);
        end

        function columnsComeFromGoverningRow(testCase)
            % 1->2 colocated 3 MHz, 2->1 icm 9 MHz: basis from 2->1.
            T = test_fold_pair_rows_rev1.rows([1 2], [2 1], [3 9], ["colocated" "icm"]);
            F = fold_pair_rows_rev1([], T);
            testCase.verifyEqual(F.basis, "icm");
        end

        function separatePairsStaySeparate(testCase)
            % Pairs {1,2} (both ways) and {1,3} (one way): 2 rows, sorted by
            % the pair's lower then higher index: {1,2} then {1,3}.
            T = test_fold_pair_rows_rev1.rows([1 3 2], [2 1 1], [4 6 8], ["icm" "icm" "icm"]);
            F = fold_pair_rows_rev1([], T);
            testCase.verifyEqual(height(F), 2);
            testCase.verifyEqual(F.delta_f_required_mhz, [8; 6]);
            testCase.verifyEqual(F.n_directions, [2; 1]);
        end

        function otherKeyNames(testCase)
            % Key columns named tx_index and rx_index.
            T = renamevars(test_fold_pair_rows_rev1.rows([1 2], [2 1], [2 1], ["icm" "icm"]), ["tx", "rx"], ["tx_index", "rx_index"]);
            F = fold_pair_rows_rev1([], T, tx_var="tx_index", rx_var="rx_index");
            testCase.verifyEqual([F.tx_index F.rx_index F.delta_f_required_mhz], [1 2 2]);
        end

        function errors(testCase)
            % The same directed pair twice, and a row from a radar to itself.
            T = test_fold_pair_rows_rev1.rows([1 1], [2 2], [3 4], ["icm" "icm"]);
            testCase.verifyError(@() fold_pair_rows_rev1([], T), "retune:foldPairs");
            T = test_fold_pair_rows_rev1.rows(1, 1, 3, "icm");
            testCase.verifyError(@() fold_pair_rows_rev1([], T), "retune:foldPairs");
        end
    end
end
