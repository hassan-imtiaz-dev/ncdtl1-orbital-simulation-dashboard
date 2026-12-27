# NCDTL-1 Orbital Simulation & Spacecraft Digital Twin Dashboard

**Tasks 01, 02 & 03 — NCGSA CubeSat Digital Twin Laboratory**

A modular Flutter application (Web/Chrome first, portable to Windows Desktop) backed by pure-Dart orbital mechanics, 1U spacecraft configuration/budgets/3D assembly/ICD engines, a deterministic Python orbit optimizer for optical imaging over Pakistan with **IST-GS-01** (`33.51981° N, 73.17582° E, 500 m, 10° mask`), and a coupled 1 Hz time-dependent spacecraft bus simulator (solar array, EPS, battery, 2-node thermal, 3-axis quaternion rigid-body attitude, reaction wheels, magnetorquers, PD control, virtual OBSW).

---

## 1. How to Run

### Flutter Dashboard (`Orbit Simulation` + `Spacecraft` + `Optimizer`)

**Prerequisites**: Flutter SDK `3.47.x` (`Dart 3.13.x`) or newer, Google Chrome (or Visual Studio C++ toolchain for Windows Desktop).

```powershell
flutter pub get
flutter run -d chrome
```

Or on Windows Desktop:

```powershell
flutter run -d windows
```

**Static analysis & automated Flutter test suite**:

```powershell
flutter analyze
flutter test
flutter test test/task02_report_test.dart
```

### Python Orbit Optimizer (`optimizer/`)

**Prerequisites**: Python `3.12.10` (`winget install Python.Python.3.12` on Windows).

```powershell
python -m venv optimizer\.venv
optimizer\.venv\Scripts\python.exe -m pip install -r optimizer\requirements.txt
```

Run the Python optimizer CLI tools and unit tests from the repository root:

```powershell
# Unit & sensitivity tests
optimizer\.venv\Scripts\python.exe -m pytest optimizer/tests -v

# Full 720-candidate coarse search (14 d @ 20 s) + top-10 refinement (30 d @ 10 s + 1 s IST bisection)
optimizer\.venv\Scripts\python.exe -m optimizer.run_optimizer

# Imaging gate (off-nadir x sun elevation) + best-candidate (alt x inc) robustness sweep
optimizer\.venv\Scripts\python.exe -m optimizer.sensitivity

# Evaluate any single orbit against Pakistan + IST-GS-01 (writes evaluated_ist_contacts.csv)
optimizer\.venv\Scripts\python.exe -m optimizer.evaluate_candidate --alt 500 --inc 97.4 --raan 0 --ma 0
```

> Root [requirements.txt](requirements.txt) delegates via `-r optimizer/requirements.txt` (`numpy>=1.26,<3.0`, `sgp4>=2.23,<3.0`, `shapely>=2.0,<3.0`, `pyshp>=2.3,<3.0`, `pytest>=8.0,<9.0`).

---

## 2. Where Results & Artifacts Live

- **Optimizer Outputs (`optimizer/results/`, also bundled as Flutter assets)**:
  - `candidates_ranked.csv` — all 720 coarse candidates (rank, elements, gaps, coverage, IST metrics, feasibility)
  - `refined_ranked.csv` — 40 refined/finalist candidates verified over 30 days with 1 s IST bisection
  - `baseline.json` & `best.json` — 30-day baseline (`BASELINE-T01`: 500 km, 97.4°, RAAN 0°, MA 0°) vs optimized (`REF-2037`: 670 km, 98.5°, RAAN 75°, MA 285°, **+27.30%** worst-gap reduction)
  - `baseline_target_gaps.csv`, `best_target_gaps.csv`, `target_grid.csv` — per-target maximum revisit gaps across the 90 Pakistan POV grid points
  - `baseline_ist_contacts.csv`, `best_ist_contacts.csv` — IST-GS-01 AOS/TCA/LOS contact tables
  - `sensitivity.csv` — 60 sensitivity rows (`gate_best`, `gate_baseline`, `robustness_alt_inc`)
  - `settings.json`, `pakistan_boundary.json` — exact run configuration, Natural Earth SHA-256 checksums, and simplified boundary rings
