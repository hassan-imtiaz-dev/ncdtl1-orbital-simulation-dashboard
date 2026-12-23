# NCDTL-1 Spacecraft Bus Simulator: Equations, Solver Settings & Initial Conditions (`Task 03`)

This document specifies the exact mathematical models, units, initial conditions, and numerical integrators implemented in `lib/bus/` (`L03 s8–s29`). Internal computation uses SI units everywhere except battery capacity / energy (`Wh`, converted via `3600 s/Wh`) and temperature limit comparisons (`degC = K - 273.15`).

---

## 1. Coupled 1 s Execution Loop & Solver Settings (`L03 s29`)

- **Fixed output cadence**: $\Delta t_{\text{out}} = 1.0\text{ s}$ (`BusParameters.outputStepSeconds`, **A**).
- **Internal attitude sub-stepping**: $\Delta t_{\text{sub}} = 0.1\text{ s}$ (`10` sub-steps per output second, **A**).
  - **Attitude Integrator (`BusSimulator.attitudeIntegratorName`)**: **Semi-Implicit Euler + Discrete Quaternion Kinematics (`RigidBodyModel.stepSemiImplicitEuler`)** — identical to `ADC-004` (`L03 s22`, `s29`):
    1. Clip commanded reaction-wheel momentum increment $\Delta h_w$ against $u_{\max} \Delta t_{\text{sub}}$ and $[-h_{\max}, +h_{\max}]$, then compute actual rate $\dot{h}_w = \Delta h_w / \Delta t_{\text{sub}}$ (`ReactionWheelModel.step`).
    2. Compute net angular acceleration $\dot{\boldsymbol{\omega}} = J^{-1}\bigl(\boldsymbol{\tau}_{\text{ext}} - A\,\dot{\mathbf{h}}_w - \boldsymbol{\omega} \times (J\boldsymbol{\omega} + A\,\mathbf{h}_w)\bigr)$, update $\boldsymbol{\omega}_{k+1} = \boldsymbol{\omega}_k + \dot{\boldsymbol{\omega}}\Delta t_{\text{sub}}$.
    3. Advance orientation using the updated angular velocity $\boldsymbol{\omega}_{k+1}$ via exact discrete quaternion increment $\delta q(\boldsymbol{\omega}_{k+1}, \Delta t_{\text{sub}})$.
  - **Step-size convergence documented in `ADC-004`** (`10°` Z slew, $J = 0.002 I\text{ kg}\cdot\text{m}^2$, $K_p = 10^{-4}\text{ N}\cdot\text{m/rad}$, $K_d = 8\times 10^{-4}\text{ N}\cdot\text{m}\cdot\text{s/rad}$):
    - $\Delta t = 1.0\text{ s} \rightarrow 1.0080^\circ$ at $t = 15\text{ s}$
    - $\Delta t = 0.1\text{ s} \text{ (default)} \rightarrow 1.0256^\circ$ at $t = 15\text{ s}$, $3.30\times 10^{-6\circ}$ at $t = 60\text{ s}$
    - $\Delta t = 0.01\text{ s} \rightarrow 1.0301^\circ$ at $t = 15\text{ s}$
    - $\Delta t = 0.001\text{ s} \rightarrow 1.0306^\circ$ at $t = 15\text{ s}$
- **PRNG (`DeterministicPrng`)**: 32-bit Mulberry32 using explicit `& 0xFFFFFFFF` masking (zero 64-bit integer operations so Dart VM and `dart2js` Chrome Web produce bitwise-identical sequences; seed `12345` first 5 `uint32` outputs pinned to `[4207900869, 1317490944, 2079646450, 3513001552, 2187978186]`).

---

## 2. Solar Array & EPS (`L03 s8–s11`)

Given body-to-ECI rotation $R(q) \in SO(3)$, unit Sun vector $\hat{\mathbf{s}}_{\text{ECI}}$, sunlit flag $L \in \{0, 1\}$ (from Task 01 cylindrical shadow model in orbit mode):

$$\hat{\mathbf{s}}_B = R(q)^T \hat{\mathbf{s}}_{\text{ECI}}$$

$$P_i = N_{\text{cells}} \, P_{\text{cell}} \, \max(0,\, \hat{\mathbf{n}}_i \cdot \hat{\mathbf{s}}_B) \, L \, k_i \quad [\text{W}], \quad i \in \{+X, -X, +Y, -Y\}$$

$$P_{\text{array}} = \sum_i P_i \quad [\text{W}], \qquad P_{\text{gen,bus}} = \eta_s P_{\text{array}} \quad [\text{W}], \qquad \dot{E}_{\text{EPS,loss}} = (1 - \eta_s) P_{\text{array}} \quad [\text{W}]$$

