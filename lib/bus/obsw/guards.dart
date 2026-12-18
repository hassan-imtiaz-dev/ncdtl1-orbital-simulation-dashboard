import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';

/// Result of evaluating OBSW mode & hardware safety guards for a 1 s step.
final class ObswGuardDecision {
  const ObswGuardDecision({
    required this.nextMode,
    required this.enteredSafe,
    required this.inhibitedLoadIds,
    required this.totalActiveLoadW,
    required this.wheelsPermitted,
    required this.wheelRejectReason,
    required this.pointingFaultFlagged,
    required this.healthGood,
  });

  final ObswMode nextMode;
  final bool enteredSafe;
  final List<String> inhibitedLoadIds;
  final double totalActiveLoadW;
  final bool wheelsPermitted;
  final String? wheelRejectReason;
  final bool pointingFaultFlagged;
  final bool healthGood;
}

/// Pure-Dart flight software mode & hardware safety guards (`L03 s27–s28`).
abstract final class ObswGuards {
  static bool canRecoverFromSafe({
    required double socPct,
    required bool healthGood,
    required bool explicitRecoveryCommand,
    double recoverySocPct = BusParameters.safeRecoverySocPct,
  }) =>
      explicitRecoveryCommand && healthGood && socPct >= recoverySocPct;

  static ({bool permitted, String? reason}) checkWheelEnable({
    required double motorRailV,
    required ObswMode mode,
    required bool healthGood,
    double minRailV = BusParameters.wheelMotorRailMinV,
  }) {
    if (motorRailV < minRailV) {
      return (
        permitted: false,
        reason:
            'Motor rail ${motorRailV.toStringAsFixed(2)} V < ${minRailV.toStringAsFixed(1)} V minimum',
      );
    }
    if (mode == ObswMode.safe) {
      return (
        permitted: false,
        reason: 'Wheels inhibited while OBSW mode is SAFE',
      );
    }
    if (!healthGood) {
      return (
        permitted: false,
        reason: 'System health not nominal; wheel enable inhibited',
      );
    }
    return (permitted: true, reason: null);
  }

  /// Computes automatic mode entry (`SOC <= 20%` -> `SAFE`), nonessential load
  /// inhibition, pointing-fault detection, and actuator guard status.
  static ObswGuardDecision evaluateStep({
    required ObswMode currentMode,
    required double socPct,
    required double motorRailV,
    required bool wheelsRequestedEnabled,
    required List<BusLoadItem> loads,
    required bool injectedPointingFault,
    required double pointingErrorDeg,
    double? pointingFaultThresholdDeg =
        BusParameters.defaultPointingFaultThresholdDeg,
    double safeEntrySocPct = BusParameters.safeEntrySocPct,
    double minRailV = BusParameters.wheelMotorRailMinV,
  }) {
    final thresholdTripped = pointingFaultThresholdDeg != null &&
        pointingErrorDeg > pointingFaultThresholdDeg;
    final pointingFault = injectedPointingFault || thresholdTripped;
    final healthGood = !pointingFault && socPct > safeEntrySocPct;

    var nextMode = currentMode;
    var enteredSafe = false;
    if (socPct <= safeEntrySocPct && currentMode != ObswMode.safe) {
      nextMode = ObswMode.safe;
      enteredSafe = true;
    }

    final inhibited = <String>[];
    var totalLoadW = 0.0;
    for (final load in loads) {
      if (!load.enabled) continue;
      if (nextMode == ObswMode.safe && !load.essential) {
        inhibited.add(load.id);
      } else {
        totalLoadW += load.powerW;
      }
    }

    final wheelCheck = checkWheelEnable(
      motorRailV: motorRailV,
      mode: nextMode,
      healthGood: !pointingFault,
      minRailV: minRailV,
    );
    final wheelsPermitted =
        wheelsRequestedEnabled && wheelCheck.permitted && nextMode == ObswMode.nominal;

    return ObswGuardDecision(
      nextMode: nextMode,
      enteredSafe: enteredSafe,
      inhibitedLoadIds: inhibited,
      totalActiveLoadW: totalLoadW,
      wheelsPermitted: wheelsPermitted,
      wheelRejectReason:
          wheelsRequestedEnabled && !wheelCheck.permitted ? wheelCheck.reason : null,
      pointingFaultFlagged: pointingFault,
      healthGood: healthGood,
    );
  }
}
