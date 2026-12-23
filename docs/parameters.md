# NCDTL-1 Spacecraft Bus Parameters (`Task 03`)

Generated directly from `lib/bus/config/bus_parameters.dart` (`BusParameters.catalog`, 41 tagged entries).

Every parameter carries one provenance tag: **`V`** (verified reference), **`A`** (assumption), **`D`** (derived), or **`TBD`** (unknown; kept `null`, never replaced with `0`).

| ID | Group | Parameter | Value | Unit | Tag | Slide Ref | Notes |
|---|---|---|---|---|---|---|---|
| `SOL-01` | Solar | PV Faces (outward unit normals) | `4: +X, -X, +Y, -Y` | unit vectors | **A** | L03 s8 | Four 1U side panels; -Z camera & +Z antenna faces carry no PV cells. |
| `SOL-02` | Solar | Cells per face (N) | `2` | cells/face | **A** | L03 s8 | - |
| `SOL-03` | Solar | Cell peak power BOL (P_cell) | `1.23` | W | **V (reference)** | L03 s8 | Matches C04 ISISPACE 1U solar panel BOL cell rating. |
| `SOL-04` | Solar | Incidence/degradation factor (k_i) | `1` | - | **A** | L03 s10 | - |
| `SOL-05` | Solar | EPS conversion efficiency (eta_s) | `0.90` | - | **A** | L03 s8 | - |
| `SOL-06` | Solar | Solar constant (S) | `1361` | W/m^2 | **V** | L03 s8 | - |
| `BAT-01` | Battery | Capacity (C) | `22.5 (28.8 unresolved)` | Wh | **A (provisional)** | L03 s13 | 28.8 Wh C03 alternative remains unresolved (see Task 02 ISS-03). |
| `BAT-02` | Battery | Initial energy / SOC | `18.0 Wh / 80 %` | Wh / % | **A** | L03 s13 | - |
| `BAT-03` | Battery | Charge / discharge efficiency (eta_c, eta_d) | `0.90, 0.90` | - | **A** | L03 s13 | - |
| `LOD-01` | Load | Nominal total load | `1.83` | W | **A (scenario)** | L03 s12 | 0.40 W essential C05 OBC (V) + 1.43 W nonessential scenario budget (A). |
| `LOD-02` | Load | Include actuator power in bus load | `false (OFF; wheels/rods logged separately)` | bool | **A** | L03 s12, s24 | Optional toggle in Bus Simulator; scenario fixtures keep 1.83 W. |
| `FSW-01` | OBSW | SAFE mode entry threshold | `SOC <= 20 % (4.50 Wh)` | % / Wh | **A** | L03 s15, s28 | - |
| `FSW-02` | OBSW | SAFE recovery criteria | `SOC >= 30 % (6.75 Wh), healthy, command` | % / Wh | **A** | L03 s28 | - |
| `FSW-03` | OBSW | Pointing-fault threshold | `null (TBD)` | deg | **TBD** | L03 s28 | D06-A unavailable; configurable in fault injection panel without guessing a default. |
| `RAL-01` | Rails | Wheel motor rail & digital rail specs | `6.4–16.8 V; 3.3 V` | V | **V** | L03 s24 | - |
| `RAL-02` | Rails | Nominal motor rail supply | `7.2` | V | **A** | L03 s13, s24 | Illustrative 2S battery bus voltage; ICEPS2 rail adaptation remains OPEN (ISS-02). |
| `THM-01` | Thermal | Initial temperatures (Ts = Tb) | `293.15 (20.00 degC)` | K | **A** | L03 s19 | - |
| `THM-02` | Thermal | Heat capacities (Cs, Cb) | `100, 80` | J/K | **A** | L03 s19 | - |
| `THM-03` | Thermal | Structure-battery conductance (G) | `0.10` | W/K | **A** | L03 s19 | - |
| `THM-04` | Thermal | Absorptivity / emissivity (alpha, epsilon) | `0.60, 0.80` | - | **A** | L03 s19 | - |
| `THM-05` | Thermal | Effective non-PV absorbing / radiating area | `0.01 / 0.01 (+X default normal)` | m^2 | **A** | L03 s19 | Absorbing face normal selectable in UI; open item for instructor. |
| `THM-06` | Thermal | Deep space sink temperature (T_space) | `3` | K | **A** | L03 s19 | - |
| `THM-07` | Thermal | Internal heat dissipation (structure / battery) | `0.8, 0.2` | W | **A** | L03 s19 | - |
| `THM-08` | Thermal | Stefan-Boltzmann constant (sigma) | `5.670374419e-8` | W/(m^2 K^4) | **V** | L03 s17 | - |
| `THM-09` | Thermal | Albedo & Earth IR heating | `disabled in starter run` | - | **A** | L03 s19 | - |
| `LIM-01` | Limits | C02 EPS temperature limits | `-20 to +70` | degC | **V (course reference)** | L03 s19 | - |
| `LIM-02` | Limits | C04 Solar panels temperature limits | `-40 to +80` | degC | **V** | L03 s19 | - |
| `LIM-03` | Limits | C05 Computer temperature limits | `-25 to +65` | degC | **V** | L03 s19 | - |
| `LIM-04` | Limits | Battery & ADCS temperature limits | `null (TBD)` | degC | **TBD** | L03 s19 | Unknown in L03 & D05 unavailable; never guessed and never flagged as pass. |
| `ADC-01` | Attitude | Initial attitude & rate (q0, omega0) | `[1,0,0,0], 0` | - / rad/s | **A** | L03 s7 | - |
| `ADC-02` | Attitude | Inertia tensor (J) | `0.002 I (1.2 kg cube, a=0.10 m)` | kg*m^2 | **A (test)** | L03 s22 | Task 02 mass properties incomplete (C08 null), so 0.002 I is an explicit test value. |
| `ADC-03` | Attitude | Camera boresight (body frame) | `[0, 0, -1]` | unit vector | **V** | L03 s6 | - |
| `ADC-04` | Attitude | Nominal orbit initial attitude (Scenario 01) | `Nadir-aligned at t0 (identity acquisition toggle)` | mode | **A** | L03 s26 | Fixed-target PD tests always keep q0=[1,0,0,0]. |
| `SEN-01` | Sensors | Gyro bias / white noise sigma | `0.001 / 0.0001` | rad/s | **A** | L03 s23 | - |
| `SEN-02` | Sensors | Orbit magnetic field model (B_ECI) | `Simple Earth dipole B0=31.2 uT (40 uT in ADC-003)` | T | **A** | L03 s23, s25 | Slides specify only the 40 uT test input; dipole used for orbit runs. |
| `WHL-01` | Wheels | Max momentum storage (h_max) | `0.00177` | N*m*s | **V** | L03 s24 | - |
| `WHL-02` | Wheels | Reaction wheel torque cap (u_max) | `0.00023` | N*m | **A (pilot)** | L03 s24 | - |
| `WHL-03` | Wheels | Reaction wheel power @ 2000 rpm | `0.18` | W | **V** | L03 s24 | - |
| `ROD-01` | Rods | Magnetorquer dipole / resistance / max voltage | `0.20 / 51 / 5` | A*m^2 / ohm / V | **V** | L03 s25 | - |
| `CTL-01` | Control | PD gains (Kp, Kd) | `1e-4, 8e-4` | N*m/rad, N*m*s/rad | **A (D06-A)** | L03 s26 | - |
| `OBC-01` | OBC | C05 iOBC supply voltage / average power | `3.3 / 0.4` | V / W | **V** | L03 s27 | - |