Constants: $N_{\text{cells}} = 2$ (**A**), $P_{\text{cell}} = 1.23\text{ W}$ (**V**), $k_i = 1.0$ (**A**), $\eta_s = 0.90$ (**A**).

---

## 3. Battery & Energy Conservation Ledger (`L03 s13–s15`)

Let $\Delta t_h = \Delta t / 3600\text{ h}$ and net bus power $\Delta P = P_{\text{gen,bus}} - P_{\text{load}}\text{ [W]}$. Before updating, $E_k \in [0, C]$ is enforced ($C = 22.5\text{ Wh}$ baseline provisional; $28.8\text{ Wh}$ variant `TBD`):

- **Charging ($\Delta P \ge 0$)**:
  - Served demand $E_{\text{served}} = P_{\text{load}}\Delta t_h$; $E_{\text{unserved}} = 0$.
  - Surplus available $E_{\text{surplus}} = \Delta P \Delta t_h$; ideal stored increment $\eta_c E_{\text{surplus}}$ clipped to headroom $C - E_k$:
    - $E_{\text{stored}} = \min(\eta_c E_{\text{surplus}}, C - E_k)$, $E_{\text{curt}} = \max(0,\, E_{\text{surplus}} - E_{\text{stored}}/\eta_c)$
    - Explicit charge loss: $E_{\text{loss,chg}} = (1 - \eta_c)\,(E_{\text{surplus}} - E_{\text{curt}})$
- **Discharging ($\Delta P < 0$)**:
  - Required withdrawal $E_{\text{req,batt}} = |\Delta P|\Delta t_h / \eta_d$, clipped to $E_k$:
    - $E_{\text{drawn}} = \min(E_k, E_{\text{req,batt}})$, $E_{\text{served}} = P_{\text{gen,bus}}\Delta t_h + \eta_d E_{\text{drawn}}$
    - $E_{\text{unserved}} = \max(0,\, |\Delta P|\Delta t_h - \eta_d E_{\text{drawn}})$
    - Explicit discharge loss: $E_{\text{loss,dis}} = (1 - \eta_d)\,E_{\text{drawn}}$

$$\text{SOC}_k = 100\,\frac{E_k}{C}\;[\%], \qquad E_{\text{loss}} = E_{\text{EPS,loss}} + E_{\text{loss,chg}} + E_{\text{loss,dis}}$$

**Conservation check** (all losses computed explicitly, never as remainders):

$$E_{\text{residual}} = E_{\text{solar}} - \bigl(E_{\text{served}} + \Delta E_{\text{batt}} + E_{\text{loss}} + E_{\text{curt}}\bigr), \qquad r_{\text{cons}} = \frac{|E_{\text{residual}}|}{\max(10^{-12},\, E_{\text{solar}} + E_{\text{batt,draw}})} \le 0.01$$

*(Note: normalizing by $E_{\text{solar}} + E_{\text{batt,draw}}$ keeps the conservation denominator well-conditioned during eclipse when $E_{\text{solar}} = 0$, documented as **A** and in `ISS-22`.)*

---

## 4. Two-Node Lumped Thermal Model (`L03 s16–s19`)

Nodes: Structure ($T_s$, $C_s = 100\text{ J/K}$) and Battery ($T_b$, $C_b = 80\text{ J/K}$). Only Structure absorbs external solar flux and radiates to deep space ($T_{\text{space}} = 3\text{ K}$); Albedo and Earth IR are disabled (**A**):

$$Q_{\text{solar}} = \alpha \, A_{\text{abs}} \, S \, \max(0,\, \hat{\mathbf{n}}_{\text{thm}} \cdot \hat{\mathbf{s}}_B) \, L \quad [\text{W}]$$
$$Q_{\text{cond}} = G \, (T_s - T_b) \quad [\text{W}] \quad (\text{equal and opposite})$$
$$Q_{\text{rad}} = \varepsilon \, \sigma \, A_{\text{rad}} \, \bigl(T_s^4 - T_{\text{space}}^4\bigr) \quad [\text{W}]$$

$$T_{s,k+1} = T_{s,k} + \frac{Q_{\text{solar}} + Q_{\text{int},s} + Q_{\text{disturb}} - Q_{\text{cond}} - Q_{\text{rad}}}{C_s}\,\Delta t \quad [\text{K}]$$
$$T_{b,k+1} = T_{b,k} + \frac{Q_{\text{int},b} + Q_{\text{cond}}}{C_b}\,\Delta t \quad [\text{K}]$$

