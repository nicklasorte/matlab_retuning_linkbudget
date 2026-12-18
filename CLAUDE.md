# CLAUDE.md — matlab_retuning_linkbudget

Generic MATLAB code for the radar retuning link budget. **Public repo.**

## Hard rules

- **No GMF data.** No pulls, extracts, real serials, exclusion lists,
  location keys from real records, or outputs. `.gitignore` blocks `data/`,
  `.xlsx`, `.xls`, `.mat`, and `external/`; don't force-add them.
- **No study inputs or pre-decisional material.** Parameter tables from
  working papers, study decisions, and real-data results aren't kept
  here. Tests use made-up records
  (`matlab_gmf_functions/tests/make_synthetic_gmf_rev1.m`) and made-up
  fixture files (`tests/fixtures/config/`).
- No credentials or API keys.
- **Don't mention private repos** by name, link, or file path in code,
  comments, docs, or commit messages (Nick, December 14, 2026).
- Generic GMF code goes in `matlab_gmf_functions`, not here.

## MATLAB rules

- **Maps (Nick, December 18, 2026: "Don't use plot google map any more. Use the geo plot. Look in the bugsplat repo for how I do it"):** draw maps with `geoplot` (points and lines), `geoplot(geopolyshape(...))` (areas) or `geoscatter`, then `legend`, `geobasemap streets-light` and `saveas` or `exportgraphics`, as the public Generic_Bugsplat repo does (`plot_multi_radial_zones_reli_geoplot_rev5.m`). Never call `plot_google_map`, and never copy it or an API key into a repo.
- MATLAB R2025b. Built-in first; a custom block carries a one-line comment
  naming the built-ins considered.
- `app` is the first argument; `[]` for headless runs.
- `arguments` blocks, `snake_case`, version-suffixed files, `error()` with
  an identifier. Don't edit a superseded revision.
- Dependencies are listed in `config/dependencies_rev1.csv` with a pinned
  commit; `setup_linkbudget_rev1` pulls them.
- Every function has tests in `tests/`. Run `runtests("tests")` and
  `checkcode` on changed files before each commit.

## Git

- Work on a branch, then merge finished work to `main` and push without
  asking (Nick, December 14, 2026: "Merge to main always").
