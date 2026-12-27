import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/budgets/data_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/mass_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/power_energy_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/rf_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/volume_budget.dart';
import 'package:orbital_simulation_dashboard/bus/sim/bus_simulator.dart';
import 'package:orbital_simulation_dashboard/bus/sim/environment_provider.dart';
import 'package:orbital_simulation_dashboard/bus/sim/scenarios.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/export/bus_exporter.dart';
import 'package:orbital_simulation_dashboard/export/simulation_exporter.dart';
import 'package:orbital_simulation_dashboard/export/spacecraft_exporter.dart';
import 'package:orbital_simulation_dashboard/interfaces/issue_register.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_checks.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_layout.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';

void main() {
  group('SimulationExporter (Milestone 5)', () {
    late SimulationState state;

    setUpAll(() {
      state = SimulationEngine.run(SimulationConfig.baseline());
    });

    test('exports 86,401 states CSV with metadata comments and exact row count', () {
      final csv = SimulationExporter.statesToCsv(state);
      final lines = csv.trimRight().split('\n');
      final dataLines = lines.where((l) => !l.startsWith('#')).toList();

      expect(lines.any((l) => l.contains('# mission=NCDTL-1')), isTrue);
      expect(lines.any((l) => l.contains('# eci_frame=TEME')), isTrue);
      expect(lines.any((l) => l.contains('# ecef_frame=ITRS')), isTrue);
      expect(lines.any((l) => l.contains('# tle_line1=1 99901U')), isTrue);
      // 1 header + 86,401 state rows
      expect(dataLines.length, MissionConstants.baselineStateCount + 1);
    });

    test('exports states JSON with metadata, frame tags, and 86,401 states', () {
      final jsonStr = SimulationExporter.statesToJson(state);
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      final meta = decoded['metadata'] as Map<String, dynamic>;
      final states = decoded['states'] as List<dynamic>;

      expect(meta['mission'], MissionConstants.satelliteName);
      expect((meta['frames'] as Map<String, dynamic>)['eci'], 'TEME');
      expect((meta['frames'] as Map<String, dynamic>)['ecef'], 'ITRS');
      expect(states.length, MissionConstants.baselineStateCount);
    });

    test('exports deterministic passes and eclipses CSV and JSON', () {
      final passesCsv1 = SimulationExporter.passesToCsv(state);
      final passesCsv2 = SimulationExporter.passesToCsv(state);
      expect(passesCsv1, passesCsv2);

      final passesJson = jsonDecode(SimulationExporter.passesToJson(state))
          as Map<String, dynamic>;
      expect((passesJson['passes'] as List<dynamic>).length, state.passes.length);

      final eclCsv = SimulationExporter.eclipsesToCsv(state);
      expect(eclCsv, contains('# shadow_model=cylindrical'));

      final eclJson = jsonDecode(SimulationExporter.eclipsesToJson(state))
          as Map<String, dynamic>;
      expect(
        (eclJson['events'] as List<dynamic>).length,
        state.eclipseSummary.events.length,
      );
    });

    test('exports Task 02 Budgets CSV and Issue Register CSV with warnings (L02 fixture)', () async {
      final cfg = await ComponentLibraryLoader.loadL02FixtureFromDirectory(
        'assets/components',
      );
      final mass = MassBudgetCalculator.compute(cfg);
      final volume = VolumeBudgetCalculator.compute(cfg);
      final power = PowerEnergyBudgetCalculator.compute(
        config: cfg,
        input: const PowerBudgetInput(mode: PowerBudgetMode.fixture),
      );
      final data = DataBudgetCalculator.compute(const DataBudgetInput());
      final rf = RfBudgetCalculator.compute(const RfBudgetInput());

      final budgetsCsv = SpacecraftExporter.budgetsToCsv(
        mass: mass,
        volume: volume,
        power: power,
        data: data,
        rf: rf,
      );
      expect(budgetsCsv, contains('Mass,Known Mass,1193.50,g'));
      expect(budgetsCsv, contains('Volume,Known Bounding-Box Volume'));
      expect(budgetsCsv, contains('Power,Orbit Net Energy'));
      expect(budgetsCsv, contains('Data,Image Size vs Pass Capacity'));
      expect(budgetsCsv, contains('RF,Link Margin'));
      expect(budgetsCsv, contains('ASSUMED - replace with D05-C'));

      final seeded =
          await IssueRegisterService.loadFromFile('docs/issue_register.csv');
      final fit = AssemblyFitChecker.evaluate(AssemblyLayoutBuilder.build(cfg));
      final issues =
          IssueRegisterService.buildCombined(seeded: seeded, fit: fit);
      final issueCsv = SpacecraftExporter.issueRegisterToCsv(issues);

      expect(issueCsv, contains('ISS-01'));
      expect(issueCsv, contains('FIT-ISS-1'));
      expect(issueCsv, contains('TEST-ISS-01'));
      expect(issueCsv, contains('# total_issues=${issues.length}'));
    });

    test('all CSV exporters format every floating-point number with explicit fixed precision (VM/Web identical)', () async {
      final statesCsv = SimulationExporter.statesToCsv(state);
      expect(
        statesCsv,
        contains('# assumptions=ut1_utc:0.000000,xp_arcsec:0.000000,yp_arcsec:0.000000,'),
      );

      final passesCsv = SimulationExporter.passesToCsv(state);
      expect(passesCsv, contains('# elevation_mask_deg=10.00'));

      final cfg = await ComponentLibraryLoader.loadL02FixtureFromDirectory(
        'assets/components',
      );
      final mass = MassBudgetCalculator.compute(cfg);
      final volume = VolumeBudgetCalculator.compute(cfg);
      final power = PowerEnergyBudgetCalculator.compute(
        config: cfg,
        input: const PowerBudgetInput(mode: PowerBudgetMode.fixture),
      );
      final data = DataBudgetCalculator.compute(const DataBudgetInput());
      final rf = RfBudgetCalculator.compute(const RfBudgetInput());
      final budgetsCsv = SpacecraftExporter.budgetsToCsv(
        mass: mass,
        volume: volume,
        power: power,
        data: data,
        rf: rf,
      );
      expect(budgetsCsv, contains('P_gen=2.70 W (derived), P_load=1.83 W'));
      expect(budgetsCsv, contains('at 437.00 MHz, 1000.00 km'));

      final busCfg = BusSimulationConfig.forScenario(
        BusScenarioId.s02AttitudePdAndActuators,
      ).copyWith(durationSeconds: 3, zeroSensorNoise: true);
      final busRun = BusSimulator.run(
        busCfg,
        environment: FixtureEnvironmentProvider(),
      );
      final busCsv = BusExporter.telemetryToCsv(busRun);
      expect(busCsv, contains('# output_step_s=1.00'));
      expect(busCsv, contains('# attitude_substep_s=0.1000'));
      // Verify integer-valued floats like 0.0 s, 10.0 deg, 7.2 V always emit fixed decimals
      expect(busCsv, contains(',0.0,'));
      expect(busCsv, contains(',7.20,'));
    });
  });
}
