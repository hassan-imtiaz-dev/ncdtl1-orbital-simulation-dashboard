# NCDTL-1 Task 02 Submission Summary

- **Project**: `orbital_simulation_dashboard` (NCGSA CubeSat Digital Twin Laboratory — Tasks 01 & 02)
- **Branch**: `task02` (branched from `task01-submission` on `main`)
- **Final Tag**: `task02-submission` (points to the final submission commit on `task02`)
- **Code, Tests & Export Bundle Commit**: `d0a8a167b95ba0bb8dc66bd33ba09f97b853ba13` (`d0a8a16`, supersedes `c912ecc`)
  *(Note: Git commit hashes are computed over the commit tree, so `SUBMISSION.md` records the immutable `d0a8a16` code/data commit above, while the `SUBMISSION.md` commit itself carries the immutable tag `task02-submission`.)*

---

## Contents of `docs/submission/`

- `SUBMISSION.md` — this manifest
- `architecture.md`, `icd.md`, `assumptions.md`, `demo_checklist.md`
- `ncdtl1_bom.csv` — exported Bill of Materials CSV (`1193.5 g` known, `-23.5 g` deficit, `INCOMPLETE`)
- `ncdtl1_spacecraft_config.json` — baseline spacecraft configuration & summary JSON
- `ncdtl1_budgets.csv` — live Mass, Volume, Power, Data, and RF budgets CSV with warnings
- `ncdtl1_issue_register.csv` — combined 19 open engineering issues (12 seeded + 7 auto-generated from 3D fit checks and the 1 skipped widget test)
- `components/` — JSON library (`C01.json..C11.json`, `AUX_harness.json`, `component_schema.json`, `manifest.json`)
- `orbit_results/` — Python optimizer outputs (`candidates_ranked.csv`, `refined_ranked.csv`, `target_grid.csv`, `baseline_target_gaps.csv`, `best_target_gaps.csv`, `baseline_ist_contacts.csv`, `best_ist_contacts.csv`, `sensitivity.csv`, `baseline.json`, `best.json`, `settings.json`, `pakistan_boundary.json`, `evaluated_ist_contacts.csv`)

---

## Measured Benchmark Verification Summary (`test/task02_report_test.dart`)

| Benchmark | Measured | Target / Tolerance | Status |
|---|---|---|---|
| Known Mass | `1193.5 g` | `1193.5 ± 0.1 g` | `INCOMPLETE + DEFICIT` (`C08` null, `C05` derived) |
| Mass Balance (10% reserve) | `-23.5 g` | `-23.5 g` | `INCOMPLETE + DEFICIT` |
| Changed Config (Wheels 3→4→3) | `1253.5 g` (`+60 g`) → `1193.5 g` | `±60.0 g` / wheel & reset | `PASS` |
| Volume Envelope Fill | `625,837.65 mm³` (`55.14%`) | `~625,838 mm³` (`55.1%`) | `INCOMPLETE` (`C04` t, `C08`, `AUX` null) |
| Power Fixture (`L02 s25`) | `-0.2368 Wh/orbit` | `-0.237 Wh (±1%)` | `INCOMPLETE + DEFICIT` (not propagated) |
| Power T01 Orbit Mode | `+0.2681 Wh/orbit` | `~+0.27 Wh` (`T=94.677 min`) | `INCOMPLETE` (only `C05=0.4 W` known) |
| Data Budget | `1,228,800 B` / `216,000 B` (`6` pass-eq) | `1,228,800 B`, `216,000 B`, `6` | `WARNING` |
| RF Link Budget | `145.25 dB` FSPL / `5.75 dB` margin | `145.25 dB` / `5.75 ± 0.1 dB` | `WARNING (ASSUMED - replace with D05-C)` |
| Task 01 Astropy (`EOP=0`) | `TEME/ITRS <= 0.00087 m`, `AOS/LOS <= 0.0024 s`, `Eclipse <= 0.0013 s` | `10 m`, `1.0 s`, `1.0 s` | `PASS` |
| Task 01 Astropy (`EOP!=0`) | `ITRS <= 0.339 m`, `Range <= 0.252 m`, `Az/El <= 0.000018°` | `10 m`, `10 m`, `0.01°` | `PASS` |
| Optimizer (`REF-2037`) | `87.18 hr` worst gap (`+27.30%` vs baseline `119.91 hr`), `100%` POV (`90/90`) | `min worst gap`, `>= 2 passes/d` (`3.667/d`), `>= 216 kB/d` (`1,088,175 B/d`) | `FEASIBLE` (grid search; narrow optimum) |
