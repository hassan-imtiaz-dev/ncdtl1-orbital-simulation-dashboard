# NCDTL-1 reference package (Task 01)

Independent Python reference for testing the Flutter dashboard. Same TLE as the app:

    1 99901U 26001A   26327.00000000  .00000000  00000+0  00000+0 0  9995
    2 99901  97.4000   0.0000 0000000   0.0000   0.0000 15.21936487    06

Window: 2026-11-23 00:00:00 UTC, 86,401 states at 1 s. Station IST-GS-01: 33.51981 N, 73.17582 E, 0.5 km, 10 deg mask.

## Files
| File | Content |
|---|---|
| reference_eop0.csv | TEME r/v (km, km/s), ITRS r, geodetic lat/lon/alt, IST az/el/range/range-rate. Assumes UT1-UTC = 0, xp = yp = 0 (the dashboard default). |
| reference_astropy_eop.csv | ITRS r and IST az/el/range using Astropy's own UT1-UTC and polar motion. |
| passes_eop0.csv | AOS / TCA / LOS (sub-second AOS, LOS), max elevation, truncation flags. |
| eclipse_events.csv | Cylindrical-shadow ENTRY / EXIT times (low-precision Sun). |
| eop_used.json | The EOP values Astropy used. Put the same numbers into the dashboard to match reference_astropy_eop.csv. |
| make_reference.py | Generator (pip install sgp4 astropy numpy). |

## Key finding
Using Astropy's real UT1-UTC (about -0.082 s) and polar motion moves ITRS positions by up to about 43 m versus the EOP = 0 assumption.
The task tolerance is 10 m, so the team must state which EOP assumption the matched reference uses (ask the instructor), and set the same values in the app.

## How to test
- TEME position/velocity: compare `teme_*` columns with the app's SGP4 output (tolerance 10 m, 0.02 m/s).
- ECEF / ground track / station geometry: use reference_eop0.csv with the app at default EOP (0, 0, 0).
- Events: compare with passes_eop0.csv and eclipse_events.csv (tolerance 1 output step).
