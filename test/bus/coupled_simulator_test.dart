import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/pd_controller.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/bus/sim/bus_simulator.dart';
import 'package:orbital_simulation_dashboard/bus/sim/environment_provider.dart';
import 'package:orbital_simulation_dashboard/bus/sim/fault_injection.dart';
import 'package:orbital_simulation_dashboard/bus/sim/scenarios.dart';
import 'package:orbital_simulation_dashboard/bus/sim/telemetry_snapshot.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/export/bus_exporter.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';
import 'package:vector_math/vector_math_64.dart';

int _fnv1a32(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash ^= unit & 0xff;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash;
}

void main() {
  group('Milestone 5 Coupled BusSimulator, Scenarios 01-04, DTL, Exporters', () {
    test('Coupled 1 s sunlit & eclipse fixture steps + snapshotStream', () async {
      final baseCfg = BusSimulationConfig.forScenario(
        BusScenarioId.s02AttitudePdAndActuators,
      ).copyWith(
        durationSeconds: 1,
        targetMode: AttitudeTargetMode.fixedTarget,
        initialQuaternion: BusQuaternion.identity(),
        initialOmegaBodyRadS: Vector3.zero(),
        wheelsEnabled: false,
        zeroSensorNoise: true,
        includeActuatorPowerInLoad: false,
      );

      final streamed = <BusTelemetrySnapshot>[];
      final sub = BusSimulator.snapshotStream.listen(streamed.add);

      final sunlitEnv = FixtureEnvironmentProvider(
        sunUnitEci: Vector3(0.6, 0.8, 0.0),
        sunlit: true,
      );
      final sunlitRes = BusSimulator.run(
        baseCfg,
        environment: sunlitEnv,
        emitSnapshotsToStream: true,
      );

      await pumpEventQueue();
      await sub.cancel();

      expect(sunlitRes.snapshots.length, equals(2));
      expect(streamed.length, equals(2));

      final s1 = sunlitRes.snapshots[1];
      expect(s1.batteryEnergyWh, closeTo(18.0003174, 1e-6));
      expect(s1.batterySocPct, closeTo(80.00141, 1e-4));
      expect(s1.structureTempK, closeTo(293.1735, 1e-4));
      expect(s1.batteryTempK, closeTo(293.1525, 1e-4));
      expect(s1.quaternion.w, closeTo(1.0, 1e-12));
      expect(s1.quaternion.x, closeTo(0.0, 1e-12));
      expect(s1.quaternion.y, closeTo(0.0, 1e-12));
      expect(s1.quaternion.z, closeTo(0.0, 1e-12));

      final eclipseEnv = FixtureEnvironmentProvider(
        sunUnitEci: Vector3(0.6, 0.8, 0.0),
        sunlit: false,
      );
      final eclipseRes = BusSimulator.run(
        baseCfg,
        environment: eclipseEnv,
      );
      final e1 = eclipseRes.snapshots[1];
      expect(e1.batteryEnergyWh, closeTo(17.999435, 1e-6));

      debugPrint(
        '[COUPLED-1S] sunlit: E=${s1.batteryEnergyWh.toStringAsFixed(7)} Wh, '
        'SOC=${s1.batterySocPct.toStringAsFixed(5)}%, '
        'Ts=${s1.structureTempK.toStringAsFixed(4)} K, '
        'Tb=${s1.batteryTempK.toStringAsFixed(4)} K | '
        'eclipse: E=${e1.batteryEnergyWh.toStringAsFixed(7)} Wh',
      );
    });

    test('SCN-01 nominal 2 orbits (nadir start + identity acquisition option)', () {
      final orbitState = SimulationEngine.run(SimulationConfig.baseline());
      final env = OrbitEnvironmentProvider(orbitState);

      final cfgNadir = BusSimulationConfig.forScenario(
        BusScenarioId.s01NominalOrbit,
        startAtNadir: true,
      );
      final resNadir = BusSimulator.run(cfgNadir, environment: env);

      expect(resNadir.snapshots.length, equals(11401));
      expect(resNadir.conservationResidualRatio, lessThanOrEqualTo(0.01));

      var minTsDegC = double.infinity;
      var maxTsDegC = double.negativeInfinity;
      var minTbDegC = double.infinity;
      var maxTbDegC = double.negativeInfinity;
      var maxPointingErr = 0.0;
      var anySaturation = false;
      final modesSeen = <String>[];

      for (final s in resNadir.snapshots) {
        minTsDegC = math.min(minTsDegC, s.structureTempDegC);
        maxTsDegC = math.max(maxTsDegC, s.structureTempDegC);
        minTbDegC = math.min(minTbDegC, s.batteryTempDegC);
        maxTbDegC = math.max(maxTbDegC, s.batteryTempDegC);
        maxPointingErr = math.max(maxPointingErr, s.pointingErrorDeg);
        if (s.wheelSaturatedAxes.isNotEmpty) anySaturation = true;
        if (modesSeen.isEmpty || modesSeen.last != s.mode.label) {
          modesSeen.add(s.mode.label);
        }
      }

      expect(maxPointingErr, lessThan(1.0));
      expect(anySaturation, isFalse);
      expect(modesSeen, equals(<String>['NOMINAL']));

      final finalSnap = resNadir.snapshots.last;
      debugPrint(
        '[SCN-01 SUMMARY] samples=${resNadir.snapshots.length} | '
        'array=${resNadir.cumSolarArrayWh.toStringAsFixed(4)} Wh | '
        'bus=${resNadir.cumBusGenWh.toStringAsFixed(4)} Wh | '
        'load_demanded=${resNadir.cumDemandWh.toStringAsFixed(4)} Wh | '
        'load_served=${resNadir.cumServedWh.toStringAsFixed(4)} Wh | '
        'final_SOC=${finalSnap.batterySocPct.toStringAsFixed(3)}% | '
        'Ts=[${minTsDegC.toStringAsFixed(2)}, ${maxTsDegC.toStringAsFixed(2)}] degC | '
        'Tb=[${minTbDegC.toStringAsFixed(2)}, ${maxTbDegC.toStringAsFixed(2)}] degC | '
        'max_pointing_err=${maxPointingErr.toStringAsFixed(4)} deg | '
        'modes=${modesSeen.join(" -> ")} | '
        'residual=${(resNadir.conservationResidualRatio * 100.0).toStringAsFixed(4)}%',
      );

      // Identity acquisition option
      final cfgIdentity = BusSimulationConfig.forScenario(
        BusScenarioId.s01NominalOrbit,
        startAtNadir: false,
      ).copyWith(durationSeconds: 1000);
      final resIdentity = BusSimulator.run(cfgIdentity, environment: env);
      expect(resIdentity.snapshots.first.pointingErrorDeg, greaterThan(5.0));
      expect(resIdentity.snapshots.last.pointingErrorDeg, lessThan(1.0));
    });

    test('SCN-02 PD slew, external disturbance wheel saturation, and 6.3 V rail rejection', () {
      final env = FixtureEnvironmentProvider(
        sunUnitEci: Vector3(1.0, 0.0, 0.0),
        sunlit: true,
      );

      // 1) Nominal 10 deg Z-axis PD slew using same integrator as ADC-004
      final cfgSlew = BusSimulationConfig.forScenario(
        BusScenarioId.s02AttitudePdAndActuators,
      );
      final resSlew = BusSimulator.run(cfgSlew, environment: env);
      final err15 = resSlew.snapshots[15].pointingErrorDeg;
      final err60 = resSlew.snapshots[60].pointingErrorDeg;
      expect((err15 - 1.031).abs() / 1.031, lessThanOrEqualTo(0.03));
      expect(err60, lessThanOrEqualTo(1.0));

      // 2) Configurable constant external disturbance torque driving wheel saturation
      // and opposing clipped bus reaction torque.
      final cfgDisturb = cfgSlew.copyWith(
        durationSeconds: 20,
        initialQuaternion: BusQuaternion.identity(),
        constantExternalTorqueBodyNm: Vector3(0.0, 0.0, 0.00025),
      );
      final resDisturb = BusSimulator.run(cfgDisturb, environment: env);
      final satIndices = <int>[
        for (var i = 1; i < resDisturb.snapshots.length; i++)
          if (resDisturb.snapshots[i].wheelSaturatedAxes.isNotEmpty) i,
      ];
      expect(satIndices, isNotEmpty);
      for (final i in satIndices) {
        final prev = resDisturb.snapshots[i - 1];
        final s = resDisturb.snapshots[i];
        final actualDhZ = s.wheelMomentumNms.z - prev.wheelMomentumNms.z;
        expect(s.wheelSaturatedAxes, contains('Z'));
        expect(
          s.wheelMomentumNms.z.abs(),
          lessThanOrEqualTo(BusParameters.wheelMaxMomentumNms + 1e-12),
        );
        // Bus reaction torque must equal -actual(dh/dt), NOT unclipped PD command
        expect(s.busReactionTorqueNm.z, closeTo(-actualDhZ, 1e-12));
        expect(
          s.busReactionTorqueNm.z.abs(),
          lessThan(s.wheelCommandTorqueNm.z.abs()),
        );
      }

      // 3) 6.3 V motor rail injection rejects wheel actuation (0 reaction torque)
      final cfgLowRail = cfgSlew.copyWith(
        faultProfile: const BusFaultProfile(
          motorRailOverrideStartS: 0.0,
          motorRailOverrideEndS: 60.0,
          overriddenMotorRailV: 6.3,
        ),
      );
      final resLowRail = BusSimulator.run(cfgLowRail, environment: env);
      expect(resLowRail.snapshots[1].wheelRailRejected, isTrue);
      expect(resLowRail.snapshots[1].busReactionTorqueNm.length, closeTo(0.0, 1e-12));
      expect(resLowRail.snapshots[1].wheelPowerW, closeTo(0.0, 1e-12));
      // Without wheels, pointing error stays at initial 10 deg
      expect(resLowRail.snapshots[60].pointingErrorDeg, closeTo(10.0, 0.01));

      debugPrint(
        '[SCN-02] slew_15s=${err15.toStringAsFixed(4)} deg, slew_60s=${err60.toStringAsExponential(3)} deg | '
        'sat_events=${satIndices.length}, low_rail_err60=${resLowRail.snapshots[60].pointingErrorDeg.toStringAsFixed(3)} deg',
      );
    });

    test('SCN-03 fault injection (20% SOC -> SAFE shed, pointing fault, early NACK, >=30% recovery ACK)', () {
      // Sun [0.6, 0.8, 0] produces 3.0996 W bus vs 0.40 W SAFE essential load ->
      // +2.6996 W surplus charges battery from 20% (4.50 Wh) to >30% (6.75 Wh) well before t=3600 s.
      final env = FixtureEnvironmentProvider(
        sunUnitEci: Vector3(0.6, 0.8, 0.0),
        sunlit: true,
      );
      final cfg = BusSimulationConfig.forScenario(
        BusScenarioId.s03FaultAndRecovery,
      );
      final res = BusSimulator.run(cfg, environment: env);

      // Step 61 (after tStart=60 s step): injected SOC 20% -> SAFE + nonessential load shed (only 0.40 W OBC served)
      final s60 = res.snapshots[61];
      expect(s60.mode, equals(ObswMode.safe));
      expect(s60.servedLoadW, closeTo(BusParameters.obcC05NominalPowerW, 1e-6));
      expect(s60.inhibitedLoadIds, isNotEmpty);

      // Pointing fault active in [300, 600] s
      expect(res.snapshots[301].pointingFaultFlagged, isTrue);
      expect(res.snapshots[301].healthGood, isFalse);

      // Early recovery attempt at t=1200 s must be NACKed (SOC < 30%)
      final earlyNacks = res.eventLog
          .where((e) => e.commandId == 'CMD-REC-EARLY')
          .toList();
      expect(earlyNacks, hasLength(1));
      expect(earlyNacks.single.kind.label, equals('NACK'));
      expect(res.snapshots[1201].mode, equals(ObswMode.safe));

      // Final recovery at t=3600 s (SOC >= 30%, pointing fault cleared) -> ACK + NOMINAL
      final finalAcks = res.eventLog
          .where((e) => e.commandId == 'CMD-REC-NOMINAL')
          .toList();
      expect(finalAcks, hasLength(1));
      expect(finalAcks.single.kind.label, equals('ACK'));
      expect(res.snapshots[3601].mode, equals(ObswMode.nominal));
      expect(res.snapshots[3601].servedLoadW, closeTo(BusParameters.nominalTotalLoadW, 1e-6));

      debugPrint(
        '[SCN-03] SAFE load=${s60.servedLoadW.toStringAsFixed(2)} W | '
        'early_cmd=${earlyNacks.single.kind.label} (${earlyNacks.single.reason}) | '
        'final_cmd=${finalAcks.single.kind.label} -> ${res.snapshots[3601].mode.label} '
        '(SOC=${res.snapshots[3601].batterySocPct.toStringAsFixed(2)}%)',
      );
    });

    test('SCN-04 thermal disturbance (+2 W 600 s) & DTL byte-identical CSV + seed isolation', () {
      final env = FixtureEnvironmentProvider(
        sunUnitEci: Vector3(0.6, 0.8, 0.0),
        sunlit: true,
      );
      final cfgA = BusSimulationConfig.forScenario(
        BusScenarioId.s04ThermalAndReplay,
        seed: 20261216,
      ).copyWith(targetMode: AttitudeTargetMode.fixedTarget, startAtNadir: false);
      final cfgB = BusSimulationConfig.forScenario(
        BusScenarioId.s04ThermalAndReplay,
        seed: 20261216,
      ).copyWith(targetMode: AttitudeTargetMode.fixedTarget, startAtNadir: false);
      final cfgNoDisturb = cfgA.copyWith(
        faultProfile: const BusFaultProfile.none(),
      );
      final cfgOtherSeed = cfgA.copyWith(seed: 987654);

      final runA = BusSimulator.run(cfgA, environment: env);
      final runB = BusSimulator.run(cfgB, environment: env);
      final runNoDisturb = BusSimulator.run(cfgNoDisturb, environment: env);
      final runOtherSeed = BusSimulator.run(cfgOtherSeed, environment: env);

      // Verify +2 W disturbance active on 0..599 and off at >=600
      expect(runA.snapshots[1].qDisturbanceW, closeTo(2.0, 1e-9));
      expect(runA.snapshots[600].qDisturbanceW, closeTo(2.0, 1e-9));
      expect(runA.snapshots[601].qDisturbanceW, closeTo(0.0, 1e-9));
      expect(
        runA.snapshots[600].structureTempK,
        greaterThan(runNoDisturb.snapshots[600].structureTempK + 5.0),
      );

      // DTL: same seed -> byte-identical CSV and identical FNV-1a digest
      final csvA = BusExporter.telemetryToCsv(runA);
      final csvB = BusExporter.telemetryToCsv(runB);
      expect(csvA, equals(csvB));
      expect(_fnv1a32(csvA), equals(_fnv1a32(csvB)));

      // Different seed -> changes ONLY noise-dependent gyro_meas_* columns;
      // all physics/EPS/thermal/true attitude columns stay identical.
      final csvOther = BusExporter.telemetryToCsv(runOtherSeed);
      expect(csvOther, isNot(equals(csvA)));

      final linesA = const LineSplitter()
          .convert(csvA)
          .where((l) => l.isNotEmpty && !l.startsWith('#'))
          .toList();
      final linesOther = const LineSplitter()
          .convert(csvOther)
          .where((l) => l.isNotEmpty && !l.startsWith('#'))
          .toList();
      expect(linesA.length, equals(linesOther.length));

      final headers = linesA.first.split(',');
      final noiseCols = <int>{
        headers.indexOf('gyro_meas_x_rad_s'),
        headers.indexOf('gyro_meas_y_rad_s'),
        headers.indexOf('gyro_meas_z_rad_s'),
      };
      expect(noiseCols.every((idx) => idx >= 0), isTrue);

      var noiseColsChanged = 0;
      for (var r = 1; r < linesA.length; r++) {
        final colsA = linesA[r].split(',');
        final colsO = linesOther[r].split(',');
        expect(colsA.length, equals(colsO.length));
        for (var c = 0; c < colsA.length; c++) {
          if (noiseCols.contains(c)) {
            if (colsA[c] != colsO[c]) noiseColsChanged++;
          } else {
            expect(
              colsO[c],
              equals(colsA[c]),
              reason: 'Column ${headers[c]} changed across seeds at row $r',
            );
          }
        }
      }
      expect(noiseColsChanged, greaterThan(0));

      debugPrint(
        '[SCN-04 / DTL] Ts_600s_disturb=${runA.snapshots[600].structureTempDegC.toStringAsFixed(2)} degC vs '
        'nominal=${runNoDisturb.snapshots[600].structureTempDegC.toStringAsFixed(2)} degC | '
        'FNV1a=0x${_fnv1a32(csvA).toRadixString(16)} | noise_cell_diffs=$noiseColsChanged',
      );
    });

    test('BusExporter formats CSV/JSON with units, tags, event log, and VT results', () {
      final env = FixtureEnvironmentProvider(
        sunUnitEci: Vector3(0.6, 0.8, 0.0),
        sunlit: true,
      );
      final cfg = BusSimulationConfig.forScenario(
        BusScenarioId.s03FaultAndRecovery,
      ).copyWith(durationSeconds: 120);
      final run = BusSimulator.run(cfg, environment: env);

      final telemCsv = BusExporter.telemetryToCsv(run);
      final telemLines = const LineSplitter().convert(telemCsv);
      final header = telemLines.firstWhere((l) => l.startsWith('step,t_s,'));
      expect(header, contains('utc,mode,eclipse,'));
      expect(header, contains('p_plus_x_w,p_minus_x_w,p_plus_y_w,p_minus_y_w'));
      expect(header, contains('e_batt_wh,soc_pct,'));
      expect(header, contains('ts_degC,tb_degC,'));
      expect(header, contains('pointing_error_deg,motor_rail_v'));

      final dataRows = telemLines.where((l) => !l.startsWith('#')).toList();
      expect(dataRows.length, equals(122)); // 1 header + 121 snapshots

      final evtCsv = BusExporter.eventLogToCsv(run.eventLog);
      expect(evtCsv, contains('t_s,utc,mode,command_id,decision,reason,inhibited_loads'));
      expect(evtCsv, contains('FAULT-INJ-SOC'));

      final cfgJsonStr = BusExporter.configToJson(config: cfg, run: run);
      final cfgJson = jsonDecode(cfgJsonStr) as Map<String, dynamic>;
      expect(cfgJson['scenario_id'], equals('SCN-03'));
      final params = cfgJson['parameters'] as List<dynamic>;
      expect(params.length, equals(BusParameters.catalog.length));

      final vtCsv = BusExporter.vtResultsToCsv(const <Map<String, String>>[
        <String, String>{
          'vt_id': 'COUPLED-1S',
          'condition': 'Sun [0.6,0.8,0], 1 s',
          'expected': '18.0003174 Wh',
          'actual': '18.0003174 Wh',
          'error': '0.0',
          'tolerance': '1e-6 Wh',
          'status': 'PASS',
        },
      ]);
      expect(vtCsv, contains('vt_id,condition,expected,actual,error,tolerance,status'));
      expect(vtCsv, contains('COUPLED-1S'));
    });
  });
}
