classdef test_apply_height_overrides_rev1 < matlab.unittest.TestCase
    %TEST_APPLY_HEIGHT_OVERRIDES_REV1 Unit tests for apply_height_overrides_rev1.
    %   Records and override lists are made up.

    properties
        radars
        folder
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (TestMethodSetup)
        function make_inputs(testCase)
            % Serials keep the GMF's inner double space.
            testCase.radars = table(["AA  000001"; "AA  000002"; "BB 000003"], [20; 450; 30], [2750; 2850; 2760], ...
                VariableNames=["gmf_serial", "ant_height_m", "gmf_freq_mhz"]);
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.folder = string(f.Folder);
        end
    end

    methods (Test)
        function overrideReplacesHeight(testCase)
            csv = testCase.write_csv(["AA  000002", "25", "made-up reason", "made-up source"]);
            out = apply_height_overrides_rev1([], testCase.radars, csv);
            % Expected by hand: record 2 goes from 450 m to 25 m; records 1
            % and 3 keep 20 m and 30 m.
            testCase.verifyEqual(out.ant_height_m, [20; 25; 30]);
            testCase.verifyEqual(out.gmf_ant_height_m, [20; 450; 30]);
            testCase.verifyEqual(out.height_override, [false; true; false]);
            testCase.verifyEqual(out.gmf_freq_mhz, testCase.radars.gmf_freq_mhz);
        end

        function serialMatchesAfterTrimOnly(testCase)
            % A trailing space in the list still matches; the inner double
            % space must match as written.
            csv = testCase.write_csv(["AA  000001 ", "15", "r", "s"]);
            out = apply_height_overrides_rev1([], testCase.radars, csv);
            testCase.verifyEqual(out.ant_height_m(1), 15);
            csv2 = testCase.write_csv(["AA 000001", "15", "r", "s"]);
            testCase.verifyError(@() apply_height_overrides_rev1([], testCase.radars, csv2), "retune:heightOverride");
        end

        function emptyListChangesNothing(testCase)
            csv = testCase.write_csv(strings(0, 4));
            out = apply_height_overrides_rev1([], testCase.radars, csv);
            testCase.verifyEqual(out, testCase.radars);
        end

        function unmatchedSerialFails(testCase)
            csv = testCase.write_csv(["ZZ  999999", "25", "r", "s"]);
            testCase.verifyError(@() apply_height_overrides_rev1([], testCase.radars, csv), "retune:heightOverride");
        end

        function duplicateSerialFails(testCase)
            csv = testCase.write_csv(["AA  000002", "25", "r", "s"; "AA  000002", "26", "r", "s"]);
            testCase.verifyError(@() apply_height_overrides_rev1([], testCase.radars, csv), "retune:heightOverride");
        end

        function badHeightFails(testCase)
            for v = ["0", "-5", "NaN", "Inf", "tall"]
                csv = testCase.write_csv(["AA  000002", v, "r", "s"]);
                testCase.verifyError(@() apply_height_overrides_rev1([], testCase.radars, csv), "retune:heightOverride", ...
                    "height " + v);
            end
        end

        function overrideAboveTheBoundFails(testCase)
            % Nick, December 16, 2026: 100 m is the upper bound. 100 m
            % passes; 101 m fails.
            csv = testCase.write_csv(["AA  000002", "100", "r", "s"]);
            out = apply_height_overrides_rev1([], testCase.radars, csv, max_height_m=100);
            testCase.verifyEqual(out.ant_height_m(2), 100);
            csv = testCase.write_csv(["AA  000002", "101", "r", "s"]);
            testCase.verifyError(@() apply_height_overrides_rev1([], testCase.radars, csv, max_height_m=100), "retune:heightOverride");
        end

        function missingColumnFails(testCase)
            f = fullfile(testCase.folder, "bad.csv");
            writelines(["gmf_serial,reason,source"; "AA  000002,r,s"], f);
            testCase.verifyError(@() apply_height_overrides_rev1([], testCase.radars, f), "retune:heightOverride");
        end

        function missingFileFails(testCase)
            testCase.verifyError(@() apply_height_overrides_rev1([], testCase.radars, fullfile(testCase.folder, "none.csv")), ...
                "retune:heightOverride");
        end
    end

    methods
        function f = write_csv(testCase, rows)
            f = fullfile(testCase.folder, "overrides_" + string(java.util.UUID.randomUUID()) + ".csv");
            lines = "gmf_serial,ant_height_m,reason,source";
            for k = 1:size(rows, 1)
                lines(end + 1, 1) = strjoin(rows(k, :), ","); %#ok<AGROW> a few rows
            end
            writelines(lines, f);
        end
    end
end
