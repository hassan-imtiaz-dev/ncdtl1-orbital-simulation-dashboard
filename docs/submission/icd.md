# NCDTL-1 Interface Control Document (Physical & Digital ICD)

**Source of Truth**: Lecture L02 slides (`L02 s21`, `L02 s22`).  
**Unavailable Source Documents**: `D05-A`, `D05-B`, `D05-C`, `D07`, `D08-A`, `R01`, `S01` are **not available**; therefore all Physical ICD items remain **`OPEN`** and all Digital Interface Contracts (`DIF-01..08`) are flagged **`PROVISIONAL - replace with D07`**.

---

## 1. Physical ICD (`L02 s21`)

| ID | Interface | Side A | Side B | Open Engineering Question | Status | Risk |
|---|---|---|---|---|---|---|
| `PICD-01` | EPS to wheel motor rail | `C02` ICEPS2 Type A | `C06` CW0017 wheels (×3) | Does a `6.4–16.8 V` rail exist on ICEPS2, or is DC-DC conversion needed? | **OPEN** | HIGH |
| `PICD-02` | OBC to camera | `C05` iOBC | `C11` KissCAM V2.0 | UART vs `RS422/RS485` electrical and protocol adaptation needed? | **OPEN** | HIGH |
| `PICD-03` | Radio to antenna | `C09` TRXVU | `C10` VHF/UHF antenna | RF connector standard, coax bend radius, and band compatibility? | **OPEN** | HIGH |
| `PICD-04` | Structure to boards | `C01` 1U structure | `C02/C05/C09/C06/C07/C08/C11/AUX` | PC104 mounting, rail thickness, `1.0–2.5 mm` radial margins, and `35.65 mm` Z-bay height vs `47 mm` `C07-3`? | **OPEN** | HIGH |

---

## 2. Digital Interface Contracts `DIF-01..08` (`L02 s22`)

Every contract is enforced by `DigitalContractValidator` (`lib/interfaces/digital_contracts.dart`), which rejects any contract missing `unit`, `frame`, `cadence`, or `validRange`, and validates runtime payloads before consumption.

| ID | Name | Producer | Consumer | Key Signals (`unit`, `frame`, `cadence`, `validRange`) | Status |
|---|---|---|---|---|---|
| `DIF-01` | Orbit State | T01 Propagator / OBC | ADCS, Payload, Ground/UI | `time_utc` (`s`, `UTC`, `1 Hz`), `position_m` (`m`, `TEME/ITRS`, `1 Hz`, `[6.4e6, 7.2e6]`), `velocity_mps` (`m/s`, `TEME/ITRS`, `1 Hz`, `[6500, 8200]`), `frame_tag` | `PROVISIONAL - replace with D07` |
| `DIF-02` | Environment State | T01 Environment Engine | EPS, Thermal, ADCS, Payload | `sun_unit_vec` (`dimensionless`, `TEME`, `1 Hz`, `[-1, 1]`), `is_sunlit` (`bool`, `Earth-Shadow`, `1 Hz`), `ist_visible` (`bool`, `ENU`, `1 Hz`) | `PROVISIONAL - replace with D07` |
| `DIF-03` | EPS State | `C02` ICEPS2 / `C03` | OBC, Thermal, UI | `bus_voltage_v` (`V`, `EPS-Bus`, `1 Hz`, `[3.0, 8.6]`), `net_power_w` (`W`, `EPS-Bus`, `1 Hz`, `[-20, 20]`), `battery_energy_wh` (`Wh`, `Battery-2S`, `0.2 Hz`, `[0, 28.8]`) | `PROVISIONAL - replace with D07` |
| `DIF-04` | ADCS State | `C08` / `C06` / `C07` | OBC, Payload, UI | `attitude_err_deg` (`deg`, `Body-to-LVLH`, `1 Hz`, `[0, 180]`), `body_rate_dps` (`deg/s`, `Body XYZ`, `1 Hz`, `[-30, 30]`), `wheel_momentum_mnms` (`mN.m.s`, `Body XYZ`, `1 Hz`, `[-1.77, 1.77]`) | `PROVISIONAL - replace with D07` |
| `DIF-05` | OBSW Commands & Telemetry | `C05` iOBC | Camera, ADCS, Radio, IST | `mode_id` (`enum`, `OBSW-StateMachine`, `0.1 Hz / event`), `cmd_seq` (`count`, `OBSW-Packet`, `event`, `[0, 65535]`), `queue_bytes` (`B`, `OBSW-Storage`, `0.2 Hz`, `[0, 2e9]`) | `PROVISIONAL - replace with D07` |
| `DIF-06` | Payload & Image Metadata | `C11` KissCAM V2.0 | OBC Storage, `C09` Radio | `image_bytes` (`B`, `Payload-Frame`, `per capture`, `[1000, 1e7]`), `off_nadir_deg` (`deg`, `Body -Z Nadir`, `per capture`, `[0, 30]`), `target_sun_elev_deg` (`deg`, `ENU`, `per capture`, `[10, 90]`) | `PROVISIONAL - replace with D07` |
| `DIF-07` | Radio & Link State | `C09` TRXVU + `C10` | OBC, IST Ground, UI RF | `tx_power_dbm` (`dBm`, `RF-Port`, `1 Hz`, `[0, 27]`), `bitrate_bps` (`bit/s`, `RF-Link`, `1 Hz`, `[1200, 9600]`), `link_margin_db` (`dB`, `IST-Downlink`, `1 Hz`, `[-20, 40]`) | `PROVISIONAL - replace with D07` |
| `DIF-08` | Dashboard Export & Config | Designer / Sim UI | Exporters, Optimizer View | `sim_elapsed_s` (`s`, `UTC-Epoch-Offset`, `1-30 Hz`, `[0, 2592000]`), `export_format` (`enum`, `File-Schema`, `on export`, `CSV, JSON`) | `PROVISIONAL - replace with D07` |
