import 'package:flutter/services.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_models.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_parser.dart';

/// Loads bundled `optimizer/results/` assets into an [OptimizerBundle].
abstract final class OptimizerLoader {
  static const String assetPrefix = 'optimizer/results/';

  static Future<OptimizerBundle> loadBundled([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    final results = await Future.wait<String>(<Future<String>>[
      b.loadString('${assetPrefix}candidates_ranked.csv'),
      b.loadString('${assetPrefix}refined_ranked.csv'),
      b.loadString('${assetPrefix}baseline.json'),
      b.loadString('${assetPrefix}best.json'),
      b.loadString('${assetPrefix}baseline_target_gaps.csv'),
      b.loadString('${assetPrefix}best_target_gaps.csv'),
      b.loadString('${assetPrefix}baseline_ist_contacts.csv'),
      b.loadString('${assetPrefix}best_ist_contacts.csv'),
      b.loadString('${assetPrefix}settings.json'),
      b.loadString('${assetPrefix}pakistan_boundary.json'),
      b.loadString('${assetPrefix}sensitivity.csv'),
    ]);

    return OptimizerBundle(
      coarseCandidates: OptimizerParser.parseCandidatesCsv(results[0]),
      refinedCandidates: OptimizerParser.parseCandidatesCsv(results[1]),
      baseline: OptimizerParser.parseSummaryJson(results[2]),
      best: OptimizerParser.parseSummaryJson(results[3]),
      baselineTargetGaps: OptimizerParser.parseTargetGapsCsv(results[4]),
      bestTargetGaps: OptimizerParser.parseTargetGapsCsv(results[5]),
      baselineIstContacts: OptimizerParser.parseIstContactsCsv(results[6]),
      bestIstContacts: OptimizerParser.parseIstContactsCsv(results[7]),
      settings: OptimizerParser.parseSettingsJson(results[8]),
      boundary: OptimizerParser.parseBoundaryJson(results[9]),
      sensitivityRows: OptimizerParser.parseSensitivityCsv(results[10]),
      sourceLabel: 'Bundled optimizer/results/',
    );
  }
}
