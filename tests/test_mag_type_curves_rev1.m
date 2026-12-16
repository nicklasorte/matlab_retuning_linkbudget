classdef test_mag_type_curves_rev1 < matlab.unittest.TestCase
    %TEST_MAG_TYPE_CURVES_REV1 Mutual antenna gain at several percentiles in
    %   one call per radar-type pair, with each unique angle pair's
    %   exceedance curve kept so any percentile can be read later.
    %   Expected values worked out by hand.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(here));
        end
    end

    methods (Test)
        function percentileFromCurve(testCase)
            % Curve: gain 0, 1, 2, 3 dBi at exceedance 50, 10, 1, 0 percent.
            % Percentile p is the smallest gain with exceedance <= 100 - p:
            % 50 -> 0 (50 <= 50), 90 -> 1, 99 -> 2, 99.9 -> 3, 99.999 -> 3.
            c = table([0; 1; 2; 3], [50; 10; 1; 0], VariableNames=["gain_dBi", "exceed_pct"]);
            g = mag_curve_percentile_rev1(c, [50 90 99 99.9 99.999]);
            testCase.verifyEqual(g, [0 1 2 3 3]);
        end

        function curveToleranceMatchesTheLibrary(testCase)
            % mag_pair_cdf_rev1 accepts exceedance up to 1e-13 (as a
            % probability) above the limit. Exceedance 1.000000000005
            % percent (5e-14 over 1 percent as a probability) counts as 1:
            % p = 99 -> gain 1.
            c = table([0; 1; 2], [50; 1.000000000005; 0], VariableNames=["gain_dBi", "exceed_pct"]);
            testCase.verifyEqual(mag_curve_percentile_rev1(c, 99), 1);
        end

        function oneCallPerTypePairWithEveryPercentile(testCase)
            % Two pairs A->B (one angle pair shared) and one B->A. The
            % fake gain: v = gA + gB + 10 el_tx + el_rx, plus pct/1000 per
            % percentile. gA = 1, gB = 2. Pair 1 (0.1, 0.2): v = 3 + 1 +
            % 0.2 = 4.2; at 99 -> 4.299, at 99.9 -> 4.2999. Pair 2 same
            % angles. Pair 3 B->A (0.3, 0.1): 3 + 3 + 0.1 = 6.1 -> 6.199,
            % 6.1999. Two type pairs, so two calls, each with
            % return_curve and both percentiles; 2 unique curves.
            tables = table(["A"; "B"], {struct(g=1); struct(g=2)}, VariableNames=["type", "T"]);
            pairs = table(["A"; "A"; "B"], ["B"; "B"; "A"], [0.1; 0.1; 0.3], [0.2; 0.2; 0.1], ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg"]);
            [mag, curves, info] = mag_type_curves_rev1([], pairs, tables, [99 99.9], mag_fn=@fake_mag_curve_rev1);
            testCase.verifyEqual(mag, [4.299 4.2999; 4.299 4.2999; 6.199 6.1999], AbsTol=1e-12);
            testCase.verifyEqual(height(curves), 2);
            testCase.verifyEqual(height(info), 2);
            testCase.verifyEqual(info.n_unique, [1; 1]);
            % The kept curve reads back: pair 3's curve is 6.1 + [0 1 2] at
            % [50 1 0] percent, so p = 99 -> 7.1.
            k = find(curves.tx_type == "B");
            testCase.verifyEqual(mag_curve_percentile_rev1(curves.curve{k}, 99), 7.1, AbsTol=1e-12);
        end

        function realGainCurveMatchesPercentiles(testCase)
            % With mutual_antenna_gain on the path: for one radar type and
            % a few angle pairs, the percentile read from each returned
            % curve equals mag_pair_cdf_rev1's own percentile, and its
            % bisection percentile (no curve), exactly.
            testCase.assumeTrue(exist("mag_pair_cdf_rev1", "file") == 2 && exist("nexrad_asr11_mag_rev1", "file") == 2, ...
                "mutual_antenna_gain not on the path");
            o = nexrad_asr11_mag_rev1(struct("seed", 1, "n_samples", 1e3, "duration_s", 60, "n_trials", 1, ...
                "nexrad_pattern", "nssl_measured"));
            [scans, names] = nexrad_mode_scans_rev1("lowest");
            T = gain_dist_table_rev1(o.sys_nexrad.tx, scans, struct("name", "WSR-88D", "mode_names", names, ...
                "el_grid_deg", -0.5:0.05:1));
            tables = table("WSR-88D", {T}, VariableNames=["type", "T"]);
            pairs = table(repmat("WSR-88D", 4, 1), repmat("WSR-88D", 4, 1), [0; 0.3; -0.2; 0.75], [0.1; 0.6; 0.2; -0.4], ...
                VariableNames=["tx_type", "rx_type", "elev_tx_deg", "elev_rx_deg"]);
            pct = [95 99 99.9 99.99];
            [mag, curves] = mag_type_curves_rev1([], pairs, tables, pct);
            for k = 1:height(pairs)
                kk = find(curves.elev_tx_deg == pairs.elev_tx_deg(k) & curves.elev_rx_deg == pairs.elev_rx_deg(k));
                testCase.verifyEqual(mag_curve_percentile_rev1(curves.curve{kk}, pct), mag(k, :));
            end
            Rb = mag_pair_cdf_rev1(T, T, pairs.elev_tx_deg, pairs.elev_rx_deg, struct("pct", pct, "el_round_deg", 0.05));
            vn = "p" + replace(compose("%.10g", pct), ".", "_");
            testCase.verifyEqual(mag, Rb.pct{:, vn});
        end
    end
end
