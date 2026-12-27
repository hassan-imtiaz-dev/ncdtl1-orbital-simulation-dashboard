import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:vector_math/vector_math_64.dart';

/// Topocentric coordinates computed from an ENU vector (`GS-01`).
final class TopocentricFromEnu {
  const TopocentricFromEnu({
    required this.slantRangeKm,
    required this.azimuthDeg,
    required this.elevationDeg,
  });

  final double slantRangeKm;
  final double azimuthDeg;
  final double elevationDeg;
}

/// Interpolated AOS/LOS crossing result over a sampled elevation trace (`GS-02`).
final class ElevationPassWindow {
  const ElevationPassWindow({
    required this.aosSeconds,
    required this.losSeconds,
    required this.durationSeconds,
    required this.maxElevationDeg,
  });

  final double aosSeconds;
  final double losSeconds;
  final double durationSeconds;
  final double maxElevationDeg;
}

/// Pure-Dart ground-station look-angle & pass crossing helpers (`D04-C`, `GS-01..02`).
abstract final class GroundStationPassService {
  /// Converts topocentric ENU [enuKm] (`E, N, U`) to range [km], azimuth [deg CW from N],
  /// and elevation [deg] (`GS-01`: `(240, 320, 300) km -> 500 km, 36.87 deg, 36.87 deg`).
  static TopocentricFromEnu lookAnglesFromEnuKm(Vector3 enuKm) {
    final e = enuKm.x;
    final n = enuKm.y;
    final u = enuKm.z;
    final horiz = math.sqrt(e * e + n * n);
    final rho = math.sqrt(horiz * horiz + u * u);
    final elDeg = rho > 0.0 ? math.atan2(u, horiz) * MissionConstants.radToDeg : 0.0;
    var azDeg = horiz > 1e-9 ? math.atan2(e, n) * MissionConstants.radToDeg : 0.0;
    if (azDeg < 0.0) azDeg += 360.0;
    return TopocentricFromEnu(
      slantRangeKm: rho,
      azimuthDeg: azDeg,
      elevationDeg: elDeg,
    );
  }

  /// Detects AOS/LOS windows from any sampled `(t_s, elevationDeg)` series with
  /// linear interpolation at mask crossings (`GS-02`).
  static List<ElevationPassWindow> detectFromElevationTrace({
    required List<double> timeSeconds,
    required List<double> elevationDeg,
    double elevationMaskDeg = MissionConstants.defaultElevationMaskDeg,
  }) {
    if (timeSeconds.length != elevationDeg.length || timeSeconds.isEmpty) {
      return const <ElevationPassWindow>[];
    }
    final out = <ElevationPassWindow>[];
    var inPass = elevationDeg.first >= elevationMaskDeg;
    var aos = timeSeconds.first;
    var maxEl = elevationDeg.first;

    for (var i = 1; i < timeSeconds.length; i++) {
      final t0 = timeSeconds[i - 1];
      final t1 = timeSeconds[i];
      final e0 = elevationDeg[i - 1];
      final e1 = elevationDeg[i];

      if (!inPass && e1 >= elevationMaskDeg) {
        final frac = (e1 - e0).abs() > 1e-12
            ? ((elevationMaskDeg - e0) / (e1 - e0)).clamp(0.0, 1.0)
            : 0.0;
        aos = t0 + frac * (t1 - t0);
        inPass = true;
        maxEl = e1;
      } else if (inPass && e1 >= elevationMaskDeg) {
        if (e1 > maxEl) maxEl = e1;
      } else if (inPass && e1 < elevationMaskDeg) {
        final frac = (e1 - e0).abs() > 1e-12
            ? ((elevationMaskDeg - e0) / (e1 - e0)).clamp(0.0, 1.0)
            : 0.0;
        final los = t0 + frac * (t1 - t0);
        out.add(
          ElevationPassWindow(
            aosSeconds: aos,
            losSeconds: los,
            durationSeconds: los - aos,
            maxElevationDeg: maxEl,
          ),
        );
        inPass = false;
      }
    }
    return out;
  }
}
