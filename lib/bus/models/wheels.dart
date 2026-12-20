import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:vector_math/vector_math_64.dart';

/// Result of stepping the 3-axis orthogonal reaction wheel assembly (`L03 s24`).
final class WheelStepResult {
  const WheelStepResult({
    required this.momentumAfterNms,
    required this.actualMomentumRateNmsPerS,
    required this.busReactionTorqueNm,
    required this.saturatedAxes,
    required this.rejectedByRailOrGuard,
    required this.wheelPowerW,
  });

  final Vector3 momentumAfterNms;
  final Vector3 actualMomentumRateNmsPerS;

  /// Torque exerted ON the spacecraft bus (`tau_bus = -A * hw_dot` for `A = I`).
  final Vector3 busReactionTorqueNm;
  final List<String> saturatedAxes;
  final bool rejectedByRailOrGuard;
  final double wheelPowerW;

  bool get isAnySaturated => saturatedAxes.isNotEmpty;
}

/// Pure-Dart 3-axis orthogonal reaction wheel model (`A = I`, `L03 s24`).
///
/// Enforces motor rail minimum (`>= 6.4 V`), torque cap `u_max`, and momentum
/// cap `h_max` BEFORE computing the actual bus reaction torque.
abstract final class ReactionWheelModel {
  static WheelStepResult step({
    required Vector3 currentMomentumNms,
    required Vector3 commandedRateNm,
    required double dtSeconds,
    required bool wheelsEnabled,
    required double motorRailV,
    int wheelCount = 3,
    double hMaxNms = BusParameters.wheelMaxMomentumNms,
    double uMaxNm = BusParameters.wheelTorqueCapNm,
    double minMotorRailV = BusParameters.wheelMotorRailMinV,
    double powerPerWheelW = BusParameters.wheelPowerAt2000RpmW,
  }) {
    if (!wheelsEnabled || motorRailV < minMotorRailV || wheelCount <= 0) {
      return WheelStepResult(
        momentumAfterNms: currentMomentumNms.clone(),
        actualMomentumRateNmsPerS: Vector3.zero(),
        busReactionTorqueNm: Vector3.zero(),
        saturatedAxes: const <String>[],
        rejectedByRailOrGuard: wheelsEnabled && motorRailV < minMotorRailV,
        wheelPowerW: 0.0,
      );
    }

    const labels = <String>['X', 'Y', 'Z'];
    final hCur = <double>[
      currentMomentumNms.x,
      currentMomentumNms.y,
      currentMomentumNms.z,
    ];
    final uCmd = <double>[
      commandedRateNm.x,
      commandedRateNm.y,
      commandedRateNm.z,
    ];

    final hNext = List<double>.filled(3, 0.0);
    final hwDot = List<double>.filled(3, 0.0);
    final tauBus = List<double>.filled(3, 0.0);
    final sat = <String>[];

    for (var i = 0; i < 3; i++) {
      if (i >= wheelCount) {
        hNext[i] = hCur[i];
        continue;
      }
      final uCapped = uCmd[i].clamp(-uMaxNm, uMaxNm).toDouble();
      final rawNext = hCur[i] + uCapped * dtSeconds;
      final clamped = rawNext.clamp(-hMaxNms, hMaxNms).toDouble();
      if ((rawNext - clamped).abs() > 1e-15 ||
          clamped.abs() >= hMaxNms - 1e-12) {
        sat.add(labels[i]);
      }
      final dhActual = clamped - hCur[i];
      hNext[i] = clamped;
      hwDot[i] = dtSeconds > 0.0 ? dhActual / dtSeconds : 0.0;
      tauBus[i] = -hwDot[i];
    }

    final activeWheels = math.min(3, wheelCount);
    final anySpinning = hwDot.any((v) => v.abs() > 1e-12) ||
        hNext.any((v) => v.abs() > 1e-12);
    final estPowerW = anySpinning ? activeWheels * powerPerWheelW : 0.0;

    return WheelStepResult(
      momentumAfterNms: Vector3(hNext[0], hNext[1], hNext[2]),
      actualMomentumRateNmsPerS: Vector3(hwDot[0], hwDot[1], hwDot[2]),
      busReactionTorqueNm: Vector3(tauBus[0], tauBus[1], tauBus[2]),
      saturatedAxes: sat,
      rejectedByRailOrGuard: false,
      wheelPowerW: estPowerW,
    );
  }
}
