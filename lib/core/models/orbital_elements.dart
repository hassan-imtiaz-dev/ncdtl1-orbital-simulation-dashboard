import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:satellite_observer/satellite_observer.dart' show GravityModel;

/// Keplerian + SGP4 drag orbital specification used to generate a synthetic TLE.
final class OrbitalElements {
  const OrbitalElements({
    required this.name,
    required this.noradId,
    required this.classification,
    required this.intlDesignator,
    required this.altitudeKm,
    required this.inclinationDeg,
    required this.eccentricity,
    required this.raanDeg,
    required this.argPerigeeDeg,
    required this.meanAnomalyDeg,
    required this.epochUtc,
    this.bStar = MissionConstants.defaultBstar,
    this.ndotOver2 = MissionConstants.defaultNdotOver2,
    this.nddotOver6 = MissionConstants.defaultNddotOver6,
    this.elementSetNumber = MissionConstants.defaultElementSetNumber,
    this.revAtEpoch = MissionConstants.defaultRevAtEpoch,
    this.gravityModel = GravityModel.wgs72,
  });

  /// Baseline NCDTL-1 mission orbit from [MissionConstants].
  factory OrbitalElements.baseline() => OrbitalElements(
        name: MissionConstants.satelliteName,
        noradId: MissionConstants.defaultNoradId,
        classification: MissionConstants.defaultClassification,
        intlDesignator: MissionConstants.defaultIntlDesignator,
        altitudeKm: MissionConstants.defaultAltitudeKm,
        inclinationDeg: MissionConstants.defaultInclinationDeg,
        eccentricity: MissionConstants.defaultEccentricity,
        raanDeg: MissionConstants.defaultRaanDeg,
        argPerigeeDeg: MissionConstants.defaultArgPerigeeDeg,
        meanAnomalyDeg: MissionConstants.defaultMeanAnomalyDeg,
        epochUtc: MissionConstants.defaultEpochUtc,
      );

  final String name;
  final int noradId;
  final String classification;
  final String intlDesignator;
  final double altitudeKm;
  final double inclinationDeg;
  final double eccentricity;
  final double raanDeg;
  final double argPerigeeDeg;
  final double meanAnomalyDeg;
  final DateTime epochUtc;
  final double bStar;
  final double ndotOver2;
  final double nddotOver6;
  final int elementSetNumber;
  final int revAtEpoch;
  final GravityModel gravityModel;

  /// Semi-major axis in kilometers referenced to WGS84 equatorial radius.
  double get semiMajorAxisKm =>
      MissionConstants.wgs84SemiMajorAxisKm + altitudeKm;

  /// Keplerian orbital period in seconds using WGS84 GM.
  double get keplerianPeriodSeconds {
    final a = semiMajorAxisKm;
    return MissionConstants.twoPi *
        math.sqrt((a * a * a) / MissionConstants.wgs84MuKm3S2);
  }

  /// Keplerian orbital period in minutes.
  double get keplerianPeriodMinutes =>
      keplerianPeriodSeconds / MissionConstants.secondsPerMinute;

  /// Mean motion in revolutions per solar day (86400 s).
  double get meanMotionRevPerDay =>
      MissionConstants.secondsPerDay / keplerianPeriodSeconds;

  OrbitalElements copyWith({
    String? name,
    int? noradId,
    String? classification,
    String? intlDesignator,
    double? altitudeKm,
    double? inclinationDeg,
    double? eccentricity,
    double? raanDeg,
    double? argPerigeeDeg,
    double? meanAnomalyDeg,
    DateTime? epochUtc,
    double? bStar,
    double? ndotOver2,
    double? nddotOver6,
    int? elementSetNumber,
    int? revAtEpoch,
    GravityModel? gravityModel,
  }) =>
      OrbitalElements(
        name: name ?? this.name,
        noradId: noradId ?? this.noradId,
        classification: classification ?? this.classification,
        intlDesignator: intlDesignator ?? this.intlDesignator,
        altitudeKm: altitudeKm ?? this.altitudeKm,
        inclinationDeg: inclinationDeg ?? this.inclinationDeg,
        eccentricity: eccentricity ?? this.eccentricity,
        raanDeg: raanDeg ?? this.raanDeg,
        argPerigeeDeg: argPerigeeDeg ?? this.argPerigeeDeg,
        meanAnomalyDeg: meanAnomalyDeg ?? this.meanAnomalyDeg,
        epochUtc: (epochUtc ?? this.epochUtc).toUtc(),
        bStar: bStar ?? this.bStar,
        ndotOver2: ndotOver2 ?? this.ndotOver2,
        nddotOver6: nddotOver6 ?? this.nddotOver6,
        elementSetNumber: elementSetNumber ?? this.elementSetNumber,
        revAtEpoch: revAtEpoch ?? this.revAtEpoch,
        gravityModel: gravityModel ?? this.gravityModel,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'noradId': noradId,
        'altitudeKm': altitudeKm,
        'semiMajorAxisKm': semiMajorAxisKm,
        'inclinationDeg': inclinationDeg,
        'eccentricity': eccentricity,
        'raanDeg': raanDeg,
        'argPerigeeDeg': argPerigeeDeg,
        'meanAnomalyDeg': meanAnomalyDeg,
        'epochUtc': epochUtc.toUtc().toIso8601String(),
        'bStar': bStar,
        'meanMotionRevPerDay': meanMotionRevPerDay,
        'keplerianPeriodMinutes': keplerianPeriodMinutes,
        'gravityModel': gravityModel.name,
      };
}
