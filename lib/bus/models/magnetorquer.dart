import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:vector_math/vector_math_64.dart';

/// Instantaneous 3-axis magnetorquer torque and electrical draw (`L03 s25`).
final class MagnetorquerOutput {
  const MagnetorquerOutput({
    required this.dipoleAm2,
    required this.voltageV,
    required this.currentA,
    required this.totalPowerW,
    required this.torqueNm,
  });

  final Vector3 dipoleAm2;
  final Vector3 voltageV;
  final Vector3 currentA;
  final double totalPowerW;
  final Vector3 torqueNm;
}

/// Pure-Dart 3-axis magnetorquer actuator (`m x B`, `I = V/R`, `P = V^2/R`, `L03 s25`).
abstract final class MagnetorquerModel {
  static MagnetorquerOutput evaluateFromDipole({
    required Vector3 commandedDipoleAm2,
    required Vector3 bFieldBodyTesla,
    double maxDipoleAm2 = BusParameters.rodMaxDipoleAm2,
    double resistanceOhm = BusParameters.rodResistanceOhm,
    double maxVoltageV = BusParameters.rodMaxVoltageV,
  }) {
    final mx = commandedDipoleAm2.x.clamp(-maxDipoleAm2, maxDipoleAm2).toDouble();
    final my = commandedDipoleAm2.y.clamp(-maxDipoleAm2, maxDipoleAm2).toDouble();
    final mz = commandedDipoleAm2.z.clamp(-maxDipoleAm2, maxDipoleAm2).toDouble();
    final mActual = Vector3(mx, my, mz);

    final vx = (mx / maxDipoleAm2) * maxVoltageV;
    final vy = (my / maxDipoleAm2) * maxVoltageV;
    final vz = (mz / maxDipoleAm2) * maxVoltageV;

    final cur = Vector3(
      vx / resistanceOhm,
      vy / resistanceOhm,
      vz / resistanceOhm,
    );
    final powerW = (vx * vx + vy * vy + vz * vz) / resistanceOhm;
    final tau = mActual.cross(bFieldBodyTesla);

    return MagnetorquerOutput(
      dipoleAm2: mActual,
      voltageV: Vector3(vx, vy, vz),
      currentA: cur,
      totalPowerW: powerW,
      torqueNm: tau,
    );
  }

  /// Evaluates proportional momentum-dumping dipole from stored wheel momentum.
  static MagnetorquerOutput momentumDumpStep({
    required Vector3 wheelMomentumNms,
    required Vector3 bFieldBodyTesla,
    double gainPerTesla = 80.0,
    double maxDipoleAm2 = BusParameters.rodMaxDipoleAm2,
    double resistanceOhm = BusParameters.rodResistanceOhm,
    double maxVoltageV = BusParameters.rodMaxVoltageV,
  }) {
    final b2 = bFieldBodyTesla.length2;
    if (b2 < 1e-16 || wheelMomentumNms.length < 1e-6) {
      return evaluateFromDipole(
        commandedDipoleAm2: Vector3.zero(),
        bFieldBodyTesla: bFieldBodyTesla,
        maxDipoleAm2: maxDipoleAm2,
        resistanceOhm: resistanceOhm,
        maxVoltageV: maxVoltageV,
      );
    }
    final tauTarget = -wheelMomentumNms * gainPerTesla * math.sqrt(b2);
    final mCmd = bFieldBodyTesla.cross(tauTarget) / b2;
    return evaluateFromDipole(
      commandedDipoleAm2: mCmd,
      bFieldBodyTesla: bFieldBodyTesla,
      maxDipoleAm2: maxDipoleAm2,
      resistanceOhm: resistanceOhm,
      maxVoltageV: maxVoltageV,
    );
  }
}
