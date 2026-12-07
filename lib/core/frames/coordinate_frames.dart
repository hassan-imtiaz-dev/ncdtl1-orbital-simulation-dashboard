import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/core/time/time_utils.dart';

/// Pure-Dart reference frame transformations:
/// - TEME <-> PEF <-> ITRS (ECEF), with configurable UT1-UTC and polar motion
/// - WGS84 ECEF <-> Geodetic LLA
/// - ITRS (ECEF) -> Topocentric ENU
/// - Documented TEME -> GCRS (via TOD/MOD/J2000 IAU-76/80 precession-nutation)
abstract final class CoordinateFrames {
  /// Rotates a TEME position and velocity pair at [utc] into PEF, then applies
  /// polar motion `W(xp, yp)` into [ReferenceFrame.itrs].
  static ({FramedVector3 position, FramedVector3 velocity}) temeToItrs({
    required DateTime utc,
    required FramedVector3 positionTeme,
    required FramedVector3 velocityTeme,
    EopConfig eop = const EopConfig(),
  }) {
    _requireFrame(positionTeme, ReferenceFrame.teme);
    _requireFrame(velocityTeme, ReferenceFrame.teme);

    final theta = TimeUtils.gmstRad(utc, ut1UtcSeconds: eop.ut1UtcSeconds);
    final cosT = math.cos(theta);
    final sinT = math.sin(theta);

    // TEME -> PEF: R3(theta)
    final xPef = cosT * positionTeme.x + sinT * positionTeme.y;
    final yPef = -sinT * positionTeme.x + cosT * positionTeme.y;
    final zPef = positionTeme.z;

    final vxRot = cosT * velocityTeme.x + sinT * velocityTeme.y;
    final vyRot = -sinT * velocityTeme.x + cosT * velocityTeme.y;
    final vzRot = velocityTeme.z;

    const omega = TimeUtils.iau82EarthRotationRateRadPerSec;
    final vxPef = vxRot + omega * yPef;
    final vyPef = vyRot - omega * xPef;
    final vzPef = vzRot;

    // PEF -> ITRS: polar motion matrix W = R2(-xp) * R1(-yp)
    final rItrs = _applyPolarMotion(xPef, yPef, zPef, eop);
    final vItrs = _applyPolarMotion(vxPef, vyPef, vzPef, eop);

    return (
      position: FramedVector3(
        x: rItrs.$1,
        y: rItrs.$2,
        z: rItrs.$3,
        frame: ReferenceFrame.itrs,
        quantity: VectorQuantity.positionMeters,
      ),
      velocity: FramedVector3(
        x: vItrs.$1,
        y: vItrs.$2,
        z: vItrs.$3,
        frame: ReferenceFrame.itrs,
        quantity: VectorQuantity.velocityMetersPerSecond,
      ),
    );
  }

  /// Inverse transform from [ReferenceFrame.itrs] back to [ReferenceFrame.teme].
  static ({FramedVector3 position, FramedVector3 velocity}) itrsToTeme({
    required DateTime utc,
    required FramedVector3 positionItrs,
    required FramedVector3 velocityItrs,
    EopConfig eop = const EopConfig(),
  }) {
    _requireFrame(positionItrs, ReferenceFrame.itrs);
    _requireFrame(velocityItrs, ReferenceFrame.itrs);

    final rPef = _applyInversePolarMotion(
      positionItrs.x,
      positionItrs.y,
      positionItrs.z,
      eop,
    );
    final vPef = _applyInversePolarMotion(
      velocityItrs.x,
      velocityItrs.y,
      velocityItrs.z,
      eop,
    );

    const omega = TimeUtils.iau82EarthRotationRateRadPerSec;
    final vxRot = vPef.$1 - omega * rPef.$2;
    final vyRot = vPef.$2 + omega * rPef.$1;
    final vzRot = vPef.$3;

    final theta = TimeUtils.gmstRad(utc, ut1UtcSeconds: eop.ut1UtcSeconds);
    final cosT = math.cos(theta);
    final sinT = math.sin(theta);

    // PEF -> TEME: R3(-theta)
    return (
      position: FramedVector3(
        x: cosT * rPef.$1 - sinT * rPef.$2,
        y: sinT * rPef.$1 + cosT * rPef.$2,
        z: rPef.$3,
        frame: ReferenceFrame.teme,
        quantity: VectorQuantity.positionMeters,
      ),
      velocity: FramedVector3(
        x: cosT * vxRot - sinT * vyRot,
        y: sinT * vxRot + cosT * vyRot,
        z: vzRot,
        frame: ReferenceFrame.teme,
        quantity: VectorQuantity.velocityMetersPerSecond,
      ),
    );
  }

