classdef test_split_csv_rev1 < matlab.unittest.TestCase
    %TEST_SPLIT_CSV_REV1 Write a table as a main CSV plus companion CSVs
    %   that list repeated values once, and read it back whole (Nick,
    %   December 14, 2026: slim the large step 2 files). Made-up rows,
    %   written to a temporary folder.

    properties
        folder
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (TestMethodSetup)
        function make_folder(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.folder = string(f.Folder);
        end
    end

    methods (Static)
        function T = pairs()
            % 4 directed pairs among records 1, 2, 3. Record 1 is "S1" (type
            % A), 2 is "S2" (A), 3 is "S3" (B). rpl_db set by type pair;
            % hash the same on every row; loss varies.
            T = table([1; 2; 1; 3], [2; 1; 3; 1], ["S1"; "S2"; "S1"; "S3"], ["S2"; "S1"; "S3"; "S1"], ...
                ["A"; "A"; "A"; "B"], ["A"; "A"; "B"; "A"], [238.5; 238.5; 240.25; 241], ...
                [120.5; 121.5; 130.25; 131], ["h1"; "h1"; "h1"; "h1"], ...
                VariableNames=["tx", "rx", "tx_serial", "rx_serial", "tx_type", "rx_type", "rpl_db", "pathloss_db", "screen_hash"]);
        end

        function g = groups()
            g = [struct(name="run", keys=strings(1, 0), cols="screen_hash", roles=strings(1, 0)), ...
                struct(name="records", keys=strings(1, 0), cols=["serial", "type"], roles=["tx", "rx"]), ...
                struct(name="type_pairs", keys=["tx_type", "rx_type"], cols="rpl_db", roles=strings(1, 0))];
        end

        function T = read_plain(file)
            T = readtable(file, TextType="string", Delimiter=",");
        end
    end

    methods (Test)
        function roundTripWithGroupsAndRoles(testCase)
            % Main keeps tx, rx, pathloss_db; companions list the hash once,
            % the 3 records once each (index, serial, type), and rpl_db per
            % type pair (3 type pairs: A-A, A-B, B-A).
            T = test_split_csv_rev1.pairs();
            file = fullfile(testCase.folder, "p.csv");
            write_split_csv_rev1([], T, file, groups=test_split_csv_rev1.groups());
            M = test_split_csv_rev1.read_plain(file);
            testCase.verifyEqual(string(M.Properties.VariableNames), ["tx", "rx", "pathloss_db"]);
            R = test_split_csv_rev1.read_plain(fullfile(testCase.folder, "p_records.csv"));
            testCase.verifyEqual(R.index, [1; 2; 3]);
            testCase.verifyEqual(R.serial, ["S1"; "S2"; "S3"]);
            testCase.verifyEqual(height(test_split_csv_rev1.read_plain(fullfile(testCase.folder, "p_type_pairs.csv"))), 3);
            testCase.verifyEqual(read_split_csv_rev1([], file), T);
        end

        function parentColumnsComeBack(testCase)
            % Child = parent rows plus mag_dbi. Written with the parent, the
            % child file holds only tx, rx, mag_dbi; reading joins the
            % parent's columns back, in the child's column order.
            T = test_split_csv_rev1.pairs();
            pf = fullfile(testCase.folder, "p.csv");
            write_split_csv_rev1([], T, pf, groups=test_split_csv_rev1.groups());
            C = T([1 3], :);
            C.mag_dbi = [37.5; 50.25];
            cf = fullfile(testCase.folder, "c.csv");
            write_split_csv_rev1([], C, cf, parent_file=pf, parent_keys=["tx", "rx"]);
            M = test_split_csv_rev1.read_plain(cf);
            testCase.verifyEqual(string(M.Properties.VariableNames), ["tx", "rx", "mag_dbi"]);
            testCase.verifyEqual(read_split_csv_rev1([], cf), C);
        end

        function parentMismatchFails(testCase)
            % The child's pathloss_db differs from the parent's: dropping it
            % would change the data, so the write stops.
            T = test_split_csv_rev1.pairs();
            pf = fullfile(testCase.folder, "p.csv");
            write_split_csv_rev1([], T, pf);
            C = T;
            C.pathloss_db(2) = 999;
            testCase.verifyError(@() write_split_csv_rev1([], C, fullfile(testCase.folder, "c.csv"), ...
                parent_file=pf, parent_keys=["tx", "rx"]), "retune:splitCsv");
        end

        function rolesMustAgree(testCase)
            % Record 1 is S1 as a transmitter but X1 as a receiver: error.
            T = test_split_csv_rev1.pairs();
            T.rx_serial(2) = "X1";
            testCase.verifyError(@() write_split_csv_rev1([], T, fullfile(testCase.folder, "p.csv"), ...
                groups=test_split_csv_rev1.groups()), "retune:splitCsv");
        end

        function plainFileReadsAsIs(testCase)
            % No manifest beside the file: read_split_csv_rev1 reads it plainly.
            T = test_split_csv_rev1.pairs();
            file = fullfile(testCase.folder, "plain.csv");
            writetable(T, file);
            testCase.verifyEqual(read_split_csv_rev1([], file), test_split_csv_rev1.read_plain(file));
        end
    end
end
