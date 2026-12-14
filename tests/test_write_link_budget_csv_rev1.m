classdef test_write_link_budget_csv_rev1 < matlab.unittest.TestCase
    %TEST_WRITE_LINK_BUDGET_CSV_REV1 The link budget CSV holds only pairs
    %   above 0 MHz (and flagged unsolvable pairs); the evaluated list holds
    %   every pair.

    properties
        folder
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (TestMethodSetup)
        function make_folder(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.folder = f.Folder;
        end
    end

    methods (Test)
        function writesNonzeroRowsOnly(testCase)
            % Rows: 6 MHz, 0 MHz, NaN (unsolvable), 10 MHz (colocated).
            % Written: pairs 1, 3, 4. Evaluated list: all 4.
            rows = table((1:4)', [6; 0; NaN; 10], ["icm"; "on_tune_ok"; "icm_unsolvable"; "colocated"], ...
                VariableNames=["pair_id", "delta_f_required_mhz", "basis"]);
            ev = rows(:, ["pair_id", "basis", "delta_f_required_mhz"]);
            out = fullfile(testCase.folder, "lb.csv");
            info = write_link_budget_csv_rev1([], rows, ev, out);
            t = readtable(out, TextType="string", Delimiter=",");
            testCase.verifyEqual(t.pair_id, [1; 3; 4]);
            testCase.verifyEqual(info.n_rows, 3);
            e = readtable(info.evaluated_csv, TextType="string", Delimiter=",");
            testCase.verifyEqual(height(e), 4);
            testCase.verifyEmpty(dir(fullfile(testCase.folder, "*.part*")));
        end

        function coverageMismatchErrors(testCase)
            % A row that isn't in the evaluated list stops the write.
            rows = table(5, 6, "icm", VariableNames=["pair_id", "delta_f_required_mhz", "basis"]);
            ev = table(1, "icm", 6, VariableNames=["pair_id", "basis", "delta_f_required_mhz"]);
            testCase.verifyError(@() write_link_budget_csv_rev1([], rows, ev, fullfile(testCase.folder, "x.csv")), ...
                "retune:linkBudgetCoverage");
        end

        function missingNonzeroPairErrors(testCase)
            % Red team RT-21: pair 2 needs 8 MHz in the evaluated list but
            % has no row, so the write stops.
            rows = table(1, 6, "icm", VariableNames=["pair_id", "delta_f_required_mhz", "basis"]);
            ev = table([1; 2], ["icm"; "icm"], [6; 8], VariableNames=["pair_id", "basis", "delta_f_required_mhz"]);
            testCase.verifyError(@() write_link_budget_csv_rev1([], rows, ev, fullfile(testCase.folder, "m.csv")), ...
                "retune:linkBudgetCoverage");
        end

        function atomicTableWrite(testCase)
            % Red team RT-22: stage tables are written to a temporary name
            % and moved into place; the file reads back and no part file stays.
            t = table([1; 2], ["a"; "b"], VariableNames=["x", "y"]);
            f = fullfile(testCase.folder, "stage.csv");
            write_table_atomic_rev1(t, f);
            back = readtable(f, TextType="string", Delimiter=",");
            testCase.verifyEqual(back.x, [1; 2]);
            testCase.verifyEmpty(dir(fullfile(testCase.folder, "*.part*")));
        end

        function keywordColumnErrors(testCase)
            % A MATLAB keyword as a column name ("end") can't be read back.
            rows = table(1, 6, "icm", 2, VariableNames=["pair_id", "delta_f_required_mhz", "basis", "end"]);
            ev = rows(:, ["pair_id", "basis", "delta_f_required_mhz"]);
            testCase.verifyError(@() write_link_budget_csv_rev1([], rows, ev, fullfile(testCase.folder, "y.csv")), ...
                "retune:columnName");
        end

        function outsideAllowedRootErrors(testCase)
            rows = table(1, 6, "icm", VariableNames=["pair_id", "delta_f_required_mhz", "basis"]);
            ev = rows(:, ["pair_id", "basis", "delta_f_required_mhz"]);
            testCase.verifyError(@() write_link_budget_csv_rev1([], rows, ev, fullfile(testCase.folder, "z.csv"), ...
                allowed_root=fullfile(testCase.folder, "data")), "retune:outputPath");
        end
    end
end