- **Task 02 Engineering Docs & Submission Package**:
  - [docs/architecture.md](docs/architecture.md) — Functional block diagram (`L02 s11`) & subsystem allocation
  - [docs/icd.md](docs/icd.md) — Open Physical ICD (`L02 s21`) & Provisional Digital Contracts `DIF-01..08` (`L02 s22`)
  - [docs/issue_register.csv](docs/issue_register.csv) — Seeded + open engineering risk register
  - [docs/assumptions.md](docs/assumptions.md) — Provenance of all derived/provisional/unresolved values
  - [docs/demo_checklist.md](docs/demo_checklist.md) — 7-minute live demo script
  - [docs/submission/](docs/submission/) — Frozen submission bundle (`SUBMISSION.md`, component JSONs, BOM CSV, config JSON, budgets CSV, issue register CSV, `architecture.md`, `icd.md`, orbit results CSVs)

---

## 3. Architecture Overview

- `lib/core/` — Pure-Dart time (`UTC`/`JD`/`GMST`), explicit frame transforms (`TEME`/`PEF`/`ITRS`/`WGS84`/`ENU`/`GCRS`), constants, and shared `SimulationClock`
- `lib/orbit/` — Pure-Dart TLE generator, `satellite_observer` SGP4 (`WGS72`) wrapper, station geometry, bisection pass detector, cylindrical eclipse analyzer, repeat cycle & revisit analyzer
- `lib/spacecraft/` — 12 component JSON records (`C01..C11`, `AUX_harness.json`), JSON schema validator, `Transform4x4` Level-2 3D assembly builder, and honest AABB/envelope/LOS/harness fit checker
- `lib/budgets/` — Pure-Dart unit-tested calculators for Mass, Volume, Power/Energy, Data, and RF budgets
- `lib/interfaces/` — Functional architecture model, Open Physical ICD, validated `DIF-01..08` contracts, and Issue Register loader
- `lib/optimizer_view/` — Pure-Dart CSV/JSON parser, asset loader, cross-platform custom file picker, and Riverpod providers
- `lib/ui/` — Three-tab Riverpod shell (`Orbit Simulation`, `Spacecraft`, `Optimizer`) sharing `SimulationClockBar`
- `lib/export/` — Task 01 & Task 02 CSV/JSON exporters

---

## 4. Assumptions, Derived, Provisional & Unresolved Items

All constants live in [lib/core/constants/mission_constants.dart](lib/core/constants/mission_constants.dart), [lib/spacecraft/spacecraft_constants.dart](lib/spacecraft/spacecraft_constants.dart), and [optimizer/config.py](optimizer/config.py). Unknown values are **never replaced with `0`**; they stay `null` with status tags and propagate into visible `INCOMPLETE` / `DEFICIT` / `WARNING` UI banners.

| Category | Item | Value / Rule | Status | Notes / Source Gap |
|---|---|---|---|---|
| **Mass / BOM** | `C05` ISISPACE iOBC mass | `105.0 g` | `derived` | L02 s15 omits iOBC mass; derived from L02 s23 known allocation `1193.5 g` (`C05 + C10 = 195 g` with `C10 = 90 g`). Re-verify with `D05-A`. |
| **Mass / BOM** | `C10` VHF/UHF antenna mass | `90.0 g` | `provisional` | L02 s17 states `< 90 g`; treated as upper bound. |
| **Mass / BOM** | `AUX` harness/brackets/conv. | `100.0 g`, dims `null` | `provisional` / `unresolved` | L02 s17 provisional mass; stored as `AUX_harness.json` (`AUX` is reserved on Windows). |
| **Mass / BOM** | `C08` Gen2 CubeADCS Core | Mass, dims, power `null` | `unresolved` | Awaiting `D05-A`; causes Mass & Volume budgets to flag `INCOMPLETE`. |
| **Mass / BOM** | `C03` 2S battery | `0 g` extra (`C02` child); `22.5` vs `28.8 Wh` | `included_in_parent` / `unresolved` | Avoids double counting; capacity variant selection remains open. |
| **Mass / BOM** | Mass balance (target `1300 g`, 10% reserve `130 g`) | `-23.5 g` deficit | `DEFICIT + INCOMPLETE` | `1300 - 130 - 1193.5 = -23.5 g` before adding `C08`. |
| **Volume / Fit** | `C04` solar panel thickness | `null` | `unresolved` | Excluded from CAD bounding volume (`625,837.65 mm^3`, `55.14%` of 1U). |
| **Power** | `P_gen` orbit-average generation | `2.70 W` | `derived` | Derived from L02 s25 fixture result `-0.237 Wh/orbit` (`P_load = 1.83 W` from `D05-C`, `T = 94.616 min`, `t_eclipse = 35.75 min` → `-0.2368 Wh/orbit`). Load breakdown incomplete (only `C05 = 0.4 W` known). |
| **RF** | Ground gain, losses, RX sens. | `Gr = 12.0 dBi`, `losses = 3.0 dB`, `sens = -115 dBm` | `ASSUMED - replace with D05-C` | Reproduces `5.75 dB` margin (`L_FS = 145.25 dB` at `437 MHz, 1000 km`). |
| **Digital ICD** | `DIF-01..DIF-08` contracts | Units, frames, cadences, ranges | `PROVISIONAL - replace with D07` | Runtime payload validation enforced; schema must be replaced when `D07` arrives. |
| **Physical ICD** | `PICD-01..04` | Motor rail, OBC-cam, RF, boards | `OPEN` | All four hardware interfaces remain open pending `D05-A/B/C`. |
| **Optimizer** | Pakistan boundary polygon | Natural Earth `v5.1.1` `10m` POV (`90` targets) vs de facto (`80` targets) @ `1.0°` | `CONFIRMED` (`PAK` POV primary) | POV ZIP SHA-256 `cb673073...3a653b`; de facto SHA-256 `ce1ac703...8a7f6`. Both counts surfaced in UI & `settings.json`. |
| **Optimizer** | Imaging gate | Off-nadir `<= 30.0°`, Sun elev `>= 10.0°` | `ASSUMED` | Swept in `sensitivity.csv` (`{15,20,30,40,45}° × {0,10,20}°`). |
| **Optimizer** | IST contact feasibility | `>= 2.0 passes/day`, `>= 216,000 B/day` (`9600 bps * 0.60 * dur / 8`) | `ASSUMED` | Mask `10°`, station `IST-GS-01`. |

