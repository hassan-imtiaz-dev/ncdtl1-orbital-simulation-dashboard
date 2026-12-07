import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';

/// WGS84 geodetic coordinates.
final class GeodeticPoint {
  const GeodeticPoint({
    required this.latitudeDeg,
    required this.longitudeDeg,
    required this.altitudeM,
  });

  final double latitudeDeg;
  final double longitudeDeg;
  final double altitudeM;

  double get altitudeKm => altitudeM * MissionConstants.kmPerMeter;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'latitudeDeg': latitudeDeg,
        'longitudeDeg': longitudeDeg,
        'altitudeM': altitudeM,
      };

  @override
  bool operator ==(Object other) =>
      other is GeodeticPoint &&
      latitudeDeg == other.latitudeDeg &&
      longitudeDeg == other.longitudeDeg &&
      altitudeM == other.altitudeM;

  @override
  int get hashCode => Object.hash(latitudeDeg, longitudeDeg, altitudeM);
}

/// Ground station or observer site definition.
final class GroundStation {
  const GroundStation({
    required this.id,
    required this.name,
    required this.latitudeDeg,
    required this.longitudeDeg,
    this.altitudeM = 0.0,
    this.elevationMaskDeg = MissionConstants.defaultElevationMaskDeg,
  });

  /// Default IST-GS-01 station from [MissionConstants].
  factory GroundStation.istDefault() => const GroundStation(
        id: MissionConstants.defaultStationId,
        name: MissionConstants.defaultStationName,
        latitudeDeg: MissionConstants.defaultStationLatDeg,
        longitudeDeg: MissionConstants.defaultStationLonDeg,
        altitudeM: MissionConstants.defaultStationAltM,
        elevationMaskDeg: MissionConstants.defaultElevationMaskDeg,
      );

  final String id;
  final String name;
  final double latitudeDeg;
  final double longitudeDeg;
  final double altitudeM;
  final double elevationMaskDeg;

  GeodeticPoint get geodetic => GeodeticPoint(
        latitudeDeg: latitudeDeg,
        longitudeDeg: longitudeDeg,
        altitudeM: altitudeM,
      );

  GroundStation copyWith({
    String? id,
    String? name,
    double? latitudeDeg,
    double? longitudeDeg,
    double? altitudeM,
    double? elevationMaskDeg,
  }) =>
      GroundStation(
        id: id ?? this.id,
        name: name ?? this.name,
        latitudeDeg: latitudeDeg ?? this.latitudeDeg,
        longitudeDeg: longitudeDeg ?? this.longitudeDeg,
        altitudeM: altitudeM ?? this.altitudeM,
        elevationMaskDeg: elevationMaskDeg ?? this.elevationMaskDeg,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'latitudeDeg': latitudeDeg,
        'longitudeDeg': longitudeDeg,
        'altitudeM': altitudeM,
        'elevationMaskDeg': elevationMaskDeg,
      };

  @override
  bool operator ==(Object other) =>
      other is GroundStation &&
      id == other.id &&
      name == other.name &&
      latitudeDeg == other.latitudeDeg &&
      longitudeDeg == other.longitudeDeg &&
      altitudeM == other.altitudeM &&
      elevationMaskDeg == other.elevationMaskDeg;

  @override
  int get hashCode =>
      Object.hash(id, name, latitudeDeg, longitudeDeg, altitudeM, elevationMaskDeg);
}
