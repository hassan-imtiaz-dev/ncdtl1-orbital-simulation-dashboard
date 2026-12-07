import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';

import 'astropy_reference_harness.dart';

void main() {
  const dir = 'test/fixtures/ncdtl_reference';

  test('Astropy reference validation (EOP=0 and Astropy EOP)', () async {
    // 1. Default EOP = 0 comparison
    final eop0Config = SimulationConfig.baseline();
    final eop0State = SimulationEngine.run(eop0Config);
    final eop0Prop = OrbitPropagator(
      tle: eop0State.tle,
      eop: eop0Config.eop,
      gravityModel: eop0Config.elements.gravityModel,
    );

    final refEop0Rows = await AstropyReferenceHarness.loadCsvFile(
      '$dir/reference_eop0.csv',
      epochUtc: MissionConstants.defaultEpochUtc,
    );
    final refPasses = await AstropyReferenceHarness.loadPassesCsv(
      '$dir/passes_eop0.csv',
    );
    final refEclipses = await AstropyReferenceHarness.loadEclipseCsv(
      '$dir/eclipse_events.csv',
    );

    final eop0Report = AstropyReferenceHarness.compare(
      propagator: eop0Prop,
      rows: refEop0Rows,
      station: eop0Config.station,
      precomputedSamples: eop0State.samples,
    );
    final eventsReport = AstropyReferenceHarness.compareEvents(
      state: eop0State,
      refPasses: refPasses,
      refEclipseTransitions: refEclipses,
    );

    // 2. Astropy EOP from eop_used.json comparison
    final astropyEop = await AstropyReferenceHarness.loadEopJson(
      '$dir/eop_used.json',
    );
    final astropyConfig = eop0Config.copyWith(eop: astropyEop);
    final astropyState = SimulationEngine.run(astropyConfig);
    final astropyProp = OrbitPropagator(
      tle: astropyState.tle,
      eop: astropyEop,
      gravityModel: astropyConfig.elements.gravityModel,
    );

    final refAstropyRows = await AstropyReferenceHarness.loadCsvFile(
      '$dir/reference_astropy_eop.csv',
      epochUtc: MissionConstants.defaultEpochUtc,
    );
    final astropyReport = AstropyReferenceHarness.compare(
      propagator: astropyProp,
      rows: refAstropyRows,
      station: astropyConfig.station,
      precomputedSamples: astropyState.samples,
    );

    _printTable('EOP = (0, 0, 0) vs reference_eop0.csv + events', eop0Report, eventsReport);
    _printTable(
      'Astropy EOP (UT1-UTC=${astropyEop.ut1UtcSeconds.toStringAsFixed(6)} s, '
      'xp=${astropyEop.xpArcsec.toStringAsFixed(6)}", '
      'yp=${astropyEop.ypArcsec.toStringAsFixed(6)}") vs reference_astropy_eop.csv',
      astropyReport,
      null,
    );

    expect(eop0Report.passesAcceptance, isTrue);
    expect(eventsReport.passesAcceptance, isTrue);
    expect(astropyReport.passesAcceptance, isTrue);
  });
}

void _printTable(
  String title,
  AstropyComparisonReport r,
  AstropyEventsReport? ev,
) {
  debugPrint('\n=== $title (${r.rowCount} states) ===');
  debugPrint(
    'Metric                  | Max Error        | RMS Error        | Tolerance     | Status',
  );
  debugPrint(
    '------------------------|------------------|------------------|---------------|-------',
  );

  void row(String name, ErrorStats s, double tol, String unit) {
    if (s.count == 0) return;
    final status = s.max <= tol ? 'PASS' : 'FAIL';
    debugPrint(
      '${name.padRight(24)}| '
      '${('${s.max.toStringAsFixed(6)} $unit').padRight(17)}| '
      '${('${s.rms.toStringAsFixed(6)} $unit').padRight(17)}| '
      '${('<= $tol $unit').padRight(14)}| $status',
    );
  }

  row('TEME Position', r.temePosErrM, MissionConstants.positionErrorToleranceM, 'm');
  row('TEME Velocity', r.temeVelErrMps, MissionConstants.velocityErrorToleranceMps, 'm/s');
  row('ITRS Position', r.itrsPosErrM, MissionConstants.positionErrorToleranceM, 'm');
  row('Ground Track', r.groundTrackErrDeg, MissionConstants.groundTrackErrorToleranceDeg, 'deg');
  row('Station Range', r.rangeErrM, MissionConstants.rangeErrorToleranceM, 'm');
  row('Station Azimuth', r.azimuthErrDeg, MissionConstants.angleErrorToleranceDeg, 'deg');
  row('Station Elevation', r.elevationErrDeg, MissionConstants.angleErrorToleranceDeg, 'deg');

  if (r.rangeRateErrMps.count > 0) {
    debugPrint(
      '${'Station Range-Rate'.padRight(24)}| '
      '${('${r.rangeRateErrMps.max.toStringAsFixed(6)} m/s').padRight(17)}| '
      '${('${r.rangeRateErrMps.rms.toStringAsFixed(6)} m/s').padRight(17)}| '
      '${'(info)'.padRight(14)}| INFO',
    );
  }

  if (ev != null) {
    final aosLosMax = math.max(ev.aosTimeErrS.max, ev.losTimeErrS.max);
    final aosLosRms = math.sqrt(
      0.5 * (ev.aosTimeErrS.rms * ev.aosTimeErrS.rms + ev.losTimeErrS.rms * ev.losTimeErrS.rms),
    );
    row(
      'AOS/LOS Time (${ev.simPassCount}/${ev.refPassCount})',
      ErrorStats(
        count: ev.aosTimeErrS.count + ev.losTimeErrS.count,
        max: aosLosMax,
        rms: aosLosRms,
      ),
      1.0,
      's',
    );
    row(
      'Eclipse Time (${ev.simEclipseTransitionCount}/${ev.refEclipseTransitionCount})',
      ev.eclipseTimeErrS,
      1.0,
      's',
    );
  }
}
