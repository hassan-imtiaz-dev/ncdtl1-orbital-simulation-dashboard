import 'package:orbital_simulation_dashboard/bus/obsw/command_handler.dart';
import 'package:vector_math/vector_math_64.dart';

/// Timed fault & command events injected deterministically during scenario runs.
final class BusFaultProfile {
  const BusFaultProfile({
    this.injectSocAtTimeS,
    this.injectedSocPct,
    this.pointingFaultStartS,
    this.pointingFaultEndS,
    this.pointingFaultThresholdDeg,
    this.thermalDisturbanceStartS,
    this.thermalDisturbanceEndS,
    this.thermalDisturbanceW = 0.0,
    this.motorRailOverrideStartS,
    this.motorRailOverrideEndS,
    this.overriddenMotorRailV,
    this.externalTorqueStartS,
    this.externalTorqueEndS,
    this.externalTorqueBodyNm,
    this.scheduledCommands = const <({double atTimeS, ObswCommand command})>[],
  });

  const BusFaultProfile.none() : this();

  final double? injectSocAtTimeS;
  final double? injectedSocPct;

  final double? pointingFaultStartS;
  final double? pointingFaultEndS;

  /// `TBD` parameter (`null` by default); configurable for testing.
  final double? pointingFaultThresholdDeg;

  final double? thermalDisturbanceStartS;
  final double? thermalDisturbanceEndS;
  final double thermalDisturbanceW;

  final double? motorRailOverrideStartS;
  final double? motorRailOverrideEndS;
  final double? overriddenMotorRailV;

  final double? externalTorqueStartS;
  final double? externalTorqueEndS;
  final Vector3? externalTorqueBodyNm;

  final List<({double atTimeS, ObswCommand command})> scheduledCommands;

  BusFaultProfile copyWith({
    double? injectSocAtTimeS,
    double? injectedSocPct,
    double? pointingFaultStartS,
    double? pointingFaultEndS,
    double? pointingFaultThresholdDeg,
    double? thermalDisturbanceStartS,
    double? thermalDisturbanceEndS,
    double? thermalDisturbanceW,
    double? motorRailOverrideStartS,
    double? motorRailOverrideEndS,
    double? overriddenMotorRailV,
    double? externalTorqueStartS,
    double? externalTorqueEndS,
    Vector3? externalTorqueBodyNm,
    List<({double atTimeS, ObswCommand command})>? scheduledCommands,
  }) =>
      BusFaultProfile(
        injectSocAtTimeS: injectSocAtTimeS ?? this.injectSocAtTimeS,
        injectedSocPct: injectedSocPct ?? this.injectedSocPct,
        pointingFaultStartS: pointingFaultStartS ?? this.pointingFaultStartS,
        pointingFaultEndS: pointingFaultEndS ?? this.pointingFaultEndS,
        pointingFaultThresholdDeg:
            pointingFaultThresholdDeg ?? this.pointingFaultThresholdDeg,
        thermalDisturbanceStartS:
            thermalDisturbanceStartS ?? this.thermalDisturbanceStartS,
        thermalDisturbanceEndS:
            thermalDisturbanceEndS ?? this.thermalDisturbanceEndS,
        thermalDisturbanceW: thermalDisturbanceW ?? this.thermalDisturbanceW,
        motorRailOverrideStartS:
            motorRailOverrideStartS ?? this.motorRailOverrideStartS,
        motorRailOverrideEndS:
            motorRailOverrideEndS ?? this.motorRailOverrideEndS,
        overriddenMotorRailV: overriddenMotorRailV ?? this.overriddenMotorRailV,
        externalTorqueStartS: externalTorqueStartS ?? this.externalTorqueStartS,
        externalTorqueEndS: externalTorqueEndS ?? this.externalTorqueEndS,
        externalTorqueBodyNm: externalTorqueBodyNm ?? this.externalTorqueBodyNm,
        scheduledCommands: scheduledCommands ?? this.scheduledCommands,
      );
}
