classdef test_check_stage_inputs_rev1 < matlab.unittest.TestCase
    %TEST_CHECK_STAGE_INPUTS_REV1 Red team RT-13 and RT-14: the link budget
    %   stage refuses a stale screen, a stale percentile, misaligned
    %   records, and incomplete coverage. Made-up records and inputs.

    properties
        radars
        cfg
        deps
        pl
        mg
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (TestMethodSetup)
        function make_inputs(testCase)
            testCase.radars = table(["S1"; "S2"; "S3"], ["ASR-9"; "ASR-9"; "WSR-88D"], ...
                VariableNames=["gmf_serial", "radar_type"]);
            testCase.cfg = struct( ...
                systems=table(["ASR-9"; "WSR-88D"], [90; 88], VariableNames=["radar_type", "tx_peak_power_dbm"]), ...
                pairs=table(["ASR-9"; "WSR-88D"], ["WSR-88D"; "ASR-9"], [99.99; 99.99], [10; 10], ...
                    VariableNames=["tx_type", "rx_type", "mac_percentile_pct", "in_db"]), ...
                settings=struct(pathloss_freq_mhz=2700));
            testCase.deps = table(["matlab_itm"; "matlab_retuning_linkbudget"], ["a59880a"; "abc1234"], ...
                VariableNames=["name", "ref"]);
            h = screen_hash_rev1(testCase.radars, testCase.cfg, testCase.deps);
            testCase.pl = table([1; 3], [3; 1], ["S1"; "S3"], ["S3"; "S1"], [h; h], ...
                VariableNames=["tx", "rx", "tx_serial", "rx_serial", "screen_hash"]);
            testCase.mg = table([1; 3], [3; 1], ["ASR-9"; "WSR-88D"], ["WSR-88D"; "ASR-9"], [99.99; 99.99], ...
                VariableNames=["tx", "rx", "tx_type", "rx_type", "pct"]);
        end
    end

    methods (Test)
        function consistentInputsPass(testCase)
            check_stage_inputs_rev1([], testCase.pl, testCase.radars, testCase.cfg, testCase.deps, ...
                mag=testCase.mg, evaluated_ids=[1; 2]);
        end

        function changedCriterionIsStale(testCase)
            % I/N criterion moves from +10 dB to -6 dB after the screen ran.
            c = testCase.cfg;
            c.pairs.in_db(:) = -6;
            testCase.verifyError(@() check_stage_inputs_rev1([], testCase.pl, testCase.radars, c, testCase.deps), ...
                "retune:staleStage");
        end

        function changedPercentileIsStale(testCase)
            % Gain computed at 99.99 percent; pair inputs now say 99.9.
            c = testCase.cfg;
            c.pairs.mac_percentile_pct(:) = 99.9;
            testCase.pl.screen_hash(:) = screen_hash_rev1(testCase.radars, c, testCase.deps);
            testCase.verifyError(@() check_stage_inputs_rev1([], testCase.pl, testCase.radars, c, testCase.deps, ...
                mag=testCase.mg), "retune:staleStage");
        end

        function reorderedRecordsAreCaught(testCase)
            % Swap records 1 and 2 (same type): the type check alone would
            % pass, the serial check doesn't. Rehash so only alignment fails.
            r = testCase.radars([2 1 3], :);
            testCase.pl.screen_hash(:) = screen_hash_rev1(r, testCase.cfg, testCase.deps);
            testCase.verifyError(@() check_stage_inputs_rev1([], testCase.pl, r, testCase.cfg, testCase.deps), ...
                "retune:linkBudgetInput");
        end

        function receiverSideChecked(testCase)
            testCase.pl.rx_serial(1) = "S2";
            testCase.verifyError(@() check_stage_inputs_rev1([], testCase.pl, testCase.radars, testCase.cfg, testCase.deps), ...
                "retune:linkBudgetInput");
        end

        function incompleteCoverageIsCaught(testCase)
            % Two pairs screened, one evaluated.
            testCase.verifyError(@() check_stage_inputs_rev1([], testCase.pl, testCase.radars, testCase.cfg, testCase.deps, ...
                evaluated_ids=1), "retune:linkBudgetCoverage");
        end
    end
end
