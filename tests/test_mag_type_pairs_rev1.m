classdef test_mag_type_pairs_rev1 < matlab.unittest.TestCase
    %TEST_MAG_TYPE_PAIRS_REV1 Mutual antenna gain by radar-type pair: one
    %   call per (tx type, rx type, percentile) on that group's unique angle
    %   pairs. A fake gain function stands in for mag_pair_cdf_rev1:
    %   MAG = T_tx.g + T_rx.g + 10*el_tx + el_rx (dBi).

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(here));
        end
    end

    methods (Test)
        function groupsAndMapsBack(testCase)
            % Rows 1 and 2: same type pair and same angles -> one unique
            % pair. Row 3: other type pair. Tables: ASR-9 g = 30, WSR-88D
            % g = 45. Row 1: 30 + 45 + 10*0.5 + 0.2 = 80.2; row 3 (WSR-88D
            % to ASR-9, angles 0.2 and 0.5): 45 + 30 + 2 + 0.5 = 77.5.
            pairs = table(["ASR-9"; "ASR-9"; "WSR-88D"], ["WSR-88D"; "WSR-88D"; "ASR-9"], ...
                [0.5; 0.5; 0.2], [0.2; 0.2; 0.5], [99.99; 99.99; 99.99], ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "pct"]);
            tables = table(["ASR-9"; "WSR-88D"], {struct(g=30); struct(g=45)}, VariableNames=["type", "T"]);
            [mag, lookup, info] = mag_type_pairs_rev1([], pairs, tables, mag_fn=@fake_mag_rev1);
            testCase.verifyEqual(mag, [80.2; 80.2; 77.5], AbsTol=1e-12);
            testCase.verifyEqual(height(lookup), 2);
            testCase.verifyEqual(sum(info.n_unique), 2);
            testCase.verifyEqual(height(info), 2);     % two type pairs, one call each
        end

        function percentileGroupsSeparately(testCase)
            % Same type pair and angles at two percentiles -> two calls.
            % The fake adds pct/1000: 99.99 -> +0.09999, 99.9 -> +0.0999.
            pairs = table(["ASR-9"; "ASR-9"], ["ASR-9"; "ASR-9"], [0; 0], [0; 0], [99.99; 99.9], ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "pct"]);
            tables = table("ASR-9", {struct(g=30)}, VariableNames=["type", "T"]);
            [mag, ~, info] = mag_type_pairs_rev1([], pairs, tables, mag_fn=@fake_mag_pct_rev1);
            testCase.verifyEqual(height(info), 2);
            testCase.verifyEqual(mag, [60 + 99.99/1000; 60 + 99.9/1000], AbsTol=1e-12);
        end

        function missingTableErrors(testCase)
            pairs = table("ASR-8", "ASR-9", 0, 0, 99.99, ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "pct"]);
            tables = table("ASR-9", {struct(g=30)}, VariableNames=["type", "T"]);
            testCase.verifyError(@() mag_type_pairs_rev1([], pairs, tables, mag_fn=@fake_mag_rev1), "retune:magTable");
        end

        function angleRangeIsAnInput(testCase)
            % Angles 0.5 and 0.2 deg lie inside [-1, 3] deg: runs, and info
            % records the range. A range of [0.3, 3] deg excludes 0.2 deg
            % and stops with retune:magAngles.
            pairs = table("ASR-9", "WSR-88D", 0.5, 0.2, 99.99, ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "pct"]);
            tables = table(["ASR-9"; "WSR-88D"], {struct(g=30); struct(g=45)}, VariableNames=["type", "T"]);
            [mag, ~, info] = mag_type_pairs_rev1([], pairs, tables, el_range_deg=[-1 3], mag_fn=@fake_mag_rev1);
            testCase.verifyEqual(mag, 80.2, AbsTol=1e-12);
            testCase.verifyEqual(info.el_min_deg, -1);
            testCase.verifyEqual(info.el_max_deg, 3);
            testCase.verifyError(@() mag_type_pairs_rev1([], pairs, tables, el_range_deg=[0.3 3], ...
                mag_fn=@fake_mag_rev1), "retune:magAngles");
        end

        function nanAngleErrors(testCase)
            pairs = table("ASR-9", "ASR-9", NaN, 0, 99.99, ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg", "pct"]);
            tables = table("ASR-9", {struct(g=30)}, VariableNames=["type", "T"]);
            testCase.verifyError(@() mag_type_pairs_rev1([], pairs, tables, mag_fn=@fake_mag_rev1), "retune:magAngles");
        end
    end
end
