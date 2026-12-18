# NCDTL-1 Task 02 Assumptions Log

Source of truth: Lecture L02 slides (`L02 sN`). Documents `D05-A`, `D05-B`, `D05-C`, `D07`, `D08-A`, `R01`, and `S01` are referenced in the slides but are **not available**; unknown values remain `null` with explicit status tags and are never replaced with `0`.

---

## 1. Component Library & Mass Budget Assumptions (L02 s13–s24)

| Item | Value | Status | Reasoning & Verification Required |
|---|---:|---|---|
| **C05** (ISISPACE iOBC) mass | `105.0 g` | `derived` | L02 s15 does not print iOBC mass. The L02 s23 benchmark states `known allocation = 1193.5 g`, which implies `C05 + C10 = 195 g` (`1193.5 - (200 + 184 + 0 + 200 + 180 + 49.5 + 75 + 10 + 100) = 195 g`). With `C10 = 90.0 g` upper bound, `C05 = 105.0 g`. **Must be re-verified against D05-A when available.** |
| **C10** (ISISPACE VHF/UHF antenna) mass | `90.0 g` | `provisional` | L02 s17 states `< 90 g`; treated as upper bound for mass budgeting. |
| **C03** (Integrated 2S battery) mass | `null` (`included_in_parent`) | `included_in_parent` | Child of `C02`; mass is included in `C02` (`184 +/- 5 g`) and must not be double-counted (`0 g` extra). |
| **C03** battery energy capacity | `22.5 Wh` baseline / `28.8 Wh` alt | `unresolved` (variant choice) | Variant selection between `22.5 Wh` baseline and `28.8 Wh` alternative remains open. |
| **C04** (ISISPACE 1U solar panels) thickness & face size | `null` | `unresolved` | L02 s14 specifies `50 g` each typical and `1.23 W/cell BOL`, with thickness `null` (and exact panel X/Y omitted). Excluded from CAD volume sum until D05-A. |
| **C08** (CubeSpace Gen2 CubeADCS Core) | `null` (mass, dims, power) | `unresolved` | Variant, mass, envelope, power, and sensors are TBD in L02 s16. Excluded from totals; causes mass and volume budgets to display **`INCOMPLETE`**. |
| **AUX** (Harness, brackets, conversion) | `100.0 g`, dims `null` | `provisional` / `unresolved` | L02 s17 allocation (`100 g` provisional); stored in `assets/components/AUX_harness.json` because `AUX.*` is a reserved Windows device filename. |
| **Target & Reserve Mass** | `1300.0 g` target, `130.0 g` (10%) reserve | `known` (L02 s23) | Baseline produces `1193.5 g` known, `106.5 g` remaining before reserve, and **`-23.5 g` deficit** after `130.0 g` reserve (`INCOMPLETE + DEFICIT`). |

---

## 2. Power, Data & RF Assumptions (To Be Verified in Milestone 3)

- **Power Generation `P_gen`**: `2.70 W` (`derived` from L02 s25 slide result `-0.237 Wh/orbit` at `P_load = 1.83 W`, `T = 94.616 min`, `t_eclipse = 35.75 min`). Static orbit-average energy balance only — **not** a dynamic propagated EPS simulation (deferred to Week 03).
- **RF Link Margin Placeholders** (`ASSUMED - replace with D05-C`): `Gr = 12.0 dBi`, `other_losses = 3.0 dB`, `rx_sensitivity = -115.0 dBm`, reproducing `5.75 dB` at `437 MHz`, `1000 km` (`L_FS = 145.25 dB`, `Pt = 27 dBm`, `Gt = 0 dBi`).

---

## 3. Digital Interfaces (To Be Verified in Milestone 5)

- **DIF-01..DIF-08** (`PROVISIONAL - replace with D07`): Signal schemas, units, frames, cadences, and valid ranges are provisional until D07 is released.

---

## 4. Orbit Optimizer & Pakistan Polygon (Executed in Milestones 6 & 6b)

