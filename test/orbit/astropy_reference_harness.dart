import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/core/time/time_utils.dart';
import 'package:orbital_simulation_dashboard/orbit/geometry/station_geometry.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';

/// Parsed state row from a Python/Astropy reference CSV.
final class AstropyReferenceRow {
  const AstropyReferenceRow({
    required this.utc,
    this.tSeconds,
    this.xTemeM,
    this.yTemeM,
    this.zTemeM,
    this.vxTemeMps,
    this.vyTemeMps,
    this.vzTemeMps,
    this.xItrsM,
    this.yItrsM,
    this.zItrsM,
    this.vxItrsMps,
    this.vyItrsMps,
    this.vzItrsMps,
    this.latDeg,
    this.lonDeg,
    this.altM,
    this.azDeg,
    this.elDeg,
    this.rangeM,
    this.rangeRateMps,
  });

  final DateTime utc;
  final double? tSeconds;
  final double? xTemeM, yTemeM, zTemeM;
  final double? vxTemeMps, vyTemeMps, vzTemeMps;
  final double? xItrsM, yItrsM, zItrsM;
  final double? vxItrsMps, vyItrsMps, vzItrsMps;
  final double? latDeg, lonDeg, altM;
  final double? azDeg, elDeg, rangeM, rangeRateMps;
}

/// Parsed pass row from `passes_eop0.csv`.
final class AstropyReferencePass {
  const AstropyReferencePass({
    required this.aosUtc,
    required this.tcaUtc,
    required this.losUtc,
    required this.durationS,
    required this.maxElDeg,
    required this.rangeAtTcaM,
    required this.truncatedStart,
    required this.truncatedEnd,
  });

  final DateTime aosUtc;
  final DateTime tcaUtc;
  final DateTime losUtc;
  final double durationS;
  final double maxElDeg;
  final double rangeAtTcaM;
  final bool truncatedStart;
  final bool truncatedEnd;
}

/// Parsed eclipse transition row from `eclipse_events.csv`.
final class AstropyReferenceEclipseTransition {
  const AstropyReferenceEclipseTransition({
    required this.kind,
    required this.timeUtc,
  });

  final String kind; // 'ENTRY' or 'EXIT'
  final DateTime timeUtc;
}

/// Aggregated max and RMS error metric.
final class ErrorStats {
  const ErrorStats({
    required this.count,
    required this.max,
    required this.rms,
  });

  final int count;
  final double max;
  final double rms;
}

final class _ErrorAccumulator {
  int _count = 0;
  double _max = 0.0;
  double _sumSq = 0.0;

  void add(double err) {
    final absErr = err.abs();
    _count++;
    if (absErr > _max) _max = absErr;
    _sumSq += absErr * absErr;
  }

  ErrorStats finish() => ErrorStats(
        count: _count,
        max: _count == 0 ? 0.0 : _max,
        rms: _count == 0 ? 0.0 : math.sqrt(_sumSq / _count),
      );
}

/// Summary of measured max and RMS errors against a Python/Astropy reference CSV.
final class AstropyComparisonReport {
  const AstropyComparisonReport({
    required this.rowCount,
    required this.temePosErrM,
    required this.temeVelErrMps,
    required this.itrsPosErrM,
    required this.itrsVelErrMps,
    required this.groundTrackErrDeg,
    required this.rangeErrM,
    required this.azimuthErrDeg,
    required this.elevationErrDeg,
    required this.rangeRateErrMps,
  });

  final int rowCount;
  final ErrorStats temePosErrM;
  final ErrorStats temeVelErrMps;
  final ErrorStats itrsPosErrM;
  final ErrorStats itrsVelErrMps;
  final ErrorStats groundTrackErrDeg;
  final ErrorStats rangeErrM;
  final ErrorStats azimuthErrDeg;
  final ErrorStats elevationErrDeg;
  final ErrorStats rangeRateErrMps;

