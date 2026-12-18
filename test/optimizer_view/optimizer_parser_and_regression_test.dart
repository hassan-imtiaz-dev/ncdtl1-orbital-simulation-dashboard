import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_models.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_parser.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';

void main() {
  group('Optimizer parser & custom overlay', () {
    test('parses real optimizer/results CSV & JSON artifacts accurately', () {
      final coarseCsv =
          File('optimizer/results/candidates_ranked.csv').readAsStringSync();
      final refinedCsv =
          File('optimizer/results/refined_ranked.csv').readAsStringSync();
      final baselineJson =
          File('optimizer/results/baseline.json').readAsStringSync();
      final bestJson = File('optimizer/results/best.json').readAsStringSync();
      final baselineGapsCsv =
          File('optimizer/results/baseline_target_gaps.csv').readAsStringSync();
      final bestGapsCsv =
          File('optimizer/results/best_target_gaps.csv').readAsStringSync();
      final baselineContactsCsv =
          File('optimizer/results/baseline_ist_contacts.csv').readAsStringSync();
      final bestContactsCsv =
          File('optimizer/results/best_ist_contacts.csv').readAsStringSync();
      final settingsJson =
          File('optimizer/results/settings.json').readAsStringSync();
      final boundaryJson =
          File('optimizer/results/pakistan_boundary.json').readAsStringSync();
      final sensitivityCsv =
          File('optimizer/results/sensitivity.csv').readAsStringSync();

      final coarse = OptimizerParser.parseCandidatesCsv(coarseCsv);
      final refined = OptimizerParser.parseCandidatesCsv(refinedCsv);
      final baseline = OptimizerParser.parseSummaryJson(baselineJson);
      final best = OptimizerParser.parseSummaryJson(bestJson);
      final baseGaps = OptimizerParser.parseTargetGapsCsv(baselineGapsCsv);
      final bestGaps = OptimizerParser.parseTargetGapsCsv(bestGapsCsv);
      final baseContacts =
          OptimizerParser.parseIstContactsCsv(baselineContactsCsv);
      final bestContacts = OptimizerParser.parseIstContactsCsv(bestContactsCsv);
      final settings = OptimizerParser.parseSettingsJson(settingsJson);
      final boundary = OptimizerParser.parseBoundaryJson(boundaryJson);
      final sensitivity = OptimizerParser.parseSensitivityCsv(sensitivityCsv);

      expect(coarse.length, 720);
      expect(refined.length, 40);
      expect(baseline.candidateId, 'BASELINE-T01');
      expect(best.candidateId, 'REF-2037');
      expect(baseGaps.length, 90);
      expect(bestGaps.length, 90);
      expect(baseContacts.length, baseline.istPassCount);
      expect(bestContacts.length, best.istPassCount);
      expect(settings.povTargetCount, 90);
      expect(settings.defactoTargetCount, 80);
      expect(boundary.rings, isNotEmpty);
      expect(sensitivity.length, 60);

      final bundle = OptimizerBundle(
        coarseCandidates: coarse,
        refinedCandidates: refined,
        baseline: baseline,
        best: best,
        baselineTargetGaps: baseGaps,
        bestTargetGaps: bestGaps,
        baselineIstContacts: baseContacts,
        bestIstContacts: bestContacts,
        settings: settings,
        boundary: boundary,
        sensitivityRows: sensitivity,
        sourceLabel: 'test',
      );

      final overridden = OptimizerParser.applyCustomFiles(bundle, {
        'custom_best.json': bestJson.replaceAll('"REF-2037"', '"CUSTOM-BEST"'),
      });
      expect(overridden.best.candidateId, 'CUSTOM-BEST');
      expect(overridden.customLoadedFiles, ['custom_best.json']);
    });
  });

  group('Task 01 vs Python optimizer IST pass regression', () {
    void verifyPassParity({
      required String label,
      required OrbitalElements elements,
      required List<PythonIstContact> pythonContacts,
    }) {
      final config = SimulationConfig.baseline().copyWith(elements: elements);
      final simState = SimulationEngine.run(config);

      // Compare all complete passes inside the 24h Task 01 window (86,400 s)
      final dartPasses = simState.passes
          .where((p) => !p.truncatedAtStart && !p.truncatedAtEnd)
          .toList();
      final pyPassesDay1 = pythonContacts
          .where(
            (p) =>
                p.aosOffsetS >= 0.0 &&
                p.losOffsetS <= config.durationSeconds &&
                !p.truncatedStart &&
                !p.truncatedEnd,
          )
          .toList();

      expect(
        dartPasses.length,
        pyPassesDay1.length,
        reason: '$label pass count in 24h window mismatch',
      );

      var maxAosDiffS = 0.0;
      var maxLosDiffS = 0.0;
      var maxElDiffDeg = 0.0;

      for (var i = 0; i < dartPasses.length; i++) {
        final d = dartPasses[i];
        final p = pyPassesDay1[i];
        final aosDiff = (d.aosOffsetSeconds - p.aosOffsetS).abs();
        final losDiff = (d.losOffsetSeconds - p.losOffsetS).abs();
        final elDiff = (d.maxElevationDeg - p.maxElDeg).abs();
        maxAosDiffS = math.max(maxAosDiffS, aosDiff);
        maxLosDiffS = math.max(maxLosDiffS, losDiff);
        maxElDiffDeg = math.max(maxElDiffDeg, elDiff);

        expect(
          aosDiff,
          lessThanOrEqualTo(1.0),
          reason: '$label pass ${i + 1} AOS diff ${aosDiff.toStringAsFixed(3)} s > 1.0 s',
        );
        expect(
          losDiff,
          lessThanOrEqualTo(1.0),
          reason: '$label pass ${i + 1} LOS diff ${losDiff.toStringAsFixed(3)} s > 1.0 s',
        );
        expect(
          elDiff,
          lessThanOrEqualTo(0.05),
          reason: '$label pass ${i + 1} maxEl diff ${elDiff.toStringAsFixed(4)} deg > 0.05 deg',
        );
      }

      // ignore: avoid_print
      print(
        '[REGRESSION $label] passes=${dartPasses.length} | '
        'max_AOS_diff=${maxAosDiffS.toStringAsFixed(4)} s | '
        'max_LOS_diff=${maxLosDiffS.toStringAsFixed(4)} s | '
        'max_EL_diff=${maxElDiffDeg.toStringAsFixed(5)} deg',
      );
    }

    test('baseline T01 engine matches baseline_ist_contacts.csv', () {
      final baseline = OptimizerParser.parseSummaryJson(
        File('optimizer/results/baseline.json').readAsStringSync(),
      );
      final baseContacts = OptimizerParser.parseIstContactsCsv(
        File('optimizer/results/baseline_ist_contacts.csv').readAsStringSync(),
      );
      verifyPassParity(
        label: baseline.candidateId,
        elements: baseline.toOrbitalElements(OrbitalElements.baseline()),
        pythonContacts: baseContacts,
      );
    });

    test('best candidate REF-2037 T01 engine matches best_ist_contacts.csv', () {
      final best = OptimizerParser.parseSummaryJson(
        File('optimizer/results/best.json').readAsStringSync(),
      );
      final bestContacts = OptimizerParser.parseIstContactsCsv(
        File('optimizer/results/best_ist_contacts.csv').readAsStringSync(),
      );
      verifyPassParity(
        label: best.candidateId,
        elements: best.toOrbitalElements(OrbitalElements.baseline()),
        pythonContacts: bestContacts,
      );
    });
  });
}
