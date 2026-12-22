classdef test_red_team_rev1 < matlab.unittest.TestCase
    %TEST_RED_TEAM_REV1 Regression tests for red team findings RT-01 to RT-08
    %   from the step 1 review (December 13, 2026).
    %   Each test failed on the code before its fix. Expected values are
    %   worked out by hand in the comments.

    properties
        g
        map
        tmp
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            root = fullfile(here, "..");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, "src")));
            setup_linkbudget_rev1(add_paths=false);
            gmf_dir = fullfile(root, "external", "matlab_gmf_functions");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(gmf_dir, "src")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(gmf_dir, "tests")));
        end
    end

    methods (TestMethodSetup)
        function load_inputs(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.map = readtable(fullfile(here, "fixtures", "config", "gmf_equipment_map_rev1.csv"), ...
                TextType="string", Delimiter=",");
            testCase.g = synthetic_named_gmf_rev1();
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.tmp = string(f.Folder);
        end
    end

    methods (Test)
        function rt01AllStandbySiteIsAConflict(testCase)
            % Both records of the one NEXRAD site are standby: the site must
            % stay visible as a conflict, not vanish. Expected: 1 site in
            % conflicts with rule nexrad_all_standby.
            g1 = testCase.g;
            g1.IsStandby(g1.SER == "C   000005") = true;
            r = build_radar_table_rev1([], select_radars_rev1([], g1, testCase.map));
            [rk, c] = apply_site_rules_rev1([], r, testCase.map);
            testCase.verifyEqual(sum(rk.radar_type == "WSR-88D") + numel(unique(c.site_id)), 1);
            testCase.verifyTrue(any(c.rule == "nexrad_all_standby"));
        end

        function rt02UnmatchedExclusionErrors(testCase)
            % One space where the GMF serial has three: no record matches.
            testCase.verifyError(@() select_radars_rev1([], testCase.g, testCase.map, "C 000006"), ...
                "retune:exclusionUnmatched");
        end

        function rt03DupFlagRecomputedAfterNexradDrops(testCase)
            % A second NEXRAD site under the same name whose only record is
            % standby. It becomes an RT-01 conflict; the first site must not
            % also be reported as a second site at the same location, because
            % the standby-only site has no operating record.
            x = testCase.g(testCase.g.SER == "C   000005", :);
            x.SER = "C   000020"; x.XLatDD = 35.5; x.IsStandby = true; x.GmfRow = 20;
            r = build_radar_table_rev1([], select_radars_rev1([], [testCase.g; x], testCase.map));
            [~, c] = apply_site_rules_rev1([], r, testCase.map);
            % Expected: no one_site_per_location conflict (only the RT-01 one).
            testCase.verifyFalse(any(c.rule == "one_site_per_location"));
        end

        function rt04RoundingBoundaryKeepsOneSite(testCase)
            % Two records of one ASR-9 about 22 m apart, on either side of the
            % 38.005 deg rounding line. Expected: 1 site, no conflict.
            g4 = testCase.g;
            g4.XLatDD(g4.SER == "FAA 000001") = 38.0049;
            g4.XLatDD(g4.SER == "FAA 000002") = 38.0051;
            r = build_radar_table_rev1([], select_radars_rev1([], g4, testCase.map));
            ids = r.site_id(ismember(r.gmf_serial, ["FAA 000001", "FAA 000002"]));
            testCase.verifyEqual(numel(unique(ids)), 1);
            testCase.verifyFalse(any(r.dup_location));
        end

        function rt04DistantSitesStaySeparate(testCase)
            % Records 0.05 deg apart with the same name are two sites.
            g4 = testCase.g;
            g4.XLatDD(g4.SER == "FAA 000002") = 38.05;
            r = build_radar_table_rev1([], select_radars_rev1([], g4, testCase.map));
            ids = r.site_id(ismember(r.gmf_serial, ["FAA 000001", "FAA 000002"]));
            testCase.verifyEqual(numel(unique(ids)), 2);
        end

        function rt05PunctuationInCityNames(testCase)
            g5 = testCase.g;
            g5.XALClean(g5.SER == "FAA 000011") = "DALLAS-FT WORTH";
            g5.XALClean(g5.SER == "FAA 000012") = "DALLAS FORT  WORTH";
            r = build_radar_table_rev1([], select_radars_rev1([], g5, testCase.map));
            testCase.verifyTrue(all(r.dup_location(ismember(r.gmf_serial, ["FAA 000011", "FAA 000012"]))));
        end

        function rt05SaintAndMount(testCase)
            % Mutation M15 survived: ST to SAINT had no test.
            g5 = testCase.g;
            g5.XALClean(g5.SER == "FAA 000011") = "ST. LOUIS";
            g5.XALClean(g5.SER == "FAA 000012") = "SAINT LOUIS";
            r = build_radar_table_rev1([], select_radars_rev1([], g5, testCase.map));
            testCase.verifyEqual(unique(r.location_key(ismember(r.gmf_serial, ["FAA 000011", "FAA 000012"]))), ...
                "ATC|MD|SAINT LOUIS");
            g5.XALClean(g5.SER == "FAA 000011") = "MT VERNON";
            g5.XALClean(g5.SER == "FAA 000012") = "MOUNT VERNON";
            r = build_radar_table_rev1([], select_radars_rev1([], g5, testCase.map));
            testCase.verifyTrue(all(r.dup_location(ismember(r.gmf_serial, ["FAA 000011", "FAA 000012"]))));
        end

        function rt06DuplicateSerialErrors(testCase)
            testCase.verifyError(@() build_radar_table_rev1([], ...
                select_radars_rev1([], [testCase.g; testCase.g(1, :)], testCase.map)), "retune:duplicateSerial");
        end

        function rt07OutsideScopeCounted(testCase)
            % Named radars outside the service and agency filter: the Air
            % Force WSR-88D (row 10) and the FAA-owned WSR-88D (row 13).
            % Expected: 2 records, both WSR-88D, with that reason. The table
            % also lists in-scope records of another system under their own
            % reason (1 here); every row has one of the two reasons.
            [~, outside] = select_radars_rev1([], testCase.g, testCase.map);
            k = outside.reason == "outside service and agency filter";
            testCase.verifyEqual(sum(outside.n_records(k)), 2);
            testCase.verifyEqual(unique(outside.system_name(k)), "WSR-88D");
            testCase.verifyEqual(sum(outside.n_records(~k)), 1);
            testCase.verifyEqual(unique(outside.reason(~k)), "in scope, other system");
        end

        function rt08OutFolderMustBeUnderAllowedRoot(testCase)
            gmf = make_synthetic_gmf_rev1();
            x = fullfile(testCase.tmp, "g.xlsx"); writetable(gmf, x);
            here = fileparts(mfilename("fullpath"));
            map_csv = fullfile(here, "fixtures", "config", "gmf_equipment_map_rev1.csv");
            testCase.verifyError(@() run_inventory_rev1([], x, map_csv, fullfile(testCase.tmp, "elsewhere"), ...
                allowed_root=fullfile(testCase.tmp, "data")), "retune:outFolder");
            [radars, ~] = run_inventory_rev1([], x, map_csv, fullfile(testCase.tmp, "data", "lb"), ...
                allowed_root=fullfile(testCase.tmp, "data"), run_id="ok");
            testCase.verifyEqual(height(radars), 7);
        end

        function m06ServiceMatchIgnoresCase(testCase)
            % Mutation M6 survived: document that service matching ignores case.
            g6 = testCase.g;
            g6.Service(g6.SER == "FAA 000001") = "aeronautical radionavigation";
            sel = select_radars_rev1([], g6, testCase.map);
            testCase.verifyTrue(ismember("FAA 000001", sel.SER));
        end
    end
end
