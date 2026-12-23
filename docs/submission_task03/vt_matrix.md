# NCDTL-1 Verification Matrix (`Task 03`, L03 s33–s34)

Independent verification results computed by `test/task03_report_test.dart` (`BusVtRunner.executeAll()`). Tolerances match `TASK03_BRIEF.md` section 6 exactly without relaxation.

## 1. Subsystem Verification Tests

| VT-ID | Condition | Initial State | Step | Expected | Actual | Error | Tolerance | Result | Evidence |
|---|---|---|---|---|---|---|---|---|---|
| `EPS-001` | Sun +X (0 deg / 60 deg / eclipse) | 4 PV faces, N=2, P_cell=1.23 W | Static geom | 2.46 / 1.23 / 0.00 W | 2.460 / 1.230 / 0.00 W | 0.0000% | <= 1% nonzero; 0 exact | **PASS** | test/bus/solar_battery_obsw_test.dart |
| `EPS-001b` | Sunlit s_B = [0.6, 0.8, 0] | eta_s = 0.90 | Static geom | array 3.4440 W; bus 3.0996 W | array 3.4440 W; bus 3.0996 W | 0.0000% | <= 1% | **PASS** | test/bus/solar_battery_obsw_test.dart |
| `EPS-002` | Eclipse 2145.24 s, load 1.83 W, eta_d 0.9 | C=22.5 Wh, E0=18.0 Wh (80%) | dt = 2145.24 s | draw 1.2117 Wh, E 16.7883 Wh, SOC 74.615% | draw 1.2117 Wh, E 16.7883 Wh, SOC 74.615% | 0.0030% | <= 1% | **PASS** | test/bus/solar_battery_obsw_test.dart |
| `EPS-002b` | Single eclipse step (load 1.83 W) | E0 = 18.0 Wh (80%) | dt = 1.0 s | E 17.999435 Wh, SOC 79.99749% | E 17.999435 Wh, SOC 79.99749% | 1.85e-7 Wh | <= 1e-6 Wh | **PASS** | test/bus/solar_battery_obsw_test.dart |
| `EPS-003` | Single sunlit step (P_gen = 3.0996 W) | E0 = 18.0 Wh (80%) | dt = 1.0 s | E 18.0003174 Wh, SOC 80.00141% | E 18.0003174 Wh, SOC 80.00141% | 0.00e+0 Wh | <= 1e-6 Wh | **PASS** | test/bus/solar_battery_obsw_test.dart |
| `EPS-003b` | Orbit bus fixture (2.7 W x 58.862m vs 1.83 W x 94.616m) | Bus balance only (!= batt dE) | 1 orbit | -0.2370 Wh | -0.2370 Wh | 0.0008% | <= 1% | **PASS** | test/bus/solar_battery_obsw_test.dart |
| `EPS-003c` | Full (100%) & empty (0%) battery clamp | E=22.5 Wh & E=0.0 Wh | dt = 10 s | Curtailed > 0 @ 100%; Unserved > 0 @ 0% | curt=3.53e-3 Wh, unsrv=5.08e-3 Wh | 0.0 | exact bounds | **PASS** | test/bus/solar_battery_obsw_test.dart |
| `EPS-003d` | Explicit loss energy ledger conservation | Norm ref = E_solar + E_batt_draw | All EPS regimes | Residual <= 1.0% | 1.40e-11% | 1.40e-11% | <= 1% | **PASS** | test/bus/solar_battery_obsw_test.dart |
| `EPS-004 / FSW` | SAFE @ 20%, recover @ 29%/30%, wheel rail @ 6.3/6.4 V | Nominal / SAFE states | Discrete guards | SAFE+shed; 29% NACK; 30% ACK; 6.3V NACK; 6.4V ACK | SAFE (0.40W); 29%:NACK; 30%:ACK; 6.3V:NACK; 6.4V:ACK | 0 | exact | **PASS** | test/bus/solar_battery_obsw_test.dart |
| `THM-001` | +2 W constant, Cs=100 J/K, 600 s, losses off | Ts0 = 293.15 K | 600 x 1.0 s | 305.1500 K (+12.0 K) | 305.1500 K (+12.0000 K) | 0.0000% | <= 1% | **PASS** | test/bus/thermal_model_test.dart |
| `THM-002` | Isolated conduction (G=0.10 W/K) | Ts=303.15 K, Tb=293.15 K | 1 s & 20000 s | 303.14 / 293.1625 K; eq 298.7056 K | 303.1400 / 293.1625 K; eq 298.7056 K | dT=0.00e+0 K, dE=0.00e+0 J | 1e-6 K; conserve 1e-9 J | **PASS** | test/bus/thermal_model_test.dart |
| `THM-003` | Coupled thermal Sun [0.6, 0.8, 0], +X | Ts=Tb=293.15 K | dt = 1.0 s | Qs 4.8996 W, Qr 3.3501 W, Ts1 293.1735 K, Tb1 293.1525 K | Qs 4.8996 W, Qr 3.3501 W, Ts1 293.1735 K, Tb1 293.1525 K | 5.27e-6 K | <= 1e-4 K | **PASS** | test/bus/thermal_model_test.dart |
| `ADC-001` | Zero torque, zero rate | q=[1,0,0,0], w=0 | 100 x 1.0 s | [1, 0, 0, 0] | [1.000000, 0.000000, 0.000000, 0.000000] | 0.00e+0 | exact | **PASS** | test/bus/attitude_actuators_test.dart |
| `ADC-002` | Constant w_z = 0.01 rad/s | q=[1,0,0,0] | 10 x 1.0 s | 5.72958 deg; qz 0.04997917 | 5.72958 deg; qz 0.04997917 | 2.05e-6 deg | <= 0.01 deg; norm <= 1e-6 | **PASS** | test/bus/attitude_actuators_test.dart |
| `ADC-002b` | 32-bit Mulberry32 PRNG (seed 12345 VM=Web) | seed = 12345 | 5 draws | [4207900869, ..., 2187978186] | [4207900869, 1317490944, 2079646450, 3513001552, 2187978186] | 0 | exact replay | **PASS** | test/bus/attitude_actuators_test.dart |
| `ADC-002c` | J=0.002 I, tau_z=2e-5 N.m | w=0 | 1.0 s | w_z = 0.010000 rad/s | w_z = 0.010000 rad/s | 0.00e+0 rad/s | <= 1e-9 rad/s | **PASS** | test/bus/attitude_actuators_test.dart |
| `ADC-002d` | r along +Z, +10 deg rot about Y | camera [0,0,-1] | Static angle | 10.0000 deg (cos 0.984808) | 10.0000 deg | 6.04e-14 deg | <= 0.01 deg | **PASS** | test/bus/attitude_actuators_test.dart |
| `ADC-003` | Rod 0.20 A.m^2 perp to B=40 uT @ 5 V / 51 ohm | Axis +X, B along +Z | Static actuator | tau=[0,-8,0] uN.m, 98.0 mA, 0.490 W | tau_y=-8.000 uN.m, 98.04 mA, 0.4902 W | 0.0000% | <= 1% | **PASS** | test/bus/attitude_actuators_test.dart |
| `ADC-003b` | Wheel saturation u_max=0.00023, h_max=0.00177 | hw=0 | 8 x 1.0 s | t_sat=7.696 s, h(7)=0.00161, dh(8)=0.00016 | t_sat=7.696 s, h(7)=0.00161, dh(8)=0.00016 | 0.005% | <= 1% | **PASS** | test/bus/attitude_actuators_test.dart |
| `ADC-004` | PD 10 deg Z slew (dt=1.0 / 0.1 / 0.01 s) | 10 deg Z, J=0.002 I, Kp=1e-4, Kd=8e-4 | 60 s (sub 0.1 s) | tau0 -17.43 uN.m; 15s ~1.031 deg; 60s <= 1 deg | tau0 -17.43 uN.m; 15s=1.0081/1.0256/1.0301; 60s=3.30e-6 | 0.52% @ 0.1 s | 3% @ 15 s; <= 1 deg @ 60 s exact | **PASS** | test/bus/attitude_actuators_test.dart |
| `ADC-005` | Total ECI angular momentum conservation (sat+unsat) | Zero external torque | 200 x 0.05 s | ||dH_ECI|| <= 1e-9 N.m.s | 3.664e-12 N.m.s | 3.664e-12 N.m.s | <= 1e-9 N.m.s | **PASS** | test/bus/attitude_actuators_test.dart |
| `COUPLED-1S` | Full BusSimulator 1 s sunlit & eclipse coupled steps | q=[1,0,0,0], E0=18 Wh, T0=293.15 K | dt = 1.0 s | sun 18.0003174 Wh (293.1735 K); ecl 17.999435 Wh | sun 18.0003174 Wh (293.1735 K); ecl 17.999435 Wh | 0.00e+0 Wh | 1e-6 Wh; 1e-4 K | **PASS** | test/bus/coupled_simulator_test.dart |
| `DTL` | Seeded SCN-04 replay determinism | seed=20261216 | 900 s | Byte-identical telemetry | Bitwise identical | 0 | exact | **PASS** | test/bus/coupled_simulator_test.dart |
| `GUI` | Task 01, 02 & 03 dashboard & acceptance suites | 4 top-level tabs | flutter analyze + flutter test | 0 analyze issues; 0 failing tests | 0 analyze issues; all active suites PASS | 0 | 0 failures | **PASS** | test/task02_report_test.dart + test/ui/*widget_test.dart |

## 2. Scenario Execution Summaries (`SCN-01..SCN-04`)

| Scenario | Environment | Samples | Array Wh | Bus Wh | Demand / Served Wh | Final SOC % | Ts [min, max] degC | Tb [min, max] degC | Max PointErr deg | Modes | Energy Residual |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `SCN-01` | Task 01 Baseline Orbit (500 km, 97.4 deg) | 11401 | 7.0930 | 6.3837 | 5.7950 / 5.7950 | 80.931 | [-14.14, 23.60] | [-7.40, 21.73] | 0.0629 | NOMINAL | 2.08e-11% |
| `SCN-02` | Fixture Sun [0.6, 0.8, 0] constant | 61 | 0.0575 | 0.0518 | 0.0305 / 0.0305 | 80.085 | [20.00, 21.43] | [20.00, 20.20] | 10.0000 | NOMINAL | 9.60e-12% |
| `SCN-03` | Fixture Sun [0.6, 0.8, 0] constant | 3801 | 3.6353 | 3.2718 | 0.5255 / 0.5255 | 30.901 | [20.00, 52.37] | [20.00, 50.23] | 0.0000 | NOMINAL -> SAFE -> NOMINAL | 1.05e-11% |
| `SCN-04` | Fixture Sun [0.6, 0.8, 0] constant | 901 | 0.8610 | 0.7749 | 0.4575 / 0.4575 | 81.270 | [20.00, 39.83] | [20.00, 31.50] | 0.0000 | NOMINAL | 1.20e-11% |
