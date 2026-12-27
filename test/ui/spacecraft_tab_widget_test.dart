import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/main.dart';

void main() {
  testWidgets('Spacecraft tab updates mass/volume on reaction wheel qty change and resets cleanly', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: OrbitalDashboardApp()));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle(const Duration(seconds: 5));

    // Switch to Spacecraft tab
    await tester.tap(find.byKey(const Key('tab-spacecraft')));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Default flight configuration adopts XCAM C3D (-98.5 g mass balance)
    expect(find.text('MASS BUDGET (L02 s23-s24)'), findsOneWidget);
    expect(find.text('VOLUME BUDGET (1U ENVELOPE)'), findsOneWidget);
    expect(find.text('POWER & ENERGY BALANCE (L02 s25)'), findsOneWidget);
    expect(find.text('DATA & DOWNLINK BUDGET (L02 s26)'), findsOneWidget);
    expect(find.text('RF LINK BUDGET (L02 s27)'), findsOneWidget);

    expect(find.text('1268.5 g'), findsOneWidget);
    expect(find.text('-98.5 g'), findsOneWidget);
    expect(find.text('1310720 B'), findsOneWidget);

    // Switch to named L02 Fixture (C11) -> restores 1193.5 g / -23.5 g / 1228800 B
    await tester.tap(find.byKey(const Key('preset-l02-fixture')));
    await tester.pump();
    expect(find.text('1193.5 g'), findsOneWidget);
    expect(find.text('-23.5 g'), findsOneWidget);
    expect(find.text('1228800 B'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('wheel-qty-text'))).data, '3');

    // Increment reaction wheels 3 -> 4 (+60 g => 1253.5 g)
    await tester.tap(find.byKey(const Key('wheel-inc')));
    await tester.pump();
    expect(find.text('1253.5 g'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('wheel-qty-text'))).data, '4');

    // Decrement reaction wheels 4 -> 2 (-120 g => 1133.5 g)
    await tester.tap(find.byKey(const Key('wheel-dec')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('wheel-dec')));
    await tester.pump();
    expect(find.text('1133.5 g'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('wheel-qty-text'))).data, '2');

    // Reset to defaults restores Flight Config (C3D, 3 wheels, 1268.5 g)
    await tester.tap(find.byKey(const Key('reset-spacecraft-btn')));
    await tester.pump();
    expect(find.text('1268.5 g'), findsOneWidget);
    expect(find.text('-98.5 g'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('wheel-qty-text'))).data, '3');
  });
}
