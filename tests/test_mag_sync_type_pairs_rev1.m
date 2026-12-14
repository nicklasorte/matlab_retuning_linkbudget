classdef test_mag_sync_type_pairs_rev1 < matlab.unittest.TestCase
    %TEST_MAG_SYNC_TYPE_PAIRS_REV1 Mutual antenna gain when both radars
    %   rotate in step at a fixed pointing offset: when one antenna points
    %   at the other, the other points 90 to 180 deg off the line between
    %   them (Nick, Dec 14 2026). Result: the maximum over the sweep and the
    %   offsets, no percentile.
    %   A fake gain function stands in for antenna_gain_rev1
    %   (fake_gain_sync_rev1): main beam ant.main dBi within +/- 1 deg of
    %   boresight, optional side lobe, 0 dBi elsewhere, plus
    %   ant.el_slope * elevation.
    %   Type A: main 30, slope 10. Type B: main 20, slope 1.
    %   Type C: main 30, side lobe 10 dBi from 95 to 105 deg off axis, slope 0.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(here));
        end
    end

    methods (Static)
        function tables = fake_tables(tilt_b)
            arguments
                tilt_b = 0
            end
            tables = table(["A"; "B"; "C"], ...
                {struct(ant=struct(main=30, half_bw=1, el_slope=10), tilt_deg=0); ...
                 struct(ant=struct(main=20, half_bw=1, el_slope=1), tilt_deg=tilt_b); ...
                 struct(ant=struct(main=30, half_bw=1, side=10, side_deg=[95 105], el_slope=0), tilt_deg=0)}, ...
                VariableNames=["type", "T"]);
        end

        function pairs = make_pairs(tx, rx, el_tx, el_rx, pct)
            pairs = table(string(tx(:)), string(rx(:)), el_tx(:), el_rx(:), pct(:), ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "pct"]);
        end

        function [m, lk] = run_fake(pairs, tables, varargin)
            [m, lk] = mag_sync_type_pairs_rev1([], pairs, tables, "gain_fn", @fake_gain_sync_rev1, ...
                "prepare_fn", @(a) a, varargin{:});
        end
    end

    methods (Test)
        function mainBeamMeetsBackLobe(testCase)
            % A to A at 0 deg, offsets 90 to 180 deg: the main beams never
            % meet; one main beam meets the other's 0 dBi lobes: 30 dBi.
            % Independent rotation would reach 30 + 30 = 60 dBi.
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "A", 0, 0, 99.99);
            [m, lk] = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), el_round_deg=0);
            testCase.verifyEqual(m, 30, AbsTol=1e-9);
            testCase.verifyEqual(lk.mag_dbi, 30, AbsTol=1e-9);
        end

        function elevationsGoToTheirEnds(testCase)
            % A to B, takeoff 1 deg at A and 2 deg at B:
            %   A on B: 30 + 10*1 + 0 + 1*2 = 42; B on A: 0 + 10 + 20 + 2 = 32 -> 42.
            % Swapped (2 deg at A, 1 deg at B):
            %   A on B: 30 + 20 + 0 + 1 = 51; B on A: 0 + 20 + 20 + 1 = 41 -> 51.
            P = test_mag_sync_type_pairs_rev1.make_pairs(["A"; "A"], ["B"; "B"], [1; 2], [2; 1], [99.99; 99.99]);
            m = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), el_round_deg=0);
            testCase.verifyEqual(m, [42; 51], AbsTol=1e-9);
        end

        function faceToFaceOffset(testCase)
            % Off-axis range down to 0 deg includes face to face: 30 + 30 = 60 dBi.
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "A", 0, 0, 99.99);
            m = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), ...
                el_round_deg=0, off_axis_deg=[0 180]);
            testCase.verifyEqual(m, 60, AbsTol=1e-9);
        end

        function sideLobeInsideRange(testCase)
            % C to C: main beam (30) meets the side lobe (10) at 95 to 105 deg
            % off axis, inside 90 to 180 deg: 30 + 10 = 40 dBi.
            P = test_mag_sync_type_pairs_rev1.make_pairs("C", "C", 0, 0, 99.99);
            m = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), el_round_deg=0);
            testCase.verifyEqual(m, 40, AbsTol=1e-9);
        end

        function sideLobeOutsideRange(testCase)
            % Range 110 to 180 deg excludes the side lobe (95 to 105 deg): 30 dBi.
            P = test_mag_sync_type_pairs_rev1.make_pairs("C", "C", 0, 0, 99.99);
            m = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), ...
                el_round_deg=0, off_axis_deg=[110 180]);
            testCase.verifyEqual(m, 30, AbsTol=1e-9);
        end

        function percentileIgnored(testCase)
            % No percentile for synchronized rotation: 50 and 99.99 give
            % the same worst case, 30 dBi (A to A at 0 deg).
            P = test_mag_sync_type_pairs_rev1.make_pairs(["A"; "A"], ["A"; "A"], [0; 0], [0; 0], [50; 99.99]);
            m = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), el_round_deg=0);
            testCase.verifyEqual(m, [30; 30], AbsTol=1e-9);
        end

        function angleCellUpperEdge(testCase)
            % el_tx 0.02 deg in a 0.05 deg cell uses the larger gain of the
            % cell edges 0 and 0.05: 10*0.05 = 0.5 dB more. A to A, el_rx 0
            % (on the grid, its own edge): 30 + 0.5 = 30.5 dBi.
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "A", 0.02, 0, 99.99);
            m = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), el_round_deg=0.05);
            testCase.verifyEqual(m, 30.5, AbsTol=1e-9);
        end

        function sharedRowsOneLookup(testCase)
            % Rows 1 and 3 share types and angles -> one lookup row; row 2
            % is B to A at 0, 0: max(20 + 0, 0 + 30) = 30 dBi.
            P = test_mag_sync_type_pairs_rev1.make_pairs(["A"; "B"; "A"], ["A"; "A"; "A"], [0; 0; 0], [0; 0; 0], [99.99; 99.99; 99.99]);
            [m, lk] = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), el_round_deg=0);
            testCase.verifyEqual(m, [30; 30; 30], AbsTol=1e-9);
            testCase.verifyEqual(height(lk), 2);
        end

        function errors(testCase)
            T = test_mag_sync_type_pairs_rev1.fake_tables();
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "D", 0, 0, 99.99);
            testCase.verifyError(@() test_mag_sync_type_pairs_rev1.run_fake(P, T), "retune:magTable");
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "A", NaN, 0, 99.99);
            testCase.verifyError(@() test_mag_sync_type_pairs_rev1.run_fake(P, T), "retune:magAngles");
            % A scanning radar with several beam tilts has no single
            % synchronized pointing.
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "B", 0, 0, 99.99);
            testCase.verifyError(@() test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables([0.5 1.5])), ...
                "retune:magSync");
            % Off-axis range must be [lo hi] within 0 to 180 deg.
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "A", 0, 0, 99.99);
            testCase.verifyError(@() test_mag_sync_type_pairs_rev1.run_fake(P, T, off_axis_deg=[180 90]), "retune:magSync");
        end
    end
end
