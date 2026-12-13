# matlab_retuning_linkbudget

Generic MATLAB code for the radar retuning link budget: turn cleaned
Government Master File (GMF) records into a radar table, apply site rules,
and read and check the link budget input files. This repo is public. **It
holds no GMF data and no study inputs or outputs**; tests use made-up
records and made-up fixture files.

## Where things live

| Repo | Holds |
| --- | --- |
| `matlab_retuning_linkbudget` (this repo, public) | Generic link budget code and tests |
| [matlab_gmf_functions](https://github.com/nicklasorte/matlab_gmf_functions) (public) | Generic GMF reading, cleaning, and system naming |
| `general_retuning` (private) | Study inputs (parameter tables, equipment map, exclusion and shared-location lists), run scripts, and outputs in `data/` |

Run the study from `general_retuning`. Its setup function pulls this repo
and `matlab_gmf_functions` at pinned commits.

## Functions

### Step 1: clean GMF to a radar table

| Function | What it does |
| --- | --- |
| `run_inventory_rev1` | Runs step 1: read, clean, name, select, build the record and site tables, apply site rules, write CSVs |
| `select_radars_rev1` | Keeps records whose service, agency, and system name match an equipment map; errors on exclusion serials that match nothing; counts named radars outside the filter |
| `build_radar_table_rev1` | One row per GMF record: unrounded location, height, frequency, site ID, location key |
| `apply_site_rules_rev1` | One-frequency rule (drop standby, keep the first record in GMF order) and one site per location key, with shared-location exemptions |
| `build_radar_sites_rev1` | One row per site |
| `plot_radar_sites_conus_rev1` | Map of the sites in the lower 48 states, one marker per radar type, saved as PNG or PDF (offline; Mapping Toolbox) |
| `lb_log_rev1` | Progress messages |

### Step 2: link budget inputs

| Function | What it does |
| --- | --- |
| `load_link_budget_config_rev1` | Reads and checks the five input CSVs (radar systems, emission masks, selectivity curves, pair inputs, run settings) |

`config/output_schema_rev1.csv` defines the link budget output columns.
`config/gmf_exclusions_template_rev1.csv` and
`config/gmf_shared_locations_template_rev1.csv` are empty templates for the
lists the analysis repo keeps.

## Use on its own

You need MATLAB R2025b and access to GitHub.

```matlab
addpath("path/to/matlab_retuning_linkbudget")
setup_linkbudget_rev1        % pulls matlab_gmf_functions into external/
[radars, sites, out_csv] = run_inventory_rev1([], "gmf_pull.xlsx", ...
    "gmf_equipment_map_rev1.csv", "path/to/your/data/folder");
```

Write outputs to a folder git ignores: they hold GMF data.

`setup_linkbudget_rev1` reads `config/dependencies_rev1.csv`, clones each
repo listed there into `external/` the first time, holds it at the pinned
commit, and adds it to the path. It uses MATLAB's built-in git functions,
so you don't run git yourself.

## Test

```matlab
results = runtests("tests")
```

The tests pull `matlab_gmf_functions` on first run. Fixture inputs are in
`tests/fixtures/config/` and hold made-up values.
