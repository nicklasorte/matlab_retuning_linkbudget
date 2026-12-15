# Red team review: link budget changes since December 14, 2026

- **Date:** 2026-12-15
- **Target:** `matlab_retuning_linkbudget@f7aceda`, commits `fcdda6c` to
  `f7aceda` (24 commits)
- **Reviewer:** independent agent (didn't write the code; same model family
  as the drafter, so a human review is still needed)
- **Verdict:** ship with fixes
- **Prior review:** none for this range

## Summary

No numeric result changed. Adding progress reporting and `fast_compose_rev1`
left every output bit-for-bit equal to the code before the range, serial and
parallel, and `promote_screen_misses_rev1` flags exactly the pairs it should.
The problems are test gaps: four of ten mutants survived, including removal of
the FDR curve sort in `required_separation_rev1`, which changes the required
separation for 1,257 of 3,000 synthetic pairs when curve rows arrive unsorted.

## Findings

### RT-01: Tests don't catch removal of the per-type-pair FDR curve sort (minor) — CONFIRMED

- **Location:** `src/required_separation_rev1.m:146`
  (`c = sortrows(curves(ci == j & curves.delta_f_mhz >= 1, :), "delta_f_mhz");`),
  `tests/test_required_separation_rev1.m`
- **Evidence:** Mutant M7 drops `sortrows`. All 16 tests in
  `test_required_separation_rev1` pass. On 3,000 synthetic pairs with the
  fixture config and shuffled curve rows, the mutant gives a different
  `delta_f_required_mhz` for 1,257 pairs; the real code gives identical
  results for sorted and shuffled curves.
- **Failure scenario:** A later edit drops or breaks the sort. The test
  fixture's curve is already sorted, so the suite stays green. Any caller that
  passes curves out of order, for example after a join or `unique`, gets
  wrong required separations.
- **Suggested fix:** Add a test that passes the fixture curve with its rows
  reversed and expects the same rows and evaluated table.
- **Failing test:** none committed. The mutant run is in "Checks run".

### RT-02: Promotion tests miss the strict inequality and the within_se condition (minor) — CONFIRMED

- **Location:** `src/promote_screen_misses_rev1.m:18`,
  `tests/test_promote_screen_misses_rev1.m`
- **Evidence:** Mutant M3 (`<` to `<=`) and mutant M4 (drop
  `~logical(t.within_se)`) both pass all 3 tests. No test row has
  `pathloss_db == rpl_db`, and no row has `within_se` and `dropped_check`
  both true.
- **Failure scenario:** A pair whose terrain loss equals its required path
  loss would be promoted under `<=`. A table where an inside pair is also
  marked `dropped_check` would get `screen_promoted = true` for a pair that
  was never dropped. `build_rx_pieces_rev1` makes `dropped_check` imply
  `~within_se` today, so M4 is harmless there, but the function takes any
  table.
- **Suggested fix:** Add one row with equal losses (expect not promoted) and
  one row with `within_se = 1` and `dropped_check = true` (expect
  `screen_promoted = false`).
- **Failing test:** none committed.

### RT-03: A second call to promote_screen_misses_rev1 erases screen_promoted (minor) — CONFIRMED

- **Location:** `src/promote_screen_misses_rev1.m:20-22`
- **Evidence:** On 5,000 synthetic rows, the first call flags 845 pairs. A
  second call on its output returns `n = 0` and `screen_promoted` all false,
  because the promoted pairs now have `within_se = 1`.
- **Failure scenario:** A rerun that starts from a saved table that has
  already been promoted, or a pipeline that calls the step twice, loses the
  record of which pairs joined through the terrain check. The output CSV
  then shows them as ordinary inside-screen pairs.
- **Suggested fix:** Keep an existing `screen_promoted` value
  (`t.screen_promoted = miss | existing`), or error when the column is
  already present.
- **Failing test:** none committed.

### RT-04: fast_compose_rev1 scrambles rows silently when the column count doesn't match the format (minor) — CONFIRMED

