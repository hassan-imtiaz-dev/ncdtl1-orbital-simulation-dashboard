import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/payload/camera_profile.dart';
import 'package:vector_math/vector_math_64.dart';

/// Curved-Earth ray intersection result for center or one of the 4 image corners.
final class RayEarthIntersection {
  const RayEarthIntersection({
    required this.hit,
    required this.itrsPointM,
    required this.geodetic,
    required this.slantRangeM,
  });

  final bool hit;
  final Vector3? itrsPointM;
  final GeodeticPoint? geodetic;
  final double? slantRangeM;
}

/// Complete optical geometry solution for one camera profile and state.
final class OpticalGeometryResult {
  const OpticalGeometryResult({
    required this.isAvailable,
    this.blockedReason,
    this.gsdM,
    this.flatFootprintWidthKm,
    this.flatFootprintHeightKm,
    this.hfovDeg,
    this.vfovDeg,
    this.motionBlurPx,
    this.maxExposureMsForHalfPixel,
    this.curvedCenter,
    this.curvedCorners = const <RayEarthIntersection>[],
    this.curvedFootprintWidthKm,
    this.curvedFootprintHeightKm,
  });

  final bool isAvailable;
  final String? blockedReason;
  final double? gsdM;
  final double? flatFootprintWidthKm;
  final double? flatFootprintHeightKm;
  final double? hfovDeg;
  final double? vfovDeg;
  final double? motionBlurPx;
  final double? maxExposureMsForHalfPixel;
  final RayEarthIntersection? curvedCenter;
  final List<RayEarthIntersection> curvedCorners; // TL, TR, BR, BL
  final double? curvedFootprintWidthKm;
  final double? curvedFootprintHeightKm;
}

/// Pure-Dart optical payload geometry calculator (`L04 s4–s12`, `OPT-01..05`).
abstract final class OpticalGeometryCalculator {
  static double computeGsdM({
    required double altitudeM,
    required double pixelPitchUm,
    required double focalLengthMm,
  }) =>
      altitudeM * (pixelPitchUm * 1e-6) / (focalLengthMm * 1e-3);

  static double computeFovDeg({
    required int pixels,
    required double pixelPitchUm,
    required double focalLengthMm,
  }) {
    final sensorMm = pixels * (pixelPitchUm * 1e-3);
    return 2.0 * math.atan(sensorMm / (2.0 * focalLengthMm)) * (180.0 / math.pi);
  }

  /// Target off-nadir angle at the spacecraft (`angle(-satPos, targetPos - satPos)`).
  static double targetOffNadirDeg({
    required Vector3 satPosM,
    required Vector3 targetPosM,
  }) {
    if (satPosM.length <= 0.0) return 180.0;
    final nadir = (-satPosM).normalized();
    final los = targetPosM - satPosM;
    if (los.length <= 0.0) return 0.0;
    final c = nadir.dot(los.normalized()).clamp(-1.0, 1.0);
    return math.acos(c) * (180.0 / math.pi);
  }

  /// Boresight-to-target angle using camera body axis `[0, 0, -1]`.
  static double boresightToTargetDeg({
    required BusQuaternion qBodyToEci,
    required Vector3 satPosEciM,
    required Vector3 targetPosEciM,
  }) {
    final los = targetPosEciM - satPosEciM;
    if (los.length <= 0.0) return 0.0;
    return BusQuaternion.cameraPointingErrorDeg(
      qBodyToEci: qBodyToEci,
      targetDirEciUnit: los.normalized(),
    );
  }

  /// Target solar elevation angle (deg above local horizon at target).
  static double targetSunElevationDeg({
    required Vector3 targetPosEciM,
    required Vector3 sunUnitEci,
  }) {
    if (targetPosEciM.length <= 0.0 || sunUnitEci.length <= 0.0) return -90.0;
    final zenith = targetPosEciM.normalized();
    final s = sunUnitEci.normalized();
    final sinEl = zenith.dot(s).clamp(-1.0, 1.0);
    return math.asin(sinEl) * (180.0 / math.pi);
  }

