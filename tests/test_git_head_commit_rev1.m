classdef test_git_head_commit_rev1 < matlab.unittest.TestCase
    %TEST_GIT_HEAD_COMMIT_REV1 Read a repo's checked-out commit from .git
    %   files (no git process). Made-up .git folders in a temporary folder.

    methods (TestClassSetup)
        function add_paths(testCase)
            here = fileparts(mfilename("fullpath"));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(here, "..", "src")));
        end
    end

    methods (Test)
        function branchRefFile(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            mkdir(fullfile(f, ".git", "refs", "heads"));
            writelines("ref: refs/heads/main", fullfile(f, ".git", "HEAD"));
            writelines("0123456789abcdef0123456789abcdef01234567", fullfile(f, ".git", "refs", "heads", "main"));
            testCase.verifyEqual(git_head_commit_rev1(f), "0123456789abcdef0123456789abcdef01234567");
        end

        function packedRef(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            mkdir(fullfile(f, ".git"));
            writelines("ref: refs/heads/dev", fullfile(f, ".git", "HEAD"));
            writelines(["# pack-refs with: peeled", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa refs/heads/dev"], ...
                fullfile(f, ".git", "packed-refs"));
            testCase.verifyEqual(git_head_commit_rev1(f), "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa");
        end

        function detachedHead(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            mkdir(fullfile(f, ".git"));
            writelines("bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", fullfile(f, ".git", "HEAD"));
            testCase.verifyEqual(git_head_commit_rev1(f), "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb");
        end

        function notARepo(testCase)
            f = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            testCase.verifyEqual(git_head_commit_rev1(f), "unknown");
        end
    end
end