  /// Converts WGS84 geodetic coordinates ([GeodeticPoint]) to an ECEF vector
  /// tagged as [ReferenceFrame.itrs] in meters.
  static FramedVector3 llaToEcefWgs84(GeodeticPoint point) {
    final lat = point.latitudeDeg * MissionConstants.degToRad;
    final lon = point.longitudeDeg * MissionConstants.degToRad;
    final h = point.altitudeM;

    final sinLat = math.sin(lat);
    final cosLat = math.cos(lat);
    final sinLon = math.sin(lon);
    final cosLon = math.cos(lon);

    const a = MissionConstants.wgs84SemiMajorAxisM;
    const e2 = MissionConstants.wgs84EccentricitySq;
    final n = a / math.sqrt(1.0 - e2 * sinLat * sinLat);

    final x = (n + h) * cosLat * cosLon;
    final y = (n + h) * cosLat * sinLon;
    final z = (n * (1.0 - e2) + h) * sinLat;

    return FramedVector3(
      x: x,
      y: y,
      z: z,
      frame: ReferenceFrame.itrs,
      quantity: VectorQuantity.positionMeters,
    );
  }

  /// Converts an ECEF ([ReferenceFrame.itrs]) position vector in meters to
  /// WGS84 geodetic latitude (deg), longitude (deg), and ellipsoidal height (m).
  ///
  /// Uses Bowring's initial estimate followed by fixed-point iteration to
  /// achieve sub-millimeter round-trip accuracy across all latitudes.
  static GeodeticPoint ecefToLlaWgs84(FramedVector3 ecef) {
    _requireFrame(ecef, ReferenceFrame.itrs);

    const a = MissionConstants.wgs84SemiMajorAxisM;
    const b = MissionConstants.wgs84SemiMinorAxisM;
    const e2 = MissionConstants.wgs84EccentricitySq;
    final ep2 = (a * a - b * b) / (b * b);

    final x = ecef.x;
    final y = ecef.y;
    final z = ecef.z;
    final p = math.sqrt(x * x + y * y);

    if (p < 1e-9) {
      // Polar axis singularity guard
      final latDeg = z >= 0.0 ? 90.0 : -90.0;
      final altM = z.abs() - b;
      return GeodeticPoint(
        latitudeDeg: latDeg,
        longitudeDeg: 0.0,
        altitudeM: altM,
      );
    }

    final lonRad = math.atan2(y, x);
    final theta = math.atan2(z * a, p * b);
    final sinTheta = math.sin(theta);
    final cosTheta = math.cos(theta);

    var latRad = math.atan2(
      z + ep2 * b * sinTheta * sinTheta * sinTheta,
      p - e2 * a * cosTheta * cosTheta * cosTheta,
    );

    // Refine to machine precision
    var n = a;
    for (var i = 0; i < 6; i++) {
      final sinLat = math.sin(latRad);
      n = a / math.sqrt(1.0 - e2 * sinLat * sinLat);
      final nextLat = math.atan2(z + e2 * n * sinLat, p);
      if ((nextLat - latRad).abs() < 1e-14) {
        latRad = nextLat;
        break;
      }
      latRad = nextLat;
    }

    final cosLat = math.cos(latRad);
    final sinLat = math.sin(latRad);
    n = a / math.sqrt(1.0 - e2 * sinLat * sinLat);
    final altM = cosLat.abs() > 1e-10
        ? (p / cosLat) - n
        : (z.abs() / sinLat.abs()) - n * (1.0 - e2);

    return GeodeticPoint(
      latitudeDeg: latRad * MissionConstants.radToDeg,
      longitudeDeg: TimeUtils.wrapLongitudeDeg(
        lonRad * MissionConstants.radToDeg,
      ),
      altitudeM: altM,
    );
  }

  /// Transforms an ECEF ([ReferenceFrame.itrs]) delta vector (position or velocity)
  /// into the local topocentric [ReferenceFrame.enu] frame at [station].
  static FramedVector3 ecefDeltaToEnu({
    required GroundStation station,
    required FramedVector3 deltaItrs,
  }) {
    _requireFrame(deltaItrs, ReferenceFrame.itrs);

    final lat = station.latitudeDeg * MissionConstants.degToRad;
    final lon = station.longitudeDeg * MissionConstants.degToRad;
    final sinLat = math.sin(lat);
    final cosLat = math.cos(lat);
    final sinLon = math.sin(lon);
    final cosLon = math.cos(lon);

    final dx = deltaItrs.x;
    final dy = deltaItrs.y;
    final dz = deltaItrs.z;

    final east = -sinLon * dx + cosLon * dy;
    final north = -sinLat * cosLon * dx - sinLat * sinLon * dy + cosLat * dz;
    final up = cosLat * cosLon * dx + cosLat * sinLon * dy + sinLat * dz;

    return FramedVector3(
      x: east,
      y: north,
      z: up,
      frame: ReferenceFrame.enu,
      quantity: deltaItrs.quantity,
    );
  }

