import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/main.dart';

void main() {
  testWidgets('Spacecraft tab renders interactive architecture, ICD, DIF-01..08, and Issue Register', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 6400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: OrbitalDashboardApp()));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    await tester.tap(find.byKey(const Key('tab-spacecraft')));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(
      find.text('FUNCTIONAL ARCHITECTURE DIAGRAM (L02 s11)'),
      findsOneWidget,
    );
    expect(find.text('PHYSICAL ICD (L02 s21)'), findsOneWidget);
    expect(
      find.text('DIGITAL INTERFACES DIF-01..08 (L02 s22)'),
      findsOneWidget,
    );
    expect(find.textContaining('ISSUE REGISTER ('), findsOneWidget);

    // Click Camera block in the interactive architecture diagram
    await tester.tap(find.byKey(const Key('arch-block-camera')));
    await tester.pump();
    expect(
      find.text('Camera (Active Subsystem)'),
      findsOneWidget,
    );
    expect(find.textContaining('C3D ×1: XCAM C3D Optical Payload'), findsOneWidget);
    expect(find.textContaining('C11 ×0: MVP Aerospace KissCAM V2.0'), findsOneWidget);

    // Verify DIF-01..08 and seeded + auto-generated issues are visible
    expect(find.text('DIF-01'), findsOneWidget);
    expect(find.text('DIF-08'), findsOneWidget);
    expect(find.text('ISS-01'), findsOneWidget);
    expect(find.text('TEST-ISS-01'), findsOneWidget);
  });
}