---

## 5. Known Limitations

1. **Unavailable Controlled Documents**: `D05-A`, `D05-B`, `D05-C`, `D07`, `D08-A`, `R01`, and `S01` are unavailable; placeholders stay explicitly marked rather than zeroed.
2. **Real Packaging & Geometry Conflicts**: The 3D fit check detects genuine 1U conflicts (layout-driven `C06-1/C06-2` vs `C07-1` AABB overlap in the ADCS bay, `35.65 mm` Z-bay height vs `47 mm` `C07-3`, `1.0 mm` radial clearance for `C10`, and unverified `+Z` antenna deployment sweep).
3. **Finite Grid Search Only**: The optimizer searches a finite coarse + local neighborhood grid; sensitivity sweeps show the `REF-2037` optimum (`670 km, 98.5°`) is narrow and degrades if pointing/altitude/inclination shift.
4. **Static Energy Balance**: Power budget computes single-orbit energy balance (`ΔE_bus`), not time-stepped solar incidence or battery SoC integration.
5. **1 Skipped Widget Test**: `test/ui/assembly_3d_widget_test.dart` (`vis-comp-C09`) is marked `skip: true` with `TODO(M4)` because the chip sits below the un-scrolled `460 px` sidebar clip height on `1600×2400`. Also tracked in the open Issue Register.
6. **Desktop File Picking/Saving**: On Windows Desktop, file export writes under `exports/` and the custom optimizer loader prompts for file paths; on Chrome Web, standard browser upload/download dialogs are used.

---

## 6. Roadmap: Week 03 & Week 04 Remaining Scope

- **Week 03 (Dynamic Subsystems)**:
  - Dynamic orbital EPS & solar-panel cosine incidence (`C04` x4 face normals + `C03` battery SoC/DoD curve).
  - Lumped-node orbital thermal balance (`T_min` / `T_max` across eclipse/sunlit cycles).
  - 3-axis ADCS pointing/slew torque and wheel momentum (`C06` `1.77 mN·m·s`, `C07` `0.20 A·m²`, target nadir/Pakistan tracking & nadir-to-sun slews), once `C08` CubeADCS Core specs arrive from `D05-A`.
- **Week 04 (Mission Payload, RF & OBSW)**:
  - Simulated Pakistan imaging capture scheduler with `C11` KissCAM FOV (`D08-A`/`D05-B`), cloud/sunlit gating, and onboard queue buffering.
  - Time-varying RF link margin, packet framing, and downlink queue drain over real IST-GS-01 passes (`D05-C`).
  ---

## 7. Task 03: Coupled 1U Spacecraft Bus Simulator (`Week 03`)

### How to Run & Verify

