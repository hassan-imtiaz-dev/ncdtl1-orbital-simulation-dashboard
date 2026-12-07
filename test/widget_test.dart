import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/main.dart';

void main() {
  testWidgets('Dashboard renders NCDTL-1 simulation and key panels on desktop', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const ProviderScope(child: OrbitalDashboardApp()));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    expect(find.text('NCDTL-1 Orbital Simulation Dashboard'), findsOneWidget);
    expect(find.text('3D ORBITAL GLOBE'), findsOneWidget);
    expect(find.text('2D GROUND TRACK & TERMINATOR'), findsOneWidget);
    expect(find.text('SPACECRAFT TELEMETRY'), findsOneWidget);
    expect(find.text('ORBITAL ELEMENTS & TLE'), findsOneWidget);
  });

  testWidgets('Dashboard renders cleanly on narrow 800x600 viewport without overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const ProviderScope(child: OrbitalDashboardApp()));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    expect(find.text('NCDTL-1 Orbital Simulation Dashboard'), findsOneWidget);
    expect(find.text('3D ORBITAL GLOBE'), findsOneWidget);
  });
}
