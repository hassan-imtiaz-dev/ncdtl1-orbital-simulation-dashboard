# NCDTL-1 Orbit Optimizer (Pakistan Optical Revisit + IST Contacts)

Deterministic Python 3.12 grid-search optimizer for Task 02 of the NCGSA CubeSat Digital Twin Laboratory.

## Environment Setup

```powershell
C:\Users\Mc\AppData\Local\Programs\Python\Python312\python.exe -m venv optimizer\.venv
optimizer\.venv\Scripts\python.exe -m pip install -r optimizer\requirements.txt
```

## CLI Usage

Run full 720-candidate search + top-10 neighborhood refinement + 30-day verification:

```powershell
optimizer\.venv\Scripts\python.exe -m optimizer.run_optimizer
```

Evaluate a single candidate orbit (defaults to 1-day horizon @ 1 s step for quick T01 contact comparison):

```powershell
optimizer\.venv\Scripts\python.exe -m optimizer.evaluate_candidate --alt 500 --inc 97.4 --raan 0 --ma 0
```

Run pytest unit tests:

```powershell
optimizer\.venv\Scripts\python.exe -m pytest optimizer/tests -v
```

## Natural Earth Boundary Dataset

- **Version**: Natural Earth v5.1.1, scale `10m` (`1:10m` Cultural Vectors)
- **Primary Target Polygon (Pakistan POV)**:
  - Dataset: `ne_10m_admin_0_countries_pak`
  - URL: `https://naciscdn.org/naturalearth/10m/cultural/ne_10m_admin_0_countries_pak.zip`
  - SHA-256: `cb6730734f7ffd64a087ec8cd801291ddf4507611c9902bd800362f2813a653b`
  - 1.0 deg interior grid target count: **90 targets** (`PK-001`..`PK-090`)
- **Comparison Polygon (Default de facto)**:
  - Dataset: `ne_10m_admin_0_countries`
  - URL: `https://naciscdn.org/naturalearth/10m/cultural/ne_10m_admin_0_countries.zip`
  - SHA-256: `ce1ac7036499a0edd641fbc093cd209a98f96a49d2eca8480aaacad35138a7f6`
  - 1.0 deg interior grid target count: **80 targets**
- **Flag for Instructor**: The POV dataset (`ne_10m_admin_0_countries_pak`, 90 points) reflects boundaries from Pakistan's point of view, whereas the default dataset (`ne_10m_admin_0_countries`, 80 points) reflects de facto control. Both counts are recorded in `results/settings.json`.

## Assumptions & Methodology Notes

- **TLE / SGP4 Parity**: Synthetic TLEs use `lib/orbit/tle/tle_generator.dart` formatting, modulo-10 checksums, WGS84 Keplerian mean motion (`a = 6378.137 + alt_km`, `mu = 398600.4418`), `WGS72` SGP4 gravity, IAU-82 GMST, and `EOP = (0, 0, 0)`.
- **Imaging Gate (ASSUMED)**: Off-nadir angle `<= 30.0 deg` and solar elevation at target `>= 10.0 deg`.
- **IST-GS-01 Contacts (ASSUMED feasibility)**: Elevation mask `>= 10.0 deg` (`33.51981 N, 73.17582 E, 500 m`), link capacity `9600 bps * 0.60 * duration / 8 B`, feasibility `>= 2.0 passes/day` AND `>= 216,000 B/day`.
- **Grid Search Disclaimer**: This is a finite coarse-plus-neighborhood grid search (`14 d @ 20 s` coarse -> `14 d` neighborhood screen -> `30 d @ 10 s` + `1 s` IST bisection verification), not a mathematical proof of a global optimum.
