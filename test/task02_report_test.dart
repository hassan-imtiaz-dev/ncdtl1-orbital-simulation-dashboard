import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/budgets/data_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/mass_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/power_energy_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/rf_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/volume_budget.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

import 'orbit/astropy_reference_harness.dart';

void main() {
  test('Task 02 Final Acceptance & Task 01 Astropy Verification Report', () async {
    final baseConfig = await ComponentLibraryLoader.loadL02FixtureFromDirectory(
      'assets/components',
    );

    // -------------------------------------------------------------------------
    // Task 02 Benchmarks (L02 s23-s27)
    // -------------------------------------------------------------------------
    final massBase = MassBudgetCalculator.compute(baseConfig);
    expect(
      massBase.knownMassG,
      closeTo(1193.5, SpacecraftConstants.massCheckToleranceG),
    );
    expect(
      massBase.reserveAdjustedBalanceG,
      closeTo(-23.5, SpacecraftConstants.massCheckToleranceG),
    );
    expect(massBase.isIncomplete, isTrue);
    expect(massBase.isDeficit, isTrue);

    // Changed configuration: C06 reaction wheels 3 -> 4 and Reset back to 3
    final config4Wheels = baseConfig.withComponentQuantity('C06', 4);
    final mass4Wheels = MassBudgetCalculator.compute(config4Wheels);
    expect(mass4Wheels.knownMassG - massBase.knownMassG, closeTo(60.0, 1e-6));
    final configReset = config4Wheels.withComponentQuantity(
      'C06',
      SpacecraftConstants.defaultReactionWheelQty,
    );
    final massReset = MassBudgetCalculator.compute(configReset);
    expect(massReset.knownMassG, closeTo(massBase.knownMassG, 1e-6));

    final volumeBase = VolumeBudgetCalculator.compute(baseConfig);
    expect(volumeBase.knownVolumeMm3, closeTo(625837.65, 1.0));
    expect(volumeBase.isIncomplete, isTrue);

    final powerFixture = PowerEnergyBudgetCalculator.compute(
      config: baseConfig,
      input: const PowerBudgetInput(mode: PowerBudgetMode.fixture),
    );
    expect(powerFixture.netEnergyWhPerOrbit, closeTo(-0.2368, 0.002));
    expect(
      (powerFixture.netEnergyWhPerOrbit - (-0.237)).abs() / 0.237,
      lessThanOrEqualTo(SpacecraftConstants.powerRelativeTolerance),
    );

    final eop0Config = SimulationConfig.baseline();
    final eop0State = SimulationEngine.run(eop0Config);
    final t01EclipseMin =
        eop0State.eclipseSummary.meanEclipseDurationPerOrbitSeconds /
            MissionConstants.secondsPerMinute;
    final powerT01 = PowerEnergyBudgetCalculator.compute(
      config: baseConfig,
      input: const PowerBudgetInput(mode: PowerBudgetMode.t01Orbit),
      t01PeriodMinutes: eop0State.computedPeriodMinutes,
      t01EclipseMinutes: t01EclipseMin,
    );
    expect(powerT01.netEnergyWhPerOrbit, inInclusiveRange(0.20, 0.35));

    final dataFixture = DataBudgetCalculator.compute(const DataBudgetInput());
    expect(dataFixture.rawImageBytes, 1228800);
    expect(dataFixture.passCapacityBytes, closeTo(216000.0, 1e-6));
    expect(dataFixture.passEquivalentsCeiling, 6);

    final rfFixture = RfBudgetCalculator.compute(const RfBudgetInput());
    expect(rfFixture.freeSpacePathLossDb, closeTo(145.25, 0.02));
    expect(
      rfFixture.linkMarginDb,
      closeTo(5.75, SpacecraftConstants.rfMarginToleranceDb),
    );

    // -------------------------------------------------------------------------
    // Task 01 Astropy Acceptance Table (must still pass cleanly)
    // -------------------------------------------------------------------------
    const dir = 'test/fixtures/ncdtl_reference';
    final eop0Prop = OrbitPropagator(
      tle: eop0State.tle,
      eop: eop0Config.eop,
      gravityModel: eop0Config.elements.gravityModel,
    );
    final refEop0Rows = await AstropyReferenceHarness.loadCsvFile(
      '$dir/reference_eop0.csv',
      epochUtc: MissionConstants.defaultEpochUtc,
    );
    final refPasses =
        await AstropyReferenceHarness.loadPassesCsv('$dir/passes_eop0.csv');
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

    expect(eop0Report.passesAcceptance, isTrue);
    expect(eventsReport.passesAcceptance, isTrue);
    expect(astropyReport.passesAcceptance, isTrue);

    debugPrint('\n=== TASK 02 BENCHMARK REPORT (MEASURED VS TARGET) ===');
    debugPrint(
      'Check                        | Measured                | Target / Tol               | Status',
    );
    debugPrint(
      '-----------------------------|-------------------------|----------------------------|-------',
    );
    debugPrint(
      'Known Mass (Baseline)        | ${massBase.knownMassG.toStringAsFixed(1)} g                 | 1193.5 +/- 0.1 g           | ${massBase.statusLabel}',
    );
    debugPrint(
      'Mass Balance (10% reserve)   | ${massBase.reserveAdjustedBalanceG.toStringAsFixed(1)} g                 | -23.5 g                    | ${massBase.statusLabel}',
    );
    debugPrint(
      'Changed Config (Wheels 3->4) | ${mass4Wheels.knownMassG.toStringAsFixed(1)} g (+60 g)        | 1253.5 g -> Reset ${massReset.knownMassG.toStringAsFixed(1)} g | PASS',
    );
    debugPrint(
      'Volume Known Envelope Fill   | ${volumeBase.knownVolumeMm3.toStringAsFixed(2)} mm3 (${volumeBase.fillPercent.toStringAsFixed(2)}%) | ~625,838 mm3 (55.1%)       | ${volumeBase.statusLabel}',
    );
    debugPrint(
      'Power Fixture (L02 s25)      | ${powerFixture.netEnergyWhPerOrbit.toStringAsFixed(4)} Wh/orbit       | -0.237 Wh (+/- 1%)         | ${powerFixture.statusLabel}',
    );
    debugPrint(
      'Power T01 Orbit Mode         | +${powerT01.netEnergyWhPerOrbit.toStringAsFixed(4)} Wh/orbit       | ~+0.27 Wh (T=${eop0State.computedPeriodMinutes.toStringAsFixed(3)}m)     | ${powerT01.statusLabel}',
    );
    debugPrint(
      'Data Payload / Pass          | ${dataFixture.rawImageBytes} B / ${dataFixture.passCapacityBytes.toStringAsFixed(0)} B | 1,228,800 B / 216,000 B (6)| ${dataFixture.statusLabel}',
    );
    debugPrint(
      'RF FSPL & Link Margin        | ${rfFixture.freeSpacePathLossDb.toStringAsFixed(2)} dB / ${rfFixture.linkMarginDb.toStringAsFixed(2)} dB    | 145.25 dB / 5.75 +/- 0.1 dB| ${rfFixture.statusLabel}',
    );

    final aosLosMax = math.max(
      eventsReport.aosTimeErrS.max,
      eventsReport.losTimeErrS.max,
    );
    debugPrint('\n=== TASK 01 ASTROPY ACCEPTANCE TABLE (86,401 STATES) ===');
    debugPrint(
      'EOP=(0,0,0): TEME pos max=${eop0Report.temePosErrM.max.toStringAsFixed(6)} m (<=10 m), '
      'vel max=${eop0Report.temeVelErrMps.max.toStringAsFixed(6)} m/s (<=0.02 m/s), '
      'ITRS pos max=${eop0Report.itrsPosErrM.max.toStringAsFixed(6)} m (<=10 m), '
      'GT max=${eop0Report.groundTrackErrDeg.max.toStringAsFixed(6)} deg (<=0.01 deg), '
      'Range max=${eop0Report.rangeErrM.max.toStringAsFixed(6)} m (<=10 m), '
      'Az/El max=${eop0Report.azimuthErrDeg.max.toStringAsFixed(6)}/${eop0Report.elevationErrDeg.max.toStringAsFixed(6)} deg (<=0.01 deg), '
      'AOS/LOS max=${aosLosMax.toStringAsFixed(6)} s (<=1 s), '
      'Eclipse max=${eventsReport.eclipseTimeErrS.max.toStringAsFixed(6)} s (<=1 s)',
    );
    debugPrint(
      'Astropy EOP: ITRS pos max=${astropyReport.itrsPosErrM.max.toStringAsFixed(6)} m (<=10 m), '
      'Range max=${astropyReport.rangeErrM.max.toStringAsFixed(6)} m (<=10 m), '
      'Az/El max=${astropyReport.azimuthErrDeg.max.toStringAsFixed(6)}/${astropyReport.elevationErrDeg.max.toStringAsFixed(6)} deg (<=0.01 deg)',
    );
  });
}
