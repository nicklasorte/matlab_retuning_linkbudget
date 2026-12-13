function info = setup_linkbudget_rev1(opts)
%setup_linkbudget_rev1  Pull the GitHub repos this repo needs and set the path.
%
%   info = setup_linkbudget_rev1() reads config/dependencies_rev1.csv, and for
%   each repo listed there:
%     1. clones it into external/<name> if it isn't there yet,
%     2. puts it on the pinned commit in the ref column (fetching first if
%        the commit isn't local), on a local branch named pin_<ref>,
%     3. adds its listed folders to the MATLAB path.
%   It then adds this repo's src folder. Run it once per MATLAB session.
%   It needs internet access to GitHub the first time.
%
%   info is a table: name, ref, commit, folder, action (cloned, pinned, or
%   ready).
%
%   Name-value options:
%     add_paths  true (default) adds folders to the path; false only makes
%                sure the repos are present and pinned (tests use this and
%                add paths with PathFixture)
%
%   In a deployed (compiled) app it does nothing: files are packaged.
%
%   Errors: linkbudget:dependency when a clone fails after 3 tries, when a
%   repo folder has uncommitted changes and needs a new commit, or when
%   the pinned commit can't be reached.
%
%   Built-ins: gitclone, gitrepo, fetch, createBranch, switchBranch
%   (MATLAB source control API; no system() calls to git).

arguments
    opts.add_paths (1,1) logical = true
end

info = table();
if isdeployed
    return
end

root = fileparts(mfilename("fullpath"));
deps_file = fullfile(root, "config", "dependencies_rev1.csv");
o = detectImportOptions(deps_file, Delimiter=",", TextType="string", VariableNamingRule="preserve");
o.VariableNamesLine = 1;
o.DataLines = [2 Inf];
o = setvartype(o, o.VariableNames, "string");
deps = readtable(deps_file, o);

n = height(deps);
info = table(deps.name, deps.ref, strings(n, 1), strings(n, 1), strings(n, 1), ...
    VariableNames=["name", "ref", "commit", "folder", "action"]);
ext = fullfile(root, "external");
if ~isfolder(ext)
    mkdir(ext);
end

for k = 1:n
    folder = fullfile(ext, deps.name(k));
    ref = deps.ref(k);
    action = "ready";
    if ~isfolder(fullfile(folder, ".git"))
        fprintf("Cloning %s into %s\n", deps.url(k), folder);
        r = clone_with_retry(deps.url(k), folder);
        action = "cloned";
    else
        r = gitrepo(folder);
    end
    if ~startsWith(r.LastCommit.ID, ref)
        if ~isempty(r.ModifiedFiles)
            error("linkbudget:dependency", ...
                "%s has uncommitted changes; can't move it to %s. Commit or discard them first.", folder, ref);
        end
        % MATLAB's git API has no branch list or commit checkout: switch to
        % pin_<ref> if it exists, else create it at the pinned commit
        % (fetching first if the commit isn't local).
        pin = "pin_" + ref;
        try
            switchBranch(r, pin);
        catch
            try
                createBranch(r, pin, StartPoint=ref);
            catch
                fetch(r);
                createBranch(r, pin, StartPoint=ref);
            end
            switchBranch(r, pin);
        end
        r = gitrepo(folder);
        if action == "ready"
            action = "pinned";
        end
    end
    if ~startsWith(r.LastCommit.ID, ref)
        error("linkbudget:dependency", "%s is at %s, not the pinned %s.", deps.name(k), ...
            extractBefore(r.LastCommit.ID, 8), ref);
    end
    info.commit(k) = extractBefore(r.LastCommit.ID, 8);
    info.folder(k) = folder;
    info.action(k) = action;
    if opts.add_paths
        for p = split(deps.paths(k), ";")'
            addpath(fullfile(folder, p));
        end
    end
end

if opts.add_paths
    addpath(fullfile(root, "src"));
end
for k = 1:n
    fprintf("%-22s %s  %s\n", info.name(k), info.commit(k), info.action(k));
end
end

function r = clone_with_retry(url, folder)
% Bounded retry: a network hiccup shouldn't hang a run.
n_try = 3;
for t = 1:n_try
    try
        r = gitclone(url, folder);
        return
    catch e
        if isfolder(folder)
            rmdir(folder, "s");
        end
        if t == n_try
            error("linkbudget:dependency", "Couldn't clone %s after %d tries: %s", url, n_try, e.message);
        end
        pause(2*t);
    end
end
end
