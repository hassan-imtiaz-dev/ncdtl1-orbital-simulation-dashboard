import 'package:orbital_simulation_dashboard/bus/models/pd_controller.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/event_log.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:vector_math/vector_math_64.dart';

/// Immutable timestamped 1 s snapshot containing all coupled subsystem states (`L03 s29`).
///
/// The dashboard only READS published snapshots and never advances physics time directly.
final class BusTelemetrySnapshot {
  const BusTelemetrySnapshot({
    required this.stepIndex,
    required this.tSeconds,
    required this.timestampUtc,
    required this.sunlit,
    required this.sunUnitEci,
    required this.sunUnitBody,
    required this.bFieldEciTesla,
    required this.positionEciM,
    required this.velocityEciMps,
    required this.nadirUnitEci,
    required this.facePlusXW,
    required this.faceMinusXW,
    required this.facePlusYW,
    required this.faceMinusYW,
    required this.arrayPowerW,
    required this.busGenPowerW,
    required this.epsLossW,
    required this.enabledLoadW,
    required this.servedLoadW,
    required this.batteryEnergyWh,
    required this.batterySocPct,
    required this.deltaBatteryEnergyWh,
    required this.curtailedEnergyCumWh,
    required this.unservedEnergyCumWh,
    required this.batteryLossWh,
    required this.conservationResidualRatio,
    required this.lowSocAlert,
    required this.structureTempK,
    required this.structureTempDegC,
    required this.batteryTempK,
    required this.batteryTempDegC,
    required this.qSolarW,
    required this.qRadW,
    required this.qCondStructureToBatteryW,
    required this.qInternalStructureW,
    required this.qInternalBatteryW,
    required this.qDisturbanceW,
    required this.thermalLimitWarnings,
    required this.quaternion,
    required this.attitudeEstimateProxy,
    required this.omegaBodyRadS,
    required this.pointingErrorDeg,
    required this.gyroMeasRadS,
    required this.magnetometerBodyTesla,
    required this.sunSensorValid,
    required this.wheelMomentumNms,
    required this.wheelCommandTorqueNm,
    required this.busReactionTorqueNm,
    required this.wheelPowerW,
    required this.wheelSaturatedAxes,
    required this.wheelRailRejected,
    required this.rodTorqueNm,
    required this.rodPowerW,
    required this.totalAngularMomentumEciNms,
    required this.mode,
    required this.motorRailV,
    required this.wheelsEnabled,
    required this.healthGood,
    required this.pointingFaultFlagged,
    required this.inhibitedLoadIds,
  });

  final int stepIndex;
  final double tSeconds;
  final DateTime timestampUtc;

  // Environment
  final bool sunlit;
  final Vector3 sunUnitEci;
  final Vector3 sunUnitBody;
  final Vector3 bFieldEciTesla;
  final Vector3 positionEciM;
  final Vector3 velocityEciMps;
  final Vector3 nadirUnitEci;

  // Solar & EPS
  final double facePlusXW;
  final double faceMinusXW;
  final double facePlusYW;
  final double faceMinusYW;
  final double arrayPowerW;
  final double busGenPowerW;
  final double epsLossW;
  final double enabledLoadW;
  final double servedLoadW;

  // Battery & Conservation
  final double batteryEnergyWh;
  final double batterySocPct;
  final double deltaBatteryEnergyWh;
  final double curtailedEnergyCumWh;
  final double unservedEnergyCumWh;
  final double batteryLossWh;
  final double conservationResidualRatio;
  final bool lowSocAlert;

  // Thermal
  final double structureTempK;
  final double structureTempDegC;
  final double batteryTempK;
  final double batteryTempDegC;
  final double qSolarW;
  final double qRadW;
  final double qCondStructureToBatteryW;
  final double qInternalStructureW;
  final double qInternalBatteryW;
  final double qDisturbanceW;
  final List<String> thermalLimitWarnings;

  // Attitude, Sensors, Actuators
  final BusQuaternion quaternion;
  final BusQuaternion attitudeEstimateProxy;
  final Vector3 omegaBodyRadS;
  final double pointingErrorDeg;
  final Vector3 gyroMeasRadS;
  final Vector3 magnetometerBodyTesla;
  final bool sunSensorValid;
  final Vector3 wheelMomentumNms;
  final Vector3 wheelCommandTorqueNm;
  final Vector3 busReactionTorqueNm;
  final double wheelPowerW;
  final List<String> wheelSaturatedAxes;
  final bool wheelRailRejected;
  final Vector3 rodTorqueNm;
  final double rodPowerW;
  final Vector3 totalAngularMomentumEciNms;

  // OBSW
  final ObswMode mode;
  final double motorRailV;
  final bool wheelsEnabled;
  final bool healthGood;
  final bool pointingFaultFlagged;
  final List<String> inhibitedLoadIds;

  bool get eclipse => !sunlit;
  double get actuatorTotalPowerW => wheelPowerW + rodPowerW;
  bool get wheelsSaturated => wheelSaturatedAxes.isNotEmpty;
  bool get hasThermalViolation => thermalLimitWarnings.isNotEmpty;
}

/// Complete trace + energy conservation ledger + OBSW log of a bus simulation run.
final class BusSimulationRunResult {
  const BusSimulationRunResult({
    required this.scenarioId,
    required this.scenarioTitle,
    required this.seed,
    required this.durationSeconds,
    required this.outputStepSeconds,
    required this.attitudeSubStepSeconds,
    required this.integratorName,
    required this.targetMode,
    required this.orbitSourceLabel,
    required this.snapshots,
    required this.eventLog,
    required this.cumSolarArrayWh,
    required this.cumBusGenWh,
    required this.cumDemandWh,
    required this.cumServedWh,
    required this.cumUnservedWh,
    required this.cumCurtailedWh,
    required this.cumEpsLossWh,
    required this.cumBatteryLossWh,
    required this.cumLossWh,
    required this.cumDeltaBatteryWh,
    required this.conservationReferenceWh,
    required this.conservationResidualRatio,
    required this.elapsedComputeMs,
  });

  final String scenarioId;
  final String scenarioTitle;
  final int seed;
  final int durationSeconds;
  final double outputStepSeconds;
  final double attitudeSubStepSeconds;
  final String integratorName;
  final AttitudeTargetMode targetMode;
  final String orbitSourceLabel;
  final List<BusTelemetrySnapshot> snapshots;
  final List<ObswEventEntry> eventLog;

  final double cumSolarArrayWh;
  final double cumBusGenWh;
  final double cumDemandWh;
  final double cumServedWh;
  final double cumUnservedWh;
  final double cumCurtailedWh;
  final double cumEpsLossWh;
  final double cumBatteryLossWh;
  final double cumLossWh;
  final double cumDeltaBatteryWh;
  final double conservationReferenceWh;
  final double conservationResidualRatio;
  final double elapsedComputeMs;
}
