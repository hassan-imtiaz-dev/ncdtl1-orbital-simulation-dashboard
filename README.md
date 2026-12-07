# NCDTL-1 Orbital Simulation Dashboard

**Task 01 — NCGSA CubeSat Digital Twin Laboratory**

A modular, pure-Dart orbital mechanics simulation engine paired with a dark mission-control Flutter dashboard for **NCDTL-1** (1U CubeSat). Built to run first on **Flutter Web (Chrome)** while staying portable to **Windows Desktop**, with a shared `SimulationClock` and `SimulationState` designed for future subsystem extensions (Power, Thermal, ADCS, Payload, Communication, and OBSW).

---

## Run Instructions

### Prerequisites
- Flutter SDK `3.47.x` (Dart `3.13.x`) or newer
- Chrome (for Web) or Visual Studio C++ toolchain (for Windows Desktop)

### Run on Flutter Web (Chrome)
```bash
flutter pub get
flutter run -d chrome
```

### Run on Windows Desktop
```bash
flutter pub get
flutter run -d windows
```

### Run Static Analysis & Automated Tests
```bash
flutter analyze
flutter test
```

---

## Architecture

```text
lib/
  core/                    # Pure Dart (zero Flutter imports)
    constants/             # mission_constants.dart (all mission/WGS84/simulation constants)
    models/                # FramedVector3 (explicit frame tags), OrbitalElements, GroundStation, SimulationState
    time/                  # UTC <-> Julian Date, IAU-1982 GMST with configurable UT1-UTC, EoE/GAST
    frames/                # TEME <-> PEF <-> ITRS (ECEF), WGS84 ECEF <-> LLA, ENU, documented TEME -> GCRS
    clock/                 # Shared SimulationClock (play/pause, speed multiplier, seek, stream)
  orbit/                   # Pure Dart (zero Flutter imports)
    tle/                   # Synthetic 69-column NORAD TLE generator & modulo-10 checksum validator
    propagator/            # SGP4 wrapper via satellite_observer (^1.0.1, MIT, Vallado SGP4-VER)
    geometry/              # Topocentric ENU, azimuth, elevation, slant range, analytical range-rate
    passes/                # AOS/TCA/LOS detection with bisection/golden-section refinement & truncation flags
    eclipse/               # Astronomical Almanac / Meeus solar ephemeris + cylindrical Earth shadow model
    groundtrack/           # J2-corrected N rev / D days repeat-cycle solver & multi-day revisit statistics
    simulation_engine.dart # Orchestrator producing SimulationState
  export/                  # Deterministic CSV & JSON serializers + conditional Web/Desktop file saver
  ui/                      # Riverpod state layer + responsive 3D globe, 2D map, telemetry, tables & editors
test/                      # Unit, widget, exporter, and Python/Astropy CSV acceptance harness
```

### State Management Justification (Riverpod)
`flutter_riverpod` (`^3.5.0`) provides compile-time safe dependency injection, pure-Dart `ProviderContainer` testability, and granular `.select()` subscriptions so 30 fps clock playback only repaints time-varying telemetry/markers rather than rebuilding tables or decimated orbit curves. Future Power, Thermal, ADCS, Payload, Comm, and OBSW modules can subscribe directly to `sharedSimulationClockProvider` and `simulationProvider`.

---

## Astropy Reference Verification Harness

Place a Python/Astropy reference CSV at `test/fixtures/astropy_reference.csv` with headers such as:
```text
t_utc,x_teme_m,y_teme_m,z_teme_m,vx_teme_mps,vy_teme_mps,vz_teme_mps,x_itrs_m,y_itrs_m,z_itrs_m,lat_deg,lon_deg,alt_m,az_deg,el_deg,range_m,range_rate_mps
```
`test/orbit/tle_and_propagator_test.dart` and `test/orbit/acceptance_report_test.dart` include `AstropyReferenceHarness` to verify:
- Position error `<= 10 m`, Velocity error `<= 0.02 m/s`
- Ground track `<= 0.01 deg`
- Station slant range `<= 10 m`, Azimuth/Elevation `<= 0.01 deg` (below `89.5 deg` zenith singularity)

---

## Baseline Measured Results (NCDTL-1)

- **Generated Synthetic TLE**:
  - Line 1: `1 99901U 26001A   26327.00000000  .00000000  00000+0  00000+0 0  9995`
  - Line 2: `2 99901  97.4000   0.0000 0000000   0.0000   0.0000 15.21936487    06`
- **Baseline States**: `86,401` (`24 h` at `1 s` step from `2026-11-23T00:00:00Z`)
- **Nodal Orbital Period**: `94.677 min` (`0.0644%` vs `94.616 min`, within `<= 0.1%`)
- **WGS84 LLA ↔ ECEF Max Round-Trip Error**: `4.897e-9 m`
- **IST-GS-01 24 h Passes (`10°` mask)**: `3` complete passes (max elevations `10.86°`, `33.82°`, `46.92°`)
- **Cylindrical Eclipse (`24 h`)**: `16` events, `73.09%` sunlit fraction, `24.549 min` mean eclipse/orbit
- **Repeat Cycle**: `289 rev / 19 days` (`0.4100°` / `45.64 km` equatorial closure error)
- **7-Day Revisit (`IST-GS-01`, `10°` mask)**: `20` passes (`min 88.28 min`, `mean 490.68 min`, `max 779.51 min`)

---

## Assumptions & Known Limitations

1. **SGP4 Gravity & Mean Motion**: SGP4 propagation uses `satellite_observer` (`GravityModel.wgs72` by default, matching canonical Vallado SGP4 test vectors). Synthetic TLE mean motion is computed from Kepler's third law using `a = R_WGS84 + altitudeKm` and `mu_WGS84`, with `B* = 0`, `ndot/2 = 0`, `nddot/6 = 0` by default.
2. **Coordinate Frames & EOPs**: SGP4 outputs `TEME`. `TEME -> PEF -> ITRS` uses IAU-1982 GMST with configurable `UT1-UTC`, `xp`, and `yp` (all defaulting to `0.0`). An approximate `TEME -> GCRS` path (IAU-76 precession + leading-order IAU-80 nutation & Equation of Equinoxes, neglecting the ~0.02 arcsec J2000-GCRS frame bias) is implemented and documented.
3. **Solar & Eclipse Models**: Solar position uses the low-precision Astronomical Almanac / Meeus model (~0.01° accuracy over 1950–2050). Earth shadow uses a cylindrical model with spherical radius `6378.137 km` (no penumbra or atmospheric refraction).
4. **Offline Coastlines**: The 2D world map and 3D globe use embedded simplified continental vector polylines so the app runs completely offline without external map tile servers.
5. **Revisit Cadence**: Multi-day revisit scans at a `10 s` coarse step with sub-second bisection refinement on mask crossings to keep interactive station updates responsive.