  /// Computes GSD, flat & curved-Earth footprints, FOVs, and motion blur.
  static OpticalGeometryResult evaluate({
    required CameraProfile profile,
    required double altitudeM,
    double groundSpeedMps = 7000.0,
    double? exposureMs,
    Vector3? satPosItrsM,
    BusQuaternion? qBodyToItrs,
  }) {
    if (!profile.hasCompleteOptics) {
      return OpticalGeometryResult(
        isAvailable: false,
        blockedReason:
            '${profile.name} focal length and pixel pitch are null (TBD) pending D05-A/D05-B.',
      );
    }

    final pitchUm = profile.pixelPitchUm!;
    final fMm = profile.focalLengthMm!;
    final gsd = computeGsdM(
      altitudeM: altitudeM,
      pixelPitchUm: pitchUm,
      focalLengthMm: fMm,
    );
    final flatWidthKm = (gsd * profile.pixelsX) / 1000.0;
    final flatHeightKm = (gsd * profile.pixelsY) / 1000.0;
    final hfov = computeFovDeg(
      pixels: profile.pixelsX,
      pixelPitchUm: pitchUm,
      focalLengthMm: fMm,
    );
    final vfov = computeFovDeg(
      pixels: profile.pixelsY,
      pixelPitchUm: pitchUm,
      focalLengthMm: fMm,
    );

    final expS = (exposureMs ?? profile.defaultExposureMs) / 1000.0;
    final blurPx = groundSpeedMps * expS / gsd;
    final maxExpMs = (0.5 * gsd / groundSpeedMps) * 1000.0;

    RayEarthIntersection? curvedCenter;
    var corners = const <RayEarthIntersection>[];
    double? curvedWKm;
    double? curvedHKm;

    if (satPosItrsM != null && qBodyToItrs != null) {
      final tanHalfH = math.tan((hfov * 0.5) * math.pi / 180.0);
      final tanHalfV = math.tan((vfov * 0.5) * math.pi / 180.0);

      // Camera boresight is body -Z; image X/Y align with body +X/+Y.
      final rayDefs = <Vector3>[
        Vector3(0.0, 0.0, -1.0), // center
        Vector3(-tanHalfH, tanHalfV, -1.0).normalized(), // TL
        Vector3(tanHalfH, tanHalfV, -1.0).normalized(), // TR
        Vector3(tanHalfH, -tanHalfV, -1.0).normalized(), // BR
        Vector3(-tanHalfH, -tanHalfV, -1.0).normalized(), // BL
      ];

      final hits = rayDefs
          .map(
            (rBody) => intersectWgs84Ray(
              originItrsM: satPosItrsM,
              dirItrsUnit: qBodyToItrs.rotateBodyToEci(rBody).normalized(),
            ),
          )
          .toList(growable: false);

      curvedCenter = hits.first;
      corners = hits.sublist(1);

      if (corners.every((c) => c.hit)) {
        final tl = corners[0].itrsPointM!;
        final tr = corners[1].itrsPointM!;
        final br = corners[2].itrsPointM!;
        final bl = corners[3].itrsPointM!;
        curvedWKm = (tl.distanceTo(tr) + bl.distanceTo(br)) * 0.5 / 1000.0;
        curvedHKm = (tl.distanceTo(bl) + tr.distanceTo(br)) * 0.5 / 1000.0;
      }
    }

    return OpticalGeometryResult(
      isAvailable: true,
      gsdM: gsd,
      flatFootprintWidthKm: flatWidthKm,
      flatFootprintHeightKm: flatHeightKm,
      hfovDeg: hfov,
      vfovDeg: vfov,
      motionBlurPx: blurPx,
      maxExposureMsForHalfPixel: maxExpMs,
      curvedCenter: curvedCenter,
      curvedCorners: corners,
      curvedFootprintWidthKm: curvedWKm,
      curvedFootprintHeightKm: curvedHKm,
    );
  }

  /// Analytic ray-ellipsoid intersection against WGS84 Earth in ITRS meters.
  static RayEarthIntersection intersectWgs84Ray({
    required Vector3 originItrsM,
    required Vector3 dirItrsUnit,
  }) {
    const a = MissionConstants.wgs84SemiMajorAxisM;
    const b = MissionConstants.wgs84SemiMinorAxisM;
    const a2Inv = 1.0 / (a * a);
    const b2Inv = 1.0 / (b * b);

    final d = dirItrsUnit.normalized();
    final ox = originItrsM.x, oy = originItrsM.y, oz = originItrsM.z;
    final dx = d.x, dy = d.y, dz = d.z;

    final aq = (dx * dx + dy * dy) * a2Inv + (dz * dz) * b2Inv;
    final bq = 2.0 * ((ox * dx + oy * dy) * a2Inv + (oz * dz) * b2Inv);
    final cq = (ox * ox + oy * oy) * a2Inv + (oz * oz) * b2Inv - 1.0;

    final disc = bq * bq - 4.0 * aq * cq;
    if (disc < 0.0 || aq <= 0.0) {
      return const RayEarthIntersection(
        hit: false,
        itrsPointM: null,
        geodetic: null,
        slantRangeM: null,
      );
    }

    final sqrtDisc = math.sqrt(disc);
    final t1 = (-bq - sqrtDisc) / (2.0 * aq);
    final t2 = (-bq + sqrtDisc) / (2.0 * aq);
    final tHit = t1 > 0.0 ? t1 : (t2 > 0.0 ? t2 : -1.0);
    if (tHit <= 0.0) {
      return const RayEarthIntersection(
        hit: false,
        itrsPointM: null,
        geodetic: null,
        slantRangeM: null,
      );
    }

    final p = originItrsM + (d * tHit);
    final geo = CoordinateFrames.ecefToLlaWgs84(
      FramedVector3(
        x: p.x,
        y: p.y,
        z: p.z,
        frame: ReferenceFrame.itrs,
      ),
    );
    return RayEarthIntersection(
      hit: true,
      itrsPointM: p,
      geodetic: geo,
      slantRangeM: tHit,
    );
  }
}
