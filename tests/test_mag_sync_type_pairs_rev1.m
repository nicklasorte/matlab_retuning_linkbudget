classdef test_mag_sync_type_pairs_rev1 < matlab.unittest.TestCase
    %TEST_MAG_SYNC_TYPE_PAIRS_REV1 Mutual antenna gain when both radars
    %   rotate in step (same compass direction at the same instant).
    %   A fake gain function stands in for antenna_gain_rev1
    %   (fake_gain_sync_rev1): main beam ant.main dBi within +/- 1 deg of
    %   boresight, 0 dBi outside, plus ant.el_slope * elevation.
    %   Type A: main 30, slope 10. Type B: main 20, slope 1.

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
            tables = table(["A"; "B"], ...
                {struct(ant=struct(main=30, half_bw=1, el_slope=10), tilt_deg=0); ...
                 struct(ant=struct(main=20, half_bw=1, el_slope=1), tilt_deg=tilt_b)}, ...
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
            % A to A at 0 deg: the two main beams never meet. When A points
            % at B, B points away: 30 + 0 = 30 dBi. Independent rotation
            % would reach 30 + 30 = 60 dBi. Samples at 30 dBi: 402 of 36000
            % (1.1 percent), so the 99.99th percentile is 30 dBi.
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "A", 0, 0, 99.99);
            [m, lk] = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), el_round_deg=0);
            testCase.verifyEqual(m, 30, AbsTol=1e-9);
            testCase.verifyEqual(lk.max_dbi, 30, AbsTol=1e-9);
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
            % offset_deg 180 turns B to face A whenever A faces B: 30 + 30 = 60 dBi.
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "A", 0, 0, 99.99);
            m = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), ...
                el_round_deg=0, offset_deg=180);
            testCase.verifyEqual(m, 60, AbsTol=1e-9);
        end

        function angleCellUpperEdge(testCase)
            % el_tx 0.02 deg in a 0.05 deg cell uses the larger gain of the
            % cell edges 0 and 0.05: 10*0.05 = 0.5 dB more. A to A, el_rx 0:
            % 30 + 0.5 = 30.5 dBi (either beam on the other).
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "A", 0.02, 0, 99.99);
            m = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), el_round_deg=0.05);
            testCase.verifyEqual(m, 30.5, AbsTol=1e-9);
        end

        function lowPercentileIsBackground(testCase)
            % At the 50th percentile neither beam points at the other:
            % 0 + 0 = 0 dBi at 0 deg elevation.
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "B", 0, 0, 50);
            m = test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables(), el_round_deg=0);
            testCase.verifyEqual(m, 0, AbsTol=1e-9);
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
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "C", 0, 0, 99.99);
            testCase.verifyError(@() test_mag_sync_type_pairs_rev1.run_fake(P, T), "retune:magTable");
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "A", NaN, 0, 99.99);
            testCase.verifyError(@() test_mag_sync_type_pairs_rev1.run_fake(P, T), "retune:magAngles");
            % A scanning radar with several beam tilts has no single
            % synchronized pointing.
            P = test_mag_sync_type_pairs_rev1.make_pairs("A", "B", 0, 0, 99.99);
            testCase.verifyError(@() test_mag_sync_type_pairs_rev1.run_fake(P, test_mag_sync_type_pairs_rev1.fake_tables([0.5 1.5])), ...
                "retune:magSync");
        end
    end
end
