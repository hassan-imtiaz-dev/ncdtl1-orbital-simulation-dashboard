import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/interfaces/architecture_model.dart';
import 'package:orbital_simulation_dashboard/interfaces/digital_contracts.dart';
import 'package:orbital_simulation_dashboard/interfaces/issue_register.dart';
import 'package:orbital_simulation_dashboard/interfaces/physical_icd.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_checks.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_layout.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';

void main() {
  group('Architecture, Physical ICD, DIF-01..08 & Issue Register (Milestone 5)', () {
    test('Functional architecture covers L02 s11 blocks and links', () {
      expect(FunctionalArchitectureCatalog.blocks.length, 8);
      final ids = FunctionalArchitectureCatalog.blocks.map((b) => b.id).toSet();
      expect(
        ids,
        equals(ArchitectureBlockId.values.toSet()),
      );
      expect(FunctionalArchitectureCatalog.links.length, greaterThanOrEqualTo(6));
    });

    test('Physical ICD L02 s21 items are all open with source and risk', () {
      expect(PhysicalIcdCatalog.items.length, 4);
      for (final item in PhysicalIcdCatalog.items) {
        expect(item.status, PhysicalIcdStatus.open);
        expect(item.source, isNotEmpty);
        expect(item.riskDetail, isNotEmpty);
        expect(item.question, isNotEmpty);
      }
    });

    test('DIF-01..08 contracts are valid and flagged PROVISIONAL - replace with D07', () {
      expect(DigitalContractCatalog.contracts.length, 8);
      final ids =
          DigitalContractCatalog.contracts.map((c) => c.id).toList();
      expect(ids, <String>[
        'DIF-01',
        'DIF-02',
        'DIF-03',
        'DIF-04',
        'DIF-05',
        'DIF-06',
        'DIF-07',
        'DIF-08',
      ]);

      for (final contract in DigitalContractCatalog.contracts) {
        expect(contract.status, 'PROVISIONAL - replace with D07');
        expect(
          () => DigitalContractValidator.validateContract(contract),
          returnsNormally,
        );
      }

      // Runtime payload validation succeeds for valid DIF-01 payload and rejects out-of-range
      final dif01 = DigitalContractCatalog.contracts.first;
      expect(
        () => DigitalContractValidator.validatePayload(
          dif01,
          <String, Object?>{
            'time_utc': '2026-11-23T00:00:00Z',
            'position_m': 6878137.0,
            'velocity_mps': 7612.6,
            'frame_tag': 'TEME',
          },
          declaredFrame: 'TEME / ITRS',
          declaredUnit: 'm',
        ),
        returnsNormally,
      );
      expect(
        () => DigitalContractValidator.validatePayload(
          dif01,
          <String, Object?>{
            'time_utc': '2026-11-23T00:00:00Z',
            'position_m': 100.0, // out of [6.4e6, 7.2e6]
            'velocity_mps': 7612.6,
            'frame_tag': 'TEME',
          },
        ),
        throwsA(isA<ContractValidationException>()),
      );
    });

    test('DigitalContractValidator rejects missing unit, frame, cadence, or valid range', () {
      DigitalContract makeBad({
        String unit = 'm',
        String frame = 'TEME',
        String cadence = '1 Hz',
        String range = '[0, 10]',
      }) =>
          DigitalContract(
            id: 'DIF-TEST',
            name: 'Test',
            producer: 'A',
            consumer: 'B',
            status: DigitalContractValidator.provisionalStatusLabel,
            notes: '',
            signals: <InterfaceSignal>[
              InterfaceSignal(
                name: 'sig',
                unit: unit,
                frame: frame,
                cadence: cadence,
                validRange: range,
              ),
            ],
          );

      expect(
        () => DigitalContractValidator.validateContract(makeBad(unit: '')),
        throwsA(isA<ContractValidationException>()),
      );
      expect(
        () => DigitalContractValidator.validateContract(makeBad(frame: '  ')),
        throwsA(isA<ContractValidationException>()),
      );
      expect(
        () => DigitalContractValidator.validateContract(makeBad(cadence: '')),
        throwsA(isA<ContractValidationException>()),
      );
      expect(
        () => DigitalContractValidator.validateContract(makeBad(range: '')),
        throwsA(isA<ContractValidationException>()),
      );
    });

    test('Issue register loads 33 seeded items (12 T02 + 10 T03 + 11 T04) and auto-generates fit and skipped-test issues', () async {
      final seeded =
          await IssueRegisterService.loadFromFile('docs/issue_register.csv');
      expect(seeded.length, 33);
      expect(seeded.any((i) => i.id == 'ISS-12'), isTrue);
      expect(seeded.any((i) => i.id == 'ISS-13'), isTrue);
      expect(seeded.any((i) => i.id == 'ISS-22'), isTrue);
      expect(seeded.any((i) => i.id == 'ISS-23'), isTrue);
      expect(seeded.any((i) => i.id == 'ISS-28'), isTrue);
      expect(seeded.any((i) => i.id == 'ISS-30'), isTrue);
      expect(seeded.any((i) => i.id == 'ISS-33'), isTrue);

      final cfg =
          await ComponentLibraryLoader.loadFromDirectory('assets/components');
      final placed = AssemblyLayoutBuilder.build(cfg);
      final fit = AssemblyFitChecker.evaluate(placed);
      expect(
        fit.overlaps.any((o) => o.instanceA == 'C3D-1' || o.instanceB == 'C3D-1'),
        isTrue,
      );

      final combined =
          IssueRegisterService.buildCombined(seeded: seeded, fit: fit);

      expect(combined.length, greaterThan(12));
      expect(combined.every((i) => !i.isClosed), isTrue);

      final allDesc = combined.map((i) => i.description).join('\n');
      expect(allDesc, contains('AABB overlap'));
      expect(allDesc, contains('Z-bay height conflict'));
      expect(allDesc, contains('1.0 mm radial margin'));
      expect(allDesc, contains('stowed +Z face is clear'));
      expect(allDesc, contains('Null-geometry placeholders'));
      expect(allDesc, contains('Skipped widget test'));

      debugPrint('\n=== MILESTONE 5 ISSUE REGISTER SUMMARY ===');
      debugPrint(
        'Seeded: ${seeded.length} | Auto-generated: ${combined.length - seeded.length} | Total Open: ${combined.length}',
      );
    });
  });
}
