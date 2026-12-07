import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';

/// Pure-Dart topocentric look-angle and range-rate calculator for any
/// [GroundStation] using WGS84 station ECEF coordinates.
abstract final class StationGeometry {
  /// Computes topocentric ENU position/velocity, azimuth, elevation, slant
  /// range, range-rate, and visibility against `station.elevationMaskDeg`.
  static StationTrackingSample compute({
    required PropagationSample sample,
    required GroundStation station,
    FramedVector3? precomputedStationEcef,
  }) {
    final stationEcef =
        precomputedStationEcef ?? CoordinateFrames.llaToEcefWgs84(station.geodetic);

    final deltaR = sample.itrsPositionM - stationEcef;
    final deltaV = sample.itrsVelocityMps; // Station velocity is 0 in ITRS.

    final enuPos = CoordinateFrames.ecefDeltaToEnu(
      station: station,
      deltaItrs: deltaR,
    );
    final enuVel = CoordinateFrames.ecefDeltaToEnu(
      station: station,
      deltaItrs: deltaV,
    );

    final e = enuPos.x;
    final n = enuPos.y;
    final u = enuPos.z;
    final horiz = math.sqrt(e * e + n * n);
    final slantRangeM = enuPos.norm;

    final elevationDeg = slantRangeM > 0.0
        ? math.atan2(u, horiz) * MissionConstants.radToDeg
        : 0.0;

    var azimuthDeg = 0.0;
    if (horiz > MissionConstants.horizonAzimuthEpsilonMeters) {
      azimuthDeg = math.atan2(e, n) * MissionConstants.radToDeg;
      if (azimuthDeg < 0.0) azimuthDeg += 360.0;
    }

    final rangeRateMps =
        slantRangeM > 0.0 ? (enuPos.dot(enuVel) / slantRangeM) : 0.0;

    return StationTrackingSample(
      enuPositionM: enuPos,
      enuVelocityMps: enuVel,
      azimuthDeg: azimuthDeg,
      elevationDeg: elevationDeg,
      slantRangeM: slantRangeM,
      rangeRateMps: rangeRateMps,
      isVisible: elevationDeg >= station.elevationMaskDeg,
    );
  }
}
