import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/core/time/time_utils.dart';

/// Low-precision Astronomical Almanac / Meeus solar ephemeris model (~0.01 deg
/// angular accuracy over 1950-2050).
///
/// Output vector is tagged as [ReferenceFrame.teme] (Mean Equator and Equinox
/// of Date; difference from TEME is < 0.005 deg, well within the model's 0.01
/// deg accuracy envelope).
abstract final class SolarEphemeris {
  /// Returns geocentric solar position vector in meters ([ReferenceFrame.teme]).
  static FramedVector3 sunPositionTemeM(DateTime utc) {
    final jd = TimeUtils.julianDateFromUtc(utc);
    final n = jd - MissionConstants.j2000EpochJulianDate;

    final meanLongDeg = _wrap360(280.460 + 0.9856474 * n);
    final meanAnomalyRad =
        _wrap360(357.528 + 0.9856003 * n) * MissionConstants.degToRad;

    final eclipticLongRad = (meanLongDeg +
            1.915 * math.sin(meanAnomalyRad) +
            0.020 * math.sin(2.0 * meanAnomalyRad)) *
        MissionConstants.degToRad;

    final distanceAu = 1.00014 -
        0.01671 * math.cos(meanAnomalyRad) -
        0.00014 * math.cos(2.0 * meanAnomalyRad);

    final obliquityRad =
        (23.439 - 0.0000004 * n) * MissionConstants.degToRad;

    final rMeters = distanceAu *
        MissionConstants.astronomicalUnitKm *
        MissionConstants.metersPerKm;

    final cosLam = math.cos(eclipticLongRad);
    final sinLam = math.sin(eclipticLongRad);
    final cosEps = math.cos(obliquityRad);
    final sinEps = math.sin(obliquityRad);

    return FramedVector3(
      x: rMeters * cosLam,
      y: rMeters * cosEps * sinLam,
      z: rMeters * sinEps * sinLam,
      frame: ReferenceFrame.teme,
      quantity: VectorQuantity.positionMeters,
    );
  }

  /// Unit vector pointing from Earth center toward the Sun in [ReferenceFrame.teme].
  static FramedVector3 sunUnitTeme(DateTime utc) {
    final pos = sunPositionTemeM(utc);
    final invNorm = 1.0 / pos.norm;
    return FramedVector3(
      x: pos.x * invNorm,
      y: pos.y * invNorm,
      z: pos.z * invNorm,
      frame: ReferenceFrame.teme,
      quantity: VectorQuantity.dimensionless,
    );
  }

  /// Subsolar geodetic point (lat/lon on WGS84) at [utc], used for 2D/3D
  /// day/night terminator rendering.
  static GeodeticPoint subsolarPoint(
    DateTime utc, {
    EopConfig eop = const EopConfig(),
  }) {
    final sunTeme = sunPositionTemeM(utc);
    const zeroVel = FramedVector3(
      x: 0.0,
      y: 0.0,
      z: 0.0,
      frame: ReferenceFrame.teme,
      quantity: VectorQuantity.velocityMetersPerSecond,
    );
    final itrs = CoordinateFrames.temeToItrs(
      utc: utc,
      positionTeme: sunTeme,
      velocityTeme: zeroVel,
      eop: eop,
    );
    return CoordinateFrames.ecefToLlaWgs84(itrs.position);
  }

  static double _wrap360(double deg) {
    var d = deg % 360.0;
    if (d < 0.0) d += 360.0;
    return d;
  }
}
