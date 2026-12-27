import 'dart:math' as math;

/// State of the rate- and stop-limited IST-GS-01 azimuth/elevation rotator (`L04 s17-s32`, `GS-03..04`).
final class RotatorMountState {
  const RotatorMountState({
    required this.commandedAzDeg,
    required this.commandedElDeg,
    required this.achievedAzDeg,
    required this.achievedElDeg,
    required this.boresightErrorDeg,
    required this.azRateDegPerS,
    required this.elRateDegPerS,
    required this.hitAzStop,
    required this.hitElStop,
    required this.rateClipped,
    required this.zenithAmbiguity,
  });

  final double commandedAzDeg;
  final double commandedElDeg;
  final double achievedAzDeg;
  final double achievedElDeg;
  final double boresightErrorDeg;
  final double azRateDegPerS;
  final double elRateDegPerS;
  final bool hitAzStop;
  final bool hitElStop;
  final bool rateClipped;
  final bool zenithAmbiguity;
}

/// Pure-Dart IST-GS-01 ground antenna rotator mount controller (`A`: `0-400 deg` @ `<= 6 deg/s`, `el 0-180 deg` @ `<= 2.77 deg/s`).
abstract final class RotatorMountController {
  static const double azMinDeg = 0.0; // (A)
  static const double azMaxDeg = 400.0; // (A, 40 deg overlap past 360 for continuous north crossing)
  static const double elMinDeg = 0.0; // (A)
  static const double elMaxDeg = 180.0; // (A)
  static const double maxAzRateDegPerS = 6.0; // (A)
  static const double maxElRateDegPerS = 2.77; // (A)
  static const double zenithAmbiguityElDeg = 85.0; // (A)

  /// Chooses the unwrapped azimuth target in `[0, 400]` nearest to [currentAzDeg]
  /// so north-crossing (`359 -> 1 deg`) stays continuous at `359 -> 361 deg` (`GS-04`).
  static double unwrapTargetAzimuthDeg({
    required double currentAzDeg,
    required double rawTargetAzDeg,
  }) {
    final norm = ((rawTargetAzDeg % 360.0) + 360.0) % 360.0;
    final candidates = <double>[
      norm,
      if (norm + 360.0 <= azMaxDeg) norm + 360.0,
    ];
    var best = candidates.first;
    var bestDiff = (best - currentAzDeg).abs();
    for (final c in candidates.skip(1)) {
      final d = (c - currentAzDeg).abs();
      if (d < bestDiff) {
        best = c;
        bestDiff = d;
      }
    }
    return best.clamp(azMinDeg, azMaxDeg);
  }

  /// Great-circle spherical boresight separation between two `(az, el)` directions.
  static double sphericalBoresightErrorDeg({
    required double az1Deg,
    required double el1Deg,
    required double az2Deg,
    required double el2Deg,
  }) {
    const d2r = math.pi / 180.0;
    final e1 = el1Deg * d2r;
    final e2 = el2Deg * d2r;
    final da = (az1Deg - az2Deg) * d2r;
    final cosAngle =
        (math.sin(e1) * math.sin(e2) +
                math.cos(e1) * math.cos(e2) * math.cos(da))
            .clamp(-1.0, 1.0);
    return math.acos(cosAngle) * (180.0 / math.pi);
  }

  /// Advances mount across [dtSeconds], enforcing stops and angular rate limits.
  static RotatorMountState step({
    required double achievedAzDeg,
    required double achievedElDeg,
    required double targetAzDeg,
    required double targetElDeg,
    required double dtSeconds,
  }) {
    final cmdAz = unwrapTargetAzimuthDeg(
      currentAzDeg: achievedAzDeg,
      rawTargetAzDeg: targetAzDeg,
    );
    final hitElStopCmd = targetElDeg < elMinDeg || targetElDeg > elMaxDeg;
    final cmdEl = targetElDeg.clamp(elMinDeg, elMaxDeg).toDouble();

    final maxAzStep = maxAzRateDegPerS * dtSeconds;
    final maxElStep = maxElRateDegPerS * dtSeconds;

    final rawAzDelta = cmdAz - achievedAzDeg;
    final rawElDelta = cmdEl - achievedElDeg;

    final clampedAzDelta = rawAzDelta.clamp(-maxAzStep, maxAzStep).toDouble();
    final clampedElDelta = rawElDelta.clamp(-maxElStep, maxElStep).toDouble();
    final clipped =
        (clampedAzDelta - rawAzDelta).abs() > 1e-9 ||
        (clampedElDelta - rawElDelta).abs() > 1e-9;

    final nextAz =
        (achievedAzDeg + clampedAzDelta).clamp(azMinDeg, azMaxDeg).toDouble();
    final nextEl =
        (achievedElDeg + clampedElDelta).clamp(elMinDeg, elMaxDeg).toDouble();

    final hitAzStop = (nextAz <= azMinDeg && rawAzDelta < -1e-9) ||
        (nextAz >= azMaxDeg && rawAzDelta > 1e-9);
    final hitElStop = hitElStopCmd ||
        (nextEl <= elMinDeg && rawElDelta < -1e-9) ||
        (nextEl >= elMaxDeg && rawElDelta > 1e-9);

    final errDeg = sphericalBoresightErrorDeg(
      az1Deg: nextAz,
      el1Deg: nextEl,
      az2Deg: targetAzDeg,
      el2Deg: cmdEl,
    );

    return RotatorMountState(
      commandedAzDeg: cmdAz,
      commandedElDeg: cmdEl,
      achievedAzDeg: nextAz,
      achievedElDeg: nextEl,
      boresightErrorDeg: errDeg,
      azRateDegPerS: dtSeconds > 0 ? clampedAzDelta / dtSeconds : 0.0,
      elRateDegPerS: dtSeconds > 0 ? clampedElDelta / dtSeconds : 0.0,
      hitAzStop: hitAzStop,
      hitElStop: hitElStop,
      rateClipped: clipped,
      zenithAmbiguity: cmdEl >= zenithAmbiguityElDeg,
    );
  }
}