- **Python Toolchain**: Python `3.12.10` (`pip 25.0.1`) installed via `winget` (`Python.Python.3.12`) at `%LOCALAPPDATA%\Programs\Python\Python312\`.
- **Boundary Dataset**: Natural Earth **v5.1.1** at **10m** scale (`https://naciscdn.org/naturalearth/10m/cultural/`):
  - **Primary (Pakistan POV)**: `ne_10m_admin_0_countries_pak.zip` (`sha256: cb6730734f7ffd64a087ec8cd801291ddf4507611c9902bd800362f2813a653b`) → **90 targets** (`PK-001..PK-090`, de jure boundaries as prescribed by Pakistan).
  - **Comparison (Default de facto)**: `ne_10m_admin_0_countries.zip` (`sha256: ce1ac7036499a0edd641fbc093cd209a98f96a49d2eca8480aaacad35138a7f6`) → **80 targets** (instructor can compare both).
- **Grid & Imaging Gate (`ASSUMED` defaults)**: `1.0 deg` spacing, `max_off_nadir_deg = 30.0 deg`, `min_sun_elev_deg = 10.0 deg`, IST mask `10.0 deg`, IST feasibility `>= 2 passes/day` and `>= 216,000 B/day`.
- **Sensitivity & Narrow Optimum**: `python -m optimizer.sensitivity` (`optimizer/results/sensitivity.csv`) confirms the `REF-2037` (`670 km, 98.5°, RAAN 75°, MA 285°`, `87.18 hr` worst gap, `+27.30%` over baseline) optimum is narrow under `alt × inc` perturbations (`255.74 hr` at `99.0°`) and degrades under tighter `20°` off-nadir (`71.11%` coverage). Finite grid search only, not proof of global optimum.

---

## 5. 3D Assembly Body Frame & Layout Rules (Milestone 4, L02 s13–s20)

- **Body Frame & Origin**: Origin `(0, 0, 0)` sits at the geometric center of the `100 x 100 x 113.5 mm` 1U envelope:
  - `X ∈ [-50.0, +50.0] mm`, `Y ∈ [-50.0, +50.0] mm` (100 mm lateral faces)
  - `Z ∈ [-56.75, +56.75] mm` (113.5 mm longitudinal axis)
  - **`-Z` = Nadir face** (`C11-1` KissCAM V2.0 mounted at `Z = -48.25 mm`, lens boresight along `-Z`)
  - **`+Z` = Zenith face** (`C10-1` VHF/UHF antenna mounted at `Z = +53.25 mm`, stowed `98 x 98 x 7 mm`)
- **Stacking & Orthogonal ADCS Placement**:
  - Upper/mid PC104 stack packed downward from `+Z`: `C10-1` (`+49.75..+56.75`) → `C09-1` (`+34.75..+49.75`) → `C05-1` (`+22.35..+34.75`) → `C02-1` (`-4.10..+22.35`, with `C03-1` integrated inside).
  - Lower ADCS bay (`Z ∈ [-39.75, -4.10] mm`, `35.65 mm` clear height above `C11-1`):
    - Reaction wheels `C06-1..3` (`28 x 28 x 26 mm`) mounted orthogonally along `X` (`Ry = 90°`), `Y` (`Rx = 90°`), and `Z`.
    - Magnetorquers `C07-1..3` (`10.5 x 47 x 10.5 mm`, long axis `Y`) mounted orthogonally along `X` (`Rz = 90°`), `Y`, and `Z` (`Rx = 90°`).
- **Known Layout vs Hardware Findings (Honest Fit Reporting)**:
  - Total stack height (`77.85 mm`) leaves only `35.65 mm` in Z, so `C07-3` (47 mm long along `Z`) overlaps `C02-1` (and approaches `C11-1`) in AABB checks — a real 1U packaging bottleneck combined with lateral PC104 board footprint (`96 x 95 mm`) leaving only `2.0–2.5 mm` radially inside `100 x 100 mm` for rails and `AUX` harness.
  - Null-geometry items (`C04` panel thickness, `C08` CubeADCS Core, `AUX` harness) are drawn as hatched placeholders and excluded from solid AABB overlap checks.
