import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:vector_math/vector_math_64.dart';

/// Selectable body-frame outward normal defining the non-PV absorbing face (`L03 s19`).
enum ThermalAbsorbingFace {
  plusX('+X', 1.0, 0.0, 0.0),
  minusX('-X', -1.0, 0.0, 0.0),
  plusY('+Y', 0.0, 1.0, 0.0),
  minusY('-Y', 0.0, -1.0, 0.0),
  plusZ('+Z', 0.0, 0.0, 1.0),
  minusZ('-Z', 0.0, 0.0, -1.0);

  const ThermalAbsorbingFace(this.label, this.nx, this.ny, this.nz);
  final String label;
  final double nx;
  final double ny;
  final double nz;

  Vector3 get unitNormal => Vector3(nx, ny, nz);
}

/// Output of a two-node thermal integration step (`L03 s16–s19`).
final class ThermalStepResult {
  const ThermalStepResult({
    required this.structureTempBeforeK,
    required this.batteryTempBeforeK,
    required this.structureTempAfterK,
    required this.batteryTempAfterK,
    required this.qSolarW,
    required this.qRadW,
    required this.qCondStructureToBatteryW,
    required this.qInternalStructureW,
    required this.qInternalBatteryW,
    required this.qDisturbanceStructureW,
    required this.qNetStructureW,
    required this.qNetBatteryW,
    required this.totalEnergyChangeJ,
    required this.exceededLimitWarnings,
    required this.tbdLimitWarnings,
  });

  final double structureTempBeforeK;
  final double batteryTempBeforeK;
  final double structureTempAfterK;
  final double batteryTempAfterK;
  final double qSolarW;
  final double qRadW;

  /// Equal-and-opposite internal conduction: positive leaves Structure and enters Battery.
  final double qCondStructureToBatteryW;
  final double qInternalStructureW;
  final double qInternalBatteryW;
  final double qDisturbanceStructureW;
  final double qNetStructureW;
  final double qNetBatteryW;
  final double totalEnergyChangeJ;

  /// Verified component limit flags on Structure (C02/C04/C05). Battery/ADCS stay empty (TBD).
  final List<String> exceededLimitWarnings;

  /// Explicit TBD limit disclosures (`Battery`, `ADCS` limits unknown).
  final List<String> tbdLimitWarnings;

  double get structureTempBeforeDegC =>
      structureTempBeforeK - BusParameters.kelvinOffset;
  double get batteryTempBeforeDegC =>
      batteryTempBeforeK - BusParameters.kelvinOffset;
  double get structureTempAfterDegC =>
      structureTempAfterK - BusParameters.kelvinOffset;
  double get batteryTempAfterDegC =>
      batteryTempAfterK - BusParameters.kelvinOffset;

  bool get hasLimitViolation => exceededLimitWarnings.isNotEmpty;
}

