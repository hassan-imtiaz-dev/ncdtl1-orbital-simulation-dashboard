import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';

void main() {
  group('Component Library & Schema Validation (Milestone 2)', () {
    test('L02 fixture loads all 12 component JSONs with valid schema, nulls, and unique instance IDs', () async {
      final config = await ComponentLibraryLoader.loadL02FixtureFromDirectory(
        'assets/components',
      );

      expect(config.components.length, 12);
      final ids = config.components.map((c) => c.componentId).toSet();
      expect(
        ids,
        equals(<String>{
          'C01',
          'C02',
          'C03',
          'C04',
          'C05',
          'C06',
          'C07',
          'C08',
          'C09',
          'C10',
          'C11',
          'AUX',
        }),
      );

      // Unique instance IDs across entire spacecraft
      final allInstances =
          config.components.expand((c) => c.instanceIds).toList();
      expect(allInstances.toSet().length, allInstances.length);

      // Unknowns stay null with explicit status (never 0)
      final c08 = config.byId('C08')!;
      expect(c08.massG.value, isNull);
      expect(c08.massG.status, DataStatus.unresolved);
      expect(c08.dimensionsMm.x, isNull);
      expect(c08.power.avgW, isNull);

      final c04 = config.byId('C04')!;
      expect(c04.quantity, 4);
      expect(c04.instanceIds, ['C04-1', 'C04-2', 'C04-3', 'C04-4']);
      expect(c04.dimensionsMm.z, isNull);
      expect(c04.dimensionsMm.status, DataStatus.unresolved);

      final c03 = config.byId('C03')!;
      expect(c03.parentId, 'C02');
      expect(c03.massG.includedInParent, isTrue);
      expect(c03.massG.value, isNull);

      final c05 = config.byId('C05')!;
      expect(c05.massG.value, 105.0);
      expect(c05.massG.status, DataStatus.derived);

      final c10 = config.byId('C10')!;
      expect(c10.massG.value, 90.0);
      expect(c10.massG.status, DataStatus.provisional);
    });

    test('Flight configuration adopts C3D (qty=1) with C11 kept at qty=0 and valid schema', () async {
      final flight =
          await ComponentLibraryLoader.loadFromDirectory('assets/components');
      expect(flight.components.length, 13);
      expect(flight.byId('C3D')!.quantity, 1);
      expect(flight.byId('C3D')!.massG.value, 85.0);
      expect(flight.byId('C11')!.quantity, 0);
      expect(flight.activeCamera?.componentId, 'C3D');
    });

    test('rejects unknown encoded as 0 and duplicate instance IDs', () async {
      final rawC08 = jsonDecode(
        await File('assets/components/C08.json').readAsString(),
      ) as Map<String, dynamic>;
      rawC08['mass_g'] = <String, dynamic>{
        'value': 0.0,
        'unit': 'g',
        'status': 'unresolved',
        'source': 'bad test fixture',
      };
      expect(
        () => ComponentLibraryLoader.parseAndValidate(rawC08),
        throwsA(isA<ComponentSchemaException>()),
      );

      final rawC01 = jsonDecode(
        await File('assets/components/C01.json').readAsString(),
      ) as Map<String, dynamic>;
      final rawC02 = jsonDecode(
        await File('assets/components/C02.json').readAsString(),
      ) as Map<String, dynamic>;
      rawC02['instance_ids'] = <String>['C01-1'];

      expect(
        () => ComponentLibraryLoader.validateLibrary(<Map<String, dynamic>>[
          rawC01,
          rawC02,
        ]),
        throwsA(isA<ComponentSchemaException>()),
      );
    });
  });
}
