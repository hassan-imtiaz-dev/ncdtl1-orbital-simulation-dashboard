import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/export/simulation_exporter.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';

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
  });
}
