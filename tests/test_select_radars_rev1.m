classdef test_select_radars_rev1 < matlab.unittest.TestCase
    %TEST_SELECT_RADARS_REV1 Unit tests for select_radars_rev1.

    properties
        gmf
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
            testCase.gmf = synthetic_named_gmf_rev1();
        end
    end

    methods (Test)
        function keepsExpectedRecords(testCase)
            sel = select_radars_rev1([], testCase.gmf, testCase.equip_map);
            expected = "FAA 0000" + ["01"; "02"; "03"; "04"; "11"; "12"];
            expected = [expected(1:4); "C   000005"; "C   000006"; expected(5:6)];
            testCase.verifyEqual(sort(sel.SER), sort(expected));
        end

        function radarTypes(testCase)
            sel = select_radars_rev1([], testCase.gmf, testCase.equip_map);
            sel = sortrows(sel, "SER");
            testCase.verifyEqual(sel.RadarType, ...
                ["WSR-88D"; "WSR-88D"; "ASR-9"; "ASR-9"; "ASR-11"; "ASR-11"; "ASR-8"; "ASR-8"]);
            testCase.verifyEqual(sel.Family, [repmat("NEXRAD", 2, 1); repmat("ATC", 6, 1)]);
        end

        function dropsNonGovernmentAndCanada(testCase)
            sel = select_radars_rev1([], testCase.gmf, testCase.equip_map);
            testCase.verifyFalse(any(contains(sel.SER, ["NG", "CAN"])));
        end

        function dropsLabBuiltAndOtherAgencies(testCase)
            sel = select_radars_rev1([], testCase.gmf, testCase.equip_map);
            testCase.verifyFalse(any(ismember(sel.SER, ["C   000007", "AF  000010", "FAA 000013"])));
        end

        function agencyListKeepsEveryNexrad(testCase)
            % agency_short may list several agencies separated by ";". With
            % "Commerce;Air Force;FAA" for WSR-88D, the Air Force record
            % (AF 000010, "WSR 88D") and the FAA record (FAA 000013,
            % "UNSWSR88D") join the two Commerce records: 4 WSR-88D records.
            map = testCase.equip_map;
            map.agency_short(map.radar_type == "WSR-88D") = "Commerce;Air Force;FAA";
            sel = select_radars_rev1([], testCase.gmf, map);
            testCase.verifyEqual(sort(sel.SER(sel.RadarType == "WSR-88D")), ...
                sort(["C   000005"; "C   000006"; "AF  000010"; "FAA 000013"]));
            % ATC rows are unchanged (6 records).
            testCase.verifyEqual(sum(sel.Family == "ATC"), 6);
        end

        function exclusionList(testCase)
            sel = select_radars_rev1([], testCase.gmf, testCase.equip_map, ["FAA 000001"; "C   000006"]);
            testCase.verifyEqual(height(sel), 6);
            testCase.verifyFalse(any(ismember(sel.SER, ["FAA 000001", "C   000006"])));
        end

        function ambiguousMapErrors(testCase)
            map2 = [testCase.equip_map; testCase.equip_map(2, :)];
            testCase.verifyError(@() select_radars_rev1([], testCase.gmf, map2), ...
                "retune:ambiguousEquipment");
        end

        function unknownNameInScopeErrors(testCase)
            g = testCase.gmf;
            g.SystemName(g.SER == "FAA 000001") = "";
            g.EquipName(g.SER == "FAA 000001") = "NEWASR";
            testCase.verifyError(@() select_radars_rev1([], g, testCase.equip_map), ...
                "retune:unknownSystemName");
        end

        function unknownNameOutOfScopeIgnored(testCase)
            g = testCase.gmf;
            g.SystemName(g.SER == "AF  000010") = "";
            sel = select_radars_rev1([], g, testCase.equip_map);
            testCase.verifyEqual(height(sel), 8);
        end

        function uncleanedInputErrors(testCase)
            testCase.verifyError(@() select_radars_rev1([], make_synthetic_gmf_rev1(), ...
                testCase.equip_map), "retune:gmfColumns");
        end

        function outsideListsInScopeOtherSystems(testCase)
            % Red team RT-03 (mil-ATC review, 2026-12-16): a record in
            % scope (service and agency match) whose system isn't in the
            % map is listed in outside with its reason, not only counted
            % in the log. FAA 000001 renamed ASR-7. By hand: one row
            % ASR-7, n_records 1, reason "in scope, other system"; the
            % Air Force WSR-88D (outside the Commerce filter) keeps reason
            % "outside service and agency filter".
            g = testCase.gmf;
            g.SystemName(g.SER == "FAA 000001") = "ASR-7";
            [~, outside] = select_radars_rev1([], g, testCase.equip_map);
            r = outside(outside.system_name == "ASR-7", :);
            testCase.verifyEqual(height(r), 1);
            testCase.verifyEqual(r.n_records, 1);
            testCase.verifyEqual(r.reason, "in scope, other system");
            a = outside(outside.agency == g.AgencyShort(g.SER == "AF  000010"), :);
            testCase.verifyEqual(a.reason, "outside service and agency filter");
        end
    end
end
