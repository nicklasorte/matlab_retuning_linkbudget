classdef test_pathloss_cache_rev1 < matlab.unittest.TestCase
    %TEST_PATHLOSS_CACHE_REV1 The path loss cache computes each directed
    %   path once and reuses it while the inputs and settings are the same.
    %   A fake loss function stands in for ITM (no terrain needed); it
    %   counts its calls through a file in the temporary folder.

    properties
        folder
        sig
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(here));
        end
    end

    methods (TestMethodSetup)
        function make_folder(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.folder = f.Folder;
            testCase.sig = struct(f_mhz=2700, reliability=20, itm_commit="abc1234");
            setenv("PL_FAKE_COUNT", fullfile(testCase.folder, "count.txt"));
        end
    end

    methods (Test)
        function computesOncePerDirectedPath(testCase)
            % Rows 1 and 2 are the same directed path (same points and
            % heights, like the two records of a two-frequency ATC site);
            % row 3 is the reverse of row 1. Expected unique paths: 2.
            tx = [38 -77 20; 38 -77 20; 39 -77 30];
            rx = [39 -77 30; 39 -77 30; 38 -77 20];
            [r, info] = pathloss_cache_rev1([], tx, rx, testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEqual(info.n_unique, 2);
            testCase.verifyEqual(info.n_computed, 2);
            testCase.verifyEqual(fake_calls(), 2);
            % fake loss = 100 + tx height + 2 * rx height: 100+20+60 = 180;
            % reverse 100+30+40 = 170.
            testCase.verifyEqual(r.loss_db, [180; 180; 170]);
        end

        function secondRunComputesNothing(testCase)
            tx = [38 -77 20; 39 -77 30];
            rx = [39 -77 30; 38 -77 20];
            pathloss_cache_rev1([], tx, rx, testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            [r, info] = pathloss_cache_rev1([], tx, rx, testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEqual(info.n_computed, 0);
            testCase.verifyEqual(info.n_cached, 2);
            testCase.verifyEqual(fake_calls(), 2);    % still the 2 calls from the first run
            testCase.verifyEqual(r.loss_db, [180; 170]);
        end

        function newPathOnlyComputesNewPath(testCase)
            % Adding one radar pair computes only that path: 2 then 1 more.
            pathloss_cache_rev1([], [38 -77 20], [39 -77 30], testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            [~, info] = pathloss_cache_rev1([], [38 -77 20; 40 -77 10], [39 -77 30; 39 -77 30], ...
                testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEqual(info.n_computed, 1);
            testCase.verifyEqual(fake_calls(), 2);
        end

        function settingsChangeStartsNewCache(testCase)
            pathloss_cache_rev1([], [38 -77 20], [39 -77 30], testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            s2 = testCase.sig;
            s2.reliability = 50;
            [~, info] = pathloss_cache_rev1([], [38 -77 20], [39 -77 30], s2, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEqual(info.n_computed, 1);
            testCase.verifyEqual(numel(dir(fullfile(testCase.folder, "pathloss_*.mat"))), 2);
        end

        function heightChangeIsANewPath(testCase)
            pathloss_cache_rev1([], [38 -77 20], [39 -77 30], testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            [r, info] = pathloss_cache_rev1([], [38 -77 25], [39 -77 30], testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEqual(info.n_computed, 1);
            testCase.verifyEqual(r.loss_db, 185);      % 100 + 25 + 60
        end

        function noTempFilesLeft(testCase)
            pathloss_cache_rev1([], [38 -77 20], [39 -77 30], testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEmpty(dir(fullfile(testCase.folder, "*.part*")));
        end
    end
end

function n = fake_calls()
f = getenv("PL_FAKE_COUNT");
if ~isfile(f)
    n = 0;
else
    n = str2double(strtrim(fileread(f)));
end
end
