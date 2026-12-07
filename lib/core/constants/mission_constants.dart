import 'dart:math' as math;

/// Centralized mission, physical, WGS84, and simulation constants for
/// the NCDTL-1 Orbital Simulation Dashboard.
///
/// No magic physical or mission constants should appear elsewhere in the
/// codebase; all modules must reference this file.
abstract final class MissionConstants {
  // ---------------------------------------------------------------------------
  // Satellite: NCDTL-1 (1U CubeSat)
  // ---------------------------------------------------------------------------
  static const String satelliteName = 'NCDTL-1';
  static const String satelliteType = '1U CubeSat';
  static const int defaultNoradId = 99901;
  static const String defaultClassification = 'U';
  static const String defaultIntlDesignator = '26001A';
  static const int defaultEphemerisType = 0;
  static const int defaultElementSetNumber = 999;
  static const int defaultRevAtEpoch = 0;

  static const double defaultAltitudeKm = 500.0;
  static const double defaultInclinationDeg = 97.4;
  static const double defaultEccentricity = 0.0;
  static const double defaultRaanDeg = 0.0;
  static const double defaultArgPerigeeDeg = 0.0;
  static const double defaultMeanAnomalyDeg = 0.0;
  static const double defaultBstar = 0.0;
  static const double defaultNdotOver2 = 0.0;
  static const double defaultNddotOver6 = 0.0;

  /// Baseline orbital epoch: 2026-11-23 00:00:00 UTC.
  static final DateTime defaultEpochUtc = DateTime.utc(2026, 11, 23, 0, 0, 0);

  /// Expected baseline Keplerian orbital period (minutes).
  static const double expectedPeriodMinutes = 94.616;

  // ---------------------------------------------------------------------------
  // Default Ground Station: IST-GS-01
  // ---------------------------------------------------------------------------
  static const String defaultStationId = 'IST-GS-01';
  static const String defaultStationName = 'IST-GS-01 (Islamabad)';
  static const double defaultStationLatDeg = 33.51981;
  static const double defaultStationLonDeg = 73.17582;
  static const double defaultStationAltM = 500.0;
  static const double defaultElevationMaskDeg = 10.0;

  // ---------------------------------------------------------------------------
  // Baseline Simulation Window & Numerical Controls
  // ---------------------------------------------------------------------------
  static const int baselineDurationSeconds = 86400; // 24 hours
  static const int baselineStepSeconds = 1; // 1 s output step
  static const int baselineStateCount =
      (baselineDurationSeconds ~/ baselineStepSeconds) + 1; // 86,401 states

  static const int defaultRevisitWindowDays = 7;
  static const double eventBisectionToleranceSeconds = 1e-3;
  static const double elevationSingularityThresholdDeg = 89.5;
  static const double horizonAzimuthEpsilonMeters = 1e-6;

  // ---------------------------------------------------------------------------
  // UI Rendering & Performance Budgets
  // ---------------------------------------------------------------------------
  static const int uiOrbitPathMaxPoints = 1440;
  static const int uiGroundTrackMaxPoints = 2160;
  static const double defaultPlaybackSpeedMultiplier = 60.0;
  static const List<double> playbackSpeedOptions = <double>[
    1.0,
    5.0,
    10.0,
    60.0,
    300.0,
    1000.0,
  ];

  // ---------------------------------------------------------------------------
  // Physical & Geodetic Constants (WGS84 / WGS72 / IAU)
  // ---------------------------------------------------------------------------
  static const double wgs84SemiMajorAxisM = 6378137.0;
  static const double wgs84SemiMajorAxisKm = 6378.137;
  static const double wgs84Flattening = 1.0 / 298.257223563;
  static const double wgs84EccentricitySq =
      wgs84Flattening * (2.0 - wgs84Flattening);
  static const double wgs84SemiMinorAxisM =
      wgs84SemiMajorAxisM * (1.0 - wgs84Flattening);
  static const double wgs84MuKm3S2 = 398600.4418;
  static const double wgs84MuM3S2 = 3.986004418e14;
  static const double wgs84J2 = 1.082629989051944e-3;
  static const double wgs84OmegaRadPerSec = 7.2921150e-5;

  /// SGP4 internal reference constants (Vallado / Spacetrack Report #3 WGS72).
  static const double wgs72RadiusKm = 6378.135;
  static const double wgs72MuKm3S2 = 398600.8;

  static const double secondsPerMinute = 60.0;
  static const double secondsPerHour = 3600.0;
  static const double secondsPerDay = 86400.0;
  static const double siderealDaySeconds = 86164.090530833;
  static const double astronomicalUnitKm = 149597870.7;

  // Julian Date & IAU-82 / IAU-76 time constants
  static const double unixEpochJulianDate = 2440587.5;
  static const double j2000EpochJulianDate = 2451545.0;
  static const double julianCenturyDays = 36525.0;

  // Earth Orientation Parameter (EOP) defaults
  static const double defaultUt1UtcSeconds = 0.0;
  static const double defaultPolarMotionXpArcsec = 0.0;
  static const double defaultPolarMotionYpArcsec = 0.0;

  // Unit conversions
  static const double metersPerKm = 1000.0;
  static const double kmPerMeter = 0.001;
  static const double degToRad = math.pi / 180.0;
  static const double radToDeg = 180.0 / math.pi;
  static const double arcsecToRad = math.pi / (180.0 * 3600.0);
  static const double twoPi = 2.0 * math.pi;

  // Acceptance tolerances (mirrored for reporting/diagnostics)
  static const double periodErrorTolerancePct = 0.1;
  static const double positionErrorToleranceM = 10.0;
  static const double velocityErrorToleranceMps = 0.02;
  static const double groundTrackErrorToleranceDeg = 0.01;
  static const double angleErrorToleranceDeg = 0.01;
  static const double rangeErrorToleranceM = 10.0;
}