  // Backward-compatible getters for existing tests
  double get maxTemePosErrM => temePosErrM.max;
  double get maxTemeVelErrMps => temeVelErrMps.max;
  double get maxItrsPosErrM => itrsPosErrM.max;
  double get maxItrsVelErrMps => itrsVelErrMps.max;
  double get maxGroundTrackErrDeg => groundTrackErrDeg.max;
  double get maxRangeErrM => rangeErrM.max;
  double get maxAzimuthErrDeg => azimuthErrDeg.max;
  double get maxElevationErrDeg => elevationErrDeg.max;
  double get maxRangeRateErrMps => rangeRateErrMps.max;

  bool get passesAcceptance =>
      temePosErrM.max <= MissionConstants.positionErrorToleranceM &&
      temeVelErrMps.max <= MissionConstants.velocityErrorToleranceMps &&
      itrsPosErrM.max <= MissionConstants.positionErrorToleranceM &&
      itrsVelErrMps.max <= MissionConstants.velocityErrorToleranceMps &&
      groundTrackErrDeg.max <= MissionConstants.groundTrackErrorToleranceDeg &&
      rangeErrM.max <= MissionConstants.rangeErrorToleranceM &&
      azimuthErrDeg.max <= MissionConstants.angleErrorToleranceDeg &&
      elevationErrDeg.max <= MissionConstants.angleErrorToleranceDeg;
}

/// Event comparison summary for passes and eclipse transitions.
final class AstropyEventsReport {
  const AstropyEventsReport({
    required this.refPassCount,
    required this.simPassCount,
    required this.aosTimeErrS,
    required this.losTimeErrS,
    required this.tcaTimeErrS,
    required this.maxElErrDeg,
    required this.refEclipseTransitionCount,
    required this.simEclipseTransitionCount,
    required this.eclipseTimeErrS,
  });

  final int refPassCount;
  final int simPassCount;
  final ErrorStats aosTimeErrS;
  final ErrorStats losTimeErrS;
  final ErrorStats tcaTimeErrS;
  final ErrorStats maxElErrDeg;
  final int refEclipseTransitionCount;
  final int simEclipseTransitionCount;
  final ErrorStats eclipseTimeErrS;

  bool get passesAcceptance =>
      refPassCount == simPassCount &&
      aosTimeErrS.max <= MissionConstants.baselineStepSeconds &&
      losTimeErrS.max <= MissionConstants.baselineStepSeconds &&
      refEclipseTransitionCount == simEclipseTransitionCount &&
      eclipseTimeErrS.max <= MissionConstants.baselineStepSeconds;
}

