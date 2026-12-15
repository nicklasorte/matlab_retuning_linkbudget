classdef test_smooth_earth_takeoff_rev1 < matlab.unittest.TestCase
    %TEST_SMOOTH_EARTH_TAKEOFF_REV1 Takeoff angles over a smooth earth, for
    %   path loss engines that return no angles (Nick, December 15, 2026:
    %   "calculate the angles based on the smooth earth"). Expected values
    %   worked out by hand with ITM's effective curvature,
    %   gme = 157e-9 (1 - 0.04665 exp(N_s / 179.3)) per meter; N_s = 301
    %   gives gme = 1.1775146373917748e-07 (a 4/3 earth).

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Test)
        function lineOfSightAimsAtTheOtherEnd(testCase)
            % 10 m and 110 m antennas 10 km apart: horizons 13.0 km and
            % 43.2 km, so line of sight. theta_tx = 100/10000 - gme*10000/2 =
            % 0.009411225 rad = 0.5392244856 deg; theta_rx = -100/10000 -
            % gme*10000/2 = -0.6066911046 deg.
            e = smooth_earth_takeoff_rev1([], 10, 110, 10, 301);
            testCase.verifyEqual(e, [0.5392244856121101, -0.6066911046495364], AbsTol=1e-10);
        end

        function beyondTheHorizonAimsAtTheHorizon(testCase)
            % 10 m and 110 m antennas 100 km apart: past both horizons
            % (13.0 + 43.2 km), so each end looks at its own horizon:
            % -sqrt(2 h gme): -0.0879267028 deg and -0.2916198821 deg.
            e = smooth_earth_takeoff_rev1([], 10, 110, 100, 301);
            testCase.verifyEqual(e, [-0.08792670275702932, -0.29161988209817397], AbsTol=1e-10);
        end

        function continuousAtTheHorizon(testCase)
            % At d = horizon 1 + horizon 2 both formulas give the same angle.
            g = 157e-9 * (1 - 0.04665 * exp(301 / 179.3));
            d_km = (sqrt(2 * 10 / g) + sqrt(2 * 110 / g)) / 1000;
            a = smooth_earth_takeoff_rev1([], 10, 110, d_km * (1 - 1e-9), 301);
            b = smooth_earth_takeoff_rev1([], 10, 110, d_km * (1 + 1e-9), 301);
            testCase.verifyEqual(a, b, AbsTol=1e-6);
        end

        function vectorsGiveOneRowEach(testCase)
            e = smooth_earth_takeoff_rev1([], [10; 10], [110; 110], [10; 100], [301; 301]);
            testCase.verifyEqual(size(e), [2 2]);
            testCase.verifyEqual(e(2, :), [-0.08792670275702932, -0.29161988209817397], AbsTol=1e-10);
        end

        function badInputErrors(testCase)
            testCase.verifyError(@() smooth_earth_takeoff_rev1([], 10, 110, 0, 301), "retune:smoothEarth");
            testCase.verifyError(@() smooth_earth_takeoff_rev1([], -1, 110, 10, 301), "retune:smoothEarth");
        end
    end
end
