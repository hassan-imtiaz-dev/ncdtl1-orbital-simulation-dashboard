import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/thermal_model.dart';
import 'package:vector_math/vector_math_64.dart';

void main() {
  group('Task 03 Milestone 3: Two-Node Thermal Model (THM-001..003)', () {
    test('THM-001: 2 W into 100 J/K for 600 s with no losses yields +12 K (305.15 K)', () {
      var ts = BusParameters.initialStructureTempK; // 293.15 K
      var tb = BusParameters.initialBatteryTempK;
      for (var s = 0; s < 600; s++) {
        final step = ThermalModel.step(
          structureTempK: ts,
          batteryTempK: tb,
          sunBodyUnit: Vector3(1.0, 0.0, 0.0),
          sunlit: false,
          dtSeconds: 1.0,
          conductanceWK: 0.0,
          absorptivityAlpha: 0.0,
          emissivityEpsilon: 0.0,
          internalStructureHeatW: 0.0,
          internalBatteryHeatW: 0.0,
          disturbanceStructureHeatW: 2.0,
        );
        ts = step.structureTempAfterK;
        tb = step.batteryTempAfterK;
      }

      final deltaK = ts - BusParameters.initialStructureTempK;
      expect((deltaK - 12.0).abs() / 12.0, lessThanOrEqualTo(0.01));
      expect((ts - 305.15).abs() / 305.15, lessThanOrEqualTo(0.01));
      expect(tb, BusParameters.initialBatteryTempK);

      debugPrint(
        '[THM-001] Ts_end=${ts.toStringAsFixed(4)} K (dT=+${deltaK.toStringAsFixed(4)} K)',
      );
    });

    test('THM-002: isolated conduction step Ts 303.14 K, Tb 293.1625 K, conservation 1e-9 J & equilibrium 298.7056 K', () {
      final oneStep = ThermalModel.step(
        structureTempK: 303.15,
        batteryTempK: 293.15,
        sunBodyUnit: Vector3(1.0, 0.0, 0.0),
        sunlit: false,
        dtSeconds: 1.0,
        conductanceWK: 0.10,
        absorptivityAlpha: 0.0,
        emissivityEpsilon: 0.0,
        internalStructureHeatW: 0.0,
        internalBatteryHeatW: 0.0,
      );

      expect((oneStep.structureTempAfterK - 303.14).abs(), lessThanOrEqualTo(1e-6));
      expect((oneStep.batteryTempAfterK - 293.1625).abs(), lessThanOrEqualTo(1e-6));
      expect(oneStep.totalEnergyChangeJ.abs(), lessThanOrEqualTo(1e-9));

      var ts = 303.15;
      var tb = 293.15;
      for (var s = 0; s < 20000; s++) {
        final res = ThermalModel.step(
          structureTempK: ts,
          batteryTempK: tb,
          sunBodyUnit: Vector3(1.0, 0.0, 0.0),
          sunlit: false,
          dtSeconds: 1.0,
          conductanceWK: 0.10,
          absorptivityAlpha: 0.0,
          emissivityEpsilon: 0.0,
          internalStructureHeatW: 0.0,
          internalBatteryHeatW: 0.0,
        );
        expect(res.totalEnergyChangeJ.abs(), lessThanOrEqualTo(1e-9));
        ts = res.structureTempAfterK;
        tb = res.batteryTempAfterK;
      }

      const expectedEq = 298.7055555555556;
      expect((ts - expectedEq).abs(), lessThanOrEqualTo(1e-4));
      expect((tb - expectedEq).abs(), lessThanOrEqualTo(1e-4));

      debugPrint(
        '[THM-002] step1: Ts=${oneStep.structureTempAfterK.toStringAsFixed(4)} K, '
        'Tb=${oneStep.batteryTempAfterK.toStringAsFixed(4)} K, '
        'dE=${oneStep.totalEnergyChangeJ.toStringAsExponential(2)} J | '
        'eq=${ts.toStringAsFixed(4)} K',
      );
    });

    test('THM-003: coupled step Qsolar 4.8996 W, Qrad 3.3501 W, Ts1 293.1735 K, Tb1 293.1525 K', () {
      final step = ThermalModel.step(
        structureTempK: 293.15,
        batteryTempK: 293.15,
        sunBodyUnit: Vector3(0.6, 0.8, 0.0),
        sunlit: true,
        dtSeconds: 1.0,
      );

      expect((step.qSolarW - 4.8996).abs(), lessThanOrEqualTo(1e-4));
      expect((step.qRadW - 3.3501).abs(), lessThanOrEqualTo(1e-4));
      expect((step.structureTempAfterK - 293.1735).abs(), lessThanOrEqualTo(1e-4));
      expect((step.batteryTempAfterK - 293.1525).abs(), lessThanOrEqualTo(1e-4));
      expect(step.hasLimitViolation, isFalse);
      expect(step.tbdLimitWarnings.length, 2);

      debugPrint(
        '[THM-003] Qsolar=${step.qSolarW.toStringAsFixed(4)} W, '
        'Qrad=${step.qRadW.toStringAsFixed(4)} W, '
        'Ts1=${step.structureTempAfterK.toStringAsFixed(4)} K, '
        'Tb1=${step.batteryTempAfterK.toStringAsFixed(4)} K',
      );
    });

    test('Extra thermal checks: eclipse Qsolar=0, sub-step dt=0.1s, C02 limit flag, unknown Tb limit never flagged, K<->degC', () {
      // 1. Units conversion K to degC uses exact 273.15 offset
      final conv = ThermalModel.step(
        structureTempK: 293.15,
        batteryTempK: 273.15,
        sunBodyUnit: Vector3(1.0, 0.0, 0.0),
        sunlit: false,
        dtSeconds: 0.0,
      );
      expect(conv.structureTempAfterDegC, closeTo(20.0, 1e-12));
      expect(conv.batteryTempAfterDegC, closeTo(0.0, 1e-12));

      // 2. Eclipse -> Qsolar == 0 regardless of sun vector
      final eclipse = ThermalModel.step(
        structureTempK: 293.15,
        batteryTempK: 293.15,
        sunBodyUnit: Vector3(1.0, 0.0, 0.0),
        sunlit: false,
        dtSeconds: 1.0,
      );
      expect(eclipse.qSolarW, 0.0);

      // 3. Sub-step comparison: dt = 0.1 s vs dt = 1.0 s over 600 s differs only slightly
      var ts1 = 293.15;
      var ts01 = 293.15;
      var tb1 = 293.15;
      var tb01 = 293.15;
      for (var s = 0; s < 600; s++) {
        final a = ThermalModel.step(
          structureTempK: ts1,
          batteryTempK: tb1,
          sunBodyUnit: Vector3(0.6, 0.8, 0.0),
          sunlit: true,
          dtSeconds: 1.0,
          internalSubStepSeconds: 1.0,
        );
        final b = ThermalModel.step(
          structureTempK: ts01,
          batteryTempK: tb01,
          sunBodyUnit: Vector3(0.6, 0.8, 0.0),
          sunlit: true,
          dtSeconds: 1.0,
          internalSubStepSeconds: 0.1,
        );
        ts1 = a.structureTempAfterK;
        tb1 = a.batteryTempAfterK;
        ts01 = b.structureTempAfterK;
        tb01 = b.batteryTempAfterK;
      }
      final subStepDiffK = (ts1 - ts01).abs();
      expect(subStepDiffK, greaterThan(0.0));
      expect(subStepDiffK, lessThan(0.05));

      // 4. Limit violation injection: Ts > 343.15 K (+70 degC) raises C02 EPS (+ C05 OBC) flags
      final hotStructure = ThermalModel.step(
        structureTempK: 344.0,
        batteryTempK: 293.15,
        sunBodyUnit: Vector3(1.0, 0.0, 0.0),
        sunlit: true,
        dtSeconds: 1.0,
      );
      expect(hotStructure.hasLimitViolation, isTrue);
      expect(hotStructure.exceededLimitWarnings.any((w) => w.contains('C02 EPS')), isTrue);

      // 5. Unknown Battery limit (TBD): extreme Tb never raises a limit violation when Ts is nominal
      final extremeBatteryNominalStructure = ThermalModel.step(
        structureTempK: 293.15,
        batteryTempK: 373.15, // +100 degC
        sunBodyUnit: Vector3(1.0, 0.0, 0.0),
        sunlit: false,
        dtSeconds: 1.0,
      );
      expect(extremeBatteryNominalStructure.hasLimitViolation, isFalse);

      // 6. Selectable thermal normal (-X receives 0 W when Sun is [+X])
      final minusXFace = ThermalModel.step(
        structureTempK: 293.15,
        batteryTempK: 293.15,
        sunBodyUnit: Vector3(1.0, 0.0, 0.0),
        sunlit: true,
        dtSeconds: 1.0,
        absorbingFace: ThermalAbsorbingFace.minusX,
      );
      expect(minusXFace.qSolarW, 0.0);

      debugPrint(
        '[THM-EXTRA] 600s sub-step |Ts(1s)-Ts(0.1s)|=${subStepDiffK.toStringAsExponential(3)} K | '
        'eclipse Qsolar=0 | hotTs flags=${hotStructure.exceededLimitWarnings.length} | extremeTb flags=0',
      );
    });
  });
}