- **Dashboard UI (`Bus Simulator` 4th top-level tab)**:
  ```powershell
  flutter pub get
  flutter run -d chrome
  ```
  Select the **Bus Simulator** tab in the top bar (or narrow-viewport tab bar). Choose between **Run scenario** (precomputes all `1 s` snapshots deterministically, scrubbable via the timeline slider) and **Interactive** (steps live `+1 s / +10 s / +60 s` and accepts immediate fault injections & ACK/NACK telecommands).
- **Automated Flutter Verification & Benchmark Report**:
  ```powershell
  flutter analyze
  flutter test
  flutter test test/task03_report_test.dart
  ```
- **Regenerate Submission Exports & Execute Numpy Verification Notebook**:
  ```powershell
  dart run tool/generate_task03_submission.dart
  optimizer\.venv\Scripts\python.exe -m jupyter nbconvert --to notebook --execute --inplace docs/submission/bus_verification.ipynb
  ```

### Scenario Environments (`L03 s33`)

- **`SCN-01` (2 Orbits, `11,401` snapshots)**: Driven by the Task 01 SGP4 orbit engine (selectable between **Task 01 Baseline** `500 km, 97.4 deg` and **Task 02 REF-2037** `670 km, 98.5 deg`) with `startAtNadir` toggle (`true` default; identity acquisition option).
- **`SCN-02` (60 s PD Slew & Actuators), `SCN-03` (Fault Injection & SAFE Recovery), `SCN-04` (+2 W Thermal & Determinism)**: Driven by a constant sunlit fixture environment (`Sun = [0.6, 0.8, 0]`, sunlit) matching the `L03` classroom analytical benchmarks.

### Provenance, Assumptions (`V / A / D / TBD`) & Known Limitations

- All bus parameters are defined in [lib/bus/config/bus_parameters.dart](lib/bus/config/bus_parameters.dart) and exported to [docs/parameters.md](docs/parameters.md), equations in [docs/bus_model_equations.md](docs/bus_model_equations.md), and Verification Matrix evidence in [docs/vt_matrix.md](docs/vt_matrix.md).
- **Unavailable Controlled Documents**: `D03-A`, `D05`, and `D06-A` are unavailable; Battery & ADCS temperature limits and the OBSW pointing-fault threshold stay `TBD` (`null`), and unknown limits never raise flags.
- **Confirmed Task 03 Engineering Choices (`A`)**:
  - Semi-implicit Euler + discrete `dq` kinematics (`dt_sub = 0.1 s` internal attitude sub-step, `1.0 s` output cadence — identical to `ADC-004`).
  - Essential SAFE load = `C05 iOBC` (`0.40 W` **V**); remaining `1.43 W` of the `1.83 W` scenario load treated as nonessential (**A**). Wheel/rod power is logged separately (`includeActuatorPowerInLoad` default `OFF`, **A**).
  - Wheel motor rail default `7.2 V` (**A**, 2S bus illustration; rail gate `>= 6.4 V` **V**).
  - Structure thermal absorbing face `+X` (`0.01 m^2` effective non-PV area, selectable over `+-X/+-Y/+-Z`, **A**); albedo & Earth IR disabled (**A**).
  - Orbit-run geomagnetic field uses a simple tilted/aligned Earth dipole (`B0 = 31.2 uT`, **A**) since `L03` gives only the `40 uT` test input.
  - Conservation residual normalizes against `E_solar + E_batt_draw` (**A**, avoids division by zero in eclipse) with explicit EPS and battery loss formulas.
  - 32-bit `Mulberry32` PRNG (`& 0xFFFFFFFF`, no 64-bit integer arithmetic) guarantees bitwise-identical noise between Dart VM and Chrome Web (`dart2js`). All CSV exporters use fixed decimal/exponential formatting for identical VM/Web output.
- **Task 03 Submission Bundle**: [docs/submission_task03/](docs/submission_task03/) (`scn01..04_telemetry.csv`, `scn01..04_events.csv`, `bus_config.json`, `vt_results.csv`, `parameters.md`, `bus_model_equations.md`, `vt_matrix.md`, `bus_verification.ipynb`, `issue_register.csv`, `requirements.txt`, `SUBMISSION03.md`).

### Pinned Dependencies

- **Dart / Flutter (`pubspec.yaml` + `pubspec.lock`)**: `satellite_observer: ^1.0.1`, `flutter_riverpod: ^3.5.0`, `vector_math: ^2.4.4`, `cupertino_icons: ^1.0.8` (no WebView dependencies).
- **Python Verification Notebook (`docs/submission_task03/requirements.txt`)**: exact `pip freeze` pinned versions of `numpy`, `matplotlib`, `nbformat`, `nbconvert`, `ipykernel` recorded alongside `optimizer/requirements.txt`.

