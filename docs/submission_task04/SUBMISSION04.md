# NCDTL-1 Task 04 Submission Package (`task04`)

- **Branch**: `task04` (NOT merged into `main`)
- **Tag**: `task04-submission`
- **Flight Camera Adoption**: `XCAM C3D` (`assets/components/C3D.json`, `85.0 g`, `95x91x27 mm`, `1280x1024`, `5.3 um`, `f=9.6 mm`, `0.845 W` peak, `I2C/SPI`) adopted as active flight camera; `C11 KissCAM` retained as named **`L02 Fixture`**.

## Included Artifacts
- **Engineering Report PDF (with C11 vs C3D trade-off)**: `docs/submission_task04/NCDTL1_Task04_Engineering_Report.pdf`
- **Demo Script**: `docs/submission_task04/demo_checklist_task04.md`
- **Issue Register**: `docs/issue_register.csv` (`ISS-01..ISS-33`)
- **Component Records**: `assets/components/C3D.json`, `assets/components/C11.json`, `assets/components/C09.json` (`ISIS-CDP-DSH-0001`), `assets/components/manifest.json`
- **14-Day (`1,209,600 s @ 1 s`) Committed Logs (`docs/submission_task04/logs/`)**:
  - `mission_ops_summary.json`
  - `evidence_passes.csv`, `evidence_captures.csv`, `evidence_thermal_violations.csv`, `evidence_telemetry_decimated.csv`, `evidence_first_original.bin`
  - `feasible_passes.csv`, `feasible_captures.csv`, `feasible_thermal_violations.csv`, `feasible_telemetry_decimated.csv`, `feasible_first_original.bin`, `feasible_first_reconstructed.bin`

## Adopted Flight Configuration vs L02 Fixture Summary
| Metric | L02 Fixture (`C11`) | Adopted Flight (`XCAM C3D`) | Notes |
|---|---:|---:|---|
| Camera Mass | `10.0 g` | `85.0 g` | `+75.0 g` |
| Known Spacecraft Mass | `1193.5 g` | `1268.5 g` | `C08` unresolved |
| Reserve Balance (`10%`) | `-23.5 g` | `-98.5 g` | `INCOMPLETE + DEFICIT` |
| Known Volume | `625,837.65 mm3` (`55.14%`) | `846,332.65 mm3` (`74.57%`) | `C04/C08/AUX` null |
| Remaining ADCS Z-Bay | `35.65 mm` | `25.65 mm` | `8` AABB overlaps (`ISS-31`) |
| Raw Frame Size | `1,228,800 B` (`6` pass-eq) | `1,310,720 B` (`7` pass-eq) | At L02 `60%` eff |
| Peak Capture Load | TBD | `+0.845 W` (`2.675 W` peak) | `avg_w` unresolved (`ISS-32`) |

## Verification Command Summary
- `flutter analyze`: `0` issues
- `flutter test -j 1`: `105` passed, `0` failed, `1` skipped (pre-existing `TODO(M4)` `vis-comp-C09`)