/// Loads and compares Python/Astropy reference fixtures against the Dart engine.
abstract final class AstropyReferenceHarness {
  /// Parses state CSV supporting both `ncdtl_reference` columns (`t_s`,
  /// `teme_x_km`, `teme_vx_kms`, `itrs_x_km`, `lat_deg`, `lon_deg`, `alt_km`,
  /// `az_deg`, `el_deg`, `range_km`, `range_rate_kms`) and SI aliases.
  static List<AstropyReferenceRow> parseCsv(
    String csvContent, {
    required DateTime epochUtc,
  }) {
    final lines = csvContent
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList();
    if (lines.length < 2) {
      throw const FormatException(
        'Reference CSV must contain a header and >= 1 row.',
      );
    }

    final headers =
        lines.first.split(',').map((h) => h.trim().toLowerCase()).toList();
    final idx = <String, int>{
      for (var i = 0; i < headers.length; i++) headers[i]: i,
    };

    double? numVal(
      List<String> cols,
      List<String> names, {
      double scale = 1.0,
    }) {
      for (final name in names) {
        final i = idx[name];
        if (i != null && i < cols.length && cols[i].trim().isNotEmpty) {
          return double.parse(cols[i].trim()) * scale;
        }
      }
      return null;
    }

    double? posMeters(
      List<String> cols, {
      required List<String> mNames,
      required List<String> kmNames,
    }) =>
        numVal(cols, mNames) ??
        numVal(cols, kmNames, scale: MissionConstants.metersPerKm);

    final rows = <AstropyReferenceRow>[];
    for (var r = 1; r < lines.length; r++) {
      final cols = lines[r].split(',');
      final tSec = numVal(cols, const ['t_s', 't_seconds', 'offset_s']);
      DateTime? utc;
      for (final key in const ['t_utc', 'utc', 'timestamp_utc', 'epoch_utc']) {
        final colIdx = idx[key];
        if (colIdx != null &&
            colIdx < cols.length &&
            cols[colIdx].trim().isNotEmpty) {
          utc = DateTime.parse(cols[colIdx].trim()).toUtc();
          break;
        }
      }
      utc ??= tSec != null
          ? epochUtc.toUtc().add(Duration(microseconds: (tSec * 1e6).round()))
          : throw const FormatException('Missing t_utc or t_s column.');

      rows.add(
        AstropyReferenceRow(
          utc: utc,
          tSeconds: tSec,
          xTemeM: posMeters(
            cols,
            mNames: const ['x_teme_m', 'teme_x_m'],
            kmNames: const ['teme_x_km', 'x_teme_km'],
          ),
          yTemeM: posMeters(
            cols,
            mNames: const ['y_teme_m', 'teme_y_m'],
            kmNames: const ['teme_y_km', 'y_teme_km'],
          ),
          zTemeM: posMeters(
            cols,
            mNames: const ['z_teme_m', 'teme_z_m'],
            kmNames: const ['teme_z_km', 'z_teme_km'],
          ),
          vxTemeMps: posMeters(
            cols,
            mNames: const ['vx_teme_mps', 'teme_vx_mps'],
            kmNames: const ['teme_vx_kms', 'vx_teme_kms'],
          ),
          vyTemeMps: posMeters(
            cols,
            mNames: const ['vy_teme_mps', 'teme_vy_m'],
            kmNames: const ['teme_vy_kms', 'vy_teme_kms'],
          ),
          vzTemeMps: posMeters(
            cols,
            mNames: const ['vz_teme_mps', 'teme_vz_mps'],
            kmNames: const ['teme_vz_kms', 'vz_teme_kms'],
          ),
          xItrsM: posMeters(
            cols,
            mNames: const ['x_itrs_m', 'itrs_x_m', 'x_ecef_m'],
            kmNames: const ['itrs_x_km', 'x_itrs_km', 'x_ecef_km'],
          ),
          yItrsM: posMeters(
            cols,
            mNames: const ['y_itrs_m', 'itrs_y_m', 'y_ecef_m'],
            kmNames: const ['itrs_y_km', 'y_itrs_km', 'y_ecef_km'],
          ),
          zItrsM: posMeters(
            cols,
            mNames: const ['z_itrs_m', 'itrs_z_m', 'z_ecef_m'],
            kmNames: const ['itrs_z_km', 'z_itrs_km', 'z_ecef_km'],
          ),
          vxItrsMps: posMeters(
            cols,
            mNames: const ['vx_itrs_mps', 'itrs_vx_mps', 'vx_ecef_mps'],
            kmNames: const ['itrs_vx_kms', 'vx_itrs_kms'],
          ),
          vyItrsMps: posMeters(
            cols,
            mNames: const ['vy_itrs_mps', 'itrs_vy_mps', 'vy_ecef_mps'],
            kmNames: const ['itrs_vy_kms', 'vy_itrs_kms'],
          ),
          vzItrsMps: posMeters(
            cols,
            mNames: const ['vz_itrs_mps', 'itrs_vz_mps', 'vz_ecef_mps'],
            kmNames: const ['itrs_vz_kms', 'vz_itrs_kms'],
          ),
          latDeg: numVal(cols, const ['lat_deg', 'latitude_deg']),
          lonDeg: numVal(cols, const ['lon_deg', 'longitude_deg']),
          altM: posMeters(
            cols,
            mNames: const ['alt_m', 'altitude_m'],
            kmNames: const ['alt_km', 'altitude_km'],
          ),
          azDeg: numVal(cols, const ['az_deg', 'azimuth_deg']),
          elDeg: numVal(cols, const ['el_deg', 'elevation_deg']),
          rangeM: posMeters(
            cols,
            mNames: const ['range_m', 'slant_range_m'],
            kmNames: const ['range_km', 'slant_range_km'],
          ),
          rangeRateMps: posMeters(
            cols,
            mNames: const ['range_rate_mps'],
            kmNames: const ['range_rate_kms'],
          ),
        ),
      );
    }
    return rows;
  }

