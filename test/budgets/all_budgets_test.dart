import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/budgets/data_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/mass_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/power_energy_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/rf_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/volume_budget.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

void main() {
  group('All Spacecraft Budgets & Benchmark Fixtures (Milestone 3)', () {
    late SpacecraftConfig config;

    setUpAll(() async {
      config = await ComponentLibraryLoader.loadL02FixtureFromDirectory(
        'assets/components',
      );
    });

    test('Volume budget matches ~625,838 mm3 (55.1%), flags unknowns as INCOMPLETE', () {
      final vol = VolumeBudgetCalculator.compute(config);

      expect(vol.referenceEnvelopeMm3, 1135000.0);
      expect(vol.knownVolumeMm3, closeTo(625837.65, 1.0));
      expect(vol.fillPercent, closeTo(55.14, 0.1));
      expect(vol.isIncomplete, isTrue);
      expect(vol.statusLabel, 'INCOMPLETE');
      expect(
        vol.unknownDimensionComponentIds,
        containsAll(<String>['C04', 'C08', 'AUX']),
      );
      expect(
        vol.warnings.any((w) => w.contains('NOT a fit check')),
        isTrue,
      );

      // Wheel mutation shifts volume by 28*28*26 = 20,384 mm^3 per wheel
      final vol4 = VolumeBudgetCalculator.compute(
        config.withComponentQuantity('C06', 4),
      );
      expect(vol4.knownVolumeMm3 - vol.knownVolumeMm3, closeTo(20384.0, 0.1));
    });

    test('Power/energy fixture reproduces -0.237 Wh/orbit within 1%, flags incomplete load & non-propagated', () {
      final pwr = PowerEnergyBudgetCalculator.compute(
        config: config,
        input: const PowerBudgetInput(mode: PowerBudgetMode.fixture),
      );

      const expected = -0.237;
      final relErr =
          ((pwr.netEnergyWhPerOrbit - expected).abs() / expected.abs());
      expect(relErr, lessThanOrEqualTo(SpacecraftConstants.powerRelativeTolerance));
      expect(pwr.netEnergyWhPerOrbit, closeTo(-0.2368, 0.001));
      expect(pwr.isDeficit, isTrue);
      expect(pwr.isLoadBreakdownIncomplete, isTrue);
      expect(pwr.knownComponentPowerSumW, closeTo(0.4, 1e-6));
      expect(pwr.statusLabel, 'INCOMPLETE + DEFICIT');
      expect(
        pwr.warnings.any((w) => w.contains('NOT a propagated')),
        isTrue,
      );

      // Battery variant 28.8 Wh flags unresolved
      final pwr28 = PowerEnergyBudgetCalculator.compute(
        config: config.withBatteryVariant(BatteryVariant.alternative28_8Wh),
        input: const PowerBudgetInput(mode: PowerBudgetMode.fixture),
      );
      expect(pwr28.isBatteryVariantUnresolved, isTrue);
    });

    test('Power/energy T01 mode uses Task 01 period & eclipse and shows ~+0.27 Wh surplus', () {
      final sim = SimulationEngine.run(SimulationConfig.baseline());
      final t01EclipseMin =
          sim.eclipseSummary.meanEclipseDurationPerOrbitSeconds /
              MissionConstants.secondsPerMinute;

      final pwrT01 = PowerEnergyBudgetCalculator.compute(
        config: config,
        input: const PowerBudgetInput(mode: PowerBudgetMode.t01Orbit),
        t01PeriodMinutes: sim.computedPeriodMinutes,
        t01EclipseMinutes: t01EclipseMin,
      );

      expect(pwrT01.netEnergyWhPerOrbit, inInclusiveRange(0.20, 0.35));
      expect(pwrT01.isDeficit, isFalse);
      // Still incomplete because only C05 component power is known
      expect(pwrT01.isLoadBreakdownIncomplete, isTrue);
      expect(pwrT01.statusLabel, 'INCOMPLETE');
    });

    test('Data budget matches 1,228,800 B, 216,000 B, 5.689 -> 6 pass-equivalents', () {
      final data = DataBudgetCalculator.compute(const DataBudgetInput());

      expect(data.rawImageBytes, 1228800);
      expect(data.passCapacityBytes, closeTo(216000.0, 1e-6));
      expect(data.passEquivalentsExact, closeTo(5.688888, 0.001));
      expect(data.passEquivalentsCeiling, 6);
      expect(data.isSinglePassDeficit, isTrue);
      expect(data.statusLabel, 'WARNING');
    });

    test('RF budget matches L_FS 145.25 dB and margin 5.75 dB +/- 0.1 dB with D05-C warnings', () {
      final rf = RfBudgetCalculator.compute(const RfBudgetInput());

      expect(rf.freeSpacePathLossDb, closeTo(145.25, 0.02));
      expect(
        rf.linkMarginDb,
        closeTo(5.75, SpacecraftConstants.rfMarginToleranceDb),
      );
      expect(rf.usesAssumedD05cPlaceholders, isTrue);
      expect(rf.statusLabel, 'WARNING (ASSUMED)');
      expect(
        rf.warnings.any((w) => w.contains('ASSUMED - replace with D05-C')),
        isTrue,
      );
    });

    test('Milestone 3 measured-vs-target benchmark report', () {
      final mass = MassBudgetCalculator.compute(config);
      final vol = VolumeBudgetCalculator.compute(config);
      final pwr = PowerEnergyBudgetCalculator.compute(
        config: config,
        input: const PowerBudgetInput(mode: PowerBudgetMode.fixture),
      );
      final sim = SimulationEngine.run(SimulationConfig.baseline());
      final pwrT01 = PowerEnergyBudgetCalculator.compute(
        config: config,
        input: const PowerBudgetInput(mode: PowerBudgetMode.t01Orbit),
        t01PeriodMinutes: sim.computedPeriodMinutes,
        t01EclipseMinutes:
            sim.eclipseSummary.meanEclipseDurationPerOrbitSeconds / 60.0,
      );
      final data = DataBudgetCalculator.compute(const DataBudgetInput());
      final rf = RfBudgetCalculator.compute(const RfBudgetInput());

      debugPrint('\n=== MILESTONE 3 MEASURED VS TARGET REPORT ===');
      debugPrint(
        'Mass Known:         ${mass.knownMassG.toStringAsFixed(1)} g | Target: 1193.5 +/- 0.1 g | ${mass.statusLabel}',
      );
      debugPrint(
        'Mass Balance:       ${mass.reserveAdjustedBalanceG.toStringAsFixed(1)} g | Target: -23.5 g | ${mass.statusLabel}',
      );
      debugPrint(
        'Volume Known:       ${vol.knownVolumeMm3.toStringAsFixed(2)} mm3 (${vol.fillPercent.toStringAsFixed(2)}%) | Target: ~625,838 mm3 (55.1%) | ${vol.statusLabel}',
      );
      debugPrint(
        'Power Fixture dE:   ${pwr.netEnergyWhPerOrbit.toStringAsFixed(4)} Wh/orb | Target: -0.237 Wh (+/-1%) | ${pwr.statusLabel}',
      );
      debugPrint(
        'Power T01 Orbit dE: ${pwrT01.netEnergyWhPerOrbit.toStringAsFixed(4)} Wh/orb | Target: ~+0.27 Wh | ${pwrT01.statusLabel}',
      );
      debugPrint(
        'Data Image/Pass:    ${data.rawImageBytes} B / ${data.passCapacityBytes.toStringAsFixed(0)} B | Ratio ${data.passEquivalentsExact.toStringAsFixed(3)} -> ${data.passEquivalentsCeiling} pass-eq',
      );
      debugPrint(
        'RF FSPL / Margin:   ${rf.freeSpacePathLossDb.toStringAsFixed(2)} dB / ${rf.linkMarginDb.toStringAsFixed(2)} dB | Target: 145.25 dB / 5.75 +/- 0.1 dB | ${rf.statusLabel}',
      );
    });
  });
}
