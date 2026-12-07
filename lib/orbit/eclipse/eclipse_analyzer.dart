import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/eclipse/solar_ephemeris.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';

/// Cylindrical Earth-shadow eclipse detector using [SolarEphemeris] and
/// spherical Earth shadow cylinder radius `MissionConstants.wgs84SemiMajorAxisM`.
abstract final class EclipseAnalyzer {
  /// Signed cylindrical shadow margin (meters):
  /// - `> 0` when the satellite is **sunlit**
  /// - `<= 0` when the satellite is **in Earth eclipse**
  ///
  /// The margin is continuous near the shadow boundary on the night side,
  /// enabling bisection root-finding of entry/exit instants.
  static double cylindricalShadowMarginM({
    required FramedVector3 satPosTemeM,
    required FramedVector3 sunUnitTeme,
    double earthShadowRadiusM = MissionConstants.wgs84SemiMajorAxisM,
  }) {
    if (satPosTemeM.frame != ReferenceFrame.teme ||
        sunUnitTeme.frame != ReferenceFrame.teme) {
      throw ArgumentError('Shadow evaluation requires TEME-tagged vectors.');
    }

    final proj = satPosTemeM.dot(sunUnitTeme);
    if (proj >= 0.0) {
      // Sunlit hemisphere; positive margin bounded below by projection/radius.
      return proj + earthShadowRadiusM;
    }

    final rSq = satPosTemeM.normSquared;
    final perpSq = math.max(0.0, rSq - proj * proj);
    final perpDist = math.sqrt(perpSq);
    return perpDist - earthShadowRadiusM;
  }

  /// Evaluates sunlit state at a single instant.
  static bool isSunlit({
    required DateTime utc,
    required FramedVector3 satPosTemeM,
  }) {
    final sunUnit = SolarEphemeris.sunUnitTeme(utc);
    return cylindricalShadowMarginM(
          satPosTemeM: satPosTemeM,
          sunUnitTeme: sunUnit,
        ) >
        0.0;
  }

  /// Computes per-sample sunlit flags (`true` = sunlit, `false` = eclipsed)
  /// and an [EclipseSummary] with entry/exit events over [samples].
  static ({List<bool> sunlitFlags, EclipseSummary summary}) analyze({
    required List<PropagationSample> samples,
    required double orbitalPeriodSeconds,
    OrbitPropagator? propagator,
  }) {
    if (samples.isEmpty) {
      return (
        sunlitFlags: const <bool>[],
        summary: const EclipseSummary(
          events: <EclipseEvent>[],
          totalEclipseSeconds: 0.0,
          totalSunlitSeconds: 0.0,
          sunlitFraction: 1.0,
          meanEclipseDurationPerOrbitSeconds: 0.0,
        ),
      );
    }

    final epochUtc = samples.first.epochUtc.subtract(
      Duration(microseconds: (samples.first.tSeconds * 1.0e6).round()),
    );

    final margins = List<double>.generate(samples.length, (i) {
      final s = samples[i];
      final sunUnit = SolarEphemeris.sunUnitTeme(s.epochUtc);
      return cylindricalShadowMarginM(
        satPosTemeM: s.temePositionM,
        sunUnitTeme: sunUnit,
      );
    }, growable: false);

    final sunlitFlags =
        List<bool>.generate(samples.length, (i) => margins[i] > 0.0, growable: false);

    final events = <EclipseEvent>[];
    var inEclipse = !sunlitFlags.first;
    var truncatedStart = inEclipse;
    var entryOffset = samples.first.tSeconds;

    for (var i = 1; i < samples.length; i++) {
      final wasSunlit = sunlitFlags[i - 1];
      final nowSunlit = sunlitFlags[i];

      if (wasSunlit && !nowSunlit) {
        entryOffset = _refineShadowCrossing(
          tLow: samples[i - 1].tSeconds,
          tHigh: samples[i].tSeconds,
          mLow: margins[i - 1],
          mHigh: margins[i],
          epochUtc: epochUtc,
          propagator: propagator,
        );
        inEclipse = true;
        truncatedStart = false;
      } else if (!wasSunlit && nowSunlit && inEclipse) {
        final exitOffset = _refineShadowCrossing(
          tLow: samples[i - 1].tSeconds,
          tHigh: samples[i].tSeconds,
          mLow: margins[i - 1],
          mHigh: margins[i],
          epochUtc: epochUtc,
          propagator: propagator,
        );
        events.add(
          _buildEvent(
            eventNumber: events.length + 1,
            epochUtc: epochUtc,
            entryOffset: entryOffset,
            exitOffset: exitOffset,
            orbitalPeriodSeconds: orbitalPeriodSeconds,
            truncatedStart: truncatedStart,
            truncatedEnd: false,
          ),
        );
        inEclipse = false;
        truncatedStart = false;
      }
    }

    if (inEclipse) {
      events.add(
        _buildEvent(
          eventNumber: events.length + 1,
          epochUtc: epochUtc,
          entryOffset: entryOffset,
          exitOffset: samples.last.tSeconds,
          orbitalPeriodSeconds: orbitalPeriodSeconds,
          truncatedStart: truncatedStart,
          truncatedEnd: true,
        ),
      );
    }

    final totalWindow =
        math.max(0.0, samples.last.tSeconds - samples.first.tSeconds);
    final totalEclipse =
        events.fold<double>(0.0, (acc, e) => acc + e.durationSeconds);
    final totalSunlit = math.max(0.0, totalWindow - totalEclipse);
    final sunlitFraction =
        totalWindow > 0.0 ? (totalSunlit / totalWindow).clamp(0.0, 1.0) : 1.0;

    final completeEvents = events.where((e) => !e.isTruncated).toList();
    final meanPerOrbit = completeEvents.isNotEmpty
        ? completeEvents.fold<double>(0.0, (a, e) => a + e.durationSeconds) /
            completeEvents.length
        : (events.isNotEmpty ? totalEclipse / events.length : 0.0);

    return (
      sunlitFlags: sunlitFlags,
      summary: EclipseSummary(
        events: events,
        totalEclipseSeconds: totalEclipse,
        totalSunlitSeconds: totalSunlit,
        sunlitFraction: sunlitFraction,
        meanEclipseDurationPerOrbitSeconds: meanPerOrbit,
      ),
    );
  }

