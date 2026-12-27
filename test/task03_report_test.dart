import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/budgets/mass_budget.dart';
import 'package:orbital_simulation_dashboard/bus/verification/vt_runner.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

import 'orbit/astropy_reference_harness.dart';

void main() {
  test('Task 03 Verification Matrix, Scenario 01-04 Summaries & Task 01/02 Regressions', () async {
    // 1. Run full Task 03 VT matrix + Scenarios 01-04
    final report = BusVtRunner.executeAll(guiPassing: true);
    for (final row in report.vtRows) {
      expect(row.passed, isTrue, reason: '${row.vtId} failed: ${row.actual}');
    }
    expect(report.scenarios.length, 4);

    // 2. Verify docs/parameters.md matches BusParameters.catalog exactly (CRLF-safe)
    final paramsFile = File('docs/parameters.md');
    expect(paramsFile.existsSync(), isTrue);
    final actualParams = (await paramsFile.readAsString()).replaceAll('\r\n', '\n');
    expect(
      actualParams,
      equals(BusVtRunner.renderParametersMarkdown().replaceAll('\r\n', '\n')),
    );

    // 3. Re-verify Task 01 Astropy acceptance (matched tolerances, never loosened)
    final t01Cfg = SimulationConfig.baseline();
    final t01State = SimulationEngine.run(t01Cfg);
    final t01Prop = OrbitPropagator(
      tle: t01State.tle,
      eop: t01Cfg.eop,
      gravityModel: t01Cfg.elements.gravityModel,
    );
    const refDir = 'test/fixtures/ncdtl_reference';
    final refRows = await AstropyReferenceHarness.loadCsvFile(
      '$refDir/reference_eop0.csv',
      epochUtc: MissionConstants.defaultEpochUtc,
    );
    final t01Metrics = AstropyReferenceHarness.compare(
      propagator: t01Prop,
      rows: refRows,
      station: t01Cfg.station,
      precomputedSamples: t01State.samples,
    );
    expect(t01Metrics.passesAcceptance, isTrue);

    // 4. Re-verify Task 02 L02 fixture mass benchmark & incomplete disclosure
    final scCfg = await ComponentLibraryLoader.loadL02FixtureFromDirectory(
      'assets/components',
    );
    final mass = MassBudgetCalculator.compute(scCfg);
    expect(
      mass.knownMassG,
      closeTo(1193.5, SpacecraftConstants.massCheckToleranceG),
    );
    expect(
      mass.reserveAdjustedBalanceG,
      closeTo(-23.5, SpacecraftConstants.massCheckToleranceG),
    );
    expect(mass.isIncomplete, isTrue);

    debugPrint('\n=== TASK 03 VERIFICATION MATRIX (MEASURED VS EXPECTED) ===');
    debugPrint('VT-ID          | Expected                                      | Actual                                                  | Tol / Status');
    debugPrint('---------------|-----------------------------------------------|---------------------------------------------------------|------------------------');
    for (final r in report.vtRows) {
      debugPrint(
        '${r.vtId.padRight(14)} | ${r.expected.padRight(45)} | ${r.actual.padRight(55)} | ${r.tolerance} -> ${r.passed ? 'PASS' : 'FAIL'}',
      );
    }

    debugPrint('\n=== TASK 03 SCENARIOS 01-04 SUMMARY ===');
    for (final s in report.scenarios) {
      debugPrint(
        '${s.scenarioId} (${s.samples} samples, ${s.environmentDescription}): '
        'array=${s.arrayWh.toStringAsFixed(4)} Wh, bus=${s.busWh.toStringAsFixed(4)} Wh, '
        'dem=${s.loadDemandedWh.toStringAsFixed(4)} Wh, srv=${s.loadServedWh.toStringAsFixed(4)} Wh, '
        'SOC_end=${s.finalSocPct.toStringAsFixed(3)}%, '
        'Ts=[${s.minTsDegC.toStringAsFixed(2)}, ${s.maxTsDegC.toStringAsFixed(2)}] degC, '
        'Tb=[${s.minTbDegC.toStringAsFixed(2)}, ${s.maxTbDegC.toStringAsFixed(2)}] degC, '
        'maxErr=${s.maxPointingErrorDeg.toStringAsFixed(4)} deg, '
        'modes=${s.modesTimeline}, res=${(s.residualRatio * 100.0).toStringAsExponential(2)}%',
      );
    }

    debugPrint(
      '\n[T01 REGRESSION] TEME pos max=${t01Metrics.temePosErrM.max.toStringAsFixed(6)} m (<=10 m), '
      'GT max=${t01Metrics.groundTrackErrDeg.max.toStringAsFixed(6)} deg (<=0.01 deg) -> PASS',
    );
    debugPrint(
      '[T02 REGRESSION] Known mass=${mass.knownMassG.toStringAsFixed(1)} g, '
      'reserve balance=${mass.reserveAdjustedBalanceG.toStringAsFixed(1)} g (${mass.statusLabel}) -> PASS',
    );
  });
}