  static Future<List<AstropyReferenceRow>> loadCsvFile(
    String path, {
    required DateTime epochUtc,
  }) async {
    final content = await File(path).readAsString();
    return parseCsv(content, epochUtc: epochUtc);
  }

  static Future<List<AstropyReferencePass>> loadPassesCsv(String path) async {
    final content = await File(path).readAsString();
    final lines = content
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList();
    if (lines.length < 2) return const <AstropyReferencePass>[];

    final headers =
        lines.first.split(',').map((h) => h.trim().toLowerCase()).toList();
    final idx = <String, int>{
      for (var i = 0; i < headers.length; i++) headers[i]: i,
    };

    final passes = <AstropyReferencePass>[];
    for (var r = 1; r < lines.length; r++) {
      final c = lines[r].split(',');
      passes.add(
        AstropyReferencePass(
          aosUtc: DateTime.parse(c[idx['aos_utc']!].trim()).toUtc(),
          tcaUtc: DateTime.parse(c[idx['tca_utc']!].trim()).toUtc(),
          losUtc: DateTime.parse(c[idx['los_utc']!].trim()).toUtc(),
          durationS: double.parse(c[idx['duration_s']!].trim()),
          maxElDeg: double.parse(c[idx['max_el_deg']!].trim()),
          rangeAtTcaM:
              double.parse(c[idx['range_at_tca_km']!].trim()) * 1000.0,
          truncatedStart: int.parse(c[idx['truncated_start']!].trim()) != 0,
          truncatedEnd: int.parse(c[idx['truncated_end']!].trim()) != 0,
        ),
      );
    }
    return passes;
  }

  static Future<List<AstropyReferenceEclipseTransition>> loadEclipseCsv(
    String path,
  ) async {
    final content = await File(path).readAsString();
    final lines = content
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList();
    if (lines.length < 2) return const <AstropyReferenceEclipseTransition>[];

    final headers =
        lines.first.split(',').map((h) => h.trim().toLowerCase()).toList();
    final idx = <String, int>{
      for (var i = 0; i < headers.length; i++) headers[i]: i,
    };

    final transitions = <AstropyReferenceEclipseTransition>[];
    for (var r = 1; r < lines.length; r++) {
      final c = lines[r].split(',');
      transitions.add(
        AstropyReferenceEclipseTransition(
          kind: c[idx['event']!].trim().toUpperCase(),
          timeUtc: DateTime.parse(c[idx['time_utc']!].trim()).toUtc(),
        ),
      );
    }
    return transitions;
  }

  /// Reads `eop_used.json` and returns an [EopConfig] using the midpoint of
  /// `[min, max]` arrays (or scalar values).
  static Future<EopConfig> loadEopJson(String path) async {
    final map =
        jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
    double readVal(dynamic v) {
      if (v is num) return v.toDouble();
      if (v is List && v.isNotEmpty) {
        final nums = v.map((e) => (e as num).toDouble()).toList();
        return nums.reduce((a, b) => a + b) / nums.length;
      }
      throw FormatException('Unsupported EOP value: $v');
    }

    return EopConfig(
      ut1UtcSeconds: readVal(map['delta_ut1_utc_s']),
      xpArcsec: readVal(map['xp_arcsec']),
      ypArcsec: readVal(map['yp_arcsec']),
    );
  }

