import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/main.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_providers.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

Future<void> _waitUntilRealAsyncDone(
  WidgetTester tester,
  bool Function() predicate,
) async {
  await tester.runAsync(() async {
    final sw = Stopwatch()..start();
    while (sw.elapsed < const Duration(seconds: 15)) {
      if (predicate()) break;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  });
  await tester.pump();
}

void main() {
  testWidgets(
    'Optimizer tab renders comparison, map, settings, sortable table and applies REF-2037',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(child: OrbitalDashboardApp()),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(OrbitalDashboardApp)),
      );
      await _waitUntilRealAsyncDone(
        tester,
        () => container.read(simulationProvider).hasValue,
      );
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // Switch to Optimizer tab and await real asset bundle I/O cleanly
      await tester.tap(find.byKey(const Key('tab-optimizer')));
      await tester.pump();
      await _waitUntilRealAsyncDone(
        tester,
        () => container.read(optimizerBundleProvider).hasValue,
      );
      await tester.pumpAndSettle(const Duration(seconds: 5));

      expect(
        find.text('Pakistan Optical Revisit Orbit Optimizer'),
        findsOneWidget,
      );
      expect(
        find.text('Baseline vs Optimized Comparison (L02 s07)'),
        findsOneWidget,
      );
      expect(find.text('Pakistan Optical Revisit Gap Map'), findsOneWidget);
      expect(
        find.text('Optimizer Settings & Assumptions (settings.json)'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Optimum is narrow; grid search, not proof of global optimum; assumptions marked ASSUMED',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('90 targets'), findsWidgets);
      expect(find.textContaining('80 targets'), findsWidgets);
      expect(
        find.text('Sensitivity & Robustness (sensitivity.csv • 30 rows)'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('sens-gate-best-btn')));
      await tester.pump();
      expect(
        find.text('Sensitivity & Robustness (sensitivity.csv • 15 rows)'),
        findsOneWidget,
      );
      expect(find.text('Ranked Candidates (40)'), findsOneWidget);
      expect(find.text('REF-2037'), findsWidgets);
      expect(find.textContaining('+27.30%'), findsOneWidget);

      // Switch ranked table from Refined (40) to Coarse (720)
      await tester.tap(find.byKey(const Key('view-coarse-btn')));
      await tester.pump();
      expect(find.text('Ranked Candidates (720)'), findsOneWidget);
      expect(find.text('CAND-683'), findsOneWidget);

      // Sort by Altitude
      await tester.tap(find.text('Alt (km)'));
      await tester.pump();

      // Apply Best (REF-2037) to simulator -> switches back to Orbit Simulation tab
      await tester.tap(find.byKey(const Key('apply-best-candidate-btn')));
      await tester.pump();
      await _waitUntilRealAsyncDone(
        tester,
        () =>
            container.read(simulationProvider).asData?.value.config.elements.altitudeKm ==
            670.0,
      );
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // Verify Orbit Editor updated with 670.00 km and 98.5000 deg
      expect(find.text('670.00'), findsWidgets);
      expect(find.text('98.5000'), findsWidgets);
    },
  );
}
