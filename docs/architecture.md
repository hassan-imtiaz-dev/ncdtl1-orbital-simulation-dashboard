# NCDTL-1 Spacecraft System Architecture

**Source of Truth**: Lecture L02 slides (`L02 s11`, `L02 s13–s22`).  
**Mission Application**: Optical imaging over Pakistan (`KissCAM V2.0`) and bidirectional telemetry/message/imagery exchange with `IST-GS-01` (`33.51981° N, 73.17582° E, 500 m, 10° mask`).

---

## 1. Functional Block Architecture (`L02 s11`)

```text
          +---------------------------------------------------+
          |       SUPPORTING SUBSYSTEMS: STRUCTURE & THERMAL  |
          |  C01 1U Frame, Rails, AUX Harness, Thermal Cycles |
          +---------------------------------------------------+
             |                     |                      |
             v                     v                      v
       +-----------+         +------------+         +--------------+
       |    EPS    |-------> |    ADCS    |         |  OBC / OBSW  |
       | C02, C03, |  Power  | C06x3, C08 |<------->|     C05      |
       | C04x4,AUX |-------> | C07x3      |  Ctrl   | iOBC + Queue |
       +-----------+  Power  +------------+         +--------------+
                                                           ^
                                                           | Cmd / Image Data
                                                           v
+-------------------+     RF Link (437 MHz)       +-----------------+
| IST-GS-01 (EXT)   |<===========================>| Radio + Antenna |
| External Station  |                             |    C09 + C10    |
+-------------------+                             +-----------------+
                                                           ^
                                                           | Queued Imagery
                                                           |
                                                  +-----------------+
                                                  |     Camera      |
                                                  |   C11 KissCAM   |
                                                  +-----------------+
```

> **Note**: Arrows represent **functional flows only**. Physical harness routing, electrical rails, RF connectors, and software data contracts (`DIF-01..08`) are documented separately in [docs/icd.md](icd.md).

---

## 2. Subsystem Allocation & Provenance Status

| Block | Component IDs | Nominal Known Mass | Status / Open Items |
|---|---|---:|---|
| **EPS** | `C02`, `C03` (child), `C04` (×4), `AUX` | `384.0 g` (`+ AUX 100.0 g` prov.) | `C03` `22.5 vs 28.8 Wh` unresolved; `C04` thickness `null`; motor rail TBD |
| **OBC / OBSW** | `C05` | `105.0 g` (`derived`) | Derived from `1193.5 g` benchmark (`L02 s23`); verify against `D05-A` |
| **ADCS** | `C06` (×3), `C07` (×3), `C08` | `229.5 g` (`C08 null`) | `C08` CubeADCS Core mass/envelope/power/sensors `null` (`INCOMPLETE`) |
| **Camera (Payload)** | `C11` | `10.0 g` | Stock wide-angle M12 lens trade & `RS422/485` adaptation open |
| **Radio + Antenna** | `C09`, `C10` | `165.0 g` (`C10` upper bound) | `C10 < 90 g` provisional; RF connectors/band & `D05-C` link parameters open |
| **Structure** | `C01`, `AUX` | `200.0 g` (`ref.`) + `100.0 g` (`prov.`) | Rail/wall thickness & harness volume unresolved (`1.0 mm` C10 radial margin) |
| **Thermal** | Passive (Week 03) | `—` | Dynamic thermal model deferred to Week 03 |
| **IST Ground (Ext.)** | External | `N/A` | `IST-GS-01` fixed at `33.51981° N, 73.17582° E, 500 m, 10° mask` |

---

## 3. Software Modularity (`orbital_simulation_dashboard`)

- **Shared Timebase & State**: `lib/core/clock/simulation_clock.dart` and Riverpod providers (`simulationProvider`, `spacecraftConfigProvider`) allow future Week 03/04 modules (dynamic EPS, thermal, ADCS, imaging scheduler, radio, OBSW) to subscribe without modifying Task 01 orbital propagation.
- **Pure-Dart Separation**: All physics, frame transforms, budgets, 3D fit checks, and interface validators reside outside `lib/ui/` and are unit-tested headless.