  /// Compares propagated states against [rows]. Pass [precomputedSamples] to
  /// evaluate all 86,401 rows quickly without re-running SGP4 per row when
  /// timestamps match the sample grid.
  static AstropyComparisonReport compare({
    required OrbitPropagator propagator,
    required List<AstropyReferenceRow> rows,
    StationTrackingSample Function(PropagationSample, GroundStation)?
        trackBuilder,
    GroundStation? station,
    List<PropagationSample>? precomputedSamples,
  }) {
    final temePosAcc = _ErrorAccumulator();
    final temeVelAcc = _ErrorAccumulator();
    final itrsPosAcc = _ErrorAccumulator();
    final itrsVelAcc = _ErrorAccumulator();
    final gtAcc = _ErrorAccumulator();
    final rangeAcc = _ErrorAccumulator();
    final azAcc = _ErrorAccumulator();
    final elAcc = _ErrorAccumulator();
    final rrAcc = _ErrorAccumulator();

    final stationEcef = station != null
        ? CoordinateFrames.llaToEcefWgs84(station.geodetic)
        : null;
    final tracker = trackBuilder ??
        (station != null
            ? (PropagationSample s, GroundStation st) =>
                StationGeometry.compute(
                  sample: s,
                  station: st,
                  precomputedStationEcef: stationEcef,
                )
            : null);

    for (final row in rows) {
      PropagationSample sample;
      if (precomputedSamples != null &&
          row.tSeconds != null &&
          (row.tSeconds! - row.tSeconds!.round()).abs() < 1e-6) {
        final idx = row.tSeconds!.round();
        if (idx >= 0 &&
            idx < precomputedSamples.length &&
            precomputedSamples[idx].epochUtc.isAtSameMomentAs(row.utc)) {
          sample = precomputedSamples[idx];
        } else {
          sample = propagator.propagateAt(row.utc);
        }
      } else {
        sample = propagator.propagateAt(row.utc);
      }

      if (row.xTemeM != null && row.yTemeM != null && row.zTemeM != null) {
        final refPos = FramedVector3(
          x: row.xTemeM!,
          y: row.yTemeM!,
          z: row.zTemeM!,
          frame: ReferenceFrame.teme,
        );
        temePosAcc.add(sample.temePositionM.distanceTo(refPos));
      }

      if (row.vxTemeMps != null &&
          row.vyTemeMps != null &&
          row.vzTemeMps != null) {
        final refVel = FramedVector3(
          x: row.vxTemeMps!,
          y: row.vyTemeMps!,
          z: row.vzTemeMps!,
          frame: ReferenceFrame.teme,
          quantity: VectorQuantity.velocityMetersPerSecond,
        );
        temeVelAcc.add(sample.temeVelocityMps.distanceTo(refVel));
      }

      if (row.xItrsM != null && row.yItrsM != null && row.zItrsM != null) {
        final refItrs = FramedVector3(
          x: row.xItrsM!,
          y: row.yItrsM!,
          z: row.zItrsM!,
          frame: ReferenceFrame.itrs,
        );
        itrsPosAcc.add(sample.itrsPositionM.distanceTo(refItrs));
      }

      if (row.vxItrsMps != null &&
          row.vyItrsMps != null &&
          row.vzItrsMps != null) {
        final refItrsV = FramedVector3(
          x: row.vxItrsMps!,
          y: row.vyItrsMps!,
          z: row.vzItrsMps!,
          frame: ReferenceFrame.itrs,
          quantity: VectorQuantity.velocityMetersPerSecond,
        );
        itrsVelAcc.add(sample.itrsVelocityMps.distanceTo(refItrsV));
      }

      if (row.latDeg != null && row.lonDeg != null) {
        final dLat = (sample.latitudeDeg - row.latDeg!).abs();
        var dLon =
            (TimeUtils.wrapLongitudeDeg(sample.longitudeDeg - row.lonDeg!))
                .abs();
        if (dLon > 180.0) dLon = 360.0 - dLon;
        final angSep = math.sqrt(
          dLat * dLat +
              math.pow(
                dLon * math.cos(sample.latitudeDeg * MissionConstants.degToRad),
                2,
              ),
        );
        gtAcc.add(angSep);
      }

      if (tracker != null && station != null) {
        final trk = tracker(sample, station);
        if (row.rangeM != null) {
          rangeAcc.add((trk.slantRangeM - row.rangeM!).abs());
        }
        if (row.rangeRateMps != null) {
          rrAcc.add((trk.rangeRateMps - row.rangeRateMps!).abs());
        }
        if (row.elDeg != null) {
          elAcc.add((trk.elevationDeg - row.elDeg!).abs());
        }
        if (row.azDeg != null &&
            trk.elevationDeg <
                MissionConstants.elevationSingularityThresholdDeg) {
          var dAz = ((trk.azimuthDeg - row.azDeg!) % 360.0).abs();
          if (dAz > 180.0) dAz = 360.0 - dAz;
          azAcc.add(dAz);
        }
      }
    }

    return AstropyComparisonReport(
      rowCount: rows.length,
      temePosErrM: temePosAcc.finish(),
      temeVelErrMps: temeVelAcc.finish(),
      itrsPosErrM: itrsPosAcc.finish(),
      itrsVelErrMps: itrsVelAcc.finish(),
      groundTrackErrDeg: gtAcc.finish(),
      rangeErrM: rangeAcc.finish(),
      azimuthErrDeg: azAcc.finish(),
      elevationErrDeg: elAcc.finish(),
      rangeRateErrMps: rrAcc.finish(),
    );
  }

