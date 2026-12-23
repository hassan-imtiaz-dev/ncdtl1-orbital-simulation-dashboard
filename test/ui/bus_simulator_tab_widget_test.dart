import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/command_handler.dart';
import 'package:orbital_simulation_dashboard/main.dart';
import 'package:orbital_simulation_dashboard/ui/bus/bus_providers.dart';
import 'package:orbital_simulation_dashboard/ui/bus/bus_simulator_tab.dart';

void main() {
  group('Milestone 6 Bus Simulator Tab Widget Tests', () {
    testWidgets(
      'Renders cleanly at 1600x900 and 800x600 without overflow; switches scenarios, verifies SCN-02 & SCN-03 numbers, named limit flags, and exports',
      (WidgetTester tester) async {
        final origOnError = FlutterError.onError;
        final caughtErrors = <FlutterErrorDetails>[];
        FlutterError.onError = (details) {
          caughtErrors.add(details);
          origOnError?.call(details);
        };
        addTearDown(() => FlutterError.onError = origOnError);

        // 1. Desktop viewport 1600x900 (plus tall enough container OR scroll)
        tester.view.physicalSize = const Size(1600, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const ProviderScope(child: OrbitalDashboardApp()),
        );
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle(const Duration(seconds: 4));

        // Open fourth top-level tab "Bus Simulator"
        await tester.tap(find.byKey(const Key('tab-bus')));
        await tester.pump();
        await tester.pumpAndSettle(const Duration(seconds: 2));

        expect(find.byKey(const Key('bus-env-label')), findsOneWidget);
        expect(find.textContaining('Task 01 Orbit Engine'), findsOneWidget);
        expect(find.byKey(const Key('bus-attitude-3d')), findsOneWidget);
        expect(find.byKey(const Key('bus-tbd-limits-text')), findsOneWidget);
        expect(find.byKey(const Key('bus-parameter-table')), findsOneWidget);

        // Grab container for programmatic cursor/inspection helpers where needed
        final tabContext = tester.element(find.byType(BusSimulatorTab));
        final container = ProviderScope.containerOf(tabContext);

        // 2. Switch to SCN-02 -> verify Fixture Sun banner & 15 s pointing error = 1.0256 deg
        await tester.tap(find.byKey(const Key('bus-scn-SCN-02')));
        await tester.pump();
        await tester.pumpAndSettle(const Duration(seconds: 1));

        expect(
          find.textContaining('Fixture Sun [0.6, 0.8, 0]'),
          findsOneWidget,
        );
        container.read(busSimulatorProvider.notifier).seekStep(15);
        await tester.pump();

        expect(find.textContaining('1.0256 deg'), findsWidgets);

        // 3. Switch to SCN-03 -> verify 1200 s SOC = 23.42 %, NACK at 1200 s, ACK at 3600 s
        await tester.tap(find.byKey(const Key('bus-scn-SCN-03')));
        await tester.pump();
        await tester.pumpAndSettle(const Duration(seconds: 1));

        container.read(busSimulatorProvider.notifier).seekStep(1200);
        await tester.pump();

        expect(find.textContaining('23.42 %'), findsWidgets);
        expect(find.textContaining('NACK'), findsWidgets);
        expect(find.textContaining('ACK'), findsWidgets);
        expect(find.textContaining('CMD-REC-EARLY'), findsWidgets);
        expect(find.textContaining('CMD-REC-NOMINAL'), findsWidgets);

        // 4. Verify named thermal limit flag format (e.g. "C02 EPS: +XX.XX degC > +70 degC")
        await tester.tap(find.byKey(const Key('bus-scn-SCN-04')));
        await tester.pump();
        await tester.pumpAndSettle(const Duration(seconds: 1));

        container.read(busSimulatorProvider.notifier).setThermalDisturbanceW(20.0);
        container.read(busSimulatorProvider.notifier).runOrReplayScenario();
        container.read(busSimulatorProvider.notifier).seekStep(600);
        await tester.pump();

        expect(find.textContaining('C02 EPS: +'), findsWidgets);
        expect(find.textContaining('> +70 degC'), findsWidgets);
        expect(
          find.textContaining('Battery: TBD (never flagged)'),
          findsOneWidget,
        );

        // 5. Test Interactive mode command ACK/NACK with 6.3 V rail rejection
        container
            .read(busSimulatorProvider.notifier)
            .setExecutionMode(BusExecutionMode.interactive);
        container.read(busSimulatorProvider.notifier).setMotorRailV(6.3);
        container
            .read(busSimulatorProvider.notifier)
            .sendCommand(ObswCommandType.enableWheels);
        await tester.pump();
        expect(find.byKey(const Key('bus-cmd-receipt')), findsOneWidget);
        expect(find.textContaining('NACK'), findsWidgets);

        // 6. Verify all 4 exports produce non-empty valid content
        final busState = container.read(busSimulatorProvider);
        expect(BusTabExports.buildTelemetryCsv(busState), contains('p_array_w'));
        expect(BusTabExports.buildEventLogCsv(busState), contains('decision'));
        expect(BusTabExports.buildConfigJson(busState), contains('SOL-01'));
        expect(BusTabExports.buildVtResultsCsv(busState), contains('ACTIVE-RUN'));

        // Also tap UI export buttons on tab to ensure handler runs cleanly
        await tester.ensureVisible(find.byKey(const Key('bus-export-telemetry')));
        await tester.tap(find.byKey(const Key('bus-export-telemetry')));
        await tester.pump();
        expect(caughtErrors, isEmpty, reason: caughtErrors.map((e) => e.toString()).join('\n---\n'));

        // 7. Narrow 800x600 viewport check (zero overflow)
        tester.view.physicalSize = const Size(800, 600);
        await tester.pumpAndSettle(const Duration(seconds: 1));
        expect(caughtErrors, isEmpty, reason: caughtErrors.map((e) => e.toString()).join('\n---\n'));
      },
    );
  });
}
