import 'dart:io';

import 'package:orbital_simulation_dashboard/bus/verification/vt_runner.dart';
import 'package:orbital_simulation_dashboard/export/bus_exporter.dart';

/// Generates Task 03 verification docs (`docs/parameters.md`, `docs/vt_matrix.md`)
/// and freezes deterministic submission telemetry CSVs, event logs, config JSON,
/// and VT matrix CSV into `docs/submission_task03/` (plus copies to `docs/submission/`
/// for notebook execution).
Future<void> main() async {
  // 1. Update docs/parameters.md & docs/vt_matrix.md
  final paramsMd = BusVtRunner.renderParametersMarkdown();
  await File('docs/parameters.md').writeAsString(paramsMd);

  final exec = BusVtRunner.executeAll(guiPassing: true);
  final vtMd = BusVtRunner.renderVtMatrixMarkdown(exec.vtRows, exec.scenarios);
  await File('docs/vt_matrix.md').writeAsString(vtMd);

  // 2. Write docs/submission_task03/ bundle
  const outDir = 'docs/submission_task03';
  await Directory(outDir).create(recursive: true);

  for (final s in exec.scenarios) {
    final prefix = s.scenarioId.toLowerCase().replaceAll('-', '');
    final telemCsv = BusExporter.telemetryToCsv(s.runResult);
    final evtCsv = BusExporter.eventLogToCsv(s.runResult.eventLog);
    await File('$outDir/${prefix}_telemetry.csv').writeAsString(telemCsv);
    await File('$outDir/${prefix}_events.csv').writeAsString(evtCsv);

    if (s.scenarioId == 'SCN-01') {
      final cfgJson = BusExporter.configToJson(
        config: s.config,
        run: s.runResult,
      );
      await File('$outDir/bus_config.json').writeAsString(cfgJson);
    }
  }

  final vtCsv = BusExporter.vtResultsToCsv(
    exec.vtRows.map((r) => r.toExportMap()).toList(),
  );
  await File('$outDir/vt_results.csv').writeAsString(vtCsv);

  await File('$outDir/parameters.md').writeAsString(paramsMd);
  await File('$outDir/vt_matrix.md').writeAsString(vtMd);
  await File('docs/bus_model_equations.md').copy('$outDir/bus_model_equations.md');
  await File('docs/issue_register.csv').copy('$outDir/issue_register.csv');

  stdout.writeln(
    'Generated docs/parameters.md, docs/vt_matrix.md, and $outDir/ telemetry & config exports.',
  );
}
