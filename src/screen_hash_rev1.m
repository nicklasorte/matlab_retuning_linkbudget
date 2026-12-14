function h = screen_hash_rev1(radars, cfg, deps)
%screen_hash_rev1  Hash of every input to the smooth-earth screen and its pairs.
%
%   h = screen_hash_rev1(radars, cfg, deps) hashes the radar records, the
%   radar systems, the pair inputs (I/N criterion and percentile), the run
%   settings, and the dependency names and pinned commits. The screen
%   stage records it; later stages recompute it and stop on a mismatch
%   (check_stage_inputs_rev1). One recipe for every stage.
%
%   Built-ins: stage_hash_rev1 (jsonencode and SHA-256).

arguments
    radars table
    cfg struct
    deps table
end
h = stage_hash_rev1(radars, cfg.systems, cfg.pairs, cfg.settings, deps(:, ["name", "ref"]));
end
