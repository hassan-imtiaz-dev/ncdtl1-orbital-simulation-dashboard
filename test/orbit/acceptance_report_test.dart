import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/geometry/station_geometry.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';

import 'astropy_reference_harness.dart';

void main() {
  test('Engineering acceptance metrics report (NCDTL-1 baseline)', () {
    final state = SimulationEngine.run(SimulationConfig.baseline());
    final prop = OrbitPropagator(
      tle: state.tle,
      eop: state.config.eop,
      gravityModel: state.config.elements.gravityModel,
    );

    // LLA <-> ECEF max round-trip error
    var maxLlaErrM = 0.0;
    for (var i = 0; i < state.samples.length; i += 600) {
      final s = state.samples[i];
      final ecefBack = CoordinateFrames.llaToEcefWgs84(s.geodetic);
      maxLlaErrM = math.max(maxLlaErrM, s.itrsPositionM.distanceTo(ecefBack));
    }
    expect(maxLlaErrM, lessThan(1e-5));

    // Matched-state harness check including StationGeometry (IST-GS-01)
    final sample0 = state.samples.first;
    final samplePass = state.passes.isNotEmpty
        ? prop.propagateAt(state.passes.first.tcaUtc)
        : state.samples[1800];
    final trk0 = StationGeometry.compute(
      sample: sample0,
      station: state.config.station,
    );
    final trkPass = StationGeometry.compute(
      sample: samplePass,
      station: state.config.station,
    );

    final csv = '''
t_utc,x_teme_m,y_teme_m,z_teme_m,vx_teme_mps,vy_teme_mps,vz_teme_mps,x_itrs_m,y_itrs_m,z_itrs_m,vx_itrs_mps,vy_itrs_mps,vz_itrs_mps,lat_deg,lon_deg,alt_m,az_deg,el_deg,range_m,range_rate_mps
${sample0.epochUtc.toIso8601String()},${sample0.temePositionM.x},${sample0.temePositionM.y},${sample0.temePositionM.z},${sample0.temeVelocityMps.x},${sample0.temeVelocityMps.y},${sample0.temeVelocityMps.z},${sample0.itrsPositionM.x},${sample0.itrsPositionM.y},${sample0.itrsPositionM.z},${sample0.itrsVelocityMps.x},${sample0.itrsVelocityMps.y},${sample0.itrsVelocityMps.z},${sample0.latitudeDeg},${sample0.longitudeDeg},${sample0.altitudeM},${trk0.azimuthDeg},${trk0.elevationDeg},${trk0.slantRangeM},${trk0.rangeRateMps}
${samplePass.epochUtc.toIso8601String()},${samplePass.temePositionM.x},${samplePass.temePositionM.y},${samplePass.temePositionM.z},${samplePass.temeVelocityMps.x},${samplePass.temeVelocityMps.y},${samplePass.temeVelocityMps.z},${samplePass.itrsPositionM.x},${samplePass.itrsPositionM.y},${samplePass.itrsPositionM.z},${samplePass.itrsVelocityMps.x},${samplePass.itrsVelocityMps.y},${samplePass.itrsVelocityMps.z},${samplePass.latitudeDeg},${samplePass.longitudeDeg},${samplePass.altitudeM},${trkPass.azimuthDeg},${trkPass.elevationDeg},${trkPass.slantRangeM},${trkPass.rangeRateMps}
''';

    final rows = AstropyReferenceHarness.parseCsv(
      csv,
      epochUtc: MissionConstants.defaultEpochUtc,
    );
    final report = AstropyReferenceHarness.compare(
      propagator: prop,
      rows: rows,
      station: state.config.station,
      trackBuilder: (s, st) => StationGeometry.compute(sample: s, station: st),
    );
    expect(report.passesAcceptance, isTrue);

    debugPrint('=== NCDTL-1 BASELINE MEASURED REPORT ===');
    debugPrint('TLE L1: ${state.tle.line1}');
    debugPrint('TLE L2: ${state.tle.line2}');
    debugPrint('States: ${state.samples.length}');
    debugPrint(
      'Nodal Period: ${state.computedPeriodMinutes.toStringAsFixed(6)} min '
      '(error ${state.periodErrorPercent.toStringAsFixed(6)}%)',
    );
    debugPrint('LLA<->ECEF max round-trip error: ${maxLlaErrM.toStringAsExponential(3)} m');
    debugPrint('IST-GS-01 24h passes (10 deg mask): ${state.passes.length}');
    for (final p in state.passes) {
      debugPrint(
        '  Pass #${p.passNumber}: AOS=${p.aosUtc.toIso8601String()} '
        'TCA=${p.tcaUtc.toIso8601String()} LOS=${p.losUtc.toIso8601String()} '
        'dur=${p.durationSeconds.toStringAsFixed(1)}s maxEl=${p.maxElevationDeg.toStringAsFixed(2)}deg '
        'trunc=${p.isTruncated}',
      );
    }
    debugPrint(
      'Eclipse events: ${state.eclipseSummary.events.length}, '
      'sunlitFraction=${(state.eclipseSummary.sunlitFraction * 100).toStringAsFixed(2)}%, '
      'meanEclipsePerOrbit=${(state.eclipseSummary.meanEclipseDurationPerOrbitSeconds / 60.0).toStringAsFixed(3)} min',
    );
    debugPrint(
      'Repeat cycle: ${state.repeatCycle.revolutionsN} rev / ${state.repeatCycle.daysD} days, '
      'closureErr=${state.repeatCycle.closureErrorDeg.toStringAsFixed(4)} deg '
      '(${state.repeatCycle.equatorialClosureErrorKm.toStringAsFixed(2)} km)',
    );
    debugPrint(
      '7-day Revisit (IST-GS-01, 10 deg): ${state.revisitAnalysis.passCount} passes, '
      'min=${(state.revisitAnalysis.minGapSeconds! / 60.0).toStringAsFixed(2)} min, '
      'mean=${(state.revisitAnalysis.meanGapSeconds! / 60.0).toStringAsFixed(2)} min, '
      'max=${(state.revisitAnalysis.maxGapSeconds! / 60.0).toStringAsFixed(2)} min',
    );
    debugPrint('Engine elapsed: ${state.computationElapsedMs.toStringAsFixed(1)} ms');
  });
}
