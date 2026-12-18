classdef test_merge_channel_pairs_rev1 < matlab.unittest.TestCase
    %TEST_MERGE_CHANNEL_PAIRS_REV1 Two records of one radar type at one
    %   site filed a set spacing apart (for example f and f + 1 MHz) count
    %   as one channel. Made-up records; expected results worked out by
    %   hand in comments.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Static)
        function R = recs(site, type, freq, row)
            n = numel(site);
            R = table("S" + string((1:n)'), site(:), string(type(:)), freq(:), row(:), repmat(4, n, 1), ...
                VariableNames=["gmf_serial", "site_id", "radar_type", "gmf_freq_mhz", "gmf_row", "n_records_at_site"]);
        end
    end

    methods (Test)
        function fourRecordsBecomeTwoChannels(testCase)
            % Site 1, type T: 2734, 2735, 2804, 2805 (rows 1-4). Pairs
            % (2734, 2735) and (2804, 2805); each keeps its lower record at
            % its own frequency: S1 at 2734 and S3 at 2804. S2 and S4 drop
            % as channel_pair; the kept rows name their partners.
            R = test_merge_channel_pairs_rev1.recs([1 1 1 1], ["T" "T" "T" "T"], [2734 2735 2804 2805], 1:4);
            [out, dropped] = merge_channel_pairs_rev1([], R, 1, "T");
            testCase.verifyEqual(out.gmf_serial, ["S1"; "S3"]);
            testCase.verifyEqual(out.gmf_freq_mhz, [2734; 2804]);
            testCase.verifyEqual(out.merged_serials, ["S2"; "S4"]);
            testCase.verifyEqual(out.n_records_at_site, [2; 2]);
            testCase.verifyEqual(dropped.gmf_serial, ["S2"; "S4"]);
            testCase.verifyEqual(dropped.reason, ["channel_pair"; "channel_pair"]);
            testCase.verifyEqual(dropped.kept_serial, ["S1"; "S3"]);
        end

        function otherTypesAndSitesUntouched(testCase)
            % Type U at site 1 (2734, 2735) isn't in the types list: no
            % merge. Type T at sites 1 and 2 (2734 and 2735) are at
            % different sites: no merge. By hand: 4 records stay, none
            % dropped, merged_serials all "".
            R = test_merge_channel_pairs_rev1.recs([1 1 1 2], ["U" "U" "T" "T"], [2734 2735 2734 2735], 1:4);
            [out, dropped] = merge_channel_pairs_rev1([], R, 1, "T");
            testCase.verifyEqual(height(out), 4);
            testCase.verifyEqual(height(dropped), 0);
            testCase.verifyEqual(out.merged_serials, strings(4, 1));
        end

        function eachRecordInOnePairOnly(testCase)
            % Rows 1-3 at 2740, 2741, 2742: (2740, 2741) pair in GMF
            % order; 2742 has no partner left and stays. Rows 4-7 at 2834,
            % 2834, 2835, 2835 (two filings of one pair): rows 4 and 6
            % pair, rows 5 and 7 pair, so S4 and S5 stay at 2834.
            R = test_merge_channel_pairs_rev1.recs([1 1 1 2 2 2 2], repmat("T", 1, 7), ...
                [2740 2741 2742 2834 2834 2835 2835], 1:7);
            [out, dropped] = merge_channel_pairs_rev1([], R, 1, "T");
            testCase.verifyEqual(out.gmf_serial, ["S1"; "S3"; "S4"; "S5"]);
            testCase.verifyEqual(out.merged_serials, ["S2"; ""; "S6"; "S7"]);
            testCase.verifyEqual(sort(dropped.gmf_serial), ["S2"; "S6"; "S7"]);
        end

        function upperRecordFirstInGmfOrder(testCase)
            % Row 1 at 2805, row 2 at 2804: the pair keeps the lower
            % frequency (S2 at 2804), whichever comes first in GMF order.
            R = test_merge_channel_pairs_rev1.recs([1 1], ["T" "T"], [2805 2804], 1:2);
            [out, dropped] = merge_channel_pairs_rev1([], R, 1, "T");
            testCase.verifyEqual(out.gmf_serial, "S2");
            testCase.verifyEqual(out.merged_serials, "S1");
            testCase.verifyEqual(dropped.gmf_serial, "S1");
        end

        function spacingMustBePositive(testCase)
            R = test_merge_channel_pairs_rev1.recs(1, "T", 2800, 1);
            testCase.verifyError(@() merge_channel_pairs_rev1([], R, 0, "T"), "retune:channelPairs");
        end
    end
end
