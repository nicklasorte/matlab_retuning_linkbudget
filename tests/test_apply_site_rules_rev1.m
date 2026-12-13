classdef test_apply_site_rules_rev1 < matlab.unittest.TestCase
    %TEST_APPLY_SITE_RULES_REV1 Unit tests for apply_site_rules_rev1.

    properties
        radars
        equip_map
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
        end
    end

    methods (TestMethodSetup)
        function load_inputs(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.equip_map = readtable(fullfile(here, "fixtures", "config", ...
                "gmf_equipment_map_rev1.csv"), TextType="string", Delimiter=",");
            sel = select_radars_rev1([], synthetic_named_gmf_rev1(), testCase.equip_map);
            testCase.radars = build_radar_table_rev1([], sel);
        end
    end

    methods (Test)
        function standbyDropped(testCase)
            [r, c] = apply_site_rules_rev1([], testCase.radars, testCase.equip_map);
            testCase.verifyEqual(height(r), 7);
            testCase.verifyFalse(ismember("C   000006", r.gmf_serial));
            testCase.verifyEqual(height(c), 0);
            nex = r(r.radar_type == "WSR-88D", :);
            testCase.verifyEqual(nex.gmf_freq_mhz, 2765);
            testCase.verifyEqual(nex.n_records_at_site, 1);
        end

        function atcKeepsBothFrequencies(testCase)
            r = apply_site_rules_rev1([], testCase.radars, testCase.equip_map);
            testCase.verifyEqual(sum(r.radar_type == "ASR-9"), 2);
            testCase.verifyEqual(sum(r.radar_type == "ASR-11"), 2);
        end

        function standbyIgnoredForAtc(testCase)
            x = testCase.radars;
            x.is_standby(x.gmf_serial == "FAA 000001") = true;
            r = apply_site_rules_rev1([], x, testCase.equip_map);
            testCase.verifyTrue(ismember("FAA 000001", r.gmf_serial));
        end

        function repeatedNexradFrequencyKeepsFirstSerial(testCase)
            x = testCase.radars;
            x.is_standby(:) = false;
            x.gmf_freq_mhz(x.gmf_serial == "C   000006") = 2765;
            [r, c] = apply_site_rules_rev1([], x, testCase.equip_map);
            testCase.verifyEqual(r.gmf_serial(r.radar_type == "WSR-88D"), "C   000005");
            testCase.verifyEqual(height(c), 0);
        end

        function twoNexradFrequenciesKeepFirstInGmf(testCase)
            % Rev2 rule: keep the first record in GMF file order.
            x = testCase.radars;
            x.is_standby(:) = false;
            [r, c, dr] = apply_site_rules_rev1([], x, testCase.equip_map);
            testCase.verifyEqual(r.gmf_serial(r.radar_type == "WSR-88D"), "C   000005");
            testCase.verifyEqual(dr.gmf_serial, "C   000006");
            testCase.verifyEqual(dr.reason, "nexrad_not_first_in_gmf");
            testCase.verifyEqual(height(c), 0);
        end

        function fileOrderNotSerialOrder(testCase)
            % The rule follows gmf_row, not the serial text.
            x = testCase.radars;
            x.is_standby(:) = false;
            x.gmf_row(x.gmf_serial == "C   000006") = 0;
            r = apply_site_rules_rev1([], x, testCase.equip_map);
            testCase.verifyEqual(r.gmf_serial(r.radar_type == "WSR-88D"), "C   000006");
        end

        function standbyDroppedEvenIfFirst(testCase)
            x = testCase.radars;
            x.is_standby(:) = false;
            x.is_standby(x.gmf_serial == "C   000005") = true;
            [r, ~, dr] = apply_site_rules_rev1([], x, testCase.equip_map);
            testCase.verifyEqual(r.gmf_serial(r.radar_type == "WSR-88D"), "C   000006");
            testCase.verifyEqual(dr.reason, "nexrad_standby");
        end

        function locationConflict(testCase)
            % Two ASR-8 sites under one location key (the flag is recomputed
            % from location_key inside apply_site_rules_rev1).
            x = testCase.radars;
            m = ismember(x.gmf_serial, ["FAA 000011", "FAA 000012"]);
            x.location_key(m) = "ATC|MD|ONE AIRPORT";
            [~, c] = apply_site_rules_rev1([], x, testCase.equip_map);
            testCase.verifyEqual(sort(c.gmf_serial), ["FAA 000011"; "FAA 000012"]);
            testCase.verifyEqual(unique(c.rule), "one_site_per_location");
        end

        function oneLocationPerRadar(testCase)
            % FAA 000001 (38.000 N) and FAA 000002 (38.001 N) are the two
            % records of one ASR-9 site. Both take the first record's
            % location in GMF order (row 1: 38.000 N, 77.000 W); the GMF
            % coordinates stay in gmf_lat_deg and gmf_lon_deg.
            r = apply_site_rules_rev1([], testCase.radars, testCase.equip_map);
            a = r(r.gmf_serial == "FAA 000001", :);
            b = r(r.gmf_serial == "FAA 000002", :);
            testCase.verifyEqual(b.lat_deg, 38.000);
            testCase.verifyEqual(b.lon_deg, -77.000);
            testCase.verifyEqual(a.lat_deg, 38.000);
            testCase.verifyEqual(b.gmf_lat_deg, 38.001);
            testCase.verifyEqual(b.gmf_lon_deg, -77.000);
        end

        function oneLocationExemptAtSharedLocation(testCase)
            % At a shared location (radars that never run at once) each
            % record keeps its own GMF location: FAA 000002 stays at 38.001.
            x = testCase.radars;
            m = ismember(x.gmf_serial, ["FAA 000001", "FAA 000002"]);
            x.location_key(m) = "ATC|VA|TRAINING";
            r = apply_site_rules_rev1([], x, testCase.equip_map, "ATC|VA|TRAINING");
            testCase.verifyEqual(r.lat_deg(r.gmf_serial == "FAA 000002"), 38.001);
        end

        function sharedLocationAllowed(testCase)
            % A training center: several radars that never run at once.
            x = testCase.radars;
            m = ismember(x.gmf_serial, ["FAA 000011", "FAA 000012"]);
            x.dup_location(m) = true;
            x.location_key(m) = "ATC|MD|TRAINING CENTER";
            [r, c] = apply_site_rules_rev1([], x, testCase.equip_map, "ATC|MD|TRAINING CENTER");
            testCase.verifyEqual(height(c), 0);
            testCase.verifyEqual(sort(r.gmf_serial(r.not_simultaneous_group ~= "")), ["FAA 000011"; "FAA 000012"]);
            testCase.verifyEqual(unique(r.not_simultaneous_group(r.not_simultaneous_group ~= "")), "ATC|MD|TRAINING CENTER");
        end

        function sharedKeyDoesNotHideNexradRule(testCase)
            x = testCase.radars;
            x.is_standby(:) = false;
            key = unique(x.location_key(x.radar_type == "WSR-88D"));
            r = apply_site_rules_rev1([], x, testCase.equip_map, key);
            testCase.verifyEqual(sum(r.radar_type == "WSR-88D"), 1);
        end

        function togetherLocationAllowedWithoutGroup(testCase)
            x = testCase.radars;
            m = ismember(x.gmf_serial, ["FAA 000011", "FAA 000012"]);
            x.dup_location(m) = true;
            x.location_key(m) = "ATC|MD|TWO SITES";
            [r, c] = apply_site_rules_rev1([], x, testCase.equip_map, strings(0, 1), "ATC|MD|TWO SITES");
            testCase.verifyEqual(height(c), 0);
            testCase.verifyTrue(all(r.not_simultaneous_group == ""));
            testCase.verifyEqual(height(r), 7);
        end

        function atcSiteKeepsFirstNFrequencies(testCase)
            % Two extra ASR-9 records at the TESTVILLE A site (same place):
            % n_frequencies = 2 keeps the first two in GMF order (rows 1, 2).
            x = testCase.radars;
            e = x(x.gmf_serial == "FAA 000001", :);
            e = [e; e];
            e.gmf_serial = ["FAA 000031"; "FAA 000032"];
            e.gmf_freq_mhz = [2830; 2840];
            e.gmf_row = [31; 32];
            [r, c, dr] = apply_site_rules_rev1([], [x; e], testCase.equip_map);
            kept = sort(r.gmf_serial(r.radar_type == "ASR-9"));
            testCase.verifyEqual(kept, ["FAA 000001"; "FAA 000002"]);
            testCase.verifyEqual(sort(dr.gmf_serial(dr.reason == "more_than_n_frequencies")), ...
                ["FAA 000031"; "FAA 000032"]);
            testCase.verifyEqual(height(c), 0);
        end

        function sharedSiteKeepsAllFrequencies(testCase)
            % A shared (training) location is exempt from n_frequencies.
            x = testCase.radars;
            e = x(x.gmf_serial == "FAA 000011", :);
            e.gmf_serial = "FAA 000033"; e.gmf_freq_mhz = 2850; e.gmf_row = 33;
            x = [x; e];
            m = x.radar_type == "ASR-8" & startsWith(x.gmf_serial, "FAA 00001");
            m = m | x.gmf_serial == "FAA 000033";
            x.location_key(m) = "ATC|MD|TRAINING";
            r = apply_site_rules_rev1([], x, testCase.equip_map, "ATC|MD|TRAINING");
            testCase.verifyTrue(ismember("FAA 000033", r.gmf_serial));
        end

        function unknownSharedKeyErrors(testCase)
            testCase.verifyError(@() apply_site_rules_rev1([], testCase.radars, testCase.equip_map, ...
                "ATC|ZZ|NOWHERE"), "retune:sharedLocation");
        end

        function noSharedMeansEmptyGroup(testCase)
            r = apply_site_rules_rev1([], testCase.radars, testCase.equip_map);
            testCase.verifyTrue(all(r.not_simultaneous_group == ""));
        end
    end
end
