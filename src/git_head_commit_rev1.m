function c = git_head_commit_rev1(repo_dir)
%git_head_commit_rev1  Checked-out commit of a repo, read from its .git files.
%
%   c = git_head_commit_rev1(repo_dir) reads .git/HEAD and the branch ref
%   (refs/heads/<branch> or packed-refs) and returns the full commit ID, or
%   "unknown" when repo_dir isn't a git checkout. It starts no git process
%   (git through system() hangs MATLAB on Nick's Mac).
%
%   Built-ins: fileread, readlines, startsWith, extractAfter.

arguments
    repo_dir (1, 1) string
end
c = "unknown";
head = fullfile(repo_dir, ".git", "HEAD");
if ~isfile(head)
    return
end
h = strtrim(string(fileread(head)));
if ~startsWith(h, "ref: ")
    c = h;                      % detached head holds the commit itself
    return
end
ref = extractAfter(h, "ref: ");
f = fullfile(repo_dir, ".git", ref);
if isfile(f)
    c = strtrim(string(fileread(f)));
    return
end
packed = fullfile(repo_dir, ".git", "packed-refs");
if isfile(packed)
    L = readlines(packed);
    m = L(endsWith(L, " " + ref));
    if ~isempty(m)
        c = extractBefore(m(1), " ");
    end
end
end
