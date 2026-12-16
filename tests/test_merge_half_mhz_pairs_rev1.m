classdef test_merge_half_mhz_pairs_rev1 < matlab.unittest.TestCase
    %TEST_MERGE_HALF_MHZ_PAIRS_REV1 Records filed as f-0.5 and f+0.5 MHz at
    %   one site count as one channel at f. Made-up records; expected
    %   results worked out by hand in comments.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Static)
        function R = recs(site, freq, row)
            n = numel(site);
            R = table("S" + string((1:n)'), site(:), repmat("T", n, 1), freq(:), row(:), repmat(2, n, 1), ...
                VariableNames=["gmf_serial", "site_id", "radar_type", "gmf_freq_mhz", "gmf_row", "n_records_at_site"]);
        end
    end

    methods (Test)
        function fourRecordsBecomeTwoChannels(testCase)
            % Site 1: 2704.5, 2705.5, 2784.5, 2785.5 (rows 1-4). Pairs
            % (2704.5, 2705.5) -> 2705 kept on row 1, (2784.5, 2785.5) ->
            % 2785 kept on row 3. Rows 2 and 4 drop as half_mhz_pair.
            R = test_merge_half_mhz_pairs_rev1.recs([1 1 1 1], [2704.5 2705.5 2784.5 2785.5], 1:4);
            [out, dropped] = merge_half_mhz_pairs_rev1([], R);
            testCase.verifyEqual(out.gmf_serial, ["S1"; "S3"]);
            testCase.verifyEqual(out.gmf_freq_mhz, [2705; 2785]);
            testCase.verifyEqual(out.half_mhz_merged, [true; true]);
            testCase.verifyEqual(out.n_records_at_site, [2; 2]);
            testCase.verifyEqual(dropped.gmf_serial, ["S2"; "S4"]);
            testCase.verifyEqual(dropped.reason, ["half_mhz_pair"; "half_mhz_pair"]);
        end

        function pairsFoundOutOfOrder(testCase)
            % Rows 1-4: 2749.5, 2885.5, 2884.5, 2750.5. Pairs (row 1, row 4)
            % -> 2750 on row 1; (row 2, row 3) -> 2885 on row 2.
            R = test_merge_half_mhz_pairs_rev1.recs([7 7 7 7], [2749.5 2885.5 2884.5 2750.5], 1:4);
            [out, dropped] = merge_half_mhz_pairs_rev1([], R);
            testCase.verifyEqual(out.gmf_serial, ["S1"; "S2"]);
            testCase.verifyEqual(out.gmf_freq_mhz, [2750; 2885]);
            testCase.verifyEqual(sort(dropped.gmf_serial), ["S3"; "S4"]);
        end

        function onlyHalfMhzPairsAtOneSiteMerge(testCase)
            % Site 1: 2884.5 alone (no partner) stays as filed. Site 2:
            % 2800 and 2801 are on the grid, so they stay. Sites 3 and 4:
            % 2730.5 and 2729.5 at different sites stay. Nothing merges, so
            % the table comes back unchanged (no added column).
            R = test_merge_half_mhz_pairs_rev1.recs([1 2 2 3 4], [2884.5 2800 2801 2730.5 2729.5], 1:5);
            [out, dropped] = merge_half_mhz_pairs_rev1([], R);
            testCase.verifyEqual(out, R);
            testCase.verifyEqual(height(dropped), 0);
        end

        function otherTypesAtTheSiteAreLeftAlone(testCase)
            % Same site id, different radar types: no pair across types.
            R = test_merge_half_mhz_pairs_rev1.recs([1 1], [2704.5 2705.5], [1 2]);
            R.radar_type = ["A"; "B"];
            [out, ~] = merge_half_mhz_pairs_rev1([], R);
            testCase.verifyEqual(out, R);
        end

        function threeHalvesPairOnceInRowOrder(testCase)
            % 2704.5, 2705.5, 2706.5 (rows 1-3): row 1 pairs with row 2
            % (first partner in row order) -> 2705; row 3 has no partner
            % left and stays at 2706.5.
            R = test_merge_half_mhz_pairs_rev1.recs([1 1 1], [2704.5 2705.5 2706.5], 1:3);
            [out, dropped] = merge_half_mhz_pairs_rev1([], R);
            testCase.verifyEqual(out.gmf_freq_mhz, [2705; 2706.5]);
            testCase.verifyEqual(out.half_mhz_merged, [true; false]);
            testCase.verifyEqual(dropped.gmf_serial, "S2");
        end
    end
end