  /// Compares simulated passes and eclipse transitions against `passes_eop0.csv`
  /// and `eclipse_events.csv`.
  static AstropyEventsReport compareEvents({
    required SimulationState state,
    required List<AstropyReferencePass> refPasses,
    required List<AstropyReferenceEclipseTransition> refEclipseTransitions,
  }) {
    final aosAcc = _ErrorAccumulator();
    final losAcc = _ErrorAccumulator();
    final tcaAcc = _ErrorAccumulator();
    final maxElAcc = _ErrorAccumulator();

    final minPasses = math.min(state.passes.length, refPasses.length);
    for (var i = 0; i < minPasses; i++) {
      final sim = state.passes[i];
      final ref = refPasses[i];
      aosAcc.add(
        sim.aosUtc.difference(ref.aosUtc).inMicroseconds.abs() / 1.0e6,
      );
      losAcc.add(
        sim.losUtc.difference(ref.losUtc).inMicroseconds.abs() / 1.0e6,
      );
      tcaAcc.add(
        sim.tcaUtc.difference(ref.tcaUtc).inMicroseconds.abs() / 1.0e6,
      );
      maxElAcc.add((sim.maxElevationDeg - ref.maxElDeg).abs());
    }

    final simTransitions = <AstropyReferenceEclipseTransition>[];
    for (final e in state.eclipseSummary.events) {
      if (!e.truncatedAtStart) {
        simTransitions.add(
          AstropyReferenceEclipseTransition(kind: 'ENTRY', timeUtc: e.entryUtc),
        );
      }
      if (!e.truncatedAtEnd) {
        simTransitions.add(
          AstropyReferenceEclipseTransition(kind: 'EXIT', timeUtc: e.exitUtc),
        );
      }
    }

    final eclAcc = _ErrorAccumulator();
    final minEcl =
        math.min(simTransitions.length, refEclipseTransitions.length);
    for (var i = 0; i < minEcl; i++) {
      final simT = simTransitions[i];
      final refT = refEclipseTransitions[i];
      if (simT.kind == refT.kind) {
        eclAcc.add(
          simT.timeUtc.difference(refT.timeUtc).inMicroseconds.abs() / 1.0e6,
        );
      } else {
        eclAcc.add(double.infinity);
      }
    }

    return AstropyEventsReport(
      refPassCount: refPasses.length,
      simPassCount: state.passes.length,
      aosTimeErrS: aosAcc.finish(),
      losTimeErrS: losAcc.finish(),
      tcaTimeErrS: tcaAcc.finish(),
      maxElErrDeg: maxElAcc.finish(),
      refEclipseTransitionCount: refEclipseTransitions.length,
      simEclipseTransitionCount: simTransitions.length,
      eclipseTimeErrS: eclAcc.finish(),
    );
  }
}
