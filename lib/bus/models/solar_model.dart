import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:vector_math/vector_math_64.dart';

/// Per-face and total Solar Array + EPS output at one simulation step (`L03 s8–s11`).
final class SolarArrayOutput {
  const SolarArrayOutput({
    required this.sunBodyUnit,
    required this.sunlit,
    required this.plusXPowerW,
    required this.minusXPowerW,
    required this.plusYPowerW,
    required this.minusYPowerW,
    required this.arrayPowerW,
    required this.busPowerW,
    required this.epsLossW,
  });

  final Vector3 sunBodyUnit;
  final bool sunlit;
  final double plusXPowerW;
  final double minusXPowerW;
  final double plusYPowerW;
  final double minusYPowerW;
  final double arrayPowerW;
  final double busPowerW;
  final double epsLossW;

  Map<String, double> get facePowersW => <String, double>{
        '+X': plusXPowerW,
        '-X': minusXPowerW,
        '+Y': plusYPowerW,
        '-Y': minusYPowerW,
      };
}

/// Pure-Dart 4-face 1U solar array and EPS conversion model (`L03 s8–s11`).
abstract final class SolarModel {
  static final Vector3 _normalPlusX = Vector3(1.0, 0.0, 0.0);
  static final Vector3 _normalMinusX = Vector3(-1.0, 0.0, 0.0);
  static final Vector3 _normalPlusY = Vector3(0.0, 1.0, 0.0);
  static final Vector3 _normalMinusY = Vector3(0.0, -1.0, 0.0);

  /// Evaluates `s_B = R(q)^T s_ECI` from body-to-ECI rotation matrix [bodyToEci],
  /// then delegates to [evaluateBody].
  static SolarArrayOutput evaluateEci({
    required Vector3 sunEciUnit,
    required Matrix3 bodyToEci,
    required bool sunlit,
    int cellsPerFace = BusParameters.cellsPerFace,
    double cellPowerBolW = BusParameters.cellPowerBolW,
    double deratingKi = BusParameters.solarDeratingKi,
    double epsEfficiency = BusParameters.epsConversionEfficiency,
  }) {
    // R^T * s_ECI transforms ECI vector into spacecraft body frame.
    final sBody = bodyToEci.transposed() * sunEciUnit;
    return evaluateBody(
      sunBodyUnit: sBody,
      sunlit: sunlit,
      cellsPerFace: cellsPerFace,
      cellPowerBolW: cellPowerBolW,
      deratingKi: deratingKi,
      epsEfficiency: epsEfficiency,
    );
  }

  /// Evaluates solar array and bus generation directly from body-frame sun vector [sunBodyUnit].
  static SolarArrayOutput evaluateBody({
    required Vector3 sunBodyUnit,
    required bool sunlit,
    int cellsPerFace = BusParameters.cellsPerFace,
    double cellPowerBolW = BusParameters.cellPowerBolW,
    double deratingKi = BusParameters.solarDeratingKi,
    double epsEfficiency = BusParameters.epsConversionEfficiency,
  }) {
    final norm = sunBodyUnit.length;
    final sHat = norm > 0.0 ? sunBodyUnit / norm : Vector3.zero();
    final l = sunlit ? 1.0 : 0.0;
    final scale = cellsPerFace * cellPowerBolW * l * deratingKi;

    double facePower(Vector3 n) {
      final cosTheta = math.max(0.0, n.dot(sHat));
      return scale * cosTheta;
    }

    final px = facePower(_normalPlusX);
    final mx = facePower(_normalMinusX);
    final py = facePower(_normalPlusY);
    final my = facePower(_normalMinusY);
    final arrayW = px + mx + py + my;
    final busW = epsEfficiency * arrayW;
    final epsLossW = arrayW - busW;

    return SolarArrayOutput(
      sunBodyUnit: sHat,
      sunlit: sunlit,
      plusXPowerW: px,
      minusXPowerW: mx,
      plusYPowerW: py,
      minusYPowerW: my,
      arrayPowerW: arrayW,
      busPowerW: busW,
      epsLossW: epsLossW,
    );
  }
}
