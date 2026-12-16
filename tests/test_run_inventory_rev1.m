classdef test_run_inventory_rev1 < matlab.unittest.TestCase
    %TEST_RUN_INVENTORY_REV1 End-to-end tests: synthetic GMF Excel -> radar CSVs.
    %   Also covers read_gmf_excel_rev1. Files are written only inside a
    %   temporary folder.

    properties
        tmp
        xlsx
        map_csv
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            root = fullfile(here, "..");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, "src")));
            % GMF functions and synthetic records: matlab_gmf_functions,
            % pulled into external/ by setup_linkbudget_rev1.
            setup_linkbudget_rev1(add_paths=false);
            gmf_dir = fullfile(root, "external", "matlab_gmf_functions");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(gmf_dir, "src")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(gmf_dir, "tests")));
            testCase.map_csv = string(fullfile(here, "fixtures", "config", "gmf_equipment_map_rev1.csv"));
        end
    end

    methods (TestMethodSetup)
        function write_synthetic_excel(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.tmp = string(f.Folder);
            gmf = make_synthetic_gmf_rev1();
            % Add columns the reader must ignore, as in a real pull.
            gmf.CLA = repmat("X", height(gmf), 1);
            gmf.NTS = repmat("note", height(gmf), 1);
            testCase.xlsx = fullfile(testCase.tmp, "gmf_synthetic.xlsx");
            writetable(gmf, testCase.xlsx);
        end
    end

    methods (Test)
        function readerKeepsNeededColumns(testCase)
            gmf = read_gmf_excel_rev1([], testCase.xlsx);
            testCase.verifyEqual(height(gmf), 13);
            testCase.verifyFalse(ismember("NTS", gmf.Properties.VariableNames));
            testCase.verifyClass(gmf.FRQMHz, "double");
            testCase.verifyClass(gmf.XAH, "string");
        end

        function noGmfAntennaGain(testCase)
            % The GMF antenna gain fields (XAG, RAG) are not used; antenna
            % gain comes from mutual_antenna_gain.
            gmf = read_gmf_excel_rev1([], testCase.xlsx);
            testCase.verifyFalse(any(ismember(["XAG", "RAG"], gmf.Properties.VariableNames)));
            out = fullfile(testCase.tmp, "out");
            radars = run_inventory_rev1([], testCase.xlsx, testCase.map_csv, out, run_id="g");
            testCase.verifyFalse(any(contains(lower(radars.Properties.VariableNames), "gain")));
        end

        function heightOverrideOption(testCase)
            % Without the option the table has no override columns; with it,
            % the listed record takes the listed height and the others keep
            % the GMF height.
            out = fullfile(testCase.tmp, "out_h");
            base = run_inventory_rev1([], testCase.xlsx, testCase.map_csv, out, run_id="h0");
            testCase.verifyFalse(ismember("height_override", base.Properties.VariableNames));
            s1 = base.gmf_serial(1);
            f = fullfile(testCase.tmp, "height_overrides.csv");
            writelines(["gmf_serial,ant_height_m,reason,source"; s1 + ",99,made-up reason,made-up source"], f);
            got = run_inventory_rev1([], testCase.xlsx, testCase.map_csv, out, run_id="h1", height_override_csv=f);
            k = got.gmf_serial == s1;
            % Expected by hand: 99 m on the listed record, base heights on the rest.
            testCase.verifyEqual(got.ant_height_m(k), 99);
            testCase.verifyEqual(got.gmf_ant_height_m(k), base.ant_height_m(base.gmf_serial == s1));
            testCase.verifyEqual(got.ant_height_m(~k), base.ant_height_m(base.gmf_serial ~= s1));
            testCase.verifyEqual(nnz(got.height_override), 1);
        end

        function heightBoundOption(testCase)
            % max_ant_height_m stops the run when a record is above it
            % after overrides; Inf (default) never stops.
            out = fullfile(testCase.tmp, "out_b");
            base = run_inventory_rev1([], testCase.xlsx, testCase.map_csv, out, run_id="b0");
            top = max(base.ant_height_m);
            run_inventory_rev1([], testCase.xlsx, testCase.map_csv, out, run_id="b1", max_ant_height_m=top);
            testCase.verifyError(@() run_inventory_rev1([], testCase.xlsx, testCase.map_csv, out, run_id="b2", ...
                max_ant_height_m=top - 0.5), "retune:antennaHeight");
        end

        function halfMhzOptionKeepsCleanData(testCase)
            % The synthetic GMF has no half-MHz pairs: the option changes
            % nothing.
            out = fullfile(testCase.tmp, "out_m");
            a = run_inventory_rev1([], testCase.xlsx, testCase.map_csv, out, run_id="m0");
            b = run_inventory_rev1([], testCase.xlsx, testCase.map_csv, out, run_id="m1", merge_half_mhz_pairs=true);
            testCase.verifyEqual(b, a);
        end

        function readerMissingColumnErrors(testCase)
            gmf = make_synthetic_gmf_rev1();
            gmf.XEQ = [];
            bad = fullfile(testCase.tmp, "bad.xlsx");
            writetable(gmf, bad);
            testCase.verifyError(@() read_gmf_excel_rev1([], bad), "gmf:columns");
        end

        function writesRecordAndSiteFiles(testCase)
            out = fullfile(testCase.tmp, "data", "inventory");
            [radars, sites, out_csv] = run_inventory_rev1([], testCase.xlsx, ...
                testCase.map_csv, out, run_id="test");
            testCase.verifyEqual(height(radars), 7);
            testCase.verifyEqual(height(sites), 5);
            testCase.verifyTrue(all(isfile(out_csv)));
            back = readtable(out_csv(1), TextType="string");
            testCase.verifyEqual(height(back), 7);
            testCase.verifyEqual(sort(back.gmf_freq_mhz), sort(radars.gmf_freq_mhz));
        end

        function exclusionFile(testCase)
            ex = fullfile(testCase.tmp, "exclusions.csv");
            writetable(table("FAA 000011", "test", "synthetic", ...
                VariableNames=["gmf_serial", "reason", "source"]), ex);
            [radars, sites] = run_inventory_rev1([], testCase.xlsx, testCase.map_csv, ...
                fullfile(testCase.tmp, "out"), run_id="ex", exclusion_csv=ex);
            testCase.verifyEqual(height(radars), 6);
            testCase.verifyEqual(height(sites), 4);
        end

        function allTextExclusionFileKeepsFirstRow(testCase)
            % Every column is text; the first serial must not become the header.
            ex = fullfile(testCase.tmp, "exclusions_text.csv");
            writelines(["gmf_serial,reason,source"; "FAA 000011,GMF duplicate,test"; ...
                "FAA 000003,GMF duplicate,test"; "FAA 000004,GMF duplicate,test"], ex);
            radars = run_inventory_rev1([], testCase.xlsx, testCase.map_csv, ...
                fullfile(testCase.tmp, "out"), run_id="txt", exclusion_csv=ex);
            testCase.verifyEqual(height(radars), 4);
            testCase.verifyFalse(any(ismember(radars.gmf_serial, ["FAA 000011", "FAA 000003", "FAA 000004"])));
        end

        function missingExclusionFileErrors(testCase)
            testCase.verifyError(@() run_inventory_rev1([], testCase.xlsx, testCase.map_csv, ...
                fullfile(testCase.tmp, "out"), exclusion_csv=fullfile(testCase.tmp, "none.csv")), ...
                "retune:exclusionFile");
        end

        function committedTemplateReadsEmpty(testCase)
            here = fileparts(mfilename("fullpath"));
            tmpl = fullfile(here, "..", "config", "gmf_exclusions_template_rev1.csv");
            [radars, ~] = run_inventory_rev1([], testCase.xlsx, testCase.map_csv, ...
                fullfile(testCase.tmp, "out"), run_id="tmpl", exclusion_csv=tmpl);
            testCase.verifyEqual(height(radars), 7);
        end

        function conflictStopsAndWritesReview(testCase)
            gmf = make_synthetic_gmf_rev1();
            extra = gmf(gmf.SER == "FAA 000003", :);
            extra.SER = "FAA 000099"; extra.XAL = "TESTVILLE A"; extra.XLatDD = 38.02; extra.XLonDD = -77.02;
            bad = fullfile(testCase.tmp, "conflict.xlsx");
            writetable([gmf; extra], bad);
            out = fullfile(testCase.tmp, "out");
            testCase.verifyError(@() run_inventory_rev1([], bad, testCase.map_csv, out, run_id="c"), ...
                "retune:siteConflicts");
            review = readtable(fullfile(out, "clean_gmf_conflicts_c.csv"), TextType="string");
            testCase.verifyEqual(sort(review.gmf_serial), ["FAA 000001"; "FAA 000002"; "FAA 000099"]);
            testCase.verifyFalse(isfile(fullfile(out, "clean_gmf_c.csv")));
            [radars, ~] = run_inventory_rev1([], bad, testCase.map_csv, out, run_id="c2", allow_conflicts=true);
            testCase.verifyEqual(height(radars), 8);
            % Listing the location as shared clears the conflict.
            sh = fullfile(testCase.tmp, "shared.csv");
            writelines(["location_key,simultaneous,reason,source"; "ATC|VA|TESTVILLE A,false,training center,test"], sh);
            [radars, sites] = run_inventory_rev1([], bad, testCase.map_csv, out, run_id="c3", shared_locations_csv=sh);
            testCase.verifyEqual(sum(radars.not_simultaneous_group ~= ""), 3);
            testCase.verifyEqual(sum(sites.not_simultaneous_group ~= ""), 2);
            % Kept as two sites that may operate together: no group.
            writelines(["location_key,simultaneous,reason,source"; "ATC|VA|TESTVILLE A,true,keep both,test"], sh);
            radars = run_inventory_rev1([], bad, testCase.map_csv, out, run_id="c4", shared_locations_csv=sh);
            testCase.verifyEqual(height(radars), 8);
            testCase.verifyTrue(all(radars.not_simultaneous_group == ""));
        end
    end
end
