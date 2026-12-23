# NCDTL-1 Task 03 Submission Manifest (`task03-submission`)

- **Project**: `orbital_simulation_dashboard` (NCGSA CubeSat Digital Twin Laboratory — Tasks 01, 02 & 03)
- **Branch**: `task03` (branched from `main` after `task02-submission`)
- **Final Tag**: `task03-submission` (points to the submission manifest commit on `task03`; not merged into `main`)
- **Code, Tests, Docs & Telemetry Bundle Commit**: `2a7aab485f1aaa313d2ec9aa89088c0a870e1754` (`2a7aab4`)
  *(Git commit hashes depend on the commit tree, so `SUBMISSION03.md` records the immutable `2a7aab4` code/data commit above, while this manifest commit carries `task03-submission`.)*

---

## Contents of `docs/submission_task03/`

- `SUBMISSION03.md` — this submission manifest
- `scn01_telemetry.csv`, `scn02_telemetry.csv`, `scn03_telemetry.csv`, `scn04_telemetry.csv` — fixed-precision 1 s coupled telemetry traces (`11,401` / `61` / `3,801` / `901` rows)
- `scn01_events.csv`, `scn02_events.csv`, `scn03_events.csv`, `scn04_events.csv` — OBSW command & guard event logs (`ACK` / `NACK` / `AUTO` / `FAULT`)
- `bus_config.json` — baseline bus configuration JSON including all `BusParameters.catalog` entries with `V / A / D / TBD` tags
- `vt_results.csv` — automated Verification Matrix results CSV (`EPS`, `THM`, `ADC`, `COUPLED-1S`, `DTL`, `GUI`)
- `parameters.md` — generated parameter catalog (`35` tagged entries)
- `bus_model_equations.md` — mathematical formulation, units, initial conditions & `ADC-004` sub-step solver convergence documentation
- `vt_matrix.md` — Verification Matrix & `SCN-01..SCN-04` measured summaries
- `bus_verification.ipynb` — executed Jupyter verification notebook (independently recomputes solar faces, EPS energy ledger, two-node thermal, quaternion kinematics, wheel saturation & `0.001 s` PD slew with `numpy`, plus `SCN-01` plots; master copy at `docs/submission/bus_verification.ipynb`)
- `issue_register.csv` — combined engineering risk register (seeded `ISS-01..ISS-22` covering Task 02 & Task 03 open assumptions/TBDs)
- `requirements.txt` — exact `pip freeze` pinned dependencies for the verification notebook (`docs/submission/requirements.txt`)

---

## Verification & Open Disclosures Summary

- **`flutter analyze`**: `0` issues
- **`flutter test`**: `84` passed, `0` failed, `1` skipped (`TODO(M4)` `vis-comp-C09` in `test/ui/assembly_3d_widget_test.dart`, also logged as `TEST-ISS-01`)
- **Unknown / TBD items remain explicit (`null`, never zeroed)**: Battery & ADCS temperature limits (`TBD`, never flagged), OBSW pointing-fault threshold (`TBD`), `C08` mass/envelope/power (`unresolved`), `C03` `22.5` vs `28.8 Wh` capacity (`provisional`).
- **Regression preservation**: Task 01 Astropy acceptance (`EOP=0` & `EOP!=0`) and Task 02 benchmarks (`1193.5 g`, `-23.5 g` deficit) continue passing without tolerance relaxation.
