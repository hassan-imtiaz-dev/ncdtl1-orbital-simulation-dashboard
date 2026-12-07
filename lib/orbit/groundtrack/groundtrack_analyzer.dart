import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/core/time/time_utils.dart';
import 'package:orbital_simulation_dashboard/orbit/passes/pass_detector.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';

/// Ground-track repeat cycle and multi-day revisit time analyzer.
abstract final class GroundTrackAnalyzer {
  static const int maxRepeatSearchDays = 30;
  static const int revisitCoarseStepSeconds = 10;

  /// Computes the closest ground-track repeat cycle `(N revolutions in D days)`
  /// up to [maxDays] using continued-fraction rational approximation of the
  /// nodal-day to nodal-period ratio `Q = T_nodalDay / T_nodalOrbit`, taking
  /// J2 secular nodal regression into account.
  static RepeatCycleAnalysis computeRepeatCycle({
    required OrbitalElements elements,
    required double measuredNodalPeriodSeconds,
    int maxDays = maxRepeatSearchDays,
  }) {
    final a = elements.semiMajorAxisKm;
    final e = elements.eccentricity.clamp(0.0, 0.999);
    final incRad = elements.inclinationDeg * MissionConstants.degToRad;
    final p = a * (1.0 - e * e);
    final n0 = math.sqrt(MissionConstants.wgs84MuKm3S2 / (a * a * a));

    // First-order J2 secular RAAN precession rate (rad/s)
    final rOverP = MissionConstants.wgs84SemiMajorAxisKm / p;
    final omegaDot = -1.5 *
        MissionConstants.wgs84J2 *
        n0 *
        rOverP *
        rOverP *
        math.cos(incRad);

    final earthRelRate = TimeUtils.iau82EarthRotationRateRadPerSec - omegaDot;
    final nodalDaySeconds = MissionConstants.twoPi / earthRelRate.abs();
    final q = nodalDaySeconds / measuredNodalPeriodSeconds;

    // Search D in [1..maxDays] for integer N minimizing equatorial closure error
    var bestD = 1;
    var bestN = q.round().clamp(1, 1000000);
    var bestClosureDeg = double.infinity;

    for (var d = 1; d <= maxDays; d++) {
      final n = (d * q).round();
      if (n < 1) continue;
      final totalAngleRad = n * measuredNodalPeriodSeconds * earthRelRate.abs();
      final modRad = totalAngleRad % MissionConstants.twoPi;
      final signedErrRad = modRad > math.pi
          ? modRad - MissionConstants.twoPi
          : modRad;
      final errDeg = signedErrRad.abs() * MissionConstants.radToDeg;
      if (errDeg < bestClosureDeg - 1e-9) {
        bestClosureDeg = errDeg;
        bestD = d;
        bestN = n;
      }
    }

    final fundamentalIntervalDeg = 360.0 / bestN;
    final equatorialClosureKm = MissionConstants.wgs84SemiMajorAxisKm *
        (bestClosureDeg * MissionConstants.degToRad);

    return RepeatCycleAnalysis(
      revolutionsN: bestN,
      daysD: bestD,
      nodalPeriodSeconds: measuredNodalPeriodSeconds,
      earthRelativeRotationRadPerSec: earthRelRate,
      fundamentalIntervalDeg: fundamentalIntervalDeg,
      closureErrorDeg: bestClosureDeg,
      equatorialClosureErrorKm: equatorialClosureKm,
      methodDescription:
          'J2-corrected nodal-day ratio Q = T_nodalDay / T_nodalOrbit with bounded integer search (1 <= D <= $maxDays days)',
    );
  }

  /// Computes multi-day revisit statistics for [station] over [windowDays]
  /// using `station.elevationMaskDeg` as the visibility criterion.
  ///
  /// Revisit gaps are defined as the out-of-view durations `pass[k+1].aos - pass[k].los`
  /// between consecutive passes.
  static RevisitAnalysis computeRevisit({
    required OrbitPropagator propagator,
    required GroundStation station,
    int windowDays = MissionConstants.defaultRevisitWindowDays,
    int stepSeconds = revisitCoarseStepSeconds,
  }) {
    final durationSeconds = windowDays * MissionConstants.baselineDurationSeconds;
    final samples = propagator.propagateSeries(
      durationSeconds: durationSeconds,
      stepSeconds: stepSeconds,
    );

    final passes = PassDetector.detectPasses(
      samples: samples,
      station: station,
      propagator: propagator,
    );

    final gaps = <double>[];
    for (var i = 1; i < passes.length; i++) {
      final gap = passes[i].aosOffsetSeconds - passes[i - 1].losOffsetSeconds;
      gaps.add(math.max(0.0, gap));
    }

    double? minGap;
    double? meanGap;
    double? maxGap;
    if (gaps.isNotEmpty) {
      minGap = gaps.reduce(math.min);
      maxGap = gaps.reduce(math.max);
      meanGap = gaps.reduce((a, b) => a + b) / gaps.length;
    }

    final coveredSeconds =
        passes.fold<double>(0.0, (acc, p) => acc + p.durationSeconds);
    final coverageFraction = durationSeconds > 0
        ? (coveredSeconds / durationSeconds).clamp(0.0, 1.0)
        : 0.0;

    return RevisitAnalysis(
      station: station,
      windowDays: windowDays,
      elevationMaskDeg: station.elevationMaskDeg,
      passCount: passes.length,
      gapCount: gaps.length,
      minGapSeconds: minGap,
      meanGapSeconds: meanGap,
      maxGapSeconds: maxGap,
      coverageFraction: coverageFraction,
      gapsSeconds: gaps,
    );
  }
}
