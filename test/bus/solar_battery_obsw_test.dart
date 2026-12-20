import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/battery_model.dart';
import 'package:orbital_simulation_dashboard/bus/models/solar_model.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/command_handler.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/event_log.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/guards.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:vector_math/vector_math_64.dart';

void main() {
  group('Task 03 Milestone 2: Solar, Battery, OBSW Guards (EPS-001..004 & FSW)', () {
    test('bus_parameters enforces V/A/D/TBD tags and keeps unknown values null', () {
      expect(BusParameters.catalog.length, greaterThanOrEqualTo(30));
      final tbdEntries =
          BusParameters.catalog.where((p) => p.tag == ParameterTag.tbd).toList();
      expect(tbdEntries.length, greaterThanOrEqualTo(2));
      for (final p in tbdEntries) {
        expect(p.value, isNull, reason: '${p.id} is TBD and must stay null');
      }
      expect(BusParameters.batteryTempMinDegC, isNull);
      expect(BusParameters.batteryTempMaxDegC, isNull);
      expect(BusParameters.adcsTempMinDegC, isNull);
      expect(BusParameters.adcsTempMaxDegC, isNull);
      expect(BusParameters.defaultPointingFaultThresholdDeg, isNull);
    });

    test('EPS-001: +X face at 0 deg, 60 deg, and eclipse', () {
      // Sun along +X (0 deg)
      final out0 = SolarModel.evaluateBody(
        sunBodyUnit: Vector3(1.0, 0.0, 0.0),
        sunlit: true,
      );
      expect((out0.plusXPowerW - 2.46).abs() / 2.46, lessThanOrEqualTo(0.01));
      expect((out0.arrayPowerW - 2.46).abs() / 2.46, lessThanOrEqualTo(0.01));
      expect(out0.minusXPowerW, 0.0);
      expect(out0.plusYPowerW, 0.0);
      expect(out0.minusYPowerW, 0.0);

      // Sun rotated 60 deg from +X in XY -> cos(60) = 0.5 on +X => 1.23 W
      final cos60 = math.cos(math.pi / 3.0);
      final sin60 = math.sin(math.pi / 3.0);
      final out60 = SolarModel.evaluateBody(
        sunBodyUnit: Vector3(cos60, sin60, 0.0),
        sunlit: true,
      );
      expect((out60.plusXPowerW - 1.23).abs() / 1.23, lessThanOrEqualTo(0.01));

      // Eclipse -> exact 0 W
      final outEclipse = SolarModel.evaluateBody(
        sunBodyUnit: Vector3(1.0, 0.0, 0.0),
        sunlit: false,
      );
      expect(outEclipse.plusXPowerW, 0.0);
      expect(outEclipse.arrayPowerW, 0.0);
      expect(outEclipse.busPowerW, 0.0);

      debugPrint(
        '[EPS-001] 0deg=${out0.plusXPowerW.toStringAsFixed(4)} W, '
        '60deg=${out60.plusXPowerW.toStringAsFixed(4)} W, '
        'eclipse=${outEclipse.arrayPowerW.toStringAsFixed(4)} W',
      );
    });

    test('EPS-001b: s_B = [0.6, 0.8, 0] sunlight yields 1.476, 0, 1.968, 0; bus 3.0996 W', () {
      final out = SolarModel.evaluateBody(
        sunBodyUnit: Vector3(0.6, 0.8, 0.0),
        sunlit: true,
      );
      expect((out.plusXPowerW - 1.476).abs() / 1.476, lessThanOrEqualTo(0.01));
      expect(out.minusXPowerW, 0.0);
      expect((out.plusYPowerW - 1.968).abs() / 1.968, lessThanOrEqualTo(0.01));
      expect(out.minusYPowerW, 0.0);
      expect((out.arrayPowerW - 3.444).abs() / 3.444, lessThanOrEqualTo(0.01));
      expect((out.busPowerW - 3.0996).abs() / 3.0996, lessThanOrEqualTo(0.01));

      debugPrint(
        '[EPS-001b] faces=[${out.plusXPowerW.toStringAsFixed(3)}, '
        '${out.minusXPowerW.toStringAsFixed(1)}, '
        '${out.plusYPowerW.toStringAsFixed(3)}, '
        '${out.minusYPowerW.toStringAsFixed(1)}] W | '
        'array=${out.arrayPowerW.toStringAsFixed(4)} W | '
        'bus=${out.busPowerW.toStringAsFixed(4)} W',
      );
    });

    test('EPS-002: eclipse 2145.24 s withdrawal 1.2117 Wh -> E 16.7883 Wh, SOC 74.615%', () {
      final step = BatteryModel.step(
        currentEnergyWh: 18.0,
        solarArrayPowerW: 0.0,
        busGenPowerW: 0.0,
        loadPowerW: 1.83,
        dtSeconds: 2145.24,
      );
      final withdrawal = -step.deltaEnergyWh;
      final socDrop = step.socBeforePct - step.socAfterPct;

      expect((withdrawal - 1.2117).abs() / 1.2117, lessThanOrEqualTo(0.01));
      expect((step.energyAfterWh - 16.7883).abs() / 16.7883, lessThanOrEqualTo(0.01));
      expect((step.socAfterPct - 74.615).abs() / 74.615, lessThanOrEqualTo(0.01));
      expect((socDrop - 5.385).abs() / 5.385, lessThanOrEqualTo(0.01));
      expect(step.conservationResidualRatio, lessThanOrEqualTo(0.01));

      debugPrint(
        '[EPS-002] draw=${withdrawal.toStringAsFixed(4)} Wh | '
        'E=${step.energyAfterWh.toStringAsFixed(4)} Wh | '
        'SOC=${step.socAfterPct.toStringAsFixed(3)}% | '
        'drop=${socDrop.toStringAsFixed(3)} pp',
      );
    });

    test('EPS-002b & EPS-003: single 1 s eclipse & sunlit steps within 1e-6 Wh', () {
      final ecl = BatteryModel.step(
        currentEnergyWh: 18.0,
        solarArrayPowerW: 0.0,
        busGenPowerW: 0.0,
        loadPowerW: 1.83,
        dtSeconds: 1.0,
      );
      expect((ecl.energyAfterWh - 17.999435).abs(), lessThanOrEqualTo(1e-6));
      expect((ecl.socAfterPct - 79.99749).abs(), lessThanOrEqualTo(1e-4));

      final sun = BatteryModel.step(
        currentEnergyWh: 18.0,
        solarArrayPowerW: 3.444,
        busGenPowerW: 3.0996,
        loadPowerW: 1.83,
        dtSeconds: 1.0,
      );
      expect((sun.energyAfterWh - 18.0003174).abs(), lessThanOrEqualTo(1e-6));
      expect((sun.socAfterPct - 80.00141).abs(), lessThanOrEqualTo(1e-4));

      debugPrint(
        '[EPS-002b] E=${ecl.energyAfterWh.toStringAsFixed(6)} Wh, SOC=${ecl.socAfterPct.toStringAsFixed(5)}% | '
        '[EPS-003] E=${sun.energyAfterWh.toStringAsFixed(7)} Wh, SOC=${sun.socAfterPct.toStringAsFixed(5)}%',
      );
    });

    test('EPS-003b: orbit bus balance (2.64879 - 2.885788 = -0.237 Wh) is distinct from battery dE', () {
      const eGenOrbitBusWh = 2.7 * (58.862 / 60.0);
      const eDemandOrbitWh = 1.83 * (94.616 / 60.0);
      const netBusBalanceWh = eGenOrbitBusWh - eDemandOrbitWh;

      expect((eGenOrbitBusWh - 2.64879).abs() / 2.64879, lessThanOrEqualTo(0.01));
      expect((eDemandOrbitWh - 2.885788).abs() / 2.885788, lessThanOrEqualTo(0.01));
      expect((netBusBalanceWh - (-0.237)).abs() / 0.237, lessThanOrEqualTo(0.01));

      // Actual battery state change over sunlit + eclipse with eta_c = eta_d = 0.90
      final sunStep = BatteryModel.step(
        currentEnergyWh: 18.0,
        solarArrayPowerW: 2.7 / 0.9,
        busGenPowerW: 2.7,
        loadPowerW: 1.83,
        dtSeconds: 58.862 * 60.0,
      );
      final eclStep = BatteryModel.step(
        currentEnergyWh: sunStep.energyAfterWh,
        solarArrayPowerW: 0.0,
        busGenPowerW: 0.0,
        loadPowerW: 1.83,
        dtSeconds: (94.616 - 58.862) * 60.0,
      );
      final dEBattWh = eclStep.energyAfterWh - 18.0;
      expect(dEBattWh, lessThan(netBusBalanceWh));

      debugPrint(
        '[EPS-003b] busGen=${eGenOrbitBusWh.toStringAsFixed(5)} Wh, '
        'demand=${eDemandOrbitWh.toStringAsFixed(6)} Wh, '
        'busNet=${netBusBalanceWh.toStringAsFixed(6)} Wh != batt_dE=${dEBattWh.toStringAsFixed(6)} Wh',
      );
    });

    test('EPS-003c & EPS-003d: full/empty battery bounds, curtailment, unserved, conservation <= 1%', () {
      // Full battery: SOC stays 100%, curtailed energy recorded
      final full = BatteryModel.step(
        currentEnergyWh: 22.5,
        solarArrayPowerW: 3.444,
        busGenPowerW: 3.0996,
        loadPowerW: 1.83,
        dtSeconds: 10.0,
      );
      expect(full.socAfterPct, 100.0);
      expect(full.energyAfterWh, 22.5);
      expect(full.epsLossWh, closeTo(3.444 * 0.10 * 10.0 / 3600.0, 1e-9));
      expect(full.batteryLossWh, 0.0);
      expect(full.curtailedEnergyWh, greaterThan(0.0));
      expect(full.unservedEnergyWh, 0.0);
      expect(full.conservationResidualRatio, lessThanOrEqualTo(0.01));

      // Empty battery: SOC stays 0%, unserved energy recorded
      final empty = BatteryModel.step(
        currentEnergyWh: 0.0,
        solarArrayPowerW: 0.0,
        busGenPowerW: 0.0,
        loadPowerW: 1.83,
        dtSeconds: 10.0,
      );
      expect(empty.socAfterPct, 0.0);
      expect(empty.energyAfterWh, 0.0);
      expect(empty.epsLossWh, 0.0);
      expect(empty.batteryLossWh, 0.0);
      expect(empty.unservedEnergyWh, closeTo(1.83 * 10.0 / 3600.0, 1e-9));
      expect(empty.servedEnergyWh, 0.0);
      expect(empty.conservationResidualRatio, lessThanOrEqualTo(0.01));

      // Partial discharge hitting empty records explicit (1 - eta_d) * E0 loss + unserved
      final partialEmpty = BatteryModel.step(
        currentEnergyWh: 0.001,
        solarArrayPowerW: 0.0,
        busGenPowerW: 0.0,
        loadPowerW: 1.83,
        dtSeconds: 10.0,
      );
      expect(partialEmpty.energyAfterWh, 0.0);
      expect(partialEmpty.batteryLossWh, closeTo(0.001 * 0.10, 1e-9));
      expect(partialEmpty.servedEnergyWh, closeTo(0.001 * 0.90, 1e-9));
      expect(partialEmpty.unservedEnergyWh, greaterThan(0.0));
      expect(partialEmpty.conservationResidualRatio, lessThanOrEqualTo(0.01));

      // Near-full partial clamp still conserves array-side energy <= 1%
      final partialFull = BatteryModel.step(
        currentEnergyWh: 22.4999,
        solarArrayPowerW: 3.444,
        busGenPowerW: 3.0996,
        loadPowerW: 1.83,
        dtSeconds: 10.0,
      );
      expect(partialFull.socAfterPct, 100.0);
      expect(partialFull.curtailedEnergyWh, greaterThan(0.0));
      expect(partialFull.conservationResidualRatio, lessThanOrEqualTo(0.01));

      debugPrint(
        '[EPS-003c/d] fullCurt=${full.curtailedEnergyWh.toStringAsExponential(3)} Wh (res=${full.conservationResidualRatio.toStringAsExponential(2)}) | '
        'emptyUnserved=${empty.unservedEnergyWh.toStringAsExponential(3)} Wh (res=${empty.conservationResidualRatio.toStringAsExponential(2)})',
      );
    });

    test('EPS-004 / FSW: SAFE entry at 20%, recovery hysteresis at 29% vs 30%, and motor rail 6.3 V vs 6.4 V', () {
      final loads = BusLoadItem.defaultNominalTable();
      final epoch = DateTime.utc(2026, 11, 23);
      final log = ObswEventLog();

      // 1. SOC 20% in NOMINAL -> enter SAFE and inhibit nonessential loads
      final safeEnter = ObswGuards.evaluateStep(
        currentMode: ObswMode.nominal,
        socPct: 20.0,
        motorRailV: 7.2,
        wheelsRequestedEnabled: true,
        loads: loads,
        injectedPointingFault: false,
        pointingErrorDeg: 0.0,
      );
      expect(safeEnter.nextMode, ObswMode.safe);
      expect(safeEnter.enteredSafe, isTrue);
      expect(safeEnter.inhibitedLoadIds, contains('SCENARIO_NONESSENTIAL'));
      expect(safeEnter.totalActiveLoadW, closeTo(0.40, 1e-9));
      expect(safeEnter.wheelsPermitted, isFalse);

      // 2. SAFE, SOC 29%, recover command -> NACK, stay SAFE
      final nack29 = ObswCommandHandler.execute(
        command: const ObswCommand(
          commandId: 'CMD-01',
          type: ObswCommandType.recoverNominal,
        ),
        tSeconds: 100.0,
        timestampUtc: epoch.add(const Duration(seconds: 100)),
        currentMode: ObswMode.safe,
        socPct: 29.0,
        healthGood: true,
        motorRailV: 7.2,
        wheelsEnabled: false,
        loads: List<BusLoadItem>.from(loads),
        eventLog: log,
      );
      expect(nack29.accepted, isFalse);
      expect(nack29.resultingMode, ObswMode.safe);

      // 3. SAFE, SOC 30%, no command -> stay SAFE
      final staySafe30 = ObswGuards.evaluateStep(
        currentMode: ObswMode.safe,
        socPct: 30.0,
        motorRailV: 7.2,
        wheelsRequestedEnabled: false,
        loads: loads,
        injectedPointingFault: false,
        pointingErrorDeg: 0.0,
      );
      expect(staySafe30.nextMode, ObswMode.safe);
      expect(staySafe30.inhibitedLoadIds, contains('SCENARIO_NONESSENTIAL'));

      // 4. SAFE, SOC 30%, healthy, explicit recover command -> ACK, NOMINAL
      final ack30 = ObswCommandHandler.execute(
        command: const ObswCommand(
          commandId: 'CMD-02',
          type: ObswCommandType.recoverNominal,
        ),
        tSeconds: 200.0,
        timestampUtc: epoch.add(const Duration(seconds: 200)),
        currentMode: ObswMode.safe,
        socPct: 30.0,
        healthGood: true,
        motorRailV: 7.2,
        wheelsEnabled: false,
        loads: List<BusLoadItem>.from(loads),
        eventLog: log,
      );
      expect(ack30.accepted, isTrue);
      expect(ack30.resultingMode, ObswMode.nominal);

      // 5. Wheel motor rail 6.3 V (NACK) vs 6.4 V (ACK when healthy + NOMINAL, NACK if SAFE)
      final railLow = ObswCommandHandler.execute(
        command: const ObswCommand(
          commandId: 'CMD-03',
          type: ObswCommandType.enableWheels,
        ),
        tSeconds: 210.0,
        timestampUtc: epoch.add(const Duration(seconds: 210)),
        currentMode: ObswMode.nominal,
        socPct: 50.0,
        healthGood: true,
        motorRailV: 6.3,
        wheelsEnabled: false,
        loads: List<BusLoadItem>.from(loads),
        eventLog: log,
      );
      expect(railLow.accepted, isFalse);
      expect(railLow.resultingWheelsEnabled, isFalse);

      final railMinOk = ObswCommandHandler.execute(
        command: const ObswCommand(
          commandId: 'CMD-04',
          type: ObswCommandType.enableWheels,
        ),
        tSeconds: 220.0,
        timestampUtc: epoch.add(const Duration(seconds: 220)),
        currentMode: ObswMode.nominal,
        socPct: 50.0,
        healthGood: true,
        motorRailV: 6.4,
        wheelsEnabled: false,
        loads: List<BusLoadItem>.from(loads),
        eventLog: log,
      );
      expect(railMinOk.accepted, isTrue);
      expect(railMinOk.resultingWheelsEnabled, isTrue);

      final railMinBlockedBySafe = ObswCommandHandler.execute(
        command: const ObswCommand(
          commandId: 'CMD-05',
          type: ObswCommandType.enableWheels,
        ),
        tSeconds: 230.0,
        timestampUtc: epoch.add(const Duration(seconds: 230)),
        currentMode: ObswMode.safe,
        socPct: 50.0,
        healthGood: true,
        motorRailV: 6.4,
        wheelsEnabled: false,
        loads: List<BusLoadItem>.from(loads),
        eventLog: log,
      );
      expect(railMinBlockedBySafe.accepted, isFalse);
      expect(log.entries.length, 5);
    });
  });
}