- **Location:** `src/fast_compose_rev1.m:20-21`
- **Evidence:** With `fmt = "%g,%g,%g"`, the input `[1 2; 3 4; 5 6]` returns
  `["1,2,3"; "4,5,6"]` (2 rows from 3), and `[1 2 3 4; 5 6 7 8]` returns
  `["1,2,3"; "4,5,6"]`. `compose` errors on the first case ("Format must have
  enough conversion operators") and keeps each row separate on the second.
- **Failure scenario:** Today's callers are safe:
  `pathloss_cache_rev1` validates `tx` and `rx` as N-by-3, and
  `build_rx_pieces_rev1` builds 3 columns. A future caller with an extra
  column gets cache keys that mix rows, which can join the wrong path loss to
  a pair without an error.
- **Suggested fix:** Error with a `retune:` identifier when `size(M, 2)`
  differs from the number of conversions in `fmt`, and add a test.
- **Failing test:** none committed.

### RT-05: The parfor remainder step in smooth_earth_screen_rev1 is untested (minor) — CONFIRMED

- **Location:** `src/smooth_earth_screen_rev1.m:121` and `:149`
  (`prog.step(numel(idx) - blk*floor(numel(idx)/blk));`)
- **Evidence:** Mutant M9 replaces the line at 121 with `prog.step(0)`. All
  12 tests in `test_step2_pairs_se_rev1` pass, because they run serial.
  When the count falls short, `finish()` waits its full limit: 5.15 s
  measured for 9 of 10 steps. The final log line then reports fewer items
  than the loop ran.
- **Failure scenario:** A wrong remainder adds 5 s to each screen call and
  writes a progress line that undercounts. No numeric result changes.
- **Suggested fix:** Have `finish()` log or warn when `done ~= n_total`
  after the wait, and test that count in one parallel screen run.
- **Failing test:** none committed.

### RT-06: Public comments describe real-data facts (minor) — PLAUSIBLE (needs the maintainer's call)

- **Location:** `src/fast_compose_rev1.m:8-9`, `src/build_rx_pieces_rev1.m:38-39`,
  and the comment in `samePointOtherCityIsOneSite` in
  `tests/test_build_radar_table_rev1.m`.
- **Evidence:** `grep` of the range diff. These lines hold no serials,
  coordinates, or credentials. They do state a pair count from a study run
  and a filing detail of specific records in a real inventory pull. This
  review doesn't repeat them.
- **Failure scenario:** The repo rule bars real-data results and
  pre-decisional material. A reader learns the study's size and a filing
  detail of specific radars.
- **Suggested fix:** Reword to generic text, for example "about 2 ms a row
  on long inputs" and "one radar filed twice at the same point under two city
  names".
- **Failing test:** not applicable.

### RT-07: One unjustified Code Analyzer message in a changed test (minor) — CONFIRMED

- **Location:** `tests/test_promote_screen_misses_rev1.m:43`
- **Evidence:** `checkcode` on the 26 changed files returns one message:
  "Value assigned to variable might be unused." The variable `t` is used
  inside the `evalc` string, so the message is a false positive, but the repo
  rule is to fix or justify each message.
- **Suggested fix:** Add `%#ok<NASGU>` with a short reason, or call the
  function directly and capture output with `evalc` on a function handle.

## Checks run

| Check | Result |
|---|---|
| P1: `runtests("tests")` from a fresh copy (`git archive` of `f7aceda`, dependencies at their pinned commits) on MATLAB R2025b | 193 passed, 0 failed, 0 incomplete |
| P1: `checkcode` on the 26 changed `.m` files | 1 message (RT-07) |
| C1: `fast_compose_rev1` against `compose`, both formats in use (3 and 6 conversions) | 637 cases, 0 mismatches: NaN, Inf, -Inf, -0, 0, negatives, 1e300, 1e-300, 5e-324, realmax, realmin, 2^53, 2^53+2, 1e15, 1e16, rounding edges (99999.95, 9.9999995), integers, 400 random matrices with special values, empty (0 rows), and one row |
| C1: column count that doesn't match the format | Differs from `compose` (RT-04); not used by any caller |
| C2: before (`fcdda6c~1`) against after (`f7aceda`), serial, synthetic inputs (24 radars, 552 directed pairs; 3,000 separation rows over 16 type pairs; 4,000 gain pairs; 600 synchronized pairs; 24 receiver pieces) | `isequaln` true for all 15 outputs: smooth-earth screen, required separation (sorted and shuffled curves), gain and lookup, synchronized gain, pieces, map, run info, collected path loss, path loss cache |
| C2: parallel (process pool) | Screen, run info, and collected path loss: before parallel equals after parallel equals after serial |
| C2: run time, after against before (serial) | Screen 1.34 s against 1.46 s; separation 0.92 s against 1.39 s; no slowdown |
| C3: `promote_screen_misses_rev1` on 5,000 synthetic rows with NaN losses, NaN required losses, equal losses, and inside rows marked dropped | 845 flagged, 845 expected, exact match; 0 NaN rows promoted; 0 equal-loss rows; other columns unchanged; `within_se` keeps its class |
| C4: `parfor_progress_rev1` with 0 items, forced wait bar with 0 items, overcount, window closed mid-run | No errors |
| C4: `matlab -batch` session (no wait bar by default), and a forced wait bar in batch | No errors; default writes log lines only |
| C4: overhead | Create and finish: 0.13 s. Per step: 3.5 µs without a wait bar, 6.8 µs with one (1e5 steps) |
| P2: mutation check, 10 mutants, each replacement matched exactly once in the intended file | 5 caught (M1, M2, M5, M6, M10), 4 missed (M3, M4, M7, M9), 1 equivalent (M8) |
| P4: search of the range diff and commit messages for "FAA ", private repo names, `Z:\`, `P:\`, user paths, keys, and tokens | No credentials, paths, or private repo names. "FAA 0000nn" serials are the synthetic records from the public GMF functions tests. Real-data wording in RT-06 |

Mutants:

| ID | File | Change | Result |
|---|---|---|---|
| M1 | `fast_compose_rev1` | keep the trailing empty line | caught (13 tests) |
| M2 | `fast_compose_rev1` | `M.'` to `M` | caught (4 tests) |
| M3 | `promote_screen_misses_rev1` | `<` to `<=` | missed (RT-02) |
| M4 | `promote_screen_misses_rev1` | drop the `within_se` condition | missed (RT-02) |
| M5 | `promote_screen_misses_rev1` | set `within_se` to 0 | caught |
| M6 | `parfor_progress_rev1` | `done + n_add` to `done + 1` | caught (`blocksAddUp`) |
| M7 | `required_separation_rev1` | drop `sortrows` | missed (RT-01) |
| M8 | `required_separation_rev1` | `delta_f_mhz >= 1` to `>= 0` | equivalent: rows reach the search only with on-tune I/N above the criterion, so the 0 MHz point (FDR equals OTR) always fails and is never picked |
| M9 | `smooth_earth_screen_rev1` | parfor remainder `step(0)` | missed (RT-05) |
| M10 | `progress_time_text_rev1` | `sec < 60` to `sec <= 60` | caught |

## Not run

- **Compiled app (`isdeployed`).** No MATLAB Compiler build was made. A build
  would show whether `feature("ShowFigureWindows")`, `batchStartupOptionUsed`,
  and `getCurrentTask` behave in the MATLAB Runtime as they do in `-batch`.
- **Linux server.** Not available. It would show whether the default wait bar
  stays off with no display.
- **Full-size timing (a study-size key set).** Not run, to keep each MATLAB
  call under 120 s. It would confirm the speedup claimed for
  `fast_compose_rev1` and the cost of per-item `step()` in the serial
  separation loop at 3.5 µs a step.
- **Reviewer calibration with seeded errors.** Not run. This is a code-only
  review with mutation testing as the strength check.

## Refuted

3 candidate findings dropped: NaN `within_se` makes
`promote_screen_misses_rev1` error (it fails loudly, and
`check_dropped_pairs_rev1` already behaves the same way); a loop error leaves
the wait bar and DataQueue open (not reproduced); a forced wait bar in a
batch session adds about 4 s (the default turns the bar off there).
