classdef test_mask_outer_points_rev1 < matlab.unittest.TestCase
    %TEST_MASK_OUTER_POINTS_REV1 Red team RT-01 (December 14, 2026): a
    %   two-sided mask whose outer offsets differ by a rounding amount
    %   (-16.77 and +16.775 MHz in the source) must keep its table's outer
    %   slope. Merging the sides had made an extra point 0.005 MHz from the
    %   last one, and the FDR code extends the curve at the slope between
    %   the two outermost points. Made-up fixture values.

    methods (Test)
        function nearlySymmetricOuterPointKeepsSlope(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
            tmp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            copyfile(fullfile(here, "fixtures", "config", "*"), tmp.Folder);
            f = fullfile(tmp.Folder, "tx_emission_masks_rev1.csv");
            t = fileread(f);
            testCase.assertEqual(numel(strfind(t, "ASR-8,-20,60,")), 1);
            t = replace(t, "ASR-8,-20,60,", "ASR-8,-19.99,60,");   % the - side's outer point 0.01 MHz inside the + side's
            fid = fopen(f, "w");
            fwrite(fid, t);
            fclose(fid);
            cfg = load_link_budget_config_rev1([], string(tmp.Folder));
            c = cfg.tx_mask([cfg.tx_mask.radar_type] == "ASR-8");
            slope = (c.att_db(1) - c.att_db(2)) / log10(c.off_mhz(1) / c.off_mhz(2));
            % Table slope: 40 dB at 10 MHz to 60 dB at 20 MHz = 20/log10(2) = 66.44 dB/decade.
            testCase.verifyEqual(slope, 20/log10(2), RelTol=0.02);
        end

        function symmetricMaskUnchanged(testCase)
            % The fixture as is (outer points -20 and +20): one outer point
            % at 20 MHz, 60 dB.
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
            cfg = load_link_budget_config_rev1([], string(fullfile(here, "fixtures", "config")));
            c = cfg.tx_mask([cfg.tx_mask.radar_type] == "ASR-8");
            testCase.verifyEqual([c.off_mhz(1), c.att_db(1)], [20, 60]);
        end
    end
end
