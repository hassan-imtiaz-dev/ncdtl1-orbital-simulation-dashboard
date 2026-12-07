import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';

/// Pure-Dart UTC, Julian Date, and sidereal time utilities.
abstract final class TimeUtils {
  /// Earth mean angular velocity (rad/s) consistent with IAU-1982 GMST.
  static const double iau82EarthRotationRateRadPerSec =
      7.292115146706979e-5;

  /// Converts a UTC [DateTime] to Julian Date (UTC scale) using the
  /// Fliegel-Van Flandern calendar algorithm with microsecond precision.
  static double julianDateFromUtc(DateTime utc) {
    final t = utc.toUtc();
    final year = t.year;
    final month = t.month;
    final day = t.day;

    final a = ((14 - month) / 12).floor();
    final y = year + 4800 - a;
    final m = month + 12 * a - 3;
    final jdn = day +
        ((153 * m + 2) / 5).floor() +
        365 * y +
        (y / 4).floor() -
        (y / 100).floor() +
        (y / 400).floor() -
        32045;

    final secondsOfDay = t.hour * MissionConstants.secondsPerHour +
        t.minute * MissionConstants.secondsPerMinute +
        t.second +
        t.millisecond / 1000.0 +
        t.microsecond / 1.0e6;
    return jdn - 0.5 + secondsOfDay / MissionConstants.secondsPerDay;
  }

  /// Converts a UTC [DateTime] to UT1 Julian Date given [ut1UtcSeconds].
  static double julianDateUt1(
    DateTime utc, {
    double ut1UtcSeconds = MissionConstants.defaultUt1UtcSeconds,
  }) =>
      julianDateFromUtc(utc) + ut1UtcSeconds / MissionConstants.secondsPerDay;

  /// Julian centuries elapsed since J2000.0 (JD 2451545.0).
  static double julianCenturiesSinceJ2000(double julianDate) =>
      (julianDate - MissionConstants.j2000EpochJulianDate) /
      MissionConstants.julianCenturyDays;

  /// Normalizes an angle in radians to `[0, 2*pi)`.
  static double normalizeTwoPi(double radians) {
    var r = radians % MissionConstants.twoPi;
    if (r < 0.0) {
      r += MissionConstants.twoPi;
    }
    return r;
  }

  /// Normalizes an angle in degrees to `[-180, 180)`.
  static double wrapLongitudeDeg(double degrees) {
    var d = (degrees + 180.0) % 360.0;
    if (d < 0.0) {
      d += 360.0;
    }
    return d - 180.0;
  }

  /// Computes IAU-1982 Greenwich Mean Sidereal Time (GMST) in radians `[0, 2*pi)`
  /// from UTC and configurable [ut1UtcSeconds] (default `0.0`).
  static double gmstRad(
    DateTime utc, {
    double ut1UtcSeconds = MissionConstants.defaultUt1UtcSeconds,
  }) {
    final jdUt1 = julianDateUt1(utc, ut1UtcSeconds: ut1UtcSeconds);
    final tUt1 = julianCenturiesSinceJ2000(jdUt1);

    final gmstSeconds = 67310.54841 +
        (876600.0 * 3600.0 + 8640184.812866) * tUt1 +
        0.093104 * tUt1 * tUt1 -
        6.2e-6 * tUt1 * tUt1 * tUt1;

    var secMod = gmstSeconds % MissionConstants.secondsPerDay;
    if (secMod < 0.0) {
      secMod += MissionConstants.secondsPerDay;
    }
    return normalizeTwoPi(
      (secMod / MissionConstants.secondsPerDay) * MissionConstants.twoPi,
    );
  }

  /// Leading-order IAU-1980 Equation of the Equinoxes (radians) for
  /// `TEME <-> TOD` orientation documentation and optional GCRS transforms.
  static double equationOfEquinoxesRad(DateTime utc) {
    final jd = julianDateFromUtc(utc);
    final t = julianCenturiesSinceJ2000(jd);

    final omegaMoonDeg = 125.04452 -
        1934.136261 * t +
        0.0020708 * t * t +
        (t * t * t) / 450000.0;
    final meanLongSunDeg = 280.4665 + 36000.7698 * t;
    final meanLongMoonDeg = 218.3165 + 481267.8813 * t;

    final omegaRad = omegaMoonDeg * MissionConstants.degToRad;
    final lSunRad = meanLongSunDeg * MissionConstants.degToRad;
    final lMoonRad = meanLongMoonDeg * MissionConstants.degToRad;

    // Nutation in longitude (arcseconds, leading terms)
    final deltaPsiArcsec = -17.20 * math.sin(omegaRad) -
        1.32 * math.sin(2.0 * lSunRad) -
        0.23 * math.sin(2.0 * lMoonRad) +
        0.21 * math.sin(2.0 * omegaRad);

    // Mean obliquity of the ecliptic (IAU 1980, arcseconds)
    final eps0Arcsec =
        84381.448 - 46.8150 * t - 0.00059 * t * t + 0.001813 * t * t * t;
    final eps0Rad = eps0Arcsec * MissionConstants.arcsecToRad;

    return (deltaPsiArcsec * MissionConstants.arcsecToRad) * math.cos(eps0Rad);
  }

  /// Greenwich Apparent Sidereal Time (GAST = GMST + EqEq) in radians.
  static double gastRad(
    DateTime utc, {
    double ut1UtcSeconds = MissionConstants.defaultUt1UtcSeconds,
  }) =>
      normalizeTwoPi(
        gmstRad(utc, ut1UtcSeconds: ut1UtcSeconds) +
            equationOfEquinoxesRad(utc),
      );
}
