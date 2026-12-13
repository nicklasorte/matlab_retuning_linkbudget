classdef test_build_radar_sites_rev1 < matlab.unittest.TestCase
    %TEST_BUILD_RADAR_SITES_REV1 Unit tests for build_radar_sites_rev1.

    properties
        radars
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
            map = readtable(fullfile(here, "fixtures", "config", "gmf_equipment_map_rev1.csv"), ...
                TextType="string", Delimiter=",");
            sel = select_radars_rev1([], synthetic_named_gmf_rev1(), map);
            testCase.radars = build_radar_table_rev1([], sel);
        end
    end

    methods (Test)
        function oneRowPerSite(testCase)
            sites = build_radar_sites_rev1([], testCase.radars);
            testCase.verifyEqual(height(sites), 5);
            testCase.verifyEqual(sum(sites.n_records), 8);
        end

        function mergedSerialsAndFrequencies(testCase)
            sites = build_radar_sites_rev1([], testCase.radars);
            s = sites(sites.radar_type == "WSR-88D", :);
            testCase.verifyEqual(s.gmf_serials, "C   000005;C   000006");
            testCase.verifyEqual(s.gmf_freqs_mhz, "2765;2770");
            testCase.verifyEqual(s.n_frequencies, 2);
            testCase.verifyEqual(s.site_name, "C" + s.site_id + "WSR-88D");
        end

        function firstRecordLocation(testCase)
            sites = build_radar_sites_rev1([], testCase.radars);
            s = sites(sites.radar_type == "ASR-9", :);
            testCase.verifyEqual([s.lat_deg, s.lon_deg], [38, -77], AbsTol=1e-12);
        end

        function locationSpreadKm(testCase)
            % 0.001 deg of latitude near 38 deg N is about 0.111 km
            % (meridian arc, independent of distance()).
            sites = build_radar_sites_rev1([], testCase.radars);
            s = sites(sites.radar_type == "ASR-9", :);
            testCase.verifyEqual(s.loc_spread_km, 0.111, AbsTol=0.001);
            testCase.verifyEqual(sites.loc_spread_km(sites.radar_type == "ASR-11"), 0);
        end

        function heightsListed(testCase)
            sites = build_radar_sites_rev1([], testCase.radars);
            s = sites(sites.radar_type == "ASR-11", :);
            testCase.verifyEqual(s.ant_height_m, 15);
            testCase.verifyEqual(s.ant_heights_m, "15");
        end

        function duplicateFlagCarried(testCase)
            r = testCase.radars;
            r.dup_location(r.gmf_serial == "FAA 000011") = true;
            sites = build_radar_sites_rev1([], r);
            testCase.verifyEqual(sum(sites.dup_location), 1);
        end

        function emptyErrors(testCase)
            testCase.verifyError(@() build_radar_sites_rev1([], testCase.radars([], :)), ...
                "retune:radarSites");
        end
    end
end
