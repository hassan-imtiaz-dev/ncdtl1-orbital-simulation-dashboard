import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/geometry/station_geometry.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';

/// Detects ground-station passes (AOS, TCA/max elevation, LOS) over a
/// precomputed sample series with optional sub-step bisection refinement.
abstract final class PassDetector {
  /// Finds all passes for [station] in [samples].
  ///
  /// When [propagator] is supplied, AOS/LOS mask crossings are refined by
  /// bisection to [MissionConstants.eventBisectionToleranceSeconds], and TCA
  /// peak elevation is refined by golden-section search.
  static List<SatellitePass> detectPasses({
    required List<PropagationSample> samples,
    required GroundStation station,
    OrbitPropagator? propagator,
  }) {
    if (samples.isEmpty) return const <SatellitePass>[];

    final stationEcef = CoordinateFrames.llaToEcefWgs84(station.geodetic);
    final maskDeg = station.elevationMaskDeg;
    final epochUtc = samples.first.epochUtc.subtract(
      Duration(microseconds: (samples.first.tSeconds * 1.0e6).round()),
    );

    final trackings = List<StationTrackingSample>.generate(
      samples.length,
      (i) => StationGeometry.compute(
        sample: samples[i],
        station: station,
        precomputedStationEcef: stationEcef,
      ),
      growable: false,
    );

    final passes = <SatellitePass>[];
    var inPass = trackings.first.elevationDeg >= maskDeg;
    var truncatedAtStart = inPass;
    var aosOffset = samples.first.tSeconds;
    var aosAz = trackings.first.azimuthDeg;
    var peakIdx = 0;

    if (inPass) {
      peakIdx = 0;
    }

    for (var i = 1; i < samples.length; i++) {
      final prevEl = trackings[i - 1].elevationDeg;
      final currEl = trackings[i].elevationDeg;

      if (!inPass && currEl >= maskDeg) {
        // AOS crossing between i - 1 and i
        final refined = _refineCrossing(
          tLow: samples[i - 1].tSeconds,
          tHigh: samples[i].tSeconds,
          elLow: prevEl,
          elHigh: currEl,
          maskDeg: maskDeg,
          epochUtc: epochUtc,
          station: station,
          stationEcef: stationEcef,
          propagator: propagator,
        );
        inPass = true;
        truncatedAtStart = false;
        aosOffset = refined.tSeconds;
        aosAz = refined.tracking.azimuthDeg;
        peakIdx = i;
      } else if (inPass && currEl >= maskDeg) {
        if (currEl > trackings[peakIdx].elevationDeg) {
          peakIdx = i;
        }
      } else if (inPass && currEl < maskDeg) {
        // LOS crossing between i - 1 and i
        final refinedLos = _refineCrossing(
          tLow: samples[i - 1].tSeconds,
          tHigh: samples[i].tSeconds,
          elLow: prevEl,
          elHigh: currEl,
          maskDeg: maskDeg,
          epochUtc: epochUtc,
          station: station,
          stationEcef: stationEcef,
          propagator: propagator,
        );

        final tca = _refinePeak(
          samples: samples,
          trackings: trackings,
          peakIdx: peakIdx,
          aosOffset: aosOffset,
          losOffset: refinedLos.tSeconds,
          epochUtc: epochUtc,
          station: station,
          stationEcef: stationEcef,
          propagator: propagator,
        );

        passes.add(
          _buildPass(
            stationId: station.id,
            passNumber: passes.length + 1,
            epochUtc: epochUtc,
            aosOffset: aosOffset,
            tcaOffset: tca.tSeconds,
            losOffset: refinedLos.tSeconds,
            maxElDeg: tca.tracking.elevationDeg,
            aosAzDeg: aosAz,
            tcaAzDeg: tca.tracking.azimuthDeg,
            losAzDeg: refinedLos.tracking.azimuthDeg,
            minRangeM: tca.minRangeM,
            truncatedAtStart: truncatedAtStart,
            truncatedAtEnd: false,
          ),
        );
        inPass = false;
        truncatedAtStart = false;
      }
    }

    if (inPass) {
      final lastIdx = samples.length - 1;
      final losOffset = samples.last.tSeconds;
      final tca = _refinePeak(
        samples: samples,
        trackings: trackings,
        peakIdx: peakIdx,
        aosOffset: aosOffset,
        losOffset: losOffset,
        epochUtc: epochUtc,
        station: station,
        stationEcef: stationEcef,
        propagator: propagator,
      );

      passes.add(
        _buildPass(
          stationId: station.id,
          passNumber: passes.length + 1,
          epochUtc: epochUtc,
          aosOffset: aosOffset,
          tcaOffset: tca.tSeconds,
          losOffset: losOffset,
          maxElDeg: tca.tracking.elevationDeg,
          aosAzDeg: aosAz,
          tcaAzDeg: tca.tracking.azimuthDeg,
          losAzDeg: trackings[lastIdx].azimuthDeg,
          minRangeM: tca.minRangeM,
          truncatedAtStart: truncatedAtStart,
          truncatedAtEnd: true,
        ),
      );
    }

    return passes;
  }