  /// Documented transformation from [ReferenceFrame.teme] to [ReferenceFrame.gcrs]
  /// (approximated via J2000 using IAU-76 precession and leading-order IAU-80
  /// nutation + Equation of the Equinoxes).
  ///
  /// Assumption: Neglects the ~0.02 arcsec IAU-2000 J2000-to-GCRS frame bias
  /// (~0.7 m at 500 km LEO) and higher-order nutation series terms (< 1 arcsec).
  static FramedVector3 temeToGcrsApprox({
    required DateTime utc,
    required FramedVector3 vectorTeme,
  }) {
    _requireFrame(vectorTeme, ReferenceFrame.teme);

    final jd = TimeUtils.julianDateFromUtc(utc);
    final t = TimeUtils.julianCenturiesSinceJ2000(jd);

    // 1. TEME -> TOD: rotate by -Equation of the Equinoxes about Z
    final eqEq = TimeUtils.equationOfEquinoxesRad(utc);
    final cosEq = math.cos(-eqEq);
    final sinEq = math.sin(-eqEq);
    final xTod = cosEq * vectorTeme.x + sinEq * vectorTeme.y;
    final yTod = -sinEq * vectorTeme.x + cosEq * vectorTeme.y;
    final zTod = vectorTeme.z;

    // 2. TOD -> MOD: inverse nutation (small-angle nutation matrix N^T)
    final omegaMoon = (125.04452 - 1934.136261 * t) * MissionConstants.degToRad;
    final lSun = (280.4665 + 36000.7698 * t) * MissionConstants.degToRad;
    final lMoon = (218.3165 + 481267.8813 * t) * MissionConstants.degToRad;
    final deltaPsi = (-17.20 * math.sin(omegaMoon) -
            1.32 * math.sin(2.0 * lSun) -
            0.23 * math.sin(2.0 * lMoon) +
            0.21 * math.sin(2.0 * omegaMoon)) *
        MissionConstants.arcsecToRad;
    final deltaEps = (9.20 * math.cos(omegaMoon) +
            0.57 * math.cos(2.0 * lSun) +
            0.10 * math.cos(2.0 * lMoon) -
            0.09 * math.cos(2.0 * omegaMoon)) *
        MissionConstants.arcsecToRad;
    final eps0 = (84381.448 - 46.8150 * t) * MissionConstants.arcsecToRad;
    final eps = eps0 + deltaEps;

    // N^T = R1(eps0) * R3(deltaPsi) * R1(-eps)
    final v1 = _rotX(xTod, yTod, zTod, -eps);
    final v2 = _rotZ(v1.$1, v1.$2, v1.$3, deltaPsi);
    final mod = _rotX(v2.$1, v2.$2, v2.$3, eps0);

    // 3. MOD -> J2000/GCRS: inverse IAU-76 precession P^T = R3(zeta) * R2(-theta) * R3(z)
    final zeta = (2306.2181 * t + 0.30188 * t * t + 0.017998 * t * t * t) *
        MissionConstants.arcsecToRad;
    final theta = (2004.3109 * t - 0.42665 * t * t - 0.041833 * t * t * t) *
        MissionConstants.arcsecToRad;
    final z = (2306.2181 * t + 1.09468 * t * t + 0.018203 * t * t * t) *
        MissionConstants.arcsecToRad;

    final p1 = _rotZ(mod.$1, mod.$2, mod.$3, z);
    final p2 = _rotY(p1.$1, p1.$2, p1.$3, -theta);
    final gcrs = _rotZ(p2.$1, p2.$2, p2.$3, zeta);

    return FramedVector3(
      x: gcrs.$1,
      y: gcrs.$2,
      z: gcrs.$3,
      frame: ReferenceFrame.gcrs,
      quantity: vectorTeme.quantity,
    );
  }

  static (double, double, double) _applyPolarMotion(
    double x,
    double y,
    double z,
    EopConfig eop,
  ) {
    final xp = eop.xpRad;
    final yp = eop.ypRad;
    if (xp == 0.0 && yp == 0.0) return (x, y, z);
    // W = R2(-xp) * R1(-yp)
    final v1 = _rotX(x, y, z, -yp);
    return _rotY(v1.$1, v1.$2, v1.$3, -xp);
  }

  static (double, double, double) _applyInversePolarMotion(
    double x,
    double y,
    double z,
    EopConfig eop,
  ) {
    final xp = eop.xpRad;
    final yp = eop.ypRad;
    if (xp == 0.0 && yp == 0.0) return (x, y, z);
    // W^T = R1(yp) * R2(xp)
    final v1 = _rotY(x, y, z, xp);
    return _rotX(v1.$1, v1.$2, v1.$3, yp);
  }

  static (double, double, double) _rotX(
    double x,
    double y,
    double z,
    double angle,
  ) {
    final c = math.cos(angle);
    final s = math.sin(angle);
    return (x, c * y + s * z, -s * y + c * z);
  }

  static (double, double, double) _rotY(
    double x,
    double y,
    double z,
    double angle,
  ) {
    final c = math.cos(angle);
    final s = math.sin(angle);
    return (c * x - s * z, y, s * x + c * z);
  }

  static (double, double, double) _rotZ(
    double x,
    double y,
    double z,
    double angle,
  ) {
    final c = math.cos(angle);
    final s = math.sin(angle);
    return (c * x + s * y, -s * x + c * y, z);
  }

  static void _requireFrame(FramedVector3 v, ReferenceFrame expected) {
    if (v.frame != expected) {
      throw ArgumentError(
        'Expected ${expected.code} vector, got ${v.frame.code}.',
      );
    }
  }
}
