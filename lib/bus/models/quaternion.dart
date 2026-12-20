import 'dart:math' as math;

import 'package:vector_math/vector_math_64.dart';

/// Scalar-first attitude quaternion `q = [w, x, y, z]` representing **body-to-ECI**
/// rotation (`L03 s20–s22`, `L03 s26`).
final class BusQuaternion {
  const BusQuaternion(this.w, this.x, this.y, this.z);

  factory BusQuaternion.identity() => const BusQuaternion(1.0, 0.0, 0.0, 0.0);

  factory BusQuaternion.fromAxisAngle(Vector3 axis, double angleRad) {
    final len = axis.length;
    if (len == 0.0 || angleRad == 0.0) {
      return BusQuaternion.identity();
    }
    final half = 0.5 * angleRad;
    final s = math.sin(half) / len;
    return BusQuaternion(
      math.cos(half),
      axis.x * s,
      axis.y * s,
      axis.z * s,
    ).normalized();
  }

  /// Builds a body-to-ECI quaternion from orthonormal ECI basis columns of body
  /// `+X`, `+Y`, and `+Z` axes.
  factory BusQuaternion.fromBasis({
    required Vector3 xBodyInEci,
    required Vector3 yBodyInEci,
    required Vector3 zBodyInEci,
  }) {
    final m00 = xBodyInEci.x, m01 = yBodyInEci.x, m02 = zBodyInEci.x;
    final m10 = xBodyInEci.y, m11 = yBodyInEci.y, m12 = zBodyInEci.y;
    final m20 = xBodyInEci.z, m21 = yBodyInEci.z, m22 = zBodyInEci.z;
    final trace = m00 + m11 + m22;

    if (trace > 0.0) {
      final s = 2.0 * math.sqrt(trace + 1.0);
      return BusQuaternion(
        0.25 * s,
        (m21 - m12) / s,
        (m02 - m20) / s,
        (m10 - m01) / s,
      ).normalized();
    } else if (m00 > m11 && m00 > m22) {
      final s = 2.0 * math.sqrt(1.0 + m00 - m11 - m22);
      return BusQuaternion(
        (m21 - m12) / s,
        0.25 * s,
        (m01 + m10) / s,
        (m02 + m20) / s,
      ).normalized();
    } else if (m11 > m22) {
      final s = 2.0 * math.sqrt(1.0 + m11 - m00 - m22);
      return BusQuaternion(
        (m02 - m20) / s,
        (m01 + m10) / s,
        0.25 * s,
        (m12 + m21) / s,
      ).normalized();
    } else {
      final s = 2.0 * math.sqrt(1.0 + m22 - m00 - m11);
      return BusQuaternion(
        (m10 - m01) / s,
        (m02 + m20) / s,
        (m12 + m21) / s,
        0.25 * s,
      ).normalized();
    }
  }

  final double w;
  final double x;
  final double y;
  final double z;

  double get normSquared => w * w + x * x + y * y + z * z;
  double get norm => math.sqrt(normSquared);
  Vector3 get vectorPart => Vector3(x, y, z);

  BusQuaternion get conjugate => BusQuaternion(w, -x, -y, -z);

  BusQuaternion normalized() {
    final n = norm;
    if (n <= 0.0) return BusQuaternion.identity();
    return BusQuaternion(w / n, x / n, y / n, z / n);
  }

  /// Ensures `w >= 0` for shortest-arc error evaluation (`L03 s26`).
  BusQuaternion canonicalPositiveScalar() =>
      w < 0.0 ? BusQuaternion(-w, -x, -y, -z) : this;

  /// Hamilton product `this (x) other`.
  BusQuaternion operator *(BusQuaternion b) => BusQuaternion(
        w * b.w - x * b.x - y * b.y - z * b.z,
        w * b.x + x * b.w + y * b.z - z * b.y,
        w * b.y - x * b.z + y * b.w + z * b.x,
        w * b.z + x * b.y - y * b.x + z * b.w,
      );

  /// Body-to-ECI rotation matrix `R(q)` so `v_eci = R(q) * v_body`.
  Matrix3 toRotationMatrix() {
    final nq = normalized();
    final q0 = nq.w, q1 = nq.x, q2 = nq.y, q3 = nq.z;
    return Matrix3(
      1.0 - 2.0 * (q2 * q2 + q3 * q3),
      2.0 * (q1 * q2 + q0 * q3),
      2.0 * (q1 * q3 - q0 * q2),
      2.0 * (q1 * q2 - q0 * q3),
      1.0 - 2.0 * (q1 * q1 + q3 * q3),
      2.0 * (q2 * q3 + q0 * q1),
      2.0 * (q1 * q3 + q0 * q2),
      2.0 * (q2 * q3 - q0 * q1),
      1.0 - 2.0 * (q1 * q1 + q2 * q2),
    );
  }

  Vector3 rotateBodyToEci(Vector3 vBody) => toRotationMatrix() * vBody;

  Vector3 rotateEciToBody(Vector3 vEci) =>
      toRotationMatrix().transposed() * vEci;

  /// Discrete quaternion propagation `q_{k+1} = normalize(q_k (x) dq)` (`L03 s21`).
  static BusQuaternion integrateKinematics({
    required BusQuaternion q,
    required Vector3 omegaBodyRadS,
    required double dtSeconds,
  }) {
    final wNorm = omegaBodyRadS.length;
    if (wNorm == 0.0 || dtSeconds == 0.0) {
      return q.normalized();
    }
    final halfAngle = 0.5 * wNorm * dtSeconds;
    final s = math.sin(halfAngle) / wNorm;
    final dq = BusQuaternion(
      math.cos(halfAngle),
      omegaBodyRadS.x * s,
      omegaBodyRadS.y * s,
      omegaBodyRadS.z * s,
    );
    return (q * dq).normalized();
  }

  /// Camera pointing error angle (deg): `acos(clamp(b . d, -1, 1))` (`L03 s21`).
  static double cameraPointingErrorDeg({
    required BusQuaternion qBodyToEci,
    required Vector3 targetDirEciUnit,
    Vector3? cameraBoresightBody,
  }) {
    final boresight = cameraBoresightBody ?? Vector3(0.0, 0.0, -1.0);
    final bEci = qBodyToEci.rotateBodyToEci(boresight).normalized();
    final dHat = targetDirEciUnit.normalized();
    final dot = bEci.dot(dHat).clamp(-1.0, 1.0).toDouble();
    return math.acos(dot) * (180.0 / math.pi);
  }

  List<double> toList() => <double>[w, x, y, z];

  @override
  String toString() =>
      'BusQuaternion(${w.toStringAsFixed(6)}, ${x.toStringAsFixed(6)}, ${y.toStringAsFixed(6)}, ${z.toStringAsFixed(6)})';
}
