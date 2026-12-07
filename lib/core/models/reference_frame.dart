import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';

/// Explicit coordinate reference frame tag carried by every physical vector.
enum ReferenceFrame {
  /// True Equator, Mean Equinox of date (native inertial output of SGP4).
  teme('TEME', 'True Equator Mean Equinox (ECI)'),

  /// Pseudo-Earth-Fixed frame (TEME rotated by GMST(UT1), prior to polar motion).
  pef('PEF', 'Pseudo-Earth-Fixed'),

  /// International Terrestrial Reference System (WGS84-aligned ECEF).
  itrs('ITRS', 'International Terrestrial Reference System (ECEF)'),

  /// Geocentric Celestial Reference System (quasi-inertial; documented TEME->J2000/GCRS transform).
  gcrs('GCRS', 'Geocentric Celestial Reference System (ECI)'),

  /// Topocentric East-North-Up frame anchored at a ground station.
  enu('ENU', 'Topocentric East-North-Up');

  const ReferenceFrame(this.code, this.description);

  final String code;
  final String description;
}

/// Physical quantity represented by a [FramedVector3].
enum VectorQuantity {
  positionMeters('m'),
  velocityMetersPerSecond('m/s'),
  dimensionless('');

  const VectorQuantity(this.unit);

  final String unit;
}

/// Immutable 3D vector tagged with its [ReferenceFrame] and [VectorQuantity].
///
/// Coordinates are stored in SI units (`m` for position, `m/s` for velocity).
final class FramedVector3 {
  const FramedVector3({
    required this.x,
    required this.y,
    required this.z,
    required this.frame,
    this.quantity = VectorQuantity.positionMeters,
  });

  /// Constructs a position vector in meters from kilometer components.
  factory FramedVector3.fromKm({
    required double xKm,
    required double yKm,
    required double zKm,
    required ReferenceFrame frame,
  }) =>
      FramedVector3(
        x: xKm * MissionConstants.metersPerKm,
        y: yKm * MissionConstants.metersPerKm,
        z: zKm * MissionConstants.metersPerKm,
        frame: frame,
        quantity: VectorQuantity.positionMeters,
      );

  /// Constructs a velocity vector in m/s from km/s components.
  factory FramedVector3.fromKmPerSec({
    required double vxKmS,
    required double vyKmS,
    required double vzKmS,
    required ReferenceFrame frame,
  }) =>
      FramedVector3(
        x: vxKmS * MissionConstants.metersPerKm,
        y: vyKmS * MissionConstants.metersPerKm,
        z: vzKmS * MissionConstants.metersPerKm,
        frame: frame,
        quantity: VectorQuantity.velocityMetersPerSecond,
      );

  final double x;
  final double y;
  final double z;
  final ReferenceFrame frame;
  final VectorQuantity quantity;

  double get xKm => x * MissionConstants.kmPerMeter;
  double get yKm => y * MissionConstants.kmPerMeter;
  double get zKm => z * MissionConstants.kmPerMeter;

  double get normSquared => x * x + y * y + z * z;
  double get norm => math.sqrt(normSquared);
  double get normKm => norm * MissionConstants.kmPerMeter;

  double dot(FramedVector3 other) {
    _assertCompatible(other);
    return x * other.x + y * other.y + z * other.z;
  }

  FramedVector3 cross(FramedVector3 other) {
    _assertCompatible(other);
    return FramedVector3(
      x: y * other.z - z * other.y,
      y: z * other.x - x * other.z,
      z: x * other.y - y * other.x,
      frame: frame,
      quantity: quantity,
    );
  }

  FramedVector3 operator +(FramedVector3 other) {
    _assertCompatible(other);
    return FramedVector3(
      x: x + other.x,
      y: y + other.y,
      z: z + other.z,
      frame: frame,
      quantity: quantity,
    );
  }

  FramedVector3 operator -(FramedVector3 other) {
    _assertCompatible(other);
    return FramedVector3(
      x: x - other.x,
      y: y - other.y,
      z: z - other.z,
      frame: frame,
      quantity: quantity,
    );
  }

  FramedVector3 scale(double factor) => FramedVector3(
        x: x * factor,
        y: y * factor,
        z: z * factor,
        frame: frame,
        quantity: quantity,
      );

  double distanceTo(FramedVector3 other) => (this - other).norm;

  void _assertCompatible(FramedVector3 other) {
    if (frame != other.frame) {
      throw ArgumentError(
        'Frame mismatch: cannot combine ${frame.code} with ${other.frame.code}.',
      );
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'frame': frame.code,
        'unit': quantity.unit,
        'x': x,
        'y': y,
        'z': z,
      };

  @override
  bool operator ==(Object other) =>
      other is FramedVector3 &&
      x == other.x &&
      y == other.y &&
      z == other.z &&
      frame == other.frame &&
      quantity == other.quantity;

  @override
  int get hashCode => Object.hash(x, y, z, frame, quantity);

  @override
  String toString() =>
      'FramedVector3(${frame.code}: [$x, $y, $z] ${quantity.unit})';
}
