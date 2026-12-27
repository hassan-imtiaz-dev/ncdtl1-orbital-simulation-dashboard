# NCDTL-1 Task 04 Submission Package (`task04`)

- **Branch**: `task04` (NOT merged into `main`)
- **Tag**: `task04-submission`
- **Deliverables Commit**: `2a4632b` (plus this `SUBMISSION04.md` record)

## Included Artifacts
- **Engineering Report PDF**: `docs/submission_task04/NCDTL1_Task04_Engineering_Report.pdf`
- **Demo Script**: `docs/submission_task04/demo_checklist_task04.md`
- **Issue Register**: `docs/issue_register.csv` (`ISS-01..ISS-29`)
- **Updated Component Evidence**: `assets/components/C09.json` (`ISIS-CDP-DSH-0001` recorded; `C10.json` kept unverified)
- **14-Day (`1,209,600 s @ 1 s`) Committed Logs (`docs/submission_task04/logs/`)**:
  - `mission_ops_summary.json`
  - `evidence_passes.csv`, `evidence_captures.csv`, `evidence_thermal_violations.csv`, `evidence_telemetry_decimated.csv`, `evidence_first_original.bin`
  - `feasible_passes.csv`, `feasible_captures.csv`, `feasible_thermal_violations.csv`, `feasible_telemetry_decimated.csv`, `feasible_first_original.bin`, `feasible_first_reconstructed.bin`

## Verification Command Summary
- `dart run tool/run_14day_mission.dart`
- `optimizer\.venv\Scripts\python.exe tool\generate_task04_report_pdf.py`
- `flutter analyze` (`0` issues)
- `flutter test -j 2` (`104` passed, `0` failed, `1` pre-existing skipped `TODO(M4)` `vis-comp-C09`)
- `flutter build web` (verified on clean clone)