  static SatellitePass _buildPass({
    required String stationId,
    required int passNumber,
    required DateTime epochUtc,
    required double aosOffset,
    required double tcaOffset,
    required double losOffset,
    required double maxElDeg,
    required double aosAzDeg,
    required double tcaAzDeg,
    required double losAzDeg,
    required double minRangeM,
    required bool truncatedAtStart,
    required bool truncatedAtEnd,
  }) =>
      SatellitePass(
        stationId: stationId,
        passNumber: passNumber,
        aosUtc: _utcAtOffset(epochUtc, aosOffset),
        tcaUtc: _utcAtOffset(epochUtc, tcaOffset),
        losUtc: _utcAtOffset(epochUtc, losOffset),
        aosOffsetSeconds: aosOffset,
        tcaOffsetSeconds: tcaOffset,
        losOffsetSeconds: losOffset,
        durationSeconds: math.max(0.0, losOffset - aosOffset),
        maxElevationDeg: maxElDeg,
        aosAzimuthDeg: aosAzDeg,
        tcaAzimuthDeg: tcaAzDeg,
        losAzimuthDeg: losAzDeg,
        minSlantRangeM: minRangeM,
        truncatedAtStart: truncatedAtStart,
        truncatedAtEnd: truncatedAtEnd,
      );

  static ({double tSeconds, StationTrackingSample tracking}) _refineCrossing({
    required double tLow,
    required double tHigh,
    required double elLow,
    required double elHigh,
    required double maskDeg,
    required DateTime epochUtc,
    required GroundStation station,
    required dynamic stationEcef,
    OrbitPropagator? propagator,
  }) {
    if (propagator == null) {
      final frac = ((maskDeg - elLow) / (elHigh - elLow)).clamp(0.0, 1.0);
      final tMid = tLow + frac * (tHigh - tLow);
      return (
        tSeconds: tMid,
        tracking: StationTrackingSample(
          enuPositionM: stationEcef,
          enuVelocityMps: stationEcef,
          azimuthDeg: 0.0,
          elevationDeg: maskDeg,
          slantRangeM: 0.0,
          rangeRateMps: 0.0,
          isVisible: true,
        ),
      );
    }

    var a = tLow;
    var b = tHigh;
    var fa = elLow - maskDeg;
    late StationTrackingSample bestTracking;
    var mid = 0.5 * (a + b);

    for (var iter = 0; iter < 24; iter++) {
      mid = 0.5 * (a + b);
      final s = propagator.propagateAt(_utcAtOffset(epochUtc, mid));
      bestTracking = StationGeometry.compute(
        sample: s,
        station: station,
        precomputedStationEcef: stationEcef,
      );
      final fm = bestTracking.elevationDeg - maskDeg;
      if ((b - a) <= MissionConstants.eventBisectionToleranceSeconds ||
          fm.abs() < 1e-6) {
        break;
      }
      if ((fa <= 0.0 && fm <= 0.0) || (fa >= 0.0 && fm >= 0.0)) {
        a = mid;
        fa = fm;
      } else {
        b = mid;
      }
    }
    return (tSeconds: mid, tracking: bestTracking);
  }

  static ({
    double tSeconds,
    StationTrackingSample tracking,
    double minRangeM,
  }) _refinePeak({
    required List<PropagationSample> samples,
    required List<StationTrackingSample> trackings,
    required int peakIdx,
    required double aosOffset,
    required double losOffset,
    required DateTime epochUtc,
    required GroundStation station,
    required dynamic stationEcef,
    OrbitPropagator? propagator,
  }) {
    if (propagator == null) {
      return (
        tSeconds: samples[peakIdx].tSeconds,
        tracking: trackings[peakIdx],
        minRangeM: trackings[peakIdx].slantRangeM,
      );
    }

    final leftIdx = math.max(0, peakIdx - 1);
    final rightIdx = math.min(samples.length - 1, peakIdx + 1);
    var a = math.max(aosOffset, samples[leftIdx].tSeconds);
    var b = math.min(losOffset, samples[rightIdx].tSeconds);

    if (b - a <= MissionConstants.eventBisectionToleranceSeconds) {
      return (
        tSeconds: samples[peakIdx].tSeconds,
        tracking: trackings[peakIdx],
        minRangeM: trackings[peakIdx].slantRangeM,
      );
    }

    // Golden-section maximization of elevation on [a, b]
    const invPhi = 0.6180339887498949; // (sqrt(5) - 1) / 2
    var c = b - invPhi * (b - a);
    var d = a + invPhi * (b - a);

    StationTrackingSample eval(double t) {
      final s = propagator.propagateAt(_utcAtOffset(epochUtc, t));
      return StationGeometry.compute(
        sample: s,
        station: station,
        precomputedStationEcef: stationEcef,
      );
    }

    var trkC = eval(c);
    var trkD = eval(d);

    for (var iter = 0; iter < 24; iter++) {
      if ((b - a) <= MissionConstants.eventBisectionToleranceSeconds) break;
      if (trkC.elevationDeg < trkD.elevationDeg) {
        a = c;
        c = d;
        trkC = trkD;
        d = a + invPhi * (b - a);
        trkD = eval(d);
      } else {
        b = d;
        d = c;
        trkD = trkC;
        c = b - invPhi * (b - a);
        trkC = eval(c);
      }
    }

    final tPeak = 0.5 * (a + b);
    final trkPeak = eval(tPeak);
    return (
      tSeconds: tPeak,
      tracking: trkPeak,
      minRangeM: trkPeak.slantRangeM,
    );
  }

  static DateTime _utcAtOffset(DateTime epochUtc, double tSeconds) =>
      epochUtc.add(Duration(microseconds: (tSeconds * 1.0e6).round()));
}
