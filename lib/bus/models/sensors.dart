import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:vector_math/vector_math_64.dart';

/// Deterministic 32-bit Mulberry32 PRNG using strictly 32-bit masking (`& 0xFFFFFFFF`)
/// and 16-bit split multiplication so Dart VM and `dart2js` (53-bit JS numbers)
/// produce bit-identical sequences.
final class DeterministicPrng {
  DeterministicPrng(int seed) : _state = seed & 0xFFFFFFFF;

  int _state;

  static int _mul32(int a, int b) {
    final aLo = a & 0xFFFF;
    final aHi = (a >> 16) & 0xFFFF;
    final bLo = b & 0xFFFF;
    final bHi = (b >> 16) & 0xFFFF;
    final lo = aLo * bLo;
    final mid = ((aHi * bLo + aLo * bHi) & 0xFFFF) << 16;
    return (lo + mid) & 0xFFFFFFFF;
  }

  /// Next unsigned 32-bit integer `[0, 2^32 - 1]`.
  int nextUint32() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _state;
    t = _mul32(t ^ (t >>> 15), t | 1);
    t = (t ^ ((t + _mul32(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return (t ^ (t >>> 14)) & 0xFFFFFFFF;
  }

  /// Uniform double in `(0, 1)`.
  double nextUniformOpen() => (nextUint32() + 1.0) / 4294967297.0;

  /// Standard normal sample `N(0, 1)` via Box-Muller transform.
  double nextGaussian() {
    final u1 = nextUniformOpen();
    final u2 = nextUint32() / 4294967296.0;
    return math.sqrt(-2.0 * math.log(u1)) * math.cos(2.0 * math.pi * u2);
  }

  Vector3 nextGaussianVector3(double sigma) {
    if (sigma <= 0.0) return Vector3.zero();
    return Vector3(
      nextGaussian() * sigma,
      nextGaussian() * sigma,
      nextGaussian() * sigma,
    );
  }
}

/// Snapshot of virtual sensor measurements + explicitly tagged estimator proxy (`L03 s23`).
final class SensorMeasurement {
  const SensorMeasurement({
    required this.gyroMeasRadS,
    required this.magnetometerBodyTesla,
    required this.sunBodyMeasUnit,
    required this.sunSensorValid,
    required this.bFieldEciTesla,
    required this.attitudeEstimateProxy,
    required this.estimatorTag,
  });

  final Vector3 gyroMeasRadS;
  final Vector3 magnetometerBodyTesla;
  final Vector3? sunBodyMeasUnit;
  final bool sunSensorValid;
  final Vector3 bFieldEciTesla;

  /// Explicitly labelled noisy proxy for onboard attitude estimation (`A`).
  final BusQuaternion attitudeEstimateProxy;
  final String estimatorTag;
}

/// Pure-Dart virtual sensor suite (gyro, magnetometer, eclipse-aware Sun sensor,
/// Earth magnetic dipole model tagged `A`, and attitude estimator proxy, `L03 s23`).
abstract final class VirtualSensorModel {
  /// Simple non-tilted Earth magnetic dipole in ECI (`A`, since L03 provides
  /// only the 40 uT test input):
  /// `B(r) = (B0 * R_E^3 / |r|^3) * (3 (m_hat . r_hat) r_hat - m_hat)` with `m_hat = [0, 0, -1]`.
  static Vector3 earthDipoleFieldEciTesla(Vector3 positionEciM) {
    final rNorm = positionEciM.length;
    if (rNorm <= 1.0) {
      return Vector3(0.0, 0.0, BusParameters.testMagneticFieldTesla);
    }
    final rHat = positionEciM / rNorm;
    final ratio = MissionConstants.wgs84SemiMajorAxisM / rNorm;
    final scale = BusParameters.dipoleEquatorialB0Tesla * ratio * ratio * ratio;
    final mHat = Vector3(0.0, 0.0, -1.0);
    final mDotR = mHat.dot(rHat);
    return ((rHat * (3.0 * mDotR)) - mHat) * scale;
  }

  static SensorMeasurement sample({
    required BusQuaternion trueQuaternion,
    required Vector3 trueOmegaBodyRadS,
    required Vector3 sunUnitEci,
    required Vector3 bFieldEciTesla,
    required bool sunlit,
    required DeterministicPrng prng,
    Vector3? gyroBiasRadS,
    double gyroNoiseSigmaRadS = BusParameters.gyroDefaultSigmaRadS,
    Vector3? magBiasTesla,
    double magNoiseSigmaTesla = 2.0e-7,
    double sunSensorNoiseSigma = 0.002,
    double estimatorNoiseSigmaRad = 0.001,
  }) {
    final gBias = gyroBiasRadS ??
        Vector3(
          BusParameters.gyroDefaultBiasRadS,
          BusParameters.gyroDefaultBiasRadS,
          BusParameters.gyroDefaultBiasRadS,
        );
    final gyroMeas = trueOmegaBodyRadS +
        gBias +
        prng.nextGaussianVector3(gyroNoiseSigmaRadS);

    final mBias = magBiasTesla ?? Vector3.zero();
    final bBodyTrue = trueQuaternion.rotateEciToBody(bFieldEciTesla);
    final magMeas =
        bBodyTrue + mBias + prng.nextGaussianVector3(magNoiseSigmaTesla);

    Vector3? sunMeas;
    if (sunlit) {
      final sBodyTrue = trueQuaternion.rotateEciToBody(sunUnitEci);
      final perturbed = sBodyTrue + prng.nextGaussianVector3(sunSensorNoiseSigma);
      sunMeas = perturbed.length > 0.0 ? perturbed.normalized() : sBodyTrue;
    }

    final errVec = prng.nextGaussianVector3(estimatorNoiseSigmaRad);
    final errAngle = errVec.length;
    final dqErr = errAngle > 0.0
        ? BusQuaternion.fromAxisAngle(errVec / errAngle, errAngle)
        : BusQuaternion.identity();
    final qEst = (trueQuaternion * dqErr).normalized();

    return SensorMeasurement(
      gyroMeasRadS: gyroMeas,
      magnetometerBodyTesla: magMeas,
      sunBodyMeasUnit: sunMeas,
      sunSensorValid: sunlit,
      bFieldEciTesla: bFieldEciTesla,
      attitudeEstimateProxy: qEst,
      estimatorTag: 'A (true attitude + seeded Gaussian proxy)',
    );
  }
}
