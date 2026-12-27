# NCDTL-1 Task 04 Submission Package (`task04`)

- **Branch**: `task04` (NOT merged into `main`)
- **Tag**: `task04-submission`
- **Flight Camera Adoption**: `XCAM C3D` (`assets/components/C3D.json`, `85.0 g`, `95x91x27 mm`, `1280x1024`, `5.3 um`, `f=9.6 mm`, `0.845 W` peak, `I2C/SPI`) adopted as active flight camera across BOM, configuration, 3D assembly, budgets, and Mission Ops; `C11 KissCAM` retained as named **`L02 Fixture`**.
- **C09 TRXVU Evidence (`ISIS-CDP-DSH-0001`)**: Datasheet lists `VHF` uplink `145.8-146 MHz` and `UHF` downlink `435-438 MHz` — tagged **`A - band option to be specified at order`** (not yet confirmed). `C10` antenna remains unverified, so `EVIDENCE` mode still blocks all 41 passes (`ISS-24`).

## Included Artifacts
- **Engineering Report PDF (C11 vs C3D trade-off, C02 cold violation + unverified mitigation, Passes 15 & 29)**: `docs/submission_task04/NCDTL1_Task04_Engineering_Report.pdf`
- **Demo Script**: `docs/submission_task04/demo_checklist_task04.md`
- **Issue Register**: `docs/issue_register.csv` (`ISS-01..ISS-33`)
- **Component Records**: `assets/components/C3D.json`, `assets/components/C11.json`, `assets/components/C09.json`, `assets/components/manifest.json`
- **14-Day (`1,209,600 s @ 1 s`) Committed Logs (`docs/submission_task04/logs/`)**:
  - `mission_ops_summary.json`
  - `evidence_passes.csv`, `evidence_captures.csv`, `evidence_thermal_violations.csv`, `evidence_telemetry_decimated.csv`, `evidence_first_original.bin`
  - `feasible_passes.csv`, `feasible_captures.csv`, `feasible_thermal_violations.csv`, `feasible_telemetry_decimated.csv`, `feasible_first_original.bin`, `feasible_first_reconstructed.bin`

## Adopted Flight Configuration vs L02 Fixture Summary
| Metric | L02 Fixture (`C11`) | Adopted Flight (`XCAM C3D`) | Notes |
|---|---:|---:|---|
| Camera Mass | `10.0 g` | `85.0 g` | `+75.0 g` |
| Known Spacecraft Mass | `1193.5 g` | `1268.5 g` | `C08` unresolved |
| Reserve Balance (`10%`) | `-23.5 g` | `-98.5 g` | `INCOMPLETE + DEFICIT` (`ISS-23`, `ISS-30`) |
| Known Volume | `625,837.65 mm3` (`55.14%`) | `846,332.65 mm3` (`74.57%`) | `C04/C08/AUX` null |
| Remaining ADCS Z-Bay | `35.65 mm` | `25.65 mm` | `8` AABB overlaps (`ISS-31`) |
| Raw Frame Size | `1,228,800 B` (`6` pass-eq) | `1,310,720 B` (`7` pass-eq) | At L02 `60%` eff |
| Peak Capture Load | TBD | `+0.845 W` (`2.675 W` peak) | `avg_w` unresolved (`ISS-32`) |

## Thermal & Ground Mount Honest Accounting
- **C02 EPS Cold Violations (`ISS-28`)**: Structure `Ts` violates `-20.0 degC` down to `-23.40 degC` (`173,089 s` across `210` episodes in `EVIDENCE`; `-23.34 degC`, `124,210 s` across `191` episodes in `FEASIBLE_TEST`). Proposed mitigation (survival heater >= `0.35 W` or lower IR emissivity + D05 Earth-IR/albedo) is marked **ASSUMED / NOT YET VERIFIED**.
- **Passes 15 & 29 (`ISS-29`)**: Steep overhead passes starting near `az ~160-164 deg` cross North CCW outside the `400 deg` azimuth overlap limit, keeping `39 s` (`minDL -2.40 dB`) and `47 s` (`minDL -5.68 dB`) transient negative downlink margins under the `20.0 dB` (`A`) side-lobe floor; all 7 other North-crossing passes dropped to `0 s`, and `negUL = 0 s` across all 41 passes.

## Verification Command Summary
- `dart run tool/run_14day_mission.dart`
- `optimizer\.venv\Scripts\python.exe tool\generate_task04_report_pdf.py`
- `flutter analyze`: `0` issues
- `flutter test` (plain default concurrency, clean clone): `105` passed, `0` failed, `1` skipped (pre-existing `TODO(M4)` `vis-comp-C09`)
