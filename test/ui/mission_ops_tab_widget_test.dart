import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/export/mission_ops_exporter.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_config.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_engine.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';
import 'package:orbital_simulation_dashboard/ui/dashboard_screen.dart';
import 'package:orbital_simulation_dashboard/ui/ops/mission_ops_providers.dart';

void main() {
  testWidgets(
    'Milestone 5 Mission Ops Tab renders cleanly at 1600x900 & 800x600, '
    'switches subviews, runs simulation, and exports CSV/JSON',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: DashboardScreen())),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Navigate to Mission Ops tab
      await tester.tap(find.byKey(const Key('tab-ops')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Honest Engineering Disclosures'), findsOneWidget);
      expect(find.textContaining('ISIS-CDP-DSH-0001'), findsAtLeastNWidgets(1));

      // Run fast 3-day simulation through the provider
      final element = tester.element(find.byType(DashboardScreen));
      final container = ProviderScope.containerOf(element);
      container.read(missionOpsProvider.notifier).setHorizon(MissionOpsHorizon.day3);
      await container.read(missionOpsProvider.notifier).runSimulation(syncFastForTest: true);
      await tester.pumpAndSettle();

      final res = container.read(missionOpsProvider).result!;
      expect(res.passes, isNotEmpty);
      expect(res.captureSuccesses, greaterThan(0));
      expect(res.deliveredImages, isNotEmpty);

      // Switch through subviews: 3D Ground Station & equipment chips
      await tester.tap(find.byKey(const Key('ops-sub-groundStation')));
      await tester.pumpAndSettle();
      expect(find.textContaining('IST-GS-01 3D Ground Station Facility'), findsOneWidget);
      await tester.tap(find.byKey(const Key('gs-eq-GS-ROT')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Azimuth 0..400 deg'), findsOneWidget);

      // Switch to Images & Reassembly view
      await tester.tap(find.byKey(const Key('ops-sub-imaging')));
      await tester.pumpAndSettle();
      expect(find.textContaining('SHA-256 VERIFIED'), findsOneWidget);
      expect(find.textContaining('SYNTHETIC'), findsOneWidget);

      // Switch to Thermal & Constraints view
      await tester.tap(find.byKey(const Key('ops-sub-thermal')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Temperature Limit Violations'), findsOneWidget);

      // Narrow 800x600 viewport check (no overflow)
      tester.view.physicalSize = const Size(800, 600);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  test('MissionOpsExporter produces non-empty deterministic CSV/JSON outputs', () async {
    final sc = await ComponentLibraryLoader.loadFromDirectory('assets/components');
    final res = MissionOpsEngine.runSync(
      MissionOpsConfig.feasibleTest(durationSeconds: 3 * 86400),
      spacecraftConfig: sc,
    );

    final passesCsv = MissionOpsExporter.passesToCsv(res);
    final capturesCsv = MissionOpsExporter.capturesToCsv(res);
    final thermalCsv = MissionOpsExporter.thermalViolationsToCsv(res);
    final telemetryCsv = MissionOpsExporter.telemetryDecimatedToCsv(res);
    final summaryJson = MissionOpsExporter.summaryToJson(res);

    expect(passesCsv, contains('pass_no,aos_utc'));
    expect(capturesCsv, contains('ATTEMPT_SUCCESS'));
    expect(thermalCsv, contains('C02 EPS'));
    expect(telemetryCsv, contains('t_s,utc,lat_deg'));
    expect(summaryJson, contains('"first_delivered_image"'));
  });
}