### Remaining for Week 04 (Payload, RF & OBSW)

- Simulated Pakistan optical payload scheduling & footprint acquisition with `C11` KissCAM FOV (`D08-A`/`D05-B`), cloud/sunlit gating, and onboard storage queue management.
- Time-varying RF downlink budget, packetization, and imagery queue drain over real `IST-GS-01` passes (`D05-C`).
- End-to-end OBSW mission-mode state machine (`SAFE`, `NOMINAL`, `IMAGING`, `DOWNLINK`) with finalized `D07` `DIF-01..08` telemetry/telecommand contracts.

---

## Task 04: Optical Payload, RF/TT&C, IST-GS-01 & 14-Day Mission Operations (`D04-A..E`)

- **Mission Ops Tab**: 5th top-level dashboard tab (`Mission Ops`) with committed-result playback cursor, `EVIDENCE` vs `FEASIBLE_TEST` selector, spacecraft antenna pattern selector (`dipoleZ` vs `isotropicZeroDbi` **A**), optical camera profile (`XCAM C3D` ref vs `C11`), `TARGET_POINT` rate feed-forward toggle, 3D IST-GS-01 facility viewer (`GS-ANT`..`GS-PC`), synthetic image & `64 B` chunk reassembly view (`SHA-256`), and CSV/JSON exports.
- **Headless 14-Day (`1,209,600 s @ 1 s`) CLI Simulation & PDF Report**:
  ```powershell
  dart run tool/run_14day_mission.dart
  optimizer\.venv\Scripts\python.exe tool\generate_task04_report_pdf.py
  flutter test test/task04_report_test.dart
  ```
- **Verified Component Evidence & Honest Accounting**:
  - **C09 TRXVU (`ISIS-CDP-DSH-0001`)**: Datasheet lists `VHF` uplink `145.8-146 MHz` (covers `145.9 MHz`) and `UHF` downlink `435-438 MHz` (covers `437 MHz`) as an **`A - band option to be specified at order`** (not yet confirmed on order). `C10` antenna remains unverified.
  - **C10 Antenna**: Still unverified (no datasheet recorded); `EVIDENCE` mode honestly blocks all 41 passes.
  - **C3D Adopted Flight Camera vs Named L02 Fixture (`C11`)**: `XCAM C3D` (`assets/components/C3D.json`, `85 g`, `95x91x27 mm`, `1280x1024`, `f=9.6 mm`, `5.3 um`, `0.845 W` peak, `I2C/SPI`) is the active flight camera across BOM, 3D assembly, budgets, and Mission Ops (`1268.5 g` known mass, **`-98.5 g`** 10%-reserve balance, `846,332.65 mm3` / `74.57%` fill, `25.65 mm` compressed ADCS bay with honest `C06`/`C07` AABB collisions logged in `ISS-30..ISS-33`). `C11 KissCAM` (`1193.5 g`, `-23.5 g`, `625,837.65 mm3`, `1,228,800 B`) is preserved via the named **`L02 Fixture`** preset.
  - **C02 Cold Limit Excursions (`ISS-28`)**: Structure `Ts` violates the `C02 EPS` `-20.0 degC` cold limit down to `-23.40 degC` (`173,089 s` in `EVIDENCE`, `124,210 s` in `FEASIBLE_TEST`); limits are preserved and never hidden.
  - **Ground Rotator AOS Pre-Positioning & Side-Lobe Floor (`ISS-29`)**: Choosing the non-wrapping `[0, 400]` azimuth at AOS eliminates North-crossing cable wraps on 7 of 9 affected passes (`0 s` negative UL margin across all 41 passes); off-beam Yagi loss uses a `20.0 dB` side-lobe floor (**A**) instead of unbounded `12*(theta/beta)^2` outside the main lobe.
- **Submission Bundle (`docs/submission_task04/`)**: [NCDTL1_Task04_Engineering_Report.pdf](docs/submission_task04/NCDTL1_Task04_Engineering_Report.pdf), [demo_checklist_task04.md](docs/submission_task04/demo_checklist_task04.md), [SUBMISSION04.md](docs/submission_task04/SUBMISSION04.md), and [docs/submission_task04/logs/](docs/submission_task04/logs/).
