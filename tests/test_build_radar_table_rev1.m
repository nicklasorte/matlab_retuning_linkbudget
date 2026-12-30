classdef test_build_radar_table_rev1 < matlab.unittest.TestCase
    %TEST_BUILD_RADAR_TABLE_REV1 Unit tests for build_radar_table_rev1.

    properties
        sel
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
            testCase.sel = select_radars_rev1([], synthetic_named_gmf_rev1(), map);
        end
    end

    methods (Test)
        function blankingNotesJoinTheTable(testCase)
            % Made-up SUP note on FAA 000002; FAA 000001 is the same site
            % (one radar), so it gets the note with blank_source_serial
            % FAA 000002. By hand: sectors "100-110", required.
            s = testCase.sel;
            s.SUP(strtrim(s.SER) == "FAA 000002") = "SECTOR BLANKING FROM 100 TO 110 DEGREES";
            radars = build_radar_table_rev1([], s);
            r = radars(ismember(radars.gmf_serial, ["FAA 000001", "FAA 000002"]), :);
            testCase.verifyEqual(r.blank_sectors_deg, ["100-110"; "100-110"]);
            testCase.verifyEqual(r.blank_kind, ["sectors"; "sectors"]);
            testCase.verifyEqual(r.blank_source_serial, ["FAA 000002"; "FAA 000002"]);
            other = radars(~ismember(radars.gmf_serial, ["FAA 000001", "FAA 000002"]), :);
            testCase.verifyTrue(all(other.blank_kind == "" & other.blank_source_serial == ""));
        end

        function oneRowPerRecord(testCase)
            radars = build_radar_table_rev1([], testCase.sel);
            testCase.verifyEqual(height(radars), 8);
            testCase.verifyEqual(numel(unique(radars.gmf_serial)), 8);
        end

        function sitesGroupRecords(testCase)
            % Records 1 and 2 differ by 0.001 deg, inside the 0.01 deg site key.
            radars = build_radar_table_rev1([], testCase.sel);
            testCase.verifyEqual(max(radars.site_id), 5);
            r = radars(ismember(radars.gmf_serial, ["FAA 000001", "FAA 000002"]), :);
            testCase.verifyEqual(r.site_id(1), r.site_id(2));
            testCase.verifyEqual(r.n_records_at_site, [2; 2]);
        end

        function fullPrecisionKept(testCase)
            radars = build_radar_table_rev1([], testCase.sel);
            lat = radars.lat_deg(radars.gmf_serial == "FAA 000002");
            testCase.verifyEqual(lat, 38.001, AbsTol=1e-12);
        end

        function noDuplicateLocationsInBase(testCase)
            % TESTVILLE C and TESTVILLE D are different airports.
            radars = build_radar_table_rev1([], testCase.sel);
            testCase.verifyFalse(any(radars.dup_location));
        end

        function twoAsrTypesAtOneAirport(testCase)
            % An ASR-11 record at the ASR-9 airport (TESTVILLE A, VA): one
            % airport has one ASR, of any type.
            s = testCase.sel;
            extra = s(s.SER == "FAA 000003", :);
            extra.SER = "FAA 000099"; extra.XALClean = "TESTVILLE A"; extra.XSCClean = "VA";
            extra.XLatDD = 38.02; extra.XLonDD = -77.02;
            radars = build_radar_table_rev1([], [s; extra]);
            flagged = sort(radars.gmf_serial(radars.dup_location));
            testCase.verifyEqual(flagged, ["FAA 000001"; "FAA 000002"; "FAA 000099"]);
        end

        function samePointOtherCityIsOneSite(testCase)
            % One radar filed twice at the same point under two city names:
            % one site, so the site rules see both records.
            s = testCase.sel;
            r1 = s(s.SER == "FAA 000001", :);
            r2 = r1;
            r2.SER = "FAA 000098";
            r2.XALClean = r1.XALClean + " NEXRAD";              % another city name, same point
            radars = build_radar_table_rev1([], [s; r2]);
            id = radars.site_id(ismember(radars.gmf_serial, ["FAA 000001", "FAA 000098"]));
            testCase.verifyEqual(id(1), id(2));
            testCase.verifyEqual(max(radars.site_id), 5);       % no new site: 5 as before
        end

        function samePointOtherCityIsOneRadar(testCase)
            % A radar filed under two names is one radar: later steps group
            % records by site, type and location key, so the key is one too.
            % The first record in GMF order gives it, whatever order the rows
            % come in and even when its frequency is the higher one.
            s = testCase.sel;
            r1 = s(s.SER == "FAA 000001", :);
            r2 = r1;
            r2.SER = "FAA 000098";
            r2.XALClean = r1.XALClean + " AHP";
            r2.GmfRow = max(s.GmfRow) + 1;                      % filed later in the pull
            r2.FRQMHz = r1.FRQMHz - 1;                          % sorts first by frequency
            radars = build_radar_table_rev1([], [r2; s]);
            alone = build_radar_table_rev1([], s);
            in = ismember(radars.gmf_serial, ["FAA 000001", "FAA 000098"]);
            want = alone.location_key(alone.gmf_serial == "FAA 000001");
            testCase.verifyEqual(radars.location_key(in), [want; want]);
            testCase.verifyFalse(any(radars.dup_location(in)));
            % Every other record keeps its key.
            [~, a, b] = intersect(alone.gmf_serial, radars.gmf_serial);
            testCase.verifyEqual(radars.location_key(b), alone.location_key(a));
        end

        function samePointOtherTypeStaysApart(testCase)
            % Two radar types at one point are two radars.
            s = testCase.sel;
            a = s(s.SER == "FAA 000001", :);
            b = s(s.SER ~= "FAA 000001" & s.RadarType ~= a.RadarType, :);
            b = b(1, :);
            b.XLatDD = a.XLatDD; b.XLonDD = a.XLonDD; b.XALClean = a.XALClean + " X";
            radars = build_radar_table_rev1([], [a; b]);
            testCase.verifyNotEqual(radars.site_id(1), radars.site_id(2));
        end

        function nearbyOtherCityStaysApart(testCase)
            % Same type, another city name, 0.005 deg (about 500 m) away: not
            % the same point, so the city-name key still decides.
            s = testCase.sel;
            r1 = s(s.SER == "FAA 000001", :);
            r2 = r1;
            r2.SER = "FAA 000097";
            r2.XALClean = r1.XALClean + " NEXRAD";
            r2.XLatDD = r1.XLatDD + 0.005;
            radars = build_radar_table_rev1([], [r1; r2]);
            testCase.verifyNotEqual(radars.site_id(1), radars.site_id(2));
        end

        function fortAndFtMatch(testCase)
            s = testCase.sel;
            a = s(s.SER == "FAA 000011", :); a.XALClean = "DALLAS FT WORTH";
            b = s(s.SER == "FAA 000012", :); b.XALClean = "DALLAS FORT  WORTH"; b.XSCClean = "MD";
            radars = build_radar_table_rev1([], [a; b]);
            testCase.verifyTrue(all(radars.dup_location));
            testCase.verifyEqual(unique(radars.location_key), "ATC|MD|DALLAS FORT WORTH");
        end

        function heightsAndFrequencies(testCase)
            radars = build_radar_table_rev1([], testCase.sel);
            r = radars(radars.gmf_serial == "FAA 000012", :);
            testCase.verifyEqual(r.ant_height_m, 12);
            testCase.verifyEqual(r.num_ant_heights, 2);
            testCase.verifyEqual(r.gmf_freq_mhz, 2725);
        end

        function missingLocationErrors(testCase)
            s = testCase.sel;
            s.XLatDD(1) = NaN;
            testCase.verifyError(@() build_radar_table_rev1([], s), "retune:radarTable");
        end

        function missingHeightErrors(testCase)
            s = testCase.sel;
            s.AntHeightM(2) = NaN;
            testCase.verifyError(@() build_radar_table_rev1([], s), "retune:radarTable");
        end

        function emptyInput(testCase)
            radars = build_radar_table_rev1([], testCase.sel([], :));
            testCase.verifyEqual(height(radars), 0);
            testCase.verifyTrue(ismember("site_id", radars.Properties.VariableNames));
        end
    end
end
