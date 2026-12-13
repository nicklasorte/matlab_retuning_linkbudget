classdef test_plot_radar_sites_conus_rev1 < matlab.unittest.TestCase
    %TEST_PLOT_RADAR_SITES_CONUS_REV1 Tests for the lower-48 site map on made-up sites.

    properties
        tmp
    end

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (TestMethodSetup)
        function make_tmp(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.tmp = string(f.Folder);
        end
    end

    methods (Test)
        function drawsLower48Only(testCase)
            % 4 made-up sites: 2 in the lower 48, 1 in AK, 1 in HI.
            s = table([38; 35; 61; 21], [-77; -97; -150; -158], ["ASR-9"; "WSR-88D"; "ASR-11"; "ASR-9"], ...
                ["VA"; "OK"; "AK"; "HI"], VariableNames=["lat_deg", "lon_deg", "radar_type", "state"]);
            f = fullfile(testCase.tmp, "map.png");
            info = plot_radar_sites_conus_rev1([], s, f);
            testCase.verifyTrue(isfile(f));
            testCase.verifyEqual([info.n_sites, info.n_plotted, info.n_outside], [4 2 2]);
            testCase.verifyEqual(info.counts.radar_type, ["ASR-9"; "WSR-88D"]);
            testCase.verifyEqual(info.counts.n_sites, [1; 1]);
            im = imfinfo(f);
            testCase.verifyGreaterThan(im.Width, 500);
        end

        function outsideBoxNotDrawn(testCase)
            % A record coded with a lower-48 state but a location outside the box.
            s = table([38; 10], [-77; -77], ["ASR-9"; "ASR-9"], ["VA"; "VA"], ...
                VariableNames=["lat_deg", "lon_deg", "radar_type", "state"]);
            info = plot_radar_sites_conus_rev1([], s, fullfile(testCase.tmp, "m.png"));
            testCase.verifyEqual(info.n_plotted, 1);
        end

        function missingColumnErrors(testCase)
            s = table(38, -77, VariableNames=["lat_deg", "lon_deg"]);
            testCase.verifyError(@() plot_radar_sites_conus_rev1([], s, fullfile(testCase.tmp, "x.png")), ...
                "retune:siteMap");
        end
    end
end
