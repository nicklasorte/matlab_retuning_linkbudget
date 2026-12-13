classdef test_step2_pairs_se_rev1 < matlab.unittest.TestCase
    %TEST_STEP2_PAIRS_SE_REV1 Tests for the pair list, FDR type-pair curves,
    %   and smooth-earth screen, on made-up radars and fixture inputs.
    %   Expected values are worked out by hand in the comments.

    properties
        cfg
        radars
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            root = fullfile(here, "..");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, "src")));
            setup_linkbudget_rev1(add_paths=false);
            ext = fullfile(root, "external");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(ext, "matlab_itm")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(ext, "FDR_itu_337", "src")));
            testCase.cfg = load_link_budget_config_rev1([], fullfile(here, "fixtures", "config"));
            % Made-up radars: A and B 1 deg of latitude apart (38 and 39 N,
            % 77 W); C 0.5 km east of A; D and E share a training group; F is
            % about 2600 km away (in the Pacific, made up).
            testCase.radars = table( ...
                ["A"; "B"; "C"; "D"; "E"; "F"], ...
                ["ASR-9"; "WSR-88D"; "ASR-9"; "ASR-11"; "ASR-8"; "ASR-9"], ...
                ["ATC"; "NEXRAD"; "ATC"; "ATC"; "ATC"; "ATC"], ...
                [38; 39; 38; 40; 40.001; 38], ...
                [-77; -77; -77 + 0.5/(111.32*cosd(38)); -90; -90; -107], ...
                [20; 30; 20; 15; 15; 20], ...
                [2750; 2800; 2760; 2770; 2780; 2790], ...
                [""; ""; ""; "G1"; "G1"; ""], ...
                [1; 2; 1; 3; 4; 5], ...
                VariableNames=["gmf_serial", "radar_type", "family", "lat_deg", "lon_deg", ...
                "ant_height_m", "gmf_freq_mhz", "not_simultaneous_group", "site_id"]);
        end
    end

    methods (Test)
        function pairCountExcludesSelfAndSharedGroup(testCase)
            % 6 radars: 6*5 = 30 directed pairs; D-E and E-D share group G1.
            % Expected 28.
            [p, info] = build_pair_list_rev1([], testCase.radars);
            testCase.verifyEqual(height(p), 28);
            testCase.verifyEqual(info.n_excluded_shared, 2);
            testCase.verifyFalse(any(p.tx == p.rx));
        end

        function pairDistanceMeridian(testCase)
            % A to B: 1 deg along a meridian from 38 to 39 N. WGS-84 meridian
            % arc per degree at 38.5 N = 111132.954 - 559.822 cos(77 deg)
            % + 1.175 cos(154 deg) = 111005.97 m, so 111.006 km.
            p = build_pair_list_rev1([], testCase.radars);
            d = p.distance_km(p.tx_serial == "A" & p.rx_serial == "B");
            testCase.verifyEqual(d, 111.006, AbsTol=0.01);
            az = p.az_tx_deg(p.tx_serial == "A" & p.rx_serial == "B");
            testCase.verifyEqual(az, 0, AbsTol=1e-6);   % due north
        end

        function sameSiteFlag(testCase)
            p = build_pair_list_rev1([], testCase.radars);
            testCase.verifyTrue(all(p.same_site(p.tx_serial == "A" & p.rx_serial == "C")));
            testCase.verifyFalse(any(p.same_site(p.tx_serial == "A" & p.rx_serial == "B")));
        end

        function fdrOtrEqualsDirectCall(testCase)
            [otr, curves] = fdr_type_pairs_rev1([], testCase.cfg);
            testCase.verifyEqual(height(otr), 16);
            t = testCase.cfg.tx_mask([testCase.cfg.tx_mask.radar_type] == "ASR-9");
            r = testCase.cfg.rx_sel([testCase.cfg.rx_sel.radar_type] == "WSR-88D");
            % Direct call on the same grid as the fixture (0:1:50 MHz):
            % fdr_sm337_vec_rev1 sizes its OTR window from the largest
            % offset, so OTR moves by about 1e-7 dB with the grid.
            [~, ~, o] = fdr_sm337_vec_rev1(t.off_mhz, t.att_db, r.off_mhz, r.att_db, struct(delta_f_mhz=(0:1:50)'));
            testCase.verifyEqual(otr.otr_db(otr.tx_type == "ASR-9" & otr.rx_type == "WSR-88D"), o, AbsTol=1e-9);
            c = curves(curves.tx_type == "ASR-9" & curves.rx_type == "WSR-88D", :);
            % Fixture grid: 0 to 50 MHz in 1 MHz steps = 51 points.
            testCase.verifyEqual(height(c), 51);
            % FDR(0) is integrated on the per-separation nodes; it equals
            % OTR within the FDR repo's stated accuracy (0.0002 dB).
            testCase.verifyEqual(c.fdr_db(1), o, AbsTol=1e-3);
            testCase.verifyGreaterThan(c.fdr_db(end), 40);
        end

        function rplByHand(testCase)
            % A (ASR-9) to B (WSR-88D), fixture: Pt 90, Lt 2, G 30 + 45
            % (mainbeam), Lr 2, N(WSR) = -198.6 + 10log10(290) +
            % 10log10(0.5e6) + 2 = -198.6 + 24.624 + 56.990 + 2 = -114.986
            % (rounded to -114.99 in the fixture), I/N 0, OTR from the FDR
            % curve. RPL = 90 - 2 + 75 - 2 + 114.99 - 0 - OTR.
            p = build_pair_list_rev1([], testCase.radars);
            otr = fdr_type_pairs_rev1([], testCase.cfg);
            s = smooth_earth_screen_rev1([], p, testCase.radars, testCase.cfg, otr);
            o = otr.otr_db(otr.tx_type == "ASR-9" & otr.rx_type == "WSR-88D");
            k = s.tx_serial == "A" & s.rx_serial == "B";
            testCase.verifyEqual(s.rpl_db(k), 90 - 2 + 75 - 2 + 114.99 - 0 - o, AbsTol=1e-9);
        end

        function screenFdrSettingReplacesOtr(testCase)
            % With run setting se_fdr_db = 0 the screen assumes 0 dB FDR
            % (no on-tune rejection). A (ASR-9) to B (WSR-88D):
            % RPL = 90 - 2 + 30 + 45 - 2 + 114.99 - 0 - 0 = 275.99 dB.
            cfg = testCase.cfg;
            cfg.settings.se_fdr_db = 0;
            p = build_pair_list_rev1([], testCase.radars);
            otr = fdr_type_pairs_rev1([], cfg);
            s = smooth_earth_screen_rev1([], p, testCase.radars, cfg, otr);
            k = s.tx_serial == "A" & s.rx_serial == "B";
            testCase.verifyEqual(s.rpl_db(k), 275.99, AbsTol=1e-9);
            % 3 dB of assumed FDR lowers every RPL by exactly 3 dB.
            cfg.settings.se_fdr_db = 3;
            s3 = smooth_earth_screen_rev1([], p, testCase.radars, cfg, otr);
            testCase.verifyEqual(s3.rpl_db, s.rpl_db - 3, AbsTol=1e-9);
        end

        function decisionMatchesAreaModeLoss(testCase)
            % Independent check: the in/out flag equals itm_area_rev1 loss
            % at the pair distance < RPL, with N0 from the P.452 map at the
            % midpoint.
            p = build_pair_list_rev1([], testCase.radars);
            otr = fdr_type_pairs_rev1([], testCase.cfg);
            s = smooth_earth_screen_rev1([], p, testCase.radars, testCase.cfg, otr);
            k = find(s.tx_serial == "A" & s.rx_serial == "B");
            [la, lo] = reckon(38, -77, s.distance_km(k)/2, 0, wgs84Ellipsoid("km"));
            n0 = itm_surface_refractivity_rev1(la, lo);
            L = itm_area_rev1(20, 30, s.distance_km(k), 0, 2700, 50, N_0=n0, climate=5, ...
                polarization=1, epsilon=15, sigma=0.005, mdvar=3, confidence=50, validity="off");
            testCase.verifyEqual(s.n0_nunits(k), n0, AbsTol=1e-9);
            testCase.verifyEqual(s.se_loss_db(k), L, AbsTol=1e-9);
            testCase.verifyEqual(s.within_se(k), L < s.rpl_db(k));
        end

        function seLimitReproducesRpl(testCase)
            % At se_limit_km the area-mode loss equals the RPL within 0.01 dB.
            p = build_pair_list_rev1([], testCase.radars);
            otr = fdr_type_pairs_rev1([], testCase.cfg);
            s = smooth_earth_screen_rev1([], p, testCase.radars, testCase.cfg, otr);
            k = find(s.tx_serial == "A" & s.rx_serial == "B");
            testCase.verifyTrue(s.within_se(k));
            L = itm_area_rev1(20, 30, s.se_limit_km(k), 0, 2700, 50, N_0=s.n0_nunits(k), climate=5, ...
                polarization=1, epsilon=15, sigma=0.005, mdvar=3, confidence=50, validity="off");
            testCase.verifyEqual(L, s.rpl_db(k), AbsTol=0.01);
            testCase.verifyGreaterThan(s.se_limit_km(k), s.distance_km(k));
        end

        function shortPathUsesFreeSpace(testCase)
            % A to C is 0.5 km (< 1 km): FSPL = 32.45 + 20log10(2700)
            % + 20log10(0.5) = 32.45 + 68.627 - 6.021 = 95.056 dB.
            p = build_pair_list_rev1([], testCase.radars);
            otr = fdr_type_pairs_rev1([], testCase.cfg);
            s = smooth_earth_screen_rev1([], p, testCase.radars, testCase.cfg, otr);
            k = s.tx_serial == "A" & s.rx_serial == "C";
            testCase.verifyEqual(s.se_model(k), "fspl");
            testCase.verifyEqual(s.se_loss_db(k), 32.45 + 20*log10(2700) + 20*log10(s.distance_km(k)), AbsTol=1e-9);
            testCase.verifyEqual(s.distance_km(k), 0.5, AbsTol=0.01);
        end

        function farPairIsOutside(testCase)
            % A to F is about 2600 km: area-mode loss is over 340 dB at
            % 2000 km and rises with distance, above any fixture RPL
            % (about 270 dB), so the pair is outside and has no limit.
            p = build_pair_list_rev1([], testCase.radars);
            otr = fdr_type_pairs_rev1([], testCase.cfg);
            s = smooth_earth_screen_rev1([], p, testCase.radars, testCase.cfg, otr);
            k = s.tx_serial == "A" & s.rx_serial == "F";
            testCase.verifyGreaterThan(s.distance_km(k), 2000);
            testCase.verifyFalse(s.within_se(k));
            testCase.verifyTrue(isnan(s.se_limit_km(k)));
        end

        function parallelEqualsSerial(testCase)
            % Same inputs on a pool give the same table (ITM is
            % deterministic). Filtered, not passed, when no pool can start.
            testCase.assumeTrue(canUseParallelPool, "No parallel pool available");
            pool = gcp;
            ext = fullfile(fileparts(mfilename("fullpath")), "..", "external");
            parfevalOnAll(pool, @addpath, 0, fullfile(ext, "matlab_itm"));
            parfevalOnAll(pool, @addpath, 0, fullfile(fileparts(mfilename("fullpath")), "..", "src"));
            p = build_pair_list_rev1([], testCase.radars);
            otr = fdr_type_pairs_rev1([], testCase.cfg);
            a = smooth_earth_screen_rev1([], p, testCase.radars, testCase.cfg, otr);
            b = smooth_earth_screen_rev1([], p, testCase.radars, testCase.cfg, otr, parallel=true);
            testCase.verifyEqual(b, a);
        end

        function everyPairAccountedFor(testCase)
            p = build_pair_list_rev1([], testCase.radars);
            otr = fdr_type_pairs_rev1([], testCase.cfg);
            s = smooth_earth_screen_rev1([], p, testCase.radars, testCase.cfg, otr);
            testCase.verifyEqual(height(s), height(p));
            testCase.verifyEqual(sum(s.within_se) + sum(~s.within_se), height(p));
        end
    end
end
