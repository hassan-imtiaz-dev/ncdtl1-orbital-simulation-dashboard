import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:vector_math/vector_math_64.dart';

enum AttitudeTargetMode {
  fixedTarget('Fixed Inertial Hold'),
  nadirTracking('Nadir Tracking (-Z nadir, +X vel perp)'),
  targetPoint('TARGET_POINT (-Z to ground target, rate FF)');

  const AttitudeTargetMode(this.label);
  final String label;
}

/// Output of the quaternion PD attitude controller (`L03 s26`).
final class PdControlOutput {
  const PdControlOutput({
    required this.qDesired,
    required this.qError,
    required this.wRefBodyRadS,
    required this.tauDesiredNm,
    required this.wheelCommandNm,
    required this.attitudeErrorDeg,
  });

  final BusQuaternion qDesired;
  final BusQuaternion qError;
  final Vector3 wRefBodyRadS;
  final Vector3 tauDesiredNm;
  final Vector3 wheelCommandNm;
  final double attitudeErrorDeg;
}

/// Pure-Dart PD attitude controller supporting Fixed Target and Nadir Tracking (`L03 s26`).
abstract final class PdController {
  /// Open yaw convention (`A`): body `-Z` points toward nadir (`-r/|r|`), body `+X`
  /// aligns with the velocity component perpendicular to `Z`, and `+Y = (+Z) x (+X)`.
  static ({BusQuaternion qDesired, Vector3 wRefBodyRadS}) nadirDesired({
    required Vector3 posEciM,
    required Vector3 velEciMps,
    bool includeOrbitalRateFeedForward = true,
  }) {
    final rNorm = posEciM.length;
    if (rNorm <= 1.0) {
      return (qDesired: BusQuaternion.identity(), wRefBodyRadS: Vector3.zero());
    }
    final zBody = posEciM / rNorm; // -Z points along -r (nadir)
    var vPerp = velEciMps - (zBody * velEciMps.dot(zBody));
    if (vPerp.length <= 1e-6) {
      vPerp = Vector3(0.0, 1.0, 0.0).cross(zBody);
    }
    final xBody = vPerp.normalized();
    final yBody = zBody.cross(xBody).normalized();

    final qd = BusQuaternion.fromBasis(
      xBodyInEci: xBody,
      yBodyInEci: yBody,
      zBodyInEci: zBody,
    );

    final omegaOrb = includeOrbitalRateFeedForward ? (vPerp.length / rNorm) : 0.0;
    return (qDesired: qd, wRefBodyRadS: Vector3(0.0, omegaOrb, 0.0));
  }

  /// Target-pointing desired attitude (`TARGET_POINT`, `L04`): body `-Z` points
  /// toward the ECI ground target `(targetPosEciM - satPosEciM)` with exact
  /// line-of-sight angular velocity feedforward `w_ref = R^T (los x v_rel / |los|^2)`.
  static ({
    BusQuaternion qDesired,
    Vector3 wRefBodyRadS,
    double losRateDegPerS,
  }) targetPointDesired({
    required Vector3 satPosEciM,
    required Vector3 satVelEciMps,
    required Vector3 targetPosEciM,
    required Vector3 targetVelEciMps,
    bool includeRateFeedForward = true,
  }) {
    final los = targetPosEciM - satPosEciM;
    final losSq = los.length2;
    if (losSq <= 1.0) {
      return (
        qDesired: BusQuaternion.identity(),
        wRefBodyRadS: Vector3.zero(),
        losRateDegPerS: 0.0,
      );
    }

    // Body +Z is opposite to -Z boresight direction (i.e. +Z = -los/|los|)
    final minusZ = los.normalized();
    final zBody = -minusZ;
    var vPerp = satVelEciMps - (zBody * satVelEciMps.dot(zBody));
    if (vPerp.length <= 1e-6) {
      vPerp = Vector3(0.0, 1.0, 0.0).cross(zBody);
    }
    final xBody = vPerp.normalized();
    final yBody = zBody.cross(xBody).normalized();

    final qd = BusQuaternion.fromBasis(
      xBodyInEci: xBody,
      yBodyInEci: yBody,
      zBodyInEci: zBody,
    );

    final relVel = targetVelEciMps - satVelEciMps;
    final omegaLosEci = los.cross(relVel) / losSq;
    final losRateDegPerS = omegaLosEci.length * (180.0 / math.pi);
    final wRef = includeRateFeedForward
        ? qd.rotateEciToBody(omegaLosEci)
        : Vector3.zero();

    return (qDesired: qd, wRefBodyRadS: wRef, losRateDegPerS: losRateDegPerS);
  }

  static PdControlOutput compute({
    required BusQuaternion qCurrent,
    required Vector3 wCurrentRadS,
    required BusQuaternion qDesired,
    Vector3? wRefBodyRadS,
    double kpNmPerRad = BusParameters.pdKpNmPerRad,
    double kdNmsPerRad = BusParameters.pdKdNmsPerRad,
  }) {
    final wRef = wRefBodyRadS ?? Vector3.zero();
    // qe = conj(q) (x) q_desired, scalar part >= 0 (shortest rotation)
    final qe = (qCurrent.conjugate * qDesired).canonicalPositiveScalar();
    final tauDesired = (qe.vectorPart * (2.0 * kpNmPerRad)) -
        ((wCurrentRadS - wRef) * kdNmsPerRad);
    final wheelCmd = -tauDesired;

    final exactAngleRad = 2.0 * math.atan2(qe.vectorPart.length, qe.w);

    return PdControlOutput(
      qDesired: qDesired,
      qError: qe,
      wRefBodyRadS: wRef,
      tauDesiredNm: tauDesired,
      wheelCommandNm: wheelCmd,
      attitudeErrorDeg: exactAngleRad * (180.0 / math.pi),
    );
  }
}
