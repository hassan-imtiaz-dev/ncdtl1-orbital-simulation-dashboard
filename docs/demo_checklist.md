# NCDTL-1 Task 01 & Task 02 Live Demo Checklist (7 Minutes)

Target time: **7:00** total. Run with `flutter run -d chrome` before presenting.

---

## 0:00 – 1:15 | Task 01 — Orbital Mechanics & Astropy Parity
1. Open the **`Orbit Simulation`** tab (`SimulationClock` bar shared at the top).
2. Point out `86,401 states` (`1 s` step over `24 h` from `2026-11-23T00:00:00Z`), generated synthetic TLE (`94.677 min` nodal period vs `94.616 min`), **3D Globe** (toggle `ECI TEME` ↔ `ECEF ITRS`), and **2D Ground Track** with solar terminator and `IST-GS-01`.
3. Click the **Play** button (`60×`) and scrub the clock slider to show live synchronization across telemetry (`TEME`, `ITRS`, `lat/lon`), station tracking (`Az/El/Range/Range-Rate`), **Passes table** (`3` IST passes in 24 h), and **Eclipse summary** (`73.09%` sunlit, `24.55 min` mean eclipse).
4. Highlight Task 01 Astropy acceptance (`TEME/ITRS pos <= 0.34 m`, `AOS/LOS <= 0.0024 s`, `Eclipse <= 0.0013 s`).

## 1:15 – 2:30 | Task 02 — Spacecraft Benchmarks (D05-C Defaults)
1. Switch to the **`Spacecraft`** tab.
2. Walk through the five live budget panels and point out that **none show green when incomplete or in deficit**:
   - **Mass**: `1193.5 g` known, `1300 g` target (`130 g` 10% reserve) → **`-23.5 g DEFICIT`** + **`INCOMPLETE`** (`C08` null, `C05 = 105 g derived`, `C10 = 90 g provisional`, `C03` `0 g` child of `C02`).
   - **Volume**: `625,837.65 mm³` (`55.14%` of 1U) → **`INCOMPLETE`** (`C08`, `C04` thickness, `AUX` null); explicitly notes volume is not a fit check.
   - **Power**: `Fixture Mode` → **`-0.2368 Wh/orbit`** (`-0.237` L02 s25 target, `INCOMPLETE + DEFICIT`, not a propagated model); toggle to `T01 Orbit Mode` → **`+0.2681 Wh/orbit`** surplus (shorter baseline `24.55 min` eclipse vs worst-case `35.75 min` fixture).
   - **Data**: `1,228,800 B` raw KissCAM frame vs `216,000 B` ideal pass → **`5.689`** (`6 pass-equivalents`, `WARNING`).
   - **RF**: `145.25 dB` FSPL (`437 MHz, 1000 km`), margin **`5.75 dB`** (`WARNING: ASSUMED - replace with D05-C`).

## 2:30 – 3:15 | Changed Configuration Demo & Reset
1. In the Component Library / Quantity Controls, increment **Reaction Wheels (`C06`)** from `3` → `4`.
2. Show live updates across Mass (`1193.5 g` → `1253.5 g`, deficit `-23.5 g` → `-83.5 g`), Volume (`+20,384 mm³`), and **3D Assembly**.
3. Click **`Reset Defaults`** → restores `3` wheels, `1193.5 g`, `-23.5 g`.

## 3:15 – 4:15 | Interactive 3D Assembly & Fit/Clearance Checks
1. Switch 3D views: **`Assembled`** → **`Internal`** (structure/panels hidden) → **`Exploded`** (drag distance slider).
2. Click a component instance (highlight + info card with instance ID, mass, dimensions, provenance status) and toggle subsystem visibility chips (`ADCS`, `EPS`).
3. Review **Fit & Clearance Panel** (report honestly, never hidden):
   - `FIT-AABB FAIL`: `C06-1` & `C06-2` vs `C07-1` layout overlaps in ADCS bay + `35.65 mm` Z-bay height conflict (`C07-3` is `47 mm` long).
   - `FIT-HARNESS FAIL`: `1.00 mm` tightest radial margin (`C10` in `100 mm`) + `AUX` unresolved.
   - `FIT-NULL INCOMPLETE`: 6 hatched placeholders (`C04-1..4`, `C08-1`, `AUX-1`).

## 4:15 – 5:00 | System Architecture, ICD & Issue Register
1. Click blocks in the **Functional Architecture Diagram** (`EPS -> ADCS / OBC -> Camera -> Radio + Antenna`, `IST-GS-01` external).
2. Show **Physical ICD (`PICD-01..04`)** all `OPEN` and **Digital Contracts (`DIF-01..08`)** all `PROVISIONAL - replace with D07`.
3. Open **Issue Register**: `12` seeded brief items + `7` auto-generated items (`19` total open, including unresolved geometry conflicts and the `1` skipped `vis-comp-C09` widget test).

## 5:00 – 6:30 | Optimizer Tab & "Apply Candidate to Simulator"
1. Switch to the **`Optimizer`** tab.
2. Show **Baseline vs Optimized Comparison (`L02 s07`)**: `BASELINE-T01` (`500 km, 97.4°`, worst gap `119.91 hr`) vs **`REF-2037`** (`670 km, 98.5°, RAAN 75°, MA 285°`, worst gap `87.18 hr`, **`+27.30%` improvement**, `100%` coverage, `3.667` IST passes/day, `1,088,175 B/day`).
3. Inspect the **2D Pakistan Target Gap Map** (`ne_10m_admin_0_countries_pak`: `90` targets vs de facto `80` targets; toggle Baseline ↔ Best; click a target point).
4. Inspect **Settings & Sensitivity (`sensitivity.csv`)**: point out the amber warning (*"Optimum is narrow; grid search, not proof of global optimum; assumptions marked ASSUMED"*), toggle `Alt × Inc` / `Gate (Best)` / `Gate (Base)`.
5. Sort the **Ranked Candidates** table (`40` refined ↔ `720` coarse) and click **`Apply Best (REF-2037) to Simulator`** → automatically returns to **`Orbit Simulation`**, showing regenerated TLE, `4` IST passes in 24 h (matching `best_ist_contacts.csv` within `<= 0.25 s`), eclipse, and ground track.

## 6:30 – 7:00 | Exports & Submission Package
1. Open the top-right **Export** menu: show Task 01 (`1s States`, `Passes`, `Eclipses` CSV/JSON) and Task 02 (`BOM CSV`, `Spacecraft Config JSON`, `Budgets CSV`, `Issue Register CSV`) downloads.
2. Note [docs/submission/](submission/) and tag `task02-submission`.
