classdef test_load_link_budget_config_rev1 < matlab.unittest.TestCase
    %TEST_LOAD_LINK_BUDGET_CONFIG_REV1 Tests for the input-file loader on made-up fixture files.
    %   The fixture files in tests/fixtures/config hold made-up values. The
    %   analysis inputs live in the analysis repo, which checks its own
    %   values against its sources.

    properties
        cfg_dir
        cfg
    end

    methods (TestClassSetup)
        function load_fixture(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
            testCase.cfg_dir = string(fullfile(here, "fixtures", "config"));
            testCase.cfg = load_link_budget_config_rev1([], testCase.cfg_dir);
        end
    end

    methods (Test)
        function systemsWide(testCase)
            s = testCase.cfg.systems;
            testCase.verifyEqual(height(s), 4);
            testCase.verifyEqual(s.tx_peak_power_dbm(s.radar_type == "ASR-11"), 74);
            testCase.verifyEqual(s.n_frequencies(s.radar_type == "WSR-88D"), 1);
            testCase.verifyTrue(isnan(s.pair_offset_mhz(s.radar_type == "WSR-88D")), "TODO reads as NaN");
            testCase.verifyEqual(s.antenna_model(1), "test pattern");
        end

        function curvesAreOneSidedDescending(testCase)
            for c = [testCase.cfg.tx_mask; testCase.cfg.rx_sel]'
                testCase.verifyTrue(all(diff(c.off_mhz) < 0), c.radar_type);
                testCase.verifyEqual(c.off_mhz(end), 0);
                testCase.verifyEqual(c.att_db(end), 0);
            end
        end

        function asymmetricCurveUsesWiderSide(testCase)
            % Fixture ASR-8 receiver: +side 20 dB at 1 MHz, -side 20 dB at 0.8 MHz.
            % At 0.8 MHz the +side is 3 + (0.8-0.5)/(1-0.5)*17 = 13.2 dB (wider side wins).
            c = testCase.cfg.rx_sel([testCase.cfg.rx_sel.radar_type] == "ASR-8");
            testCase.verifyEqual(interp1(c.off_mhz, c.att_db, 0.8), 13.2, AbsTol=1e-9);
            testCase.verifyEqual(interp1(c.off_mhz, c.att_db, 1), 20, AbsTol=1e-9);
        end

        function pairsAndSettings(testCase)
            testCase.verifyEqual(height(testCase.cfg.pairs), 16);
            s = testCase.cfg.settings;
            testCase.verifyEqual(s.itm_reliability_pct, 50);
            testCase.verifyEqual(s.fdr_kind, "average");
            testCase.verifyEqual(s.smooth_earth_model, "ITM area mode, terrain irregularity delta h = 0 m");
        end

        function todoListed(testCase)
            todo = testCase.cfg.todo;
            testCase.verifyTrue(any(contains(todo, "surface_refractivity")));
            testCase.verifyTrue(any(contains(todo, "WSR-88D: pair_offset_mhz")));
        end

        function belowFloorErrors(testCase)
            d = copy_config(testCase);
            p = fullfile(d, "pair_inputs_rev1.csv");
            s = readlines(p); s(2) = replace(s(2), ",99,0,", ",99,-10,"); writelines(s, p);
            testCase.verifyError(@() load_link_budget_config_rev1([], d), "retune:linkBudgetConfig");
        end

        function missingPairErrors(testCase)
            d = copy_config(testCase);
            p = fullfile(d, "pair_inputs_rev1.csv");
            s = readlines(p); s(3) = []; writelines(s(strlength(s) > 0), p);
            testCase.verifyError(@() load_link_budget_config_rev1([], d), "retune:linkBudgetConfig");
        end

        function wrongNoiseErrors(testCase)
            d = copy_config(testCase);
            p = fullfile(d, "radar_systems_rev1.csv");
            s = readlines(p); i = find(startsWith(s, "ASR-9,rx_noise_dbm,"));
            parts = split(s(i), ","); parts(3) = "-90"; s(i) = join(parts, ","); writelines(s, p);
            testCase.verifyError(@() load_link_budget_config_rev1([], d), "retune:linkBudgetConfig");
        end

        function nonMonotoneCurveErrors(testCase)
            d = copy_config(testCase);
            p = fullfile(d, "rx_selectivity_rev1.csv");
            s = readlines(p); i = find(startsWith(s, "ASR-9,3,60"));
            s(i) = replace(s(i), "ASR-9,3,60", "ASR-9,3,10"); writelines(s, p);
            testCase.verifyError(@() load_link_budget_config_rev1([], d), "retune:linkBudgetConfig");
        end

        function missingFileErrors(testCase)
            d = copy_config(testCase);
            delete(fullfile(d, "run_settings_rev1.csv"));
            testCase.verifyError(@() load_link_budget_config_rev1([], d), "retune:linkBudgetConfig");
        end
    end
end

function d = copy_config(testCase)
f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
d = string(f.Folder);
copyfile(fullfile(testCase.cfg_dir, "*.csv"), d);
end
