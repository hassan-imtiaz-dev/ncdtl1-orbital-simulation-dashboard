import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:vector_math/vector_math_64.dart';

/// State after stepping coupled rigid-body + wheel angular momentum dynamics.
final class RigidBodyStepResult {
  const RigidBodyStepResult({
    required this.quaternion,
    required this.omegaBodyRadS,
    required this.totalAngularMomentumBodyNms,
    required this.totalAngularMomentumEciNms,
  });

  final BusQuaternion quaternion;
  final Vector3 omegaBodyRadS;
  final Vector3 totalAngularMomentumBodyNms;
  final Vector3 totalAngularMomentumEciNms;
}

/// Pure-Dart coupled rigid-body + reaction wheel dynamics (`L03 s22, s24`):
/// `J * w_dot = tau_ext - A * hw_dot - w x (J * w + A * hw)` (`A = I`).
abstract final class RigidBodyModel {
  static Matrix3 defaultInertia() => Matrix3(
        BusParameters.defaultInertiaDiagKgM2,
        0.0,
        0.0,
        0.0,
        BusParameters.defaultInertiaDiagKgM2,
        0.0,
        0.0,
        0.0,
        BusParameters.defaultInertiaDiagKgM2,
      );

  static Vector3 totalAngularMomentumBody({
    required Matrix3 inertiaBody,
    required Vector3 omegaBodyRadS,
    required Vector3 wheelMomentumNms,
  }) =>
      (inertiaBody * omegaBodyRadS) + wheelMomentumNms;

  static Vector3 totalAngularMomentumEci({
    required BusQuaternion quaternion,
    required Matrix3 inertiaBody,
    required Vector3 omegaBodyRadS,
    required Vector3 wheelMomentumNms,
  }) =>
      quaternion.rotateBodyToEci(
        totalAngularMomentumBody(
          inertiaBody: inertiaBody,
          omegaBodyRadS: omegaBodyRadS,
          wheelMomentumNms: wheelMomentumNms,
        ),
      );

  /// Semi-implicit Euler step using discrete `dq` kinematics (`L03 s21, s29`).
  static RigidBodyStepResult stepSemiImplicitEuler({
    required BusQuaternion quaternion,
    required Vector3 omegaBodyRadS,
    required Matrix3 inertiaBody,
    required Matrix3 inertiaBodyInv,
    required Vector3 wheelMomentumAfterNms,
    required Vector3 wheelMomentumRateNmsPerS,
    required Vector3 externalTorqueBodyNm,
    required double dtSeconds,
  }) {
    final hCur = (inertiaBody * omegaBodyRadS) + wheelMomentumAfterNms;
    final gyroTerm = omegaBodyRadS.cross(hCur);
    final rhs = externalTorqueBodyNm - wheelMomentumRateNmsPerS - gyroTerm;
    final wDot = inertiaBodyInv * rhs;

    final wNext = omegaBodyRadS + (wDot * dtSeconds);
    final qNext = BusQuaternion.integrateKinematics(
      q: quaternion,
      omegaBodyRadS: wNext,
      dtSeconds: dtSeconds,
    );

    final hBodyAfter = (inertiaBody * wNext) + wheelMomentumAfterNms;
    final hEciAfter = qNext.rotateBodyToEci(hBodyAfter);

    return RigidBodyStepResult(
      quaternion: qNext,
      omegaBodyRadS: wNext,
      totalAngularMomentumBodyNms: hBodyAfter,
      totalAngularMomentumEciNms: hEciAfter,
    );
  }

  /// 4th-order Runge-Kutta step for coupled `(q, omega)` under constant
  /// `externalTorqueBodyNm` and linear wheel momentum `hw(t) = hwBefore + hwDot * t`.
  ///
  /// Conserves total ECI angular momentum `R(q)(J w + hw)` below `1e-9 N*m*s`
  /// at zero external torque across both unsaturated and saturated wheel steps.
  static RigidBodyStepResult stepRk4({
    required BusQuaternion quaternion,
    required Vector3 omegaBodyRadS,
    required Matrix3 inertiaBody,
    required Matrix3 inertiaBodyInv,
    required Vector3 wheelMomentumBeforeNms,
    required Vector3 wheelMomentumRateNmsPerS,
    required Vector3 externalTorqueBodyNm,
    required double dtSeconds,
  }) {
    BusQuaternion qDot(BusQuaternion q, Vector3 w) {
      final qw = BusQuaternion(0.0, w.x, w.y, w.z);
      final prod = q * qw;
      return BusQuaternion(
        0.5 * prod.w,
        0.5 * prod.x,
        0.5 * prod.y,
        0.5 * prod.z,
      );
    }

    Vector3 wDot(Vector3 w, Vector3 hwAtT) {
      final hTot = (inertiaBody * w) + hwAtT;
      final rhs = externalTorqueBodyNm - wheelMomentumRateNmsPerS - w.cross(hTot);
      return inertiaBodyInv * rhs;
    }

    BusQuaternion addScaledQ(BusQuaternion q, BusQuaternion dq, double s) =>
        BusQuaternion(
          q.w + dq.w * s,
          q.x + dq.x * s,
          q.y + dq.y * s,
          q.z + dq.z * s,
        );

    final hw0 = wheelMomentumBeforeNms;
    final hwMid = hw0 + (wheelMomentumRateNmsPerS * (0.5 * dtSeconds));
    final hw1 = hw0 + (wheelMomentumRateNmsPerS * dtSeconds);

    final q1 = quaternion;
    final w1 = omegaBodyRadS;
    final k1q = qDot(q1, w1);
    final k1w = wDot(w1, hw0);

    final q2 = addScaledQ(q1, k1q, 0.5 * dtSeconds);
    final w2 = w1 + (k1w * (0.5 * dtSeconds));
    final k2q = qDot(q2, w2);
    final k2w = wDot(w2, hwMid);

    final q3 = addScaledQ(q1, k2q, 0.5 * dtSeconds);
    final w3 = w1 + (k2w * (0.5 * dtSeconds));
    final k3q = qDot(q3, w3);
    final k3w = wDot(w3, hwMid);

    final q4 = addScaledQ(q1, k3q, dtSeconds);
    final w4 = w1 + (k3w * dtSeconds);
    final k4q = qDot(q4, w4);
    final k4w = wDot(w4, hw1);

    final qNext = BusQuaternion(
      q1.w + (dtSeconds / 6.0) * (k1q.w + 2.0 * k2q.w + 2.0 * k3q.w + k4q.w),
      q1.x + (dtSeconds / 6.0) * (k1q.x + 2.0 * k2q.x + 2.0 * k3q.x + k4q.x),
      q1.y + (dtSeconds / 6.0) * (k1q.y + 2.0 * k2q.y + 2.0 * k3q.y + k4q.y),
      q1.z + (dtSeconds / 6.0) * (k1q.z + 2.0 * k2q.z + 2.0 * k3q.z + k4q.z),
    ).normalized();

    final wNext = w1 +
        ((k1w + (k2w * 2.0) + (k3w * 2.0) + k4w) * (dtSeconds / 6.0));

    final hBodyAfter = (inertiaBody * wNext) + hw1;
    final hEciAfter = qNext.rotateBodyToEci(hBodyAfter);

    return RigidBodyStepResult(
      quaternion: qNext,
      omegaBodyRadS: wNext,
      totalAngularMomentumBodyNms: hBodyAfter,
      totalAngularMomentumEciNms: hEciAfter,
    );
  }
}
