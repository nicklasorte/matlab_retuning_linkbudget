classdef test_required_separation_two_level_rev1 < matlab.unittest.TestCase
    %TEST_REQUIRED_SEPARATION_TWO_LEVEL_REV1 Two-level I/N criterion (Link
    %   Budget Analysis Rev 5, Section 4.5: an on-tune threshold below the
    %   boundary offset and an off-tune threshold at and above it).
    %   Fixture (made up, as test_required_separation_rev1): ASR-9 to
    %   WSR-88D, I/N without FDR 10.99 dB on pair 1, FDR = 2*df dB on
    %   0:1:50 MHz, OTR 0 dB. Run setting in_mode = two_level.

    properties
        cfg
        curves
        otr
        p
        here
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            testCase.here = fileparts(mfilename("fullpath"));
            root = fullfile(testCase.here, "..");
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, "src")));
            setup_linkbudget_rev1(add_paths=false);
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, "external", "FDR_itu_337", "src")));
            testCase.cfg = load_link_budget_config_rev1([], fullfile(testCase.here, "fixtures", "config"));
            df = (0:50)';
            testCase.curves = table(repmat("ASR-9", 51, 1), repmat("WSR-88D", 51, 1), df, 2*df, 2*df, ...
                VariableNames=["tx_type", "rx_type", "delta_f_mhz", "fdr_db", "ofr_db"]);
            testCase.otr = table("ASR-9", "WSR-88D", 0, VariableNames=["tx_type", "rx_type", "otr_db"]);
            testCase.p = table(1, "ASR-9", "WSR-88D", "itm", 1, 0, 250, 60, 2750, 2760, ...
                VariableNames=["pair_id", "tx_type", "rx_type", "category", "within_se", "dropped_check", ...
                "pathloss_db", "mag_dbi", "tx_gmf_freq_mhz", "rx_gmf_freq_mhz"]);
        end
    end

    methods
        function c = two_level(testCase, on_db, off_db, boundary_mhz)
            % Every pair gets the same two-level criterion.
            c = testCase.cfg;
            c.settings.in_mode = "two_level";
            n = height(c.pairs);
            c.pairs.in_on_tune_db = repmat(on_db, n, 1);
            c.pairs.in_off_tune_db = repmat(off_db, n, 1);
            c.pairs.in_boundary_mhz = repmat(boundary_mhz, n, 1);
        end
    end

    methods (Test)
        function offTuneBelowBoundaryNeedsSixMhz(testCase)
            % On 20 dB below 3 MHz, off 0 dB at and above 3 MHz.
            % I/N(df) = 10.99 - 2*df. df 0..2: I/N <= 10.99 < 20, pass.
            % df 3: 4.99 > 0 fail; 4: 2.99 fail; 5: 0.99 fail; 6: -1.01 pass.
            % Last failing offset 5 MHz, so 6 MHz; threshold at 6 MHz is 0 dB,
            % margin 0 - (-1.01) = 1.01 dB.
            [rows, ev] = required_separation_rev1([], testCase.p, testCase.two_level(20, 0, 3), testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.delta_f_required_mhz, 6);
            testCase.verifyEqual(rows.in_at_rfs_db, 0);
            testCase.verifyEqual(rows.margin_at_rfs_db, 1.01, AbsTol=1e-9);
            testCase.verifyEqual(ev.basis, "icm");
        end

        function passingEverywhereIsOnTuneOk(testCase)
            % On 20 dB, off 10 dB, boundary 3 MHz: df 0..2 pass (I/N <= 10.99),
            % df 3: 4.99 <= 10 pass, larger df pass. 0 MHz, no row.
            [rows, ev] = required_separation_rev1([], testCase.p, testCase.two_level(20, 10, 3), testCase.curves, testCase.otr);
            testCase.verifyEmpty(rows);
            testCase.verifyEqual(ev.basis, "on_tune_ok");
            testCase.verifyEqual(ev.delta_f_required_mhz, 0);
        end

        function strictOnTuneLenientOffTune(testCase)
            % On 0 dB, off 20 dB, boundary 3 MHz: df 0: 10.99 > 0 fail,
            % 1: 8.99 fail, 2: 6.99 fail, 3: 4.99 <= 20 pass: 3 MHz.
            rows = required_separation_rev1([], testCase.p, testCase.two_level(0, 20, 3), testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.delta_f_required_mhz, 3);
            testCase.verifyEqual(rows.in_at_rfs_db, 20);
        end

        function currentUsesThresholdAtTodaysOffset(testCase)
            % Today's offset is 10 MHz (2750 against 2760), above the 3 MHz
            % boundary: icm_current = i_n_current - off-tune (0 dB).
            rows = required_separation_rev1([], testCase.p, testCase.two_level(20, 0, 3), testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.icm_current_db, rows.i_n_current_db - 0, AbsTol=1e-12);
            testCase.verifyEqual(rows.in_on_tune_db, 20);
            testCase.verifyEqual(rows.in_off_tune_db, 0);
            testCase.verifyEqual(rows.in_boundary_mhz, 3);
        end

        function singleModeIsUnchanged(testCase)
            % Without in_mode the criterion is in_db (fixture 0 dB) at every
            % offset: same as test_required_separation_rev1 row 1, 6 MHz, and
            % the two-level columns are NaN.
            rows = required_separation_rev1([], testCase.p, testCase.cfg, testCase.curves, testCase.otr);
            testCase.verifyEqual(rows.delta_f_required_mhz, 6);
            testCase.verifyEqual(rows.in_at_rfs_db, 0);
            testCase.verifyTrue(isnan(rows.in_boundary_mhz));
        end

        function loaderNeedsTheColumns(testCase)
            % in_mode = two_level without the three columns stops at load.
            d = testCase.copy_fixture();
            testCase.set_mode(d, "two_level");
            testCase.verifyError(@() load_link_budget_config_rev1([], d), "retune:linkBudgetConfig");
        end

        function loaderEnforcesTheFloor(testCase)
            % An off-tune value below the -6 dB floor stops at load.
            d = testCase.copy_fixture();
            testCase.set_mode(d, "two_level");
            f = fullfile(d, "pair_inputs_rev1.csv");
            T = readtable(f, TextType="string", Delimiter=",");
            T.in_on_tune_db = repmat(20, height(T), 1);
            T.in_off_tune_db = repmat(-10, height(T), 1);
            T.in_boundary_mhz = repmat(3, height(T), 1);
            writetable(T, f);
            testCase.verifyError(@() load_link_budget_config_rev1([], d), "retune:linkBudgetConfig");
        end

        function loaderReadsTheColumns(testCase)
            % Valid columns load as numbers.
            d = testCase.copy_fixture();
            testCase.set_mode(d, "two_level");
            f = fullfile(d, "pair_inputs_rev1.csv");
            T = readtable(f, TextType="string", Delimiter=",");
            T.in_on_tune_db = repmat(20, height(T), 1);
            T.in_off_tune_db = zeros(height(T), 1);
            T.in_boundary_mhz = repmat(2.5, height(T), 1);
            writetable(T, f);
            c = load_link_budget_config_rev1([], d);
            testCase.verifyEqual(c.pairs.in_boundary_mhz(1), 2.5);
            testCase.verifyEqual(string(c.settings.in_mode), "two_level");
        end
    end

    methods
        function d = copy_fixture(testCase)
            d = string(testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder);
            copyfile(fullfile(testCase.here, "fixtures", "config", "*"), d);
        end

        function set_mode(~, d, mode)
            f = fullfile(d, "run_settings_rev1.csv");
            writelines("in_mode," + mode + ",,test,", f, WriteMode="append");
        end
    end
end
