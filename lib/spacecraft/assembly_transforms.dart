import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';

/// Pure-Dart 4x4 row-major homogeneous transform matrix in body millimeters.
final class Transform4x4 {
  const Transform4x4(this.m);

  factory Transform4x4.identity() => const Transform4x4(<double>[
        1, 0, 0, 0,
        0, 1, 0, 0,
        0, 0, 1, 0,
        0, 0, 0, 1,
      ]);

  factory Transform4x4.translation(double tx, double ty, double tz) =>
      Transform4x4(<double>[
        1, 0, 0, tx,
        0, 1, 0, ty,
        0, 0, 1, tz,
        0, 0, 0, 1,
      ]);

  /// Row-major 16-element matrix.
  final List<double> m;

  double get tx => m[3];
  double get ty => m[7];
  double get tz => m[11];

  /// Rotates 90 deg increments or general Euler XYZ into a translation matrix.
  factory Transform4x4.fromTranslationRotationDeg({
    required double tx,
    required double ty,
    required double tz,
    double rxDeg = 0.0,
    double ryDeg = 0.0,
    double rzDeg = 0.0,
  }) {
    final rx = rxDeg * math.pi / 180.0;
    final ry = ryDeg * math.pi / 180.0;
    final rz = rzDeg * math.pi / 180.0;
    final cx = math.cos(rx), sx = math.sin(rx);
    final cy = math.cos(ry), sy = math.sin(ry);
    final cz = math.cos(rz), sz = math.sin(rz);

    // R = Rz * Ry * Rx
    final r00 = cz * cy;
    final r01 = cz * sy * sx - sz * cx;
    final r02 = cz * sy * cx + sz * sx;
    final r10 = sz * cy;
    final r11 = sz * sy * sx + cz * cx;
    final r12 = sz * sy * cx - cz * sx;
    final r20 = -sy;
    final r21 = cy * sx;
    final r22 = cy * cx;

    return Transform4x4(<double>[
      r00, r01, r02, tx,
      r10, r11, r12, ty,
      r20, r21, r22, tz,
      0, 0, 0, 1,
    ]);
  }

  /// Transforms a local point `(x, y, z)` into spacecraft body coordinates.
  (double, double, double) transformPoint(double x, double y, double z) => (
        m[0] * x + m[1] * y + m[2] * z + m[3],
        m[4] * x + m[5] * y + m[6] * z + m[7],
        m[8] * x + m[9] * y + m[10] * z + m[11],
      );

  /// Axis-aligned bounding extent `(dx, dy, dz)` in body frame after rotation.
  (double, double, double) rotatedExtent(double lx, double ly, double lz) => (
        m[0].abs() * lx + m[1].abs() * ly + m[2].abs() * lz,
        m[4].abs() * lx + m[5].abs() * ly + m[6].abs() * lz,
        m[8].abs() * lx + m[9].abs() * ly + m[10].abs() * lz,
      );
}

/// Physical placement of a single component instance in the 1U spacecraft body
/// frame (`X, Y` across 100 mm faces, `Z` along 113.5 mm, `-Z` = nadir, `+Z` = zenith).
final class ComponentInstance {
  const ComponentInstance({
    required this.instanceId,
    required this.component,
    required this.transform,
    required this.explodeDirection,
    required this.mountingNote,
  });

  final String instanceId;
  final SpacecraftComponent component;
  final Transform4x4 transform;
  final (double, double, double) explodeDirection;
  final String mountingNote;
}
