# NCDTL-1 Task 04 Demo Checklist

1. **Launch Dashboard & Inspect Mission Ops Disclosures**:
   - Run `flutter run -d chrome` and click the **Mission Ops** tab.
   - Verify honest disclosures banner:
     - `C09 TRXVU`: `ISIS-CDP-DSH-0001` lists `145.8-146 MHz` UL / `435-438 MHz` DL (**`A - band option to be specified at order`**).
     - `C10 Antenna`: unverified (`EVIDENCE` blocks all 41 passes).
     - `XCAM C3D` reference optics swap mass delta (`1268.5 g` known, `-98.5 g` reserve balance).
     - `C02 EPS` cold-limit thermal violation (`-20.0 °C` crossed down to `-23.40 °C`).
2. **Minimum Required Live Demo Cases**:
   - **Aligned IST Pass + Rotator Mount**: Switch to **3D Ground Station & Passes** sub-view, scrub **Committed Playback** cursor to Pass #3 (`2026-11-23T14:17:42Z`), observe `3D` crossed-Yagi array tracking spacecraft `(Az, El)`, pre-positioned overlap azimuths, and `GS-ANT`..`GS-PC` equipment nodes.
   - **Negative RF Margin Block**: Switch mode to `EVIDENCE` (`Z-Axis Linear Dipole`) vs `FEASIBLE_TEST` (`Passes 15 & 29`), confirm blocked pass reasons and link gates (`CMD UL` / `HK DL` / `IMG DL`).
   - **SAFE Mode & Recovery Guards**: Show `MIS-03` (`18%` -> `SAFE`) and `MIS-04` (`28%` rejected / `32%` recovered with command + health) in `test/ops/mission_ops_test.dart`.
   - **Interrupted Transfer, Duplicate Suppression, & SHA-256 Reassembly**: Open **Images & Reassembly** sub-view, verify `IMG-0001` (`1,310,720 B = 20,480 x 64 B`, transferred across Passes `[3, 4, 5, 6]`, matching original and reconstructed `SHA-256`).
3. **Headless 14-Day CLI & Exports**:
   - Run `dart run tool/run_14day_mission.dart` to regenerate `docs/submission_task04/logs/*`.
   - Verify **Export** menu (`T04 Passes`, `Captures`, `Thermal Violations`, `Telemetry`, `Summary JSON`) produces non-empty CSV/JSON.