Default thermal face: $\hat{\mathbf{n}}_{\text{thm}} = +X$ (selectable over $\pm X, \pm Y, \pm Z$, **A**). Verified limits flagged on Structure: `C02 EPS [-20, +70] degC`, `C04 Solar [-40, +80] degC`, `C05 OBC [-25, +65] degC`. Battery & ADCS limits stay **`TBD`** and never trigger flags.

---

## 5. Attitude Kinematics, Dynamics, Control & Actuators (`L03 s20–s26`)

- **Quaternion**: scalar-first $q = [q_0, q_1, q_2, q_3]^T$ (body-to-ECI), $q_{k+1} = \text{normalize}(q_k \otimes [\cos(|\boldsymbol{\omega}|\Delta t/2), \hat{\boldsymbol{\omega}}\sin(|\boldsymbol{\omega}|\Delta t/2)]^T)$.
- **Pointing error**: $\hat{\mathbf{b}}_{\text{ECI}} = R(q)[0,0,-1]^T$, $\hat{\mathbf{d}} = -\mathbf{r}/\|\mathbf{r}\|$, $\theta_{\text{err}} = \arccos(\text{clamp}(\hat{\mathbf{b}}_{\text{ECI}} \cdot \hat{\mathbf{d}}, -1, 1))$.
- **Nadir desired attitude (`A`)**: body $-Z \to \hat{\mathbf{d}}$ (nadir), body $+X \to \text{proj}_{\perp}(-Z)\mathbf{v}$ (along-track velocity), $+Y = (+Z) \times (+X)$.
- **PD Control**: $q_e = q^* \otimes q_{\text{desired}}$ chosen with $q_{e,0} \ge 0$, $\boldsymbol{\tau}_{\text{desired}} = 2 K_p \text{vec}(q_e) - K_d (\boldsymbol{\omega} - \boldsymbol{\omega}_{\text{ref}})$, $\mathbf{u} = -\boldsymbol{\tau}_{\text{desired}}$.
- **Reaction wheels**: $u_{\max} = 0.00023\text{ N}\cdot\text{m}$, $h_{\max} = 0.00177\text{ N}\cdot\text{m}\cdot\text{s}$, motor rail gate $V_{\text{rail}} \ge 6.4\text{ V}$.
- **Magnetorquer**: $\boldsymbol{\tau}_{\text{rod}} = \mathbf{m} \times \mathbf{B}_{\text{body}}$, $I = V/R$, $P = V^2/R$ ($m_{\max} = 0.20\text{ A}\cdot\text{m}^2$, $R = 51\ \Omega$, $V_{\max} = 5\text{ V}$). For full-orbit runs without external geomagnetic files, $\mathbf{B}_{\text{ECI}}$ uses a simple Earth dipole ($B_0 = 31.2\ \mu\text{T}$, **A**).

---

## 6. Default Initial Conditions per Scenario

| Parameter | `SCN-01` (Nominal Orbit) | `SCN-02` (PD & Actuators) | `SCN-03` (Fault & Recovery) | `SCN-04` (Thermal & Replay) |
|---|---|---|---|---|
| **Environment** | Task 01 Baseline Orbit (`500 km, 97.4 deg`), 11,400 s | Fixture Sun `[0.6, 0.8, 0]` constant, 60 s | Fixture Sun `[0.6, 0.8, 0]` constant, 3,800 s | Fixture Sun `[0.6, 0.8, 0]` constant, 900 s |
| **Initial $q_0$** | Desired nadir attitude at $t_0$ (**A**) | `10 deg` about $+Z$ | `[1, 0, 0, 0]` | Desired nadir / fixed target |
| **Initial $\boldsymbol{\omega}_0$** | Orbital pitch rate (nadir) | `[0, 0, 0]` rad/s | `[0, 0, 0]` rad/s | `[0, 0, 0]` rad/s |
| **Battery $E_0 / C$** | `18.0 Wh / 22.5 Wh` (`80 %`) | `18.0 Wh / 22.5 Wh` (`80 %`) | `18.0 Wh` -> `20 %` fault at `60 s` | `18.0 Wh / 22.5 Wh` (`80 %`) |
| **Initial $T_{s,0}, T_{b,0}$** | `293.15 K` (`20.0 degC`) | `293.15 K` (`20.0 degC`) | `293.15 K` (`20.0 degC`) | `293.15 K`, `+2 W` on $0..600\text{ s}$ |
| **Actuators in load** | `false` (`OFF`, **A**) | `false` (`OFF`, **A**) | `false` (`OFF`, **A**) | `false` (`OFF`, **A**) |