  static EclipseEvent _buildEvent({
    required int eventNumber,
    required DateTime epochUtc,
    required double entryOffset,
    required double exitOffset,
    required double orbitalPeriodSeconds,
    required bool truncatedStart,
    required bool truncatedEnd,
  }) {
    final orbitNum = orbitalPeriodSeconds > 0.0
        ? (entryOffset / orbitalPeriodSeconds).floor() + 1
        : 1;
    return EclipseEvent(
      eventNumber: eventNumber,
      entryUtc: _utcAtOffset(epochUtc, entryOffset),
      exitUtc: _utcAtOffset(epochUtc, exitOffset),
      entryOffsetSeconds: entryOffset,
      exitOffsetSeconds: exitOffset,
      durationSeconds: math.max(0.0, exitOffset - entryOffset),
      orbitNumber: orbitNum,
      truncatedAtStart: truncatedStart,
      truncatedAtEnd: truncatedEnd,
    );
  }

  static double _refineShadowCrossing({
    required double tLow,
    required double tHigh,
    required double mLow,
    required double mHigh,
    required DateTime epochUtc,
    OrbitPropagator? propagator,
  }) {
    if (propagator == null) {
      final denom = mHigh - mLow;
      if (denom.abs() < 1e-12) return 0.5 * (tLow + tHigh);
      final frac = (-mLow / denom).clamp(0.0, 1.0);
      return tLow + frac * (tHigh - tLow);
    }

    var a = tLow;
    var b = tHigh;
    var fa = mLow;
    var mid = 0.5 * (a + b);

    for (var iter = 0; iter < 24; iter++) {
      mid = 0.5 * (a + b);
      final utc = _utcAtOffset(epochUtc, mid);
      final sat = propagator.propagateAt(utc);
      final fm = cylindricalShadowMarginM(
        satPosTemeM: sat.temePositionM,
        sunUnitTeme: SolarEphemeris.sunUnitTeme(utc),
      );
      if ((b - a) <= MissionConstants.eventBisectionToleranceSeconds ||
          fm.abs() < 1e-3) {
        break;
      }
      if ((fa <= 0.0 && fm <= 0.0) || (fa >= 0.0 && fm >= 0.0)) {
        a = mid;
        fa = fm;
      } else {
        b = mid;
      }
    }
    return mid;
  }

  static DateTime _utcAtOffset(DateTime epochUtc, double tSeconds) =>
      epochUtc.add(Duration(microseconds: (tSeconds * 1.0e6).round()));
}
