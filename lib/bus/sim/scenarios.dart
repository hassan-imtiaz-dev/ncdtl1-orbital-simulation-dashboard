import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/pd_controller.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/bus/models/thermal_model.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/command_handler.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/bus/sim/fault_injection.dart';
import 'package:vector_math/vector_math_64.dart';

/// Required Week 03 scenarios (`L03 s33`).
enum BusScenarioId {
  s01NominalOrbit(
    'SCN-01',
    '01 Nominal Orbital Run (2 Orbits)',
    'Two successive Task 01/02 orbits (nadir start default, optional identity start).',
  ),
  s02AttitudePdAndActuators(
    'SCN-02',
    '02 Attitude & Actuator Tests (60 s)',
    '10 deg PD slew, optional external disturbance torque saturation, rail 6.3 V check.',
  ),
  s03FaultAndRecovery(
    'SCN-03',
    '03 Fault Injection & Recovery',
    'Low SOC (20% -> SAFE), pointing fault, NACK @ <30%, ACK >= 30% on command.',
  ),
  s04ThermalAndReplay(
    'SCN-04',
    '04 Thermal Disturbance & Replay',
    '+2 W structure heating for 600 s; deterministic seeded replay verification.',
  );

  const BusScenarioId(this.code, this.title, this.subtitle);
  final String code;
  final String title;
  final String subtitle;
}

/// Complete immutable configuration for running a coupled bus simulation.
final class BusSimulationConfig {
  BusSimulationConfig({
    required this.scenarioId,
    required this.scenarioTitle,
    required this.durationSeconds,
    required this.seed,
    required this.targetMode,
    required this.startAtNadir,
    required this.initialQuaternion,
    required this.initialOmegaBodyRadS,
    required this.initialBatteryEnergyWh,
    required this.batteryCapacityWh,
    required this.initialStructureTempK,
    required this.initialBatteryTempK,
    required this.thermalAbsorbingFace,
    required this.motorRailV,
    required this.wheelsEnabled,
    required this.wheelCount,
    required this.includeActuatorPowerInLoad,
    required this.zeroSensorNoise,
    required this.enableMomentumDumpRods,
    required this.attitudeSubStepSeconds,
    required this.loads,
    required this.faultProfile,
    this.constantExternalTorqueBodyNm,
  });

  final BusScenarioId scenarioId;
  final String scenarioTitle;
  final int durationSeconds;
  final int seed;
  final AttitudeTargetMode targetMode;

  /// When true in [AttitudeTargetMode.nadirTracking], initializes `(q0, w0)` to
  /// desired nadir alignment & orbital rate at `t0` (`A`); toggle `false` for
  /// "start from identity (acquisition)".
  final bool startAtNadir;

  final BusQuaternion initialQuaternion;
  final Vector3 initialOmegaBodyRadS;
  final double initialBatteryEnergyWh;
  final double batteryCapacityWh;
  final double initialStructureTempK;
  final double initialBatteryTempK;
  final ThermalAbsorbingFace thermalAbsorbingFace;
  final double motorRailV;
  final bool wheelsEnabled;
  final int wheelCount;
  final bool includeActuatorPowerInLoad;
  final bool zeroSensorNoise;
  final bool enableMomentumDumpRods;
  final double attitudeSubStepSeconds;
  final List<BusLoadItem> loads;
  final BusFaultProfile faultProfile;
  final Vector3? constantExternalTorqueBodyNm;

