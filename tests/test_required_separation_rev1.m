classdef test_required_separation_rev1 < matlab.unittest.TestCase
    %TEST_REQUIRED_SEPARATION_REV1 Required frequency separation per pair.
    %   Fixture systems (made up): ASR-9 tx 90 dBm, 2 dB loss; WSR-88D rx
    %   2 dB loss, noise -114.99 dBm; I/N criterion 0 dB (fixture pair
    %   inputs); ASR-9 pair offset 10 MHz. A made-up FDR curve for ASR-9 to
    %   WSR-88D: FDR = 2*df dB on 0:1:50 MHz, OTR 0 dB.

    properties
        cfg
        curves
        otr
        p
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            root = fullfile(here, "..");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, "src")));
            setup_linkbudget_rev1(add_paths=false);
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, "external", "FDR_itu_337", "src")));
            testCase.cfg = load_link_budget_config_rev1([], fullfile(here, "fixtures", "config"));
            df = (0:50)';
            testCase.curves = table(repmat("ASR-9", 51, 1), repmat("WSR-88D", 51, 1), df, 2*df, 2*df, ...
                VariableNames=["tx_type", "rx_type", "delta_f_mhz", "fdr_db", "ofr_db"]);
            testCase.otr = table("ASR-9", "WSR-88D", 0, VariableNames=["tx_type", "rx_type", "otr_db"]);
            n = 6;
            t = repmat("ASR-9", n, 1);
            r = repmat("WSR-88D", n, 1);
            r(4) = "ASR-9";
            testCase.p = table((1:n)', t, r, ["itm"; "itm"; "itm"; "colocated"; "itm"; "itm"], ...
                [1; 1; 1; 1; 0; 0], [0; 0; 0; 0; 0; 1], [250; 270; 100; NaN; 300; 280], [60; 60; 60; NaN; NaN; NaN], ...
                repmat(2750, n, 1), repmat(2760, n, 1), ...
                VariableNames=["pair_id", "tx_type", "rx_type", "category", "within_se", "dropped_check", ...
                "pathloss_db", "mag_dbi", "tx_gmf_freq_mhz", "rx_gmf_freq_mhz"]);
        end
    end

    methods (Test)
        function evaluatedHasCurrentStateForEveryLinkBudgetPair(testCase)
            % Baseline at today's frequencies: the I/N at today's GMF separation for every
            % pair inside the screen, not only the pairs with a row.
            % Pair 2: I/N without FDR = 90 - 2 + 60 - 270 - 2 + 114.99 =
            % -9.01 dB, so on tune OK and no row; it still gets today's
            % offset (|2750 - 2760| = 10 MHz), FDR there, and I/N.
            [rows, ev] = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            need = ["tx_gmf_freq_mhz", "rx_gmf_freq_mhz", "delta_f_current_mhz", "in_db", "i_n_no_fdr_db", ...
                "fdr_current_db", "i_n_current_db", "icm_current_db", "current_exceeds"];
            testCase.verifyTrue(all(ismember(need, string(ev.Properties.VariableNames))));
            e2 = ev(ev.pair_id == 2, :);
            testCase.verifyEqual(e2.basis, "on_tune_ok");
            testCase.verifyFalse(any(rows.pair_id == 2));
            testCase.verifyEqual(e2.delta_f_current_mhz, 10);
            testCase.verifyEqual(e2.i_n_no_fdr_db, -9.01, "AbsTol", 1e-9);
            t = testCase.cfg.tx_mask([testCase.cfg.tx_mask.radar_type] == "ASR-9");
            r = testCase.cfg.rx_sel([testCase.cfg.rx_sel.radar_type] == "WSR-88D");
            f10 = fdr_sm337_vec_rev1(t.off_mhz, t.att_db, r.off_mhz, r.att_db, struct(delta_f_mhz=10));
            testCase.verifyEqual(e2.fdr_current_db, f10, "AbsTol", 1e-12);
            testCase.verifyEqual(e2.i_n_current_db, -9.01 - f10, "AbsTol", 1e-9);
            testCase.verifyEqual(e2.icm_current_db, -9.01 - f10 - 0, "AbsTol", 1e-9);    % criterion 0 dB
            testCase.verifyFalse(e2.current_exceeds);
            % Pairs with a row: the evaluated values equal the row's.
            [~, k] = ismember(rows.pair_id, ev.pair_id);
            rr = rows(rows.category ~= "colocated", :);
            [~, kk] = ismember(rr.pair_id, ev.pair_id);
            testCase.verifyEqual(ev.i_n_current_db(kk), rr.i_n_current_db);
            testCase.verifyEqual(ev.current_exceeds(k), rows.current_exceeds);
            % Outside the screen (pair 5) and the dropped-pair check
            % (pair 6): no link budget I/N.
            testCase.verifyTrue(isnan(ev.i_n_current_db(ev.pair_id == 5)));
            testCase.verifyTrue(isnan(ev.i_n_current_db(ev.pair_id == 6)));
            % Colocated (pair 4): no I/N; today's 10 MHz offset against the
            % 10 MHz pair offset: doesn't exceed.
            testCase.verifyTrue(isnan(ev.i_n_current_db(ev.pair_id == 4)));
            testCase.verifyFalse(ev.current_exceeds(ev.pair_id == 4));
        end

        function curveRowOrderDoesNotMatter(testCase)
            % Red team RT-01 (December 15, 2026): the FDR curve is sorted by
            % separation once per type pair; with the rows shuffled, every
            % result must be the same as with them in order (removing the
            % sort went unnoticed before).
            [r1, e1] = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            rs = RandStream("mrg32k3a", Seed=7);
            shuffled = testCase.curves(randperm(rs, height(testCase.curves)), :);
            [r2, e2] = required_separation_rev1([], testCase.p, testCase.cfg, shuffled, testCase.otr);
            testCase.verifyEqual(r2, r1);
            testCase.verifyEqual(e2, e1);
        end

        function icmPairNeedsSixMhz(testCase)
            % Row 1: I/N without FDR = 90 - 2 + 60 - 250 - 2 + 114.99 = 10.99 dB.
            % On tune (OTR 0): ICM = 10.99 dB > 0. FDR = 2*df must reach
            % 10.99 dB: df >= 5.495 MHz, so 6 MHz on the 1 MHz grid. At 6 MHz:
            % FDR 12 dB, I/N -1.01 dB, margin -1.01 dB.
            [rows, ev] = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            k = rows.pair_id == 1;
            testCase.verifyEqual(rows.delta_f_required_mhz(k), 6);
            testCase.verifyEqual(rows.i_n_no_fdr_db(k), 10.99, AbsTol=1e-9);
            testCase.verifyEqual(rows.icm_on_tune_db(k), 10.99, AbsTol=1e-9);
            testCase.verifyEqual(rows.fdr_at_rfs_db(k), 12, AbsTol=1e-9);
            testCase.verifyEqual(rows.i_n_at_rfs_db(k), -1.01, AbsTol=1e-9);
            testCase.verifyEqual(rows.category(k), "icm");
            testCase.verifyEqual(ev.delta_f_required_mhz(ev.pair_id == 1), 6);
        end

        function iNAtTheCriterionPasses(testCase)
            % I/N equal to the criterion passes, on tune and at an offset.
            % Receiver noise -115 dBm keeps every value a whole number, so
            % the equality is exact. I/N without FDR = 90 - 2 + 60 - L - 2 +
            % 115 = 261 - L, criterion 0 dB, FDR = 2*df.
            %   Pair 1, L = 261 dB: 0 dB on tune: passes, 0 MHz, no row.
            %   Pair 3, L = 249 dB: 12 dB; at 5 MHz 2 dB (fails), at 6 MHz
            %   exactly 0 dB (passes): 6 MHz, not 7, with margin 0 dB.
            cfg_e = testCase.cfg;
            cfg_e.systems.rx_noise_dbm(cfg_e.systems.radar_type == "WSR-88D") = -115;
            q = testCase.p([1 3], :);
            q.pathloss_db = [261; 249];
            [rows, ev] = required_separation_rev1([], q, cfg_e, testCase.curves, testCase.otr);
            testCase.assertEqual(ev.i_n_no_fdr_db, [0; 12]);        % exact, or the test shows nothing
            testCase.verifyEqual(ev.basis(1), "on_tune_ok");
            testCase.verifyEqual(ev.delta_f_required_mhz, [0; 6]);
            testCase.verifyEqual(rows.pair_id, 3);
            testCase.verifyEqual(rows.i_n_at_rfs_db, 0);
            testCase.verifyEqual(rows.margin_at_rfs_db, 0);
        end

        function onTuneOkHasNoRow(testCase)
            % Row 2: 10.99 - 20 = -9.01 dB on tune: 0 MHz, no row.
            [rows, ev] = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            testCase.verifyFalse(any(rows.pair_id == 2));
            testCase.verifyEqual(ev.delta_f_required_mhz(ev.pair_id == 2), 0);
            testCase.verifyEqual(ev.basis(ev.pair_id == 2), "on_tune_ok");
        end

        function unsolvablePairIsFlagged(testCase)
            % Row 3: I/N without FDR = 160.99 dB; the curve reaches only
            % 100 dB at 50 MHz, so no separation on the grid works: a row
            % with NaN and category icm_unsolvable.
            [rows, ev] = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            k = rows.pair_id == 3;
            testCase.verifyTrue(isnan(rows.delta_f_required_mhz(k)));
            testCase.verifyEqual(rows.category(k), "icm_unsolvable");
            testCase.verifyEqual(ev.basis(ev.pair_id == 3), "icm_unsolvable");
        end

        function colocatedUsesPairOffset(testCase)
            % Row 4: two records of one ASR-9: the fixture pair offset, 10 MHz.
            rows = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.delta_f_required_mhz(rows.pair_id == 4), 10);
            testCase.verifyEqual(rows.category(rows.pair_id == 4), "colocated");
        end

        function screenedOutPairsAreEvaluatedZero(testCase)
            % Row 5 is outside the screen and unchecked; row 6 passed the
            % dropped-pair terrain check. Both 0 MHz, no row, listed.
            [rows, ev] = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            testCase.verifyFalse(any(ismember(rows.pair_id, [5 6])));
            testCase.verifyEqual(ev.basis(ev.pair_id == 5), "outside_screen");
            testCase.verifyEqual(ev.basis(ev.pair_id == 6), "dropped_check_terrain");
            testCase.verifyEqual(height(ev), 6);
        end

        function currentStateUsesExactOffset(testCase)
            % Current offset |2750 - 2760| = 10 MHz. FDR there comes from a
            % direct fdr_sm337_vec_rev1 call on the fixture masks, not the
            % made-up grid curve.
            rows = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            k = rows.pair_id == 1;
            t = testCase.cfg.tx_mask([testCase.cfg.tx_mask.radar_type] == "ASR-9");
            r = testCase.cfg.rx_sel([testCase.cfg.rx_sel.radar_type] == "WSR-88D");
            f = fdr_sm337_vec_rev1(t.off_mhz, t.att_db, r.off_mhz, r.att_db, struct(delta_f_mhz=10));
            testCase.verifyEqual(rows.delta_f_current_mhz(k), 10);
            testCase.verifyEqual(rows.fdr_current_db(k), f, AbsTol=1e-9);
            testCase.verifyEqual(rows.i_n_current_db(k), 10.99 - f, AbsTol=1e-9);
            testCase.verifyEqual(rows.current_exceeds(k), 10.99 - f > 0);
        end

        function currentVersusRequired(testCase)
            % Row 1 needs 6 MHz; today's GMF frequencies are 2750 and 2760
            % MHz, 10 MHz apart: meets, shortfall 0. With the receiver at
            % 2752 MHz (2 MHz apart): short by 6 - 2 = 4 MHz.
            rows = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            k = rows.pair_id == 1;
            testCase.verifyTrue(rows.current_meets_calculated(k));
            testCase.verifyEqual(rows.shortfall_mhz(k), 0);
            q = testCase.p;
            q.rx_gmf_freq_mhz(1) = 2752;
            rows = required_separation_rev1([], q, testCase.cfg, testCase.curves, testCase.otr);
            k = rows.pair_id == 1;
            testCase.verifyFalse(rows.current_meets_calculated(k));
            testCase.verifyEqual(rows.shortfall_mhz(k), 4);
        end

        function colocatedComparesWithPairOffset(testCase)
            % Row 4: two ASR-9 records 10 MHz apart today (2750, 2760) with a
            % 10 MHz pair offset: meets. At 2755 MHz (5 MHz apart): short by
            % 5 MHz, and current_exceeds is true (red team RT-19).
            q = testCase.p;
            q.rx_gmf_freq_mhz(4) = 2755;
            rows = required_separation_rev1([], q, testCase.cfg, testCase.curves, testCase.otr);
            k = rows.pair_id == 4;
            testCase.verifyFalse(rows.current_meets_calculated(k));
            testCase.verifyEqual(rows.shortfall_mhz(k), 5);
            testCase.verifyTrue(rows.current_exceeds(k));
        end

        function unsolvableNeverMeets(testCase)
            % Row 3 can't be solved by separation: never meets; shortfall NaN.
            rows = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            k = rows.pair_id == 3;
            testCase.verifyFalse(rows.current_meets_calculated(k));
            testCase.verifyTrue(isnan(rows.shortfall_mhz(k)));
        end

        function capAtGmfSeparation(testCase)
            % Run setting cap_at_gmf_separation = true (Nick, December 13,
            % 2026): when today's GMF separation is smaller than the
            % calculated one, the GMF separation is the requirement.
            % Row 1: calculated 6 MHz, today 2 MHz (2750, 2752) -> 2 MHz,
            % capped, shortfall 4 MHz. Row 3 (unsolvable): today 10 MHz ->
            % 10 MHz, capped. Row 4 (colocated, offset 10 MHz): today 5 MHz
            % -> 5 MHz.
            cfg = testCase.cfg;
            cfg.settings.cap_at_gmf_separation = true;
            q = testCase.p;
            q.rx_gmf_freq_mhz([1 4]) = [2752; 2755];
            [rows, ev] = required_separation_rev1([], q, cfg, testCase.curves, testCase.otr);
            r1 = rows(rows.pair_id == 1, :);
            testCase.verifyEqual(r1.delta_f_required_mhz, 2);
            testCase.verifyEqual(r1.delta_f_calculated_mhz, 6);
            testCase.verifyTrue(r1.capped_at_gmf);
            testCase.verifyEqual(r1.shortfall_mhz, 4);
            r3 = rows(rows.pair_id == 3, :);
            testCase.verifyEqual(r3.delta_f_required_mhz, 10);
            testCase.verifyTrue(isnan(r3.delta_f_calculated_mhz));
            testCase.verifyTrue(r3.capped_at_gmf);
            testCase.verifyEqual(rows.delta_f_required_mhz(rows.pair_id == 4), 5);
            testCase.verifyEqual(ev.delta_f_required_mhz(ev.pair_id == 1), 2);
            testCase.verifyEqual(ev.delta_f_calculated_mhz(ev.pair_id == 1), 6);
        end

        function capSkipsColocatedRowsWithAnOffsetRule(testCase)
            % Run setting cap_skips_pair_rules = "fixed;minimum": a colocated
            % row whose type's pair_offset_rule is one of them keeps its pair
            % offset. Row 4
            % (colocated ASR-9, offset 10 MHz, today 5 MHz): rule "minimum"
            % -> 10 MHz, not capped. Row 1 (not colocated): still capped to
            % today's 2 MHz.
            cfg = testCase.cfg;
            cfg.settings.cap_at_gmf_separation = true;
            cfg.settings.cap_skips_pair_rules = "fixed;minimum";
            cfg.systems.pair_offset_rule(cfg.systems.radar_type == "ASR-9") = "minimum";
            q = testCase.p;
            q.rx_gmf_freq_mhz([1 4]) = [2752; 2755];
            rows = required_separation_rev1([], q, cfg, testCase.curves, testCase.otr);
            r4 = rows(rows.pair_id == 4, :);
            testCase.verifyEqual(r4.delta_f_required_mhz, 10);
            testCase.verifyFalse(r4.capped_at_gmf);
            testCase.verifyEqual(rows.delta_f_required_mhz(rows.pair_id == 1), 2);
            % A type whose rule isn't listed is still capped: rule "TODO" -> 5 MHz.
            cfg.systems.pair_offset_rule(cfg.systems.radar_type == "ASR-9") = "TODO";
            rows = required_separation_rev1([], q, cfg, testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.delta_f_required_mhz(rows.pair_id == 4), 5);
        end

        function capSettingAsCsvText(testCase)
            % The CSV loader gives text: "true" caps, "false" doesn't.
            cfg = testCase.cfg;
            q = testCase.p;
            q.rx_gmf_freq_mhz(1) = 2752;
            cfg.settings.cap_at_gmf_separation = "true";
            rows = required_separation_rev1([], q, cfg, testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.delta_f_required_mhz(rows.pair_id == 1), 2);
            cfg.settings.cap_at_gmf_separation = "false";
            rows = required_separation_rev1([], q, cfg, testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.delta_f_required_mhz(rows.pair_id == 1), 6);
        end

        function noCapWithoutSetting(testCase)
            % Without the setting the calculated separation stands: 6 MHz.
            q = testCase.p;
            q.rx_gmf_freq_mhz(1) = 2752;
            rows = required_separation_rev1([], q, testCase.cfg, testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.delta_f_required_mhz(rows.pair_id == 1), 6);
            testCase.verifyFalse(rows.capped_at_gmf(rows.pair_id == 1));
        end

        function marginAtRfsFollowsSchemaSign(testCase)
            % Red team RT-20. Schema: margin = in_db - I/N at RFS, 0 or
            % more. Row 1: I/N at 6 MHz = -1.01 dB; in_db 0 -> +1.01 dB.
            rows = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.margin_at_rfs_db(rows.pair_id == 1), 1.01, AbsTol=1e-9);
        end

        function nonzeroOtrCriterionAndLosses(testCase)
            % Red team RT-17. OTR 3 dB, criterion -6 dB, ASR-9 tx loss 4 dB,
            % WSR-88D rx loss 1 dB: I/N without FDR = 90 - 4 + 60 - 250 - 1
            % + 114.99 = 9.99 dB. On tune: 9.99 - 3 + 6 = 12.99 dB > 0.
            % Search: 9.99 - 2*df + 6 <= 0 -> df >= 7.995 -> 8 MHz.
            c = testCase.cfg;
            c.pairs.in_db(c.pairs.tx_type == "ASR-9" & c.pairs.rx_type == "WSR-88D") = -6;
            c.systems.tx_loss_db(c.systems.radar_type == "ASR-9") = 4;
            c.systems.rx_loss_db(c.systems.radar_type == "WSR-88D") = 1;
            o = testCase.otr;
            o.otr_db = 3;
            rows = required_separation_rev1([], testCase.p(1, :), c, testCase.curves, o);
            testCase.verifyEqual(rows.i_n_no_fdr_db, 9.99, AbsTol=1e-9);
            testCase.verifyEqual(rows.icm_on_tune_db, 12.99, AbsTol=1e-9);
            testCase.verifyEqual(rows.delta_f_required_mhz, 8);
        end

        function evaluatedCarriesIdentity(testCase)
            % Red team RT-18: the evaluated list carries tx and rx indexes
            % and serials when the pairs table has them.
            q = testCase.p;
            q.tx = (11:16)';
            q.rx = (21:26)';
            q.tx_serial = "T" + string(q.tx);
            q.rx_serial = "R" + string(q.rx);
            [~, ev] = required_separation_rev1([], q, testCase.cfg, testCase.curves, testCase.otr);
            testCase.verifyEqual(ev.tx_serial(ev.pair_id == 2), "T12");
            testCase.verifyEqual(ev.rx(ev.pair_id == 2), 22);
        end

        function nonMonotoneCurveIsConservative(testCase)
            % FDR dips at 8 MHz: 2*df except FDR(8) = 5 dB. Required must be
            % the smallest df at and above which every grid point clears:
            % 9 MHz, not 6 MHz.
            c = testCase.curves;
            c.fdr_db(c.delta_f_mhz == 8) = 5;
            rows = required_separation_rev1([], testCase.p, testCase.cfg, c, testCase.otr);
            testCase.verifyEqual(rows.delta_f_required_mhz(rows.pair_id == 1), 9);
        end
    end
end
