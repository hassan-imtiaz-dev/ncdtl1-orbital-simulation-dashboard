import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:satellite_observer/satellite_observer.dart' show GpElements;

/// Generates and validates standard 69-column NORAD Two-Line Elements (TLE).
abstract final class TleGenerator {
  /// Computes the standard NORAD modulo-10 TLE checksum over the first 68
  /// characters of [line] (digits count as their face value, `'-'` counts as
  /// `1`, all other characters count as `0`).
  static int computeChecksum(String line) {
    if (line.length < 68) {
      throw ArgumentError(
        'TLE line must have at least 68 characters to compute checksum.',
      );
    }
    var sum = 0;
    for (var i = 0; i < 68; i++) {
      final code = line.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        sum += code - 48;
      } else if (code == 45) {
        sum += 1;
      }
    }
    return sum % 10;
  }

  /// Verifies that [line] has length >= 69 and its column-69 digit matches
  /// [computeChecksum].
  static bool verifyChecksum(String line) {
    if (line.length < 69) return false;
    final expected = computeChecksum(line);
    final actual = int.tryParse(line[68]);
    return actual != null && actual == expected;
  }

  /// Generates a synthetic TLE from [elements] with valid modulo-10 checksums.
  static TleData generate(OrbitalElements elements) {
    final epoch = elements.epochUtc.toUtc();
    final twoDigitYear = epoch.year % 100;
    final startOfYear = DateTime.utc(epoch.year, 1, 1);
    final dayOfYear =
        1.0 +
        epoch.difference(startOfYear).inMicroseconds /
            (MissionConstants.secondsPerDay * 1.0e6);

    final catNum = elements.noradId.clamp(0, 99999).toString().padLeft(5, '0');
    final classification =
        elements.classification.isEmpty ? 'U' : elements.classification[0];
    final intlDes = elements.intlDesignator.padRight(8).substring(0, 8);
    final yearStr = twoDigitYear.toString().padLeft(2, '0');
    final dayStr = _formatEpochDay(dayOfYear);
    final ndotStr = _formatSignedDecimal10(elements.ndotOver2);
    final nddotStr = _formatAssumedDecimal8(elements.nddotOver6);
    final bstarStr = _formatAssumedDecimal8(elements.bStar);
    final elSetStr =
        elements.elementSetNumber.clamp(0, 9999).toString().padLeft(4, ' ');

    final line1Body =
        '1 $catNum$classification $intlDes $yearStr$dayStr $ndotStr $nddotStr $bstarStr ${MissionConstants.defaultEphemerisType} $elSetStr';
    assert(line1Body.length == 68, 'TLE line 1 body length must be 68');
    final line1 = '$line1Body${computeChecksum(line1Body)}';

    final incStr = _wrap360(elements.inclinationDeg)
        .clamp(0.0, 179.9999)
        .toStringAsFixed(4)
        .padLeft(8);
    final raanStr = _wrap360(elements.raanDeg).toStringAsFixed(4).padLeft(8);
    final eccInt = (elements.eccentricity.clamp(0.0, 0.9999999) * 1.0e7)
        .round()
        .clamp(0, 9999999);
    final eccStr = eccInt.toString().padLeft(7, '0');
    final argpStr =
        _wrap360(elements.argPerigeeDeg).toStringAsFixed(4).padLeft(8);
    final maStr =
        _wrap360(elements.meanAnomalyDeg).toStringAsFixed(4).padLeft(8);
    final mmStr = elements.meanMotionRevPerDay.toStringAsFixed(8).padLeft(11);
    final revStr =
        elements.revAtEpoch.clamp(0, 99999).toString().padLeft(5, ' ');

    final line2Body =
        '2 $catNum $incStr $raanStr $eccStr $argpStr $maStr $mmStr$revStr';
    assert(line2Body.length == 68, 'TLE line 2 body length must be 68');
    final line2 = '$line2Body${computeChecksum(line2Body)}';

    return TleData(name: elements.name, line1: line1, line2: line2);
  }

  /// Parses a [TleData] pair into [GpElements] for `satellite_observer`.
  static GpElements toGpElements(TleData tle) =>
      GpElements.fromTle(tle.line1, tle.line2, name: tle.name);

  static String _formatEpochDay(double dayOfYear) {
    final whole = dayOfYear.floor();
    final frac = dayOfYear - whole;
    final wholeStr = whole.toString().padLeft(3, '0');
    final fracStr = frac.toStringAsFixed(8).substring(1); // ".xxxxxxxx"
    return '$wholeStr$fracStr';
  }

  static String _formatSignedDecimal10(double value) {
    if (value == 0.0) return ' .00000000';
    final sign = value < 0 ? '-' : ' ';
    final absVal = value.abs().clamp(0.0, 0.99999999);
    final frac = absVal.toStringAsFixed(8).substring(1); // ".xxxxxxxx"
    return '$sign$frac';
  }

  static String _formatAssumedDecimal8(double value) {
    if (value == 0.0) return ' 00000+0';
    final sign = value < 0 ? '-' : ' ';
    final absVal = value.abs();
    final expRaw = (math.log(absVal) / math.ln10).floor() + 1;
    final mantissaScaled =
        (absVal / math.pow(10.0, expRaw.toDouble()) * 1.0e5).round();
    var mantissa = mantissaScaled;
    var exp = expRaw;
    if (mantissa >= 100000) {
      mantissa = (mantissa / 10).round();
      exp += 1;
    }
    final mantStr = mantissa.clamp(0, 99999).toString().padLeft(5, '0');
    final expSign = exp < 0 ? '-' : '+';
    final expDigit = exp.abs().clamp(0, 9).toString();
    return '$sign$mantStr$expSign$expDigit';
  }

  static double _wrap360(double deg) {
    var d = deg % 360.0;
    if (d < 0.0) d += 360.0;
    return d;
  }
}