  BusSimulationConfig copyWith({
    BusScenarioId? scenarioId,
    String? scenarioTitle,
    int? durationSeconds,
    int? seed,
    AttitudeTargetMode? targetMode,
    bool? startAtNadir,
    BusQuaternion? initialQuaternion,
    Vector3? initialOmegaBodyRadS,
    double? initialBatteryEnergyWh,
    double? batteryCapacityWh,
    double? initialStructureTempK,
    double? initialBatteryTempK,
    ThermalAbsorbingFace? thermalAbsorbingFace,
    double? motorRailV,
    bool? wheelsEnabled,
    int? wheelCount,
    bool? includeActuatorPowerInLoad,
    bool? zeroSensorNoise,
    bool? enableMomentumDumpRods,
    double? attitudeSubStepSeconds,
    List<BusLoadItem>? loads,
    BusFaultProfile? faultProfile,
    Vector3? constantExternalTorqueBodyNm,
  }) =>
      BusSimulationConfig(
        scenarioId: scenarioId ?? this.scenarioId,
        scenarioTitle: scenarioTitle ?? this.scenarioTitle,
        durationSeconds: durationSeconds ?? this.durationSeconds,
        seed: seed ?? this.seed,
        targetMode: targetMode ?? this.targetMode,
        startAtNadir: startAtNadir ?? this.startAtNadir,
        initialQuaternion: initialQuaternion ?? this.initialQuaternion,
        initialOmegaBodyRadS: initialOmegaBodyRadS ?? this.initialOmegaBodyRadS,
        initialBatteryEnergyWh:
            initialBatteryEnergyWh ?? this.initialBatteryEnergyWh,
        batteryCapacityWh: batteryCapacityWh ?? this.batteryCapacityWh,
        initialStructureTempK:
            initialStructureTempK ?? this.initialStructureTempK,
        initialBatteryTempK: initialBatteryTempK ?? this.initialBatteryTempK,
        thermalAbsorbingFace:
            thermalAbsorbingFace ?? this.thermalAbsorbingFace,
        motorRailV: motorRailV ?? this.motorRailV,
        wheelsEnabled: wheelsEnabled ?? this.wheelsEnabled,
        wheelCount: wheelCount ?? this.wheelCount,
        includeActuatorPowerInLoad:
            includeActuatorPowerInLoad ?? this.includeActuatorPowerInLoad,
        zeroSensorNoise: zeroSensorNoise ?? this.zeroSensorNoise,
        enableMomentumDumpRods:
            enableMomentumDumpRods ?? this.enableMomentumDumpRods,
        attitudeSubStepSeconds:
            attitudeSubStepSeconds ?? this.attitudeSubStepSeconds,
        loads: loads ?? List<BusLoadItem>.from(this.loads),
        faultProfile: faultProfile ?? this.faultProfile,
        constantExternalTorqueBodyNm:
            constantExternalTorqueBodyNm ?? this.constantExternalTorqueBodyNm,
      );