/// Pure-Dart two-node lumped thermal model (`Structure` + `Battery`, `L03 s16–s19`).
///
/// Only the structure node absorbs external solar heat (`alpha * A * S * max(0, n.s_B) * L`)
/// and radiates to deep space (`eps * sigma * A * (Ts^4 - Tspace^4)`). Albedo and Earth IR
/// remain disabled in starter runs (`A`). Battery and ADCS temperature limits are `TBD` and
/// never raise violation flags.
abstract final class ThermalModel {
  /// Advances `(Ts, Tb)` across [dtSeconds], optionally divided into uniform internal
  /// Euler sub-steps of [internalSubStepSeconds] (defaults to `1.0 s`, i.e., one step
  /// when `dtSeconds == 1.0`).
  static ThermalStepResult step({
    required double structureTempK,
    required double batteryTempK,
    required Vector3 sunBodyUnit,
    required bool sunlit,
    required double dtSeconds,
    double internalSubStepSeconds = 1.0,
    ThermalAbsorbingFace absorbingFace = ThermalAbsorbingFace.plusX,
    double structureHeatCapacityJK = BusParameters.structureHeatCapacityJK,
    double batteryHeatCapacityJK = BusParameters.batteryHeatCapacityJK,
    double conductanceWK = BusParameters.thermalConductanceWK,
    double absorptivityAlpha = BusParameters.structureAbsorptivityAlpha,
    double emissivityEpsilon = BusParameters.structureEmissivityEpsilon,
    double absorbingAreaM2 = BusParameters.structureAbsorbingAreaM2,
    double radiatingAreaM2 = BusParameters.structureRadiatingAreaM2,
    double solarConstantWm2 = BusParameters.solarConstantWm2,
    double deepSpaceTempK = BusParameters.deepSpaceTempK,
    double internalStructureHeatW = BusParameters.structureInternalHeatW,
    double internalBatteryHeatW = BusParameters.batteryInternalHeatW,
    double disturbanceStructureHeatW = 0.0,
    double sigma = BusParameters.stefanBoltzmannSigma,
  }) {
    if (structureHeatCapacityJK <= 0.0 ||
        batteryHeatCapacityJK <= 0.0 ||
        dtSeconds < 0.0 ||
        internalSubStepSeconds <= 0.0) {
      throw ArgumentError(
        'Heat capacities & sub-step must be > 0 and dtSeconds >= 0.',
      );
    }

    final norm = sunBodyUnit.length;
    final sHat = norm > 0.0 ? sunBodyUnit / norm : Vector3.zero();
    final cosInc =
        sunlit ? math.max(0.0, absorbingFace.unitNormal.dot(sHat)) : 0.0;
    final qSolarW =
        absorptivityAlpha * absorbingAreaM2 * solarConstantWm2 * cosInc;
    final tsp4 = math.pow(deepSpaceTempK, 4).toDouble();

    final nSub = dtSeconds == 0.0
        ? 1
        : math.max(1, (dtSeconds / internalSubStepSeconds).round());
    final subDt = nSub == 0 ? 0.0 : dtSeconds / nSub;

    var ts = structureTempK;
    var tb = batteryTempK;
    var lastQRadW = 0.0;
    var lastQCondW = 0.0;
    var lastQNetS = 0.0;
    var lastQNetB = 0.0;

    for (var k = 0; k < nSub; k++) {
      final ts4 = math.pow(ts, 4).toDouble();
      lastQRadW = emissivityEpsilon * sigma * radiatingAreaM2 * (ts4 - tsp4);
      // Equal & opposite internal conduction
      lastQCondW = conductanceWK * (ts - tb);

      lastQNetS = qSolarW +
          internalStructureHeatW +
          disturbanceStructureHeatW -
          lastQCondW -
          lastQRadW;
      lastQNetB = internalBatteryHeatW + lastQCondW;

      ts = ts + (lastQNetS / structureHeatCapacityJK) * subDt;
      tb = tb + (lastQNetB / batteryHeatCapacityJK) * subDt;
    }

    final totalEnergyDeltaJ =
        structureHeatCapacityJK * (ts - structureTempK) +
            batteryHeatCapacityJK * (tb - batteryTempK);

    // Check only verified structure/board temperature limits (C02, C04, C05).
    // Battery & ADCS limits are TBD (null) and never flagged.
    final tsDegC = ts - BusParameters.kelvinOffset;
    String fmtTempC(double v) => '${v >= 0.0 ? '+' : ''}${v.toStringAsFixed(2)} degC';
    String fmtBoundC(double v) => '${v >= 0.0 ? '+' : ''}${v.toStringAsFixed(0)} degC';

    final violations = <String>[];
    if (tsDegC > BusParameters.epsC02MaxDegC) {
      violations.add(
        'C02 EPS: ${fmtTempC(tsDegC)} > ${fmtBoundC(BusParameters.epsC02MaxDegC)}',
      );
    } else if (tsDegC < BusParameters.epsC02MinDegC) {
      violations.add(
        'C02 EPS: ${fmtTempC(tsDegC)} < ${fmtBoundC(BusParameters.epsC02MinDegC)}',
      );
    }
    if (tsDegC > BusParameters.solarC04MaxDegC) {
      violations.add(
        'C04 Solar: ${fmtTempC(tsDegC)} > ${fmtBoundC(BusParameters.solarC04MaxDegC)}',
      );
    } else if (tsDegC < BusParameters.solarC04MinDegC) {
      violations.add(
        'C04 Solar: ${fmtTempC(tsDegC)} < ${fmtBoundC(BusParameters.solarC04MinDegC)}',
      );
    }
    if (tsDegC > BusParameters.obcC05MaxDegC) {
      violations.add(
        'C05 OBC: ${fmtTempC(tsDegC)} > ${fmtBoundC(BusParameters.obcC05MaxDegC)}',
      );
    } else if (tsDegC < BusParameters.obcC05MinDegC) {
      violations.add(
        'C05 OBC: ${fmtTempC(tsDegC)} < ${fmtBoundC(BusParameters.obcC05MinDegC)}',
      );
    }

    const tbdWarnings = <String>[
      'Battery temperature limits TBD (never assumed or flagged)',
      'ADCS temperature limits TBD (never assumed or flagged)',
    ];

    return ThermalStepResult(
      structureTempBeforeK: structureTempK,
      batteryTempBeforeK: batteryTempK,
      structureTempAfterK: ts,
      batteryTempAfterK: tb,
      qSolarW: qSolarW,
      qRadW: lastQRadW,
      qCondStructureToBatteryW: lastQCondW,
      qInternalStructureW: internalStructureHeatW,
      qInternalBatteryW: internalBatteryHeatW,
      qDisturbanceStructureW: disturbanceStructureHeatW,
      qNetStructureW: lastQNetS,
      qNetBatteryW: lastQNetB,
      totalEnergyChangeJ: totalEnergyDeltaJ,
      exceededLimitWarnings: violations,
      tbdLimitWarnings: tbdWarnings,
    );
  }
}
