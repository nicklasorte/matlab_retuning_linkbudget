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

        function reliabilityArrayKeepsAColumnEach(testCase)
            % sig.reliability = [10 50]: the loss function returns one
            % column per reliability, and the cache keeps both. Path
            % 38/20 m -> 39/30 m: 100 + 20 + 60 = 180, plus 10 and 50:
            % [190 230]. Reverse path: 170 + [10 50] = [180 220]. A second
            % call reads both columns back from the cache.
            s = testCase.sig; s.reliability = [10 50];
            fn = @(t, r) fake_loss_rel_rev1(t, r, s.reliability);
            tx = [38 -77 20; 39 -77 30]; rx = [39 -77 30; 38 -77 20];
            r = pathloss_cache_rev1([], tx, rx, s, testCase.folder, compute_fn=fn);
            testCase.verifyEqual(r.loss_db, [190 230; 180 220]);
            [r2, info] = pathloss_cache_rev1([], tx, rx, s, testCase.folder, compute_fn=fn);
            testCase.verifyEqual(info.n_computed, 0);
            testCase.verifyEqual(r2.loss_db, [190 230; 180 220]);
        end

        function arrayColumnMatchesScalarRun(testCase)
            % Column 2 of a [10 50] run equals a scalar run at 50: 230 for
            % the path above (separate caches, since the settings differ).
            s = testCase.sig; s.reliability = [10 50];
            ra = pathloss_cache_rev1([], [38 -77 20], [39 -77 30], s, testCase.folder, ...
                compute_fn=@(t, r) fake_loss_rel_rev1(t, r, s.reliability));
            s1 = testCase.sig; s1.reliability = 50;
            r1 = pathloss_cache_rev1([], [38 -77 20], [39 -77 30], s1, testCase.folder, ...
                compute_fn=@(t, r) fake_loss_rel_rev1(t, r, s1.reliability));
            testCase.verifyEqual(ra.loss_db(:, 2), r1.loss_db);
            testCase.verifyEqual(r1.loss_db, 230);
        end

        function wrongColumnCountStops(testCase)
            % A loss function that returns 1 column when sig asks for 2
            % reliabilities stops (retune:pathlossInput), so a mixed cache
            % can't be written.
            s = testCase.sig; s.reliability = [10 50];
            testCase.verifyError(@() pathloss_cache_rev1([], [38 -77 20], [39 -77 30], s, testCase.folder, ...
                compute_fn=@fake_loss_rev1), "retune:pathlossInput");
        end

        function heightChangeIsANewPath(testCase)
            pathloss_cache_rev1([], [38 -77 20], [39 -77 30], testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            [r, info] = pathloss_cache_rev1([], [38 -77 25], [39 -77 30], testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEqual(info.n_computed, 1);
            testCase.verifyEqual(r.loss_db, 185);      % 100 + 25 + 60
        end

        function progressCountsEveryPath(testCase)
            % Nick, December 15, 2026: the wait bar moves for each path
            % calculated, not each chunk. Five paths, one already cached:
            % the progress counts add up to 5 (1 cached at once, 4 computed).
            % A loss function that takes a third argument reports each path
            % itself: 4 calls of 1. One that doesn't is counted per chunk.
            pathloss_cache_rev1([], [38 -77 20], [39 -77 30], testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1);
            tx = [38 -77 20; 38 -77 21; 38 -77 22; 38 -77 23; 38 -77 24];
            rx = repmat([39 -77 30], 5, 1);
            got = zeros(0, 1);
            function tick(k)
                got(end + 1, 1) = k;
            end
            function [L, E, M] = per_path(t, r, progress)
                [L, E, M] = fake_loss_rev1(t, r);
                for j = 1:size(t, 1)
                    progress(1);
                end
            end
            pathloss_cache_rev1([], tx, rx, testCase.sig, testCase.folder, compute_fn=@per_path, progress=@tick);
            testCase.verifyEqual(sum(got), 5);
            testCase.verifyEqual(got, [1; 1; 1; 1; 1]);          % 1 cached, then one per computed path
            got = zeros(0, 1);
            tx2 = tx;
            tx2(:, 3) = tx2(:, 3) + 10;                        % 5 new paths, batched function
            pathloss_cache_rev1([], tx2, rx, testCase.sig, testCase.folder, compute_fn=@fake_loss_rev1, progress=@tick, chunk=2);
            testCase.verifyEqual(got, [2; 2; 1]);              % one count per chunk of 2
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