  factory BusSimulationConfig.forScenario(
    BusScenarioId id, {
    double batteryCapacityWh = BusParameters.batteryCapacityWh,
    int wheelCount = 3,
    int seed = BusParameters.defaultSeed,
    bool startAtNadir = BusParameters.scenario01StartAtNadirDefault,
  }) {
    final baseLoads = BusLoadItem.defaultNominalTable();
    switch (id) {
      case BusScenarioId.s01NominalOrbit:
        // Two successive ~94.7 min orbits = 190 min = 11,400 s
        return BusSimulationConfig(
          scenarioId: id,
          scenarioTitle: id.title,
          durationSeconds: 11400,
          seed: seed,
          targetMode: AttitudeTargetMode.nadirTracking,
          startAtNadir: startAtNadir,
          initialQuaternion: BusQuaternion.identity(),
          initialOmegaBodyRadS: Vector3.zero(),
          initialBatteryEnergyWh:
              batteryCapacityWh * (BusParameters.batteryInitialSocPct / 100.0),
          batteryCapacityWh: batteryCapacityWh,
          initialStructureTempK: BusParameters.initialStructureTempK,
          initialBatteryTempK: BusParameters.initialBatteryTempK,
          thermalAbsorbingFace: ThermalAbsorbingFace.plusX,
          motorRailV: BusParameters.defaultWheelMotorRailV,
          wheelsEnabled: wheelCount > 0,
          wheelCount: wheelCount,
          includeActuatorPowerInLoad:
              BusParameters.includeActuatorPowerInLoadDefault,
          zeroSensorNoise: false,
          enableMomentumDumpRods: false,
          attitudeSubStepSeconds: BusParameters.defaultAttitudeSubStepSeconds,
          loads: baseLoads,
          faultProfile: const BusFaultProfile.none(),
        );

      case BusScenarioId.s02AttitudePdAndActuators:
        return BusSimulationConfig(
          scenarioId: id,
          scenarioTitle: id.title,
          durationSeconds: 60,
          seed: seed,
          targetMode: AttitudeTargetMode.fixedTarget,
          startAtNadir: false,
          initialQuaternion: BusQuaternion.fromAxisAngle(
            Vector3(0.0, 0.0, 1.0),
            10.0 * math.pi / 180.0,
          ),
          initialOmegaBodyRadS: Vector3.zero(),
          initialBatteryEnergyWh:
              batteryCapacityWh * (BusParameters.batteryInitialSocPct / 100.0),
          batteryCapacityWh: batteryCapacityWh,
          initialStructureTempK: BusParameters.initialStructureTempK,
          initialBatteryTempK: BusParameters.initialBatteryTempK,
          thermalAbsorbingFace: ThermalAbsorbingFace.plusX,
          motorRailV: BusParameters.defaultWheelMotorRailV,
          wheelsEnabled: true,
          wheelCount: wheelCount,
          includeActuatorPowerInLoad: false,
          zeroSensorNoise: true,
          enableMomentumDumpRods: false,
          attitudeSubStepSeconds: BusParameters.defaultAttitudeSubStepSeconds,
          loads: baseLoads,
          faultProfile: const BusFaultProfile.none(),
        );

      case BusScenarioId.s03FaultAndRecovery:
        return BusSimulationConfig(
          scenarioId: id,
          scenarioTitle: id.title,
          durationSeconds: 3800,
          seed: seed,
          targetMode: AttitudeTargetMode.fixedTarget,
          startAtNadir: false,
          initialQuaternion: BusQuaternion.identity(),
          initialOmegaBodyRadS: Vector3.zero(),
          initialBatteryEnergyWh:
              batteryCapacityWh * (BusParameters.batteryInitialSocPct / 100.0),
          batteryCapacityWh: batteryCapacityWh,
          initialStructureTempK: BusParameters.initialStructureTempK,
          initialBatteryTempK: BusParameters.initialBatteryTempK,
          thermalAbsorbingFace: ThermalAbsorbingFace.plusX,
          motorRailV: BusParameters.defaultWheelMotorRailV,
          wheelsEnabled: true,
          wheelCount: wheelCount,
          includeActuatorPowerInLoad: false,
          zeroSensorNoise: false,
          enableMomentumDumpRods: false,
          attitudeSubStepSeconds: BusParameters.defaultAttitudeSubStepSeconds,
          loads: baseLoads,
          faultProfile: const BusFaultProfile(
            injectSocAtTimeS: 60.0,
            injectedSocPct: 20.0,
            pointingFaultStartS: 300.0,
            pointingFaultEndS: 600.0,
            scheduledCommands: <({double atTimeS, ObswCommand command})>[
              (
                atTimeS: 1200.0,
                command: ObswCommand(
                  commandId: 'CMD-REC-EARLY',
                  type: ObswCommandType.recoverNominal,
                ),
              ),
              (
                atTimeS: 3600.0,
                command: ObswCommand(
                  commandId: 'CMD-REC-NOMINAL',
                  type: ObswCommandType.recoverNominal,
                ),
              ),
            ],
          ),
        );

      case BusScenarioId.s04ThermalAndReplay:
        return BusSimulationConfig(
          scenarioId: id,
          scenarioTitle: id.title,
          durationSeconds: 900,
          seed: seed,
          targetMode: AttitudeTargetMode.nadirTracking,
          startAtNadir: startAtNadir,
          initialQuaternion: BusQuaternion.identity(),
          initialOmegaBodyRadS: Vector3.zero(),
          initialBatteryEnergyWh:
              batteryCapacityWh * (BusParameters.batteryInitialSocPct / 100.0),
          batteryCapacityWh: batteryCapacityWh,
          initialStructureTempK: BusParameters.initialStructureTempK,
          initialBatteryTempK: BusParameters.initialBatteryTempK,
          thermalAbsorbingFace: ThermalAbsorbingFace.plusX,
          motorRailV: BusParameters.defaultWheelMotorRailV,
          wheelsEnabled: true,
          wheelCount: wheelCount,
          includeActuatorPowerInLoad: false,
          zeroSensorNoise: false,
          enableMomentumDumpRods: false,
          attitudeSubStepSeconds: BusParameters.defaultAttitudeSubStepSeconds,
          loads: baseLoads,
          faultProfile: const BusFaultProfile(
            thermalDisturbanceStartS: 0.0,
            thermalDisturbanceEndS: BusParameters.scenario04ThermalDurationS,
            thermalDisturbanceW: BusParameters.scenario04ThermalSpikeW,
          ),
        );
    }
  }
}
