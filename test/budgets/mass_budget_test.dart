import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/budgets/mass_budget.dart';
import 'package:orbital_simulation_dashboard/export/spacecraft_exporter.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

void main() {
  group('Mass Budget & BOM Export (Milestone 2)', () {
    late SpacecraftConfig baseline;

    setUp(() async {
      baseline = await ComponentLibraryLoader.loadL02FixtureFromDirectory(
        'assets/components',
      );
    });

    test('baseline matches 1193.5 g known mass, -23.5 g deficit, and incomplete status', () {
      final res = MassBudgetCalculator.compute(baseline);

      expect(
        res.knownMassG,
        closeTo(
          SpacecraftConstants.benchmarkKnownMassG,
          SpacecraftConstants.massCheckToleranceG,
        ),
      );
      expect(res.remainingBeforeReserveG, closeTo(106.5, 0.1));
      expect(res.reserveAdjustedBalanceG, closeTo(-23.5, 0.1));
      expect(res.isDeficit, isTrue);
      expect(res.isIncomplete, isTrue);
      expect(res.unresolvedComponentIds, contains('C08'));
      expect(res.statusLabel, 'INCOMPLETE + DEFICIT');

      // C03 battery must not double-count mass
      final c03Line =
          res.lineItems.firstWhere((item) => item.componentId == 'C03');
      expect(c03Line.includedInParent, isTrue);
      expect(c03Line.totalMassG, 0.0);
    });

    test('changing reaction wheel quantity 3 -> 0 or 4 shifts mass by 60 g/wheel and reset restores 3', () {
      final zeroWheels = baseline.withComponentQuantity('C06', 0);
      final res0 = MassBudgetCalculator.compute(zeroWheels);
      expect(res0.knownMassG, closeTo(1193.5 - 180.0, 0.01));
      expect(zeroWheels.byId('C06')!.instanceIds, isEmpty);

      final fourWheels = baseline.withComponentQuantity('C06', 4);
      final res4 = MassBudgetCalculator.compute(fourWheels);
      expect(res4.knownMassG, closeTo(1193.5 + 60.0, 0.01));
      expect(
        fourWheels.byId('C06')!.instanceIds,
        ['C06-1', 'C06-2', 'C06-3', 'C06-4'],
      );

      final reset = fourWheels.resetToDefaults();
      final resReset = MassBudgetCalculator.compute(reset);
      expect(reset.byId('C06')!.quantity, 3);
      expect(resReset.knownMassG, closeTo(1193.5, 0.01));
    });

    test('BOM CSV and Config JSON export units, statuses, and deficit warnings', () {
      final res = MassBudgetCalculator.compute(baseline);
      final csv = SpacecraftExporter.bomToCsv(baseline, res);

      expect(csv, contains('# status=INCOMPLETE + DEFICIT'));
      expect(csv, contains('# known_mass_g=1193.5'));
      expect(csv, contains('# reserve_adjusted_balance_g=-23.5'));
      expect(csv, contains('# unresolved_components=C08'));
      expect(csv, contains('unit_mass_g,total_mass_g'));
      expect(csv, contains('C03,Integrated 2S battery (child of C02),EPS,1,C03-1,C02,included_in_parent,0.00_parent'));

      final jsonMap = jsonDecode(SpacecraftExporter.configToJson(baseline, res))
          as Map<String, dynamic>;
      expect(
        (jsonMap['mass_budget_summary'] as Map<String, dynamic>)['status'],
        'INCOMPLETE + DEFICIT',
      );
      expect((jsonMap['components'] as List<dynamic>).length, 12);
    });
  });
}
