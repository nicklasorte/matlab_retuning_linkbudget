classdef test_step2_pieces_rev1 < matlab.unittest.TestCase
    %TEST_STEP2_PIECES_REV1 Tests for pair categories, stage hashes, receiver
    %   pieces, the piece runner (with claims), and the dropped-pair check.
    %   Made-up radars and a fake loss function (no terrain, no ITM).
    %   Expected values are worked out by hand in the comments.

    properties
        folder
        radars
        screen
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(here));
        end
    end

    methods (TestMethodSetup)
        function make_inputs(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.folder = f.Folder;
            setenv("PL_FAKE_COUNT", fullfile(testCase.folder, "count.txt"));
            % Records: 1 and 2 are the two records of one ASR-9 (same site,
            % same location, heights 20 m and 25 m); 3 is a WSR-88D 0.5 km
            % away at the same site; 4 is an ASR-11 100 km away in NV; 5 is an
            % ASR-8 in AZ 300 km away.
            testCase.radars = table( ...
                ["S1"; "S2"; "S3"; "S4"; "S5"], ...
                ["ASR-9"; "ASR-9"; "WSR-88D"; "ASR-11"; "ASR-8"], ...
                [36; 36; 36; 36.9; 34], [-118; -118; -117.9944; -118; -116], ...
                [20; 25; 30; 15; 18], [1; 1; 1; 2; 3], ["CA"; "CA"; "CA"; "NV"; "AZ"], ...
                VariableNames=["gmf_serial", "radar_type", "lat_deg", "lon_deg", ...
                "ant_height_m", "site_id", "state"]);
            % Screen rows (directed): distances and screen results made up.
            tx = [1; 2; 1; 3; 1; 4; 4; 5; 1];
            rx = [2; 1; 3; 1; 4; 1; 3; 1; 5];
            d  = [0; 0; 0.5; 0.5; 100; 100; 100; 300; 300];
            testCase.screen = table(tx, rx, testCase.radars.radar_type(tx), testCase.radars.radar_type(rx), d, ...
                testCase.radars.site_id(tx) == testCase.radars.site_id(rx), ...
                [true; true; true; true; true; true; false; false; false], ...
                [250; 250; 250; 250; 250; 250; 250; 250; 250], ...
                [-Inf; -Inf; 95; 95; 200; 200; 290; 260; 330], ...
                VariableNames=["tx", "rx", "tx_type", "rx_type", "distance_km", "same_site", ...
                "within_se", "rpl_db", "se_loss_db"]);
        end
    end

    methods (Test)
        function categories(testCase)
            % Rows 1-2: same site, same type -> colocated. Rows 3-4: same site,
            % different type, 0.5 km < 1 km -> free_space. Others -> itm.
            cfg.settings = struct(fspl_below_km=1);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            testCase.verifyEqual(s.category, ["colocated"; "colocated"; "free_space"; "free_space"; ...
                "itm"; "itm"; "itm"; "itm"; "itm"]);
        end

        function cositeSettingUsedWhenPresent(testCase)
            % cosite_distance_km = 150: rows 3-6 (0.5 and 100 km) become
            % cosited; rows 7-9 (100 km is row 7 too) -> 100 km < 150 also
            % cosited; 300 km stays itm.
            cfg.settings = struct(fspl_below_km=1, cosite_distance_km=150);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            testCase.verifyEqual(s.category, ["colocated"; "colocated"; "cosited"; "cosited"; ...
                "cosited"; "cosited"; "cosited"; "itm"; "itm"]);
        end

        function colocatedNeedsSameLocation(testCase)
            % Red team RT-15 guard: same site and type but 0.5 km apart is a
            % free-space pair, not colocated.
            s = testCase.screen;
            s.distance_km(1) = 0.5;
            cfg.settings = struct(fspl_below_km=1);
            out = classify_pairs_rev1([], s, testCase.radars, cfg);
            testCase.verifyEqual(out.category(1), "free_space");
        end

        function zeroDistanceWithoutColocationErrors(testCase)
            % Two different radar types at the same point with no cosite
            % setting: free-space loss at 0 km is -Inf, so stop.
            s = testCase.screen;
            s.distance_km(3) = 0;
            cfg.settings = struct(fspl_below_km=1);
            testCase.verifyError(@() classify_pairs_rev1([], s, testCase.radars, cfg), "retune:zeroDistance");
        end

        function stageHash(testCase)
            a = stage_hash_rev1(struct(x=1, y="a"), table([1; 2]));
            b = stage_hash_rev1(struct(x=1, y="a"), table([1; 2]));
            c = stage_hash_rev1(struct(x=1, y="a"), table([1; 3]));
            testCase.verifyEqual(a, b);
            testCase.verifyNotEqual(a, c);
            testCase.verifyEqual(strlength(a), 64);
        end

        function piecesItmOnlyAndStates(testCase)
            % itm rows 5-9. Inside the screen: 5, 6. Dropped rows 7 (290 - 250
            % = 40 dB) and 8 (10 dB) are within the 50 dB margin; row 9 (80 dB)
            % is not. States CA and NV drop rows 8 and 9 (AZ). Kept: 5, 6, 7.
            % Receivers: row 5 rx S4; row 6 rx S1; row 7 rx S3 -> 3 pieces.
            cfg.settings = struct(fspl_below_km=1);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            [pieces, map] = build_rx_pieces_rev1([], s, testCase.radars, states=["CA", "NV"], dropped_margin_db=50);
            testCase.verifyEqual(sort(map.screen_row), [5; 6; 7]);
            testCase.verifyEqual(height(pieces), 3);
            testCase.verifyEqual(map.dropped_check(map.screen_row == 7), true);
            testCase.verifyEqual(sum(pieces.n_tx), 3);
        end

        function piecesShareReceiverKey(testCase)
            % Two transmitters (S4 at 100 km and S5 at 300 km) to receiver S1
            % make one piece with 2 transmitters (no state filter, margin 100).
            cfg.settings = struct(fspl_below_km=1);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            [pieces, map] = build_rx_pieces_rev1([], s, testCase.radars, dropped_margin_db=100);
            k = map.piece(map.screen_row == 6);
            testCase.verifyEqual(map.piece(map.screen_row == 8), k);
            testCase.verifyEqual(pieces.n_tx(k), 2);
        end

        function runComputesOnceAndCollects(testCase)
            % fake loss = 100 + h_tx + 2 h_rx. Row 5: S1 (20 m) -> S4 (15 m)
            % = 150; row 6: S4 (15) -> S1 (20) = 155; row 7: S4 -> S3 (30) =
            % 175.
            cfg.settings = struct(fspl_below_km=1);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            [pieces, map] = build_rx_pieces_rev1([], s, testCase.radars, states=["CA", "NV"], dropped_margin_db=50);
            sig = struct(f_mhz=2700, tag="test");
            info = run_rx_pieces_rev1([], pieces, sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEqual(sum(info.n_computed), 3);
            info2 = run_rx_pieces_rev1([], pieces, sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEqual(sum(info2.n_computed), 0);
            r = collect_rx_pieces_pathloss_rev1([], pieces, map, sig, testCase.folder);
            [~, o] = sort(r.screen_row);
            testCase.verifyEqual(r.pathloss_db(o), [150; 155; 175]);
            testCase.verifyEqual(height(dir(fullfile(testCase.folder, "**", "rx_*.mat"))), 3);
        end

        function collectKeepsAColumnPerReliability(testCase)
            % sig.reliability = [10 50] gives two path loss columns per
            % pair: rows 5-7 of runComputesOnceAndCollects plus 10 and 50.
            cfg.settings = struct(fspl_below_km=1);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            [pieces, map] = build_rx_pieces_rev1([], s, testCase.radars, states=["CA", "NV"], dropped_margin_db=50);
            sig = struct(f_mhz=2700, reliability=[10 50], tag="test");
            run_rx_pieces_rev1([], pieces, sig, testCase.folder, compute_fn=@(t, r) fake_loss_rel_rev1(t, r, sig.reliability));
            r = collect_rx_pieces_pathloss_rev1([], pieces, map, sig, testCase.folder);
            [~, o] = sort(r.screen_row);
            testCase.verifyEqual(r.pathloss_db(o, :), [150 155 175]' + [10 50]);
        end

        function collectStopsWhenAPieceIsMissing(testCase)
            cfg.settings = struct(fspl_below_km=1);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            [pieces, map] = build_rx_pieces_rev1([], s, testCase.radars, states=["CA", "NV"], dropped_margin_db=50);
            sig = struct(f_mhz=2700, tag="test");
            run_rx_pieces_rev1([], pieces(1:2, :), sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyError(@() collect_rx_pieces_pathloss_rev1([], pieces, map, sig, testCase.folder), ...
                "retune:pieceIncomplete");
        end

        function claimedPieceIsSkipped(testCase)
            % A claim held by another server (fresh) makes this server skip
            % the piece; an expired claim is taken over.
            cfg.settings = struct(fspl_below_km=1);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            pieces = build_rx_pieces_rev1([], s, testCase.radars, states=["CA", "NV"], dropped_margin_db=50);
            sig = struct(f_mhz=2700, tag="test");
            claims = fullfile(testCase.folder, "claims");
            mkdir(claims);
            writelines("other", fullfile(claims, piece_file_key_rev1(pieces.rx_key(1)) + ".claim"));
            info = run_rx_pieces_rev1([], pieces, sig, testCase.folder, compute_fn=@fake_loss_rev1, ...
                claim_dir=claims, claim_timeout_s=3600);
            testCase.verifyEqual(sum(info.status == "claimed_elsewhere"), 1);
            info2 = run_rx_pieces_rev1([], pieces, sig, testCase.folder, compute_fn=@fake_loss_rev1, ...
                claim_dir=claims, claim_timeout_s=0);
            testCase.verifyEqual(sum(info2.status == "claimed_elsewhere"), 0);
            testCase.verifyEmpty(dir(fullfile(claims, "*.claim")));
        end

        function twoServersShareOneFolder(testCase)
            % Two servers (two pool workers) run the same pieces on one
            % folder with claims. Each of the 3 paths is computed exactly
            % once in total, every piece is collected, and no claim file is
            % left. Filtered, not passed, without a pool.
            testCase.assumeTrue(canUseParallelPool, "No parallel pool available");
            pool = gcp;
            here = fileparts(mfilename("fullpath"));
            parfevalOnAll(pool, @addpath, 0, fullfile(here, "..", "src"));
            parfevalOnAll(pool, @addpath, 0, here);
            cfg.settings = struct(fspl_below_km=1);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            [pieces, map] = build_rx_pieces_rev1([], s, testCase.radars, states=["CA", "NV"], dropped_margin_db=50);
            sig = struct(f_mhz=2700, tag="test");
            claims = fullfile(testCase.folder, "claims");
            f1 = parfeval(pool, @run_rx_pieces_rev1, 1, [], pieces, sig, testCase.folder, ...
                "compute_fn", @fake_loss_rev1, "claim_dir", claims);
            f2 = parfeval(pool, @run_rx_pieces_rev1, 1, [], pieces, sig, testCase.folder, ...
                "compute_fn", @fake_loss_rev1, "claim_dir", claims);
            i1 = fetchOutputs(f1);
            i2 = fetchOutputs(f2);
            % A piece claimed by the other server may be left undone by
            % this one; a rerun picks it up. Total computed must be 3.
            info3 = run_rx_pieces_rev1([], pieces, sig, testCase.folder, compute_fn=@fake_loss_rev1);
            testCase.verifyEqual(sum(i1.n_computed) + sum(i2.n_computed) + sum(info3.n_computed), 3);
            r = collect_rx_pieces_pathloss_rev1([], pieces, map, sig, testCase.folder);
            testCase.verifyEqual(sort(r.pathloss_db), [150; 155; 175]);
            testCase.verifyEmpty(dir(fullfile(claims, "*.claim")));
            testCase.verifyEmpty(dir(fullfile(testCase.folder, "**", "*.part*")));
        end

        function parallelEqualsSerial(testCase)
            testCase.assumeTrue(canUseParallelPool, "No parallel pool available");
            pool = gcp;
            here = fileparts(mfilename("fullpath"));
            parfevalOnAll(pool, @addpath, 0, fullfile(here, "..", "src"));
            parfevalOnAll(pool, @addpath, 0, here);
            cfg.settings = struct(fspl_below_km=1);
            s = classify_pairs_rev1([], testCase.screen, testCase.radars, cfg);
            [pieces, map] = build_rx_pieces_rev1([], s, testCase.radars, states=["CA", "NV"], dropped_margin_db=50);
            sig = struct(f_mhz=2700, tag="test");
            run_rx_pieces_rev1([], pieces, sig, fullfile(testCase.folder, "par"), compute_fn=@fake_loss_rev1, parallel=true);
            run_rx_pieces_rev1([], pieces, sig, fullfile(testCase.folder, "ser"), compute_fn=@fake_loss_rev1);
            a = collect_rx_pieces_pathloss_rev1([], pieces, map, sig, fullfile(testCase.folder, "par"));
            b = collect_rx_pieces_pathloss_rev1([], pieces, map, sig, fullfile(testCase.folder, "ser"));
            testCase.verifyEqual(a, b);
        end

        function droppedPairCheck(testCase)
            % A dropped pair with terrain loss 240 dB < RPL 250 dB stops the
            % run; at 260 dB it passes with a smallest margin of 10 dB.
            t = table([false; true], [250; 250], [240; 100], [true; false], ...
                VariableNames=["within_se", "rpl_db", "pathloss_db", "dropped_check"]);
            testCase.verifyError(@() check_dropped_pairs_rev1([], t), "retune:screenMissed");
            t.pathloss_db(1) = 260;
            m = check_dropped_pairs_rev1([], t);
            testCase.verifyEqual(m, 10);
        end
    end
end
