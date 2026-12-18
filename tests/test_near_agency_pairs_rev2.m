classdef test_near_agency_pairs_rev2 < matlab.unittest.TestCase
    % Tests for near_agency_pairs_rev2 (the 1 km rule for every agency).
    % Records, all on the equator (0.001 deg of longitude = 0.11132 km):
    %   s1 ATC FAA       site 1, 0 E
    %   s2 ATC Air Force site 2, 0.005 E  (0.5566 km from s1)
    %   s3 NEXRAD Commerce site 3, 0.001 E (another family)
    %   s4 ATC FAA       site 4, 0.002 E  (0.2226 km from s1)
    %   s5 ATC FAA       site 1, 0 E      (second record of s1's radar)

    methods (TestClassSetup)
        function add_path(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(fileparts(fileparts(mfilename("fullpath"))), "src")));
        end
    end

    methods (Static)
        function r = records()
            r = table(["s1"; "s2"; "s3"; "s4"; "s5"], ["FAA"; "Air Force"; "Commerce"; "FAA"; "FAA"], ...
                ["ATC"; "ATC"; "NEXRAD"; "ATC"; "ATC"], [1; 2; 3; 4; 1], zeros(5, 1), [0; 0.005; 0.001; 0.002; 0], ...
                VariableNames=["gmf_serial", "agency", "family", "site_id", "lat_deg", "lon_deg"]);
        end
    end

    methods (Test)
        function defaultMatchesRev1(testCase)
            % By hand, different agencies within 1 km: (s1,s2), (s2,s4),
            % (s2,s5); rev1 gives the same pairs.
            r = test_near_agency_pairs_rev2.records();
            p = near_agency_pairs_rev2([], r, 1);
            testCase.verifyEqual(sortrows([p.serial_a p.serial_b]), ["s1" "s2"; "s2" "s4"; "s2" "s5"]);
            q = near_agency_pairs_rev1([], r, 1);
            testCase.verifyEqual(sortrows([p.serial_a p.serial_b]), sortrows([q.serial_a q.serial_b]));
        end

        function allAgenciesAddsSameAgencyOtherSite(testCase)
            % By hand, all agencies within 1 km: the three above plus
            % (s1,s4) and (s4,s5), 0.2226 km, same agency at another
            % site; not (s1,s5) (same site) and not s3 (other family).
            r = test_near_agency_pairs_rev2.records();
            p = near_agency_pairs_rev2([], r, 1, all_agencies=true);
            testCase.verifyEqual(sortrows([p.serial_a p.serial_b]), ...
                ["s1" "s2"; "s1" "s4"; "s2" "s4"; "s2" "s5"; "s4" "s5"]);
            testCase.verifyEqual(p.distance_km(p.serial_a == "s1" & p.serial_b == "s4"), 0.2226, AbsTol=0.001);
        end

        function allAgenciesShorterLimit(testCase)
            % By hand, under 0.3 km: only (s1,s4) and (s4,s5), 0.2226 km;
            % s2-s4 is 0.334 km.
            r = test_near_agency_pairs_rev2.records();
            p = near_agency_pairs_rev2([], r, 0.3, all_agencies=true);
            testCase.verifyEqual(sortrows([p.serial_a p.serial_b]), ["s1" "s4"; "s4" "s5"]);
            testCase.verifyEqual(height(near_agency_pairs_rev2([], r, 0.3)), 0);
        end

        function allAgenciesNeedsSiteId(testCase)
            r = removevars(test_near_agency_pairs_rev2.records(), "site_id");
            testCase.verifyError(@() near_agency_pairs_rev2([], r, 1, all_agencies=true), "retune:nearPairsInput");
        end

        function emptyTable(testCase)
            r = test_near_agency_pairs_rev2.records();
            p = near_agency_pairs_rev2([], r([], :), 1, all_agencies=true);
            testCase.verifyEqual(height(p), 0);
        end
    end
end
