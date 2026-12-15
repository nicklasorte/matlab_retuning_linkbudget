classdef test_itm_seadlib_compute_rev1 < matlab.unittest.TestCase
    %TEST_ITM_SEADLIB_COMPUTE_REV1 The SEADLib ITM DLL engine (Nick,
    %   December 15, 2026: a tf_itm_dll flag for the pipeline that uses
    %   ITMP2P with the DLL and the terrain in C:\USGS). The DLL runs only on
    %   Windows, so these tests stand in a fake DLL call (call_fn) and a
    %   fixed refractivity (n0_fn) and check what the wrapper does around
    %   it: the inputs it passes, the smooth-earth angles, and loud failures.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Static)
        function sig = sig()
            sig = struct(f_mhz=2800, reliability=20, confidence=50, climate=5, epsilon=25, sigma=0.02, ...
                polarization="vertical", seadlib_dir="C:\USGS");
        end
    end

    methods (Test)
        function passesTheLinkBudgetSettings(testCase)
            % The fake call records its arguments. Expected, from sig:
            % conductivity 0.02, permittivity 25, 2800 MHz, climate 5 (int32),
            % vertical (1), confidence 0.50 and reliability 0.20 (fractions,
            % as SEADLib takes them), refractivity 320 from n0_fn, terrain
            % handler 1 (USGS) and folder C:\USGS\.
            got = {};
            function [L, m] = fake(varargin)
                got = varargin;
                L = 150;
                m = 4;
            end
            tx = [40.0, -105.0, 10];
            rx = [40.5, -105.0, 110];
            [L, e, m] = itm_seadlib_compute_rev1(tx, rx, test_stage_sig(), call_fn=@fake, n0_fn=@(lat, lon) 320);
            testCase.verifyEqual(L, 150);
            testCase.verifyEqual(m, 4);
            testCase.verifyEqual(got{1}, 10);              % TxHtm
            testCase.verifyEqual(got{2}, 110);             % RxHtm
            testCase.verifyEqual(got{3}, 320);             % Refrac (N_0 at the midpoint)
            testCase.verifyEqual(got{4}, 0.02);            % Conduct
            testCase.verifyEqual(got{5}, 25);              % Dielectric
            testCase.verifyEqual(got{6}, 2800);            % FreqMHz
            testCase.verifyEqual(got{7}, int32(5));        % RadClim
            testCase.verifyEqual(got{8}, int32(1));        % Tpol, vertical
            testCase.verifyEqual(got{9}, 0.5);             % ConfPct
            testCase.verifyEqual(got{10}, 0.2);            % RelPct
            testCase.verifyEqual([got{11:14}], [40.0, -105.0, 40.5, -105.0]);
            testCase.verifyEqual(got{15}, int32(1));       % USGS terrain handler
            testCase.verifyEqual(string(got{16}), "C:\USGS\");
            % Angles: smooth earth with N_s = 320 over the geodesic distance.
            d_km = distance(40.0, -105.0, 40.5, -105.0, wgs84Ellipsoid("km"));
            testCase.verifyEqual(e, smooth_earth_takeoff_rev1([], 10, 110, d_km, 320), AbsTol=1e-12);
        end

        function silentFailureValuesStopTheRun(testCase)
            % SEADLib reports an error as 1000 dB (or 999 or Inf) without
            % raising one; the wrapper raises retune:seadlib instead.
            tx = [40.0, -105.0, 10];
            rx = [40.5, -105.0, 110];
            for bad = [1000, 999, Inf, NaN]
                testCase.verifyError(@() itm_seadlib_compute_rev1(tx, rx, test_stage_sig(), ...
                    call_fn=@(varargin) deal(bad, 4), n0_fn=@(lat, lon) 320), "retune:seadlib");
            end
            testCase.verifyError(@() itm_seadlib_compute_rev1(tx, rx, test_stage_sig(), ...
                call_fn=@(varargin) deal(150, 333), n0_fn=@(lat, lon) 320), "retune:seadlib");
        end

        function oneCallPerPath(testCase)
            % Three paths, three calls, in row order.
            n = 0;
            function [L, m] = fake(varargin)
                n = n + 1;
                L = 100 + n;
                m = 0;
            end
            tx = [40 -105 10; 41 -105 10; 42 -105 10];
            rx = [40.2 -105 30; 41.2 -105 30; 42.2 -105 30];
            L = itm_seadlib_compute_rev1(tx, rx, test_stage_sig(), call_fn=@fake, n0_fn=@(lat, lon) 301);
            testCase.verifyEqual(L, [101; 102; 103]);
        end

        function progressPerPath(testCase)
            % One progress count after each path the DLL computes.
            n = 0;
            function tick(k)
                n = n + k;
            end
            tx = [40 -105 10; 41 -105 10; 42 -105 10];
            rx = [40.2 -105 30; 41.2 -105 30; 42.2 -105 30];
            itm_seadlib_compute_rev1(tx, rx, test_stage_sig(), call_fn=@(varargin) deal(120, 0), ...
                n0_fn=@(lat, lon) 301, progress=@tick);
            testCase.verifyEqual(n, 3);
        end

        function realDllNeedsWindows(testCase)
            % Without call_fn the DLL is loaded, which only works on Windows.
            testCase.assumeFalse(ispc, "On Windows this would load SEADLib.dll.");
            testCase.verifyError(@() itm_seadlib_compute_rev1([40 -105 10], [40.5 -105 110], test_stage_sig(), ...
                n0_fn=@(lat, lon) 301), "retune:seadlib");
        end
    end
end

function sig = test_stage_sig()
sig = test_itm_seadlib_compute_rev1.sig();
end
