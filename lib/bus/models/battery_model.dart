import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';

/// Instantaneous battery + EPS energy accounting step result (`L03 s13–s15`).
final class BatteryStepResult {
  const BatteryStepResult({
    required this.energyBeforeWh,
    required this.energyAfterWh,
    required this.socBeforePct,
    required this.socAfterPct,
    required this.deltaEnergyWh,
    required this.solarArrayEnergyWh,
    required this.busGeneratedEnergyWh,
    required this.demandEnergyWh,
    required this.servedEnergyWh,
    required this.unservedEnergyWh,
    required this.curtailedEnergyWh,
    required this.epsLossWh,
    required this.batteryLossWh,
    required this.totalLossWh,
    required this.conservationResidualWh,
    required this.conservationReferenceWh,
    required this.conservationResidualRatio,
    required this.lowSocAlert,
  });

  final double energyBeforeWh;
  final double energyAfterWh;
  final double socBeforePct;
  final double socAfterPct;
  final double deltaEnergyWh;

  /// Array-side solar electrical input: `E_solar = P_array * dt / 3600`.
  final double solarArrayEnergyWh;
  final double busGeneratedEnergyWh;
  final double demandEnergyWh;
  final double servedEnergyWh;
  final double unservedEnergyWh;
  final double curtailedEnergyWh;
  final double epsLossWh;
  final double batteryLossWh;
  final double totalLossWh;

  /// `E_solar - (E_served + dE_batt + E_loss + E_curt)` [Wh].
  final double conservationResidualWh;

  /// Documented conservation denominator `max(E_solar + battDraw, E_bus_gen + battDraw, 1e-12 Wh)`.
  /// Needed because `E_solar == 0` in eclipse while load is still served from the battery.
  final double conservationReferenceWh;
  final double conservationResidualRatio;
  final bool lowSocAlert;
}

/// Pure-Dart battery energy, SOC, bounded integration, and conservation model (`L03 s13–s15`).
abstract final class BatteryModel {
  /// Advances battery energy by [dtSeconds] given EPS bus power [busGenPowerW],
  /// solar array input [solarArrayPowerW], and served/requested load [loadPowerW].
  ///
  /// Enforces `0 <= E <= capacityWh` BEFORE clamping updated state and records
  /// exact curtailed energy (when full) and unserved energy (when empty).
  static BatteryStepResult step({
    required double currentEnergyWh,
    required double solarArrayPowerW,
    required double busGenPowerW,
    required double loadPowerW,
    required double dtSeconds,
    double capacityWh = BusParameters.batteryCapacityWh,
    double epsEfficiency = BusParameters.epsConversionEfficiency,
    double etaCharge = BusParameters.batteryChargeEfficiency,
    double etaDischarge = BusParameters.batteryDischargeEfficiency,
    double lowSocThresholdPct = BusParameters.safeEntrySocPct,
  }) {
    if (capacityWh <= 0.0 || dtSeconds < 0.0) {
      throw ArgumentError('Battery capacity must be > 0 and dtSeconds >= 0.');
    }
    if (epsEfficiency <= 0.0 ||
        epsEfficiency > 1.0 ||
        etaCharge <= 0.0 ||
        etaCharge > 1.0 ||
        etaDischarge <= 0.0 ||
        etaDischarge > 1.0) {
      throw ArgumentError('EPS and battery efficiencies must lie in (0, 1].');
    }

    // Clamp pre-step stored energy into physical [0, C] bounds before update.
    final e0 = currentEnergyWh.clamp(0.0, capacityWh).toDouble();
    final socBefore = (e0 / capacityWh) * 100.0;

    final dtHours = dtSeconds / BusParameters.secondsPerHour;
    final eSolarWh = solarArrayPowerW * dtHours;
    final eBusGenWh = busGenPowerW * dtHours;
    final eDemandWh = math.max(0.0, loadPowerW) * dtHours;
    // Explicit EPS conversion loss formula: (1 - eta_s) * E_solar (never a remainder).
    final epsLossWh = (1.0 - epsEfficiency) * eSolarWh;

    final dP = busGenPowerW - loadPowerW;

    double eAfter;
    double eServedWh;
    double eUnservedWh;
    double eCurtWh;
    double battLossWh;
    double battDrawWh = 0.0;

    if (dP >= 0.0) {
      // Charging regime (bus generation covers entire demand + surplus to battery)
      eServedWh = eDemandWh;
      eUnservedWh = 0.0;
      final busSurplusWh = dP * dtHours;
      final rawChargeStoredWh = etaCharge * busSurplusWh;
      final headroomWh = math.max(0.0, capacityWh - e0);

      if (rawChargeStoredWh <= headroomWh) {
        eAfter = e0 + rawChargeStoredWh;
        eCurtWh = 0.0;
        // Explicit charge loss formula: (1 - eta_c) * E_charge_in
        battLossWh = (1.0 - etaCharge) * busSurplusWh;
      } else {
        eAfter = capacityWh;
        final storedWh = headroomWh;
        final busUsedForChargeWh = storedWh / etaCharge;
        // Explicit charge loss on actual energy sent into charger
        battLossWh = (1.0 - etaCharge) * busUsedForChargeWh;
        eCurtWh = math.max(0.0, busSurplusWh - busUsedForChargeWh);
      }
    } else {
      // Discharging regime (battery supplies deficit eDeficitBusWh = -dP * dtHours)
      eCurtWh = 0.0;
      final eDeficitBusWh = (-dP) * dtHours;
      final requiredFromBattWh = eDeficitBusWh / etaDischarge;

      if (requiredFromBattWh <= e0) {
        eAfter = e0 - requiredFromBattWh;
        battDrawWh = requiredFromBattWh;
        // Explicit discharge loss formula: (1 - eta_d) * E_batt_draw
        battLossWh = (1.0 - etaDischarge) * requiredFromBattWh;
        eServedWh = eDemandWh;
        eUnservedWh = 0.0;
      } else {
        eAfter = 0.0;
        battDrawWh = e0;
        final maxDeliveredBusWh = e0 * etaDischarge;
        // Explicit discharge loss formula on maximum available internal draw
        battLossWh = (1.0 - etaDischarge) * e0;
        eServedWh = eBusGenWh + maxDeliveredBusWh;
        eUnservedWh = math.max(0.0, eDemandWh - eServedWh);
      }
    }

    final dEBattWh = eAfter - e0;
    final totalLossWh = epsLossWh + battLossWh;
    final residualWh =
        eSolarWh - (eServedWh + dEBattWh + totalLossWh + eCurtWh);

    // Reference energy denominator covers both sunlit (E_solar > 0) and eclipse
    // (battery discharge > 0) intervals without division-by-zero.
    final refWh = math.max(
      1e-12,
      eSolarWh + battDrawWh,
    );
    final residualRatio = residualWh.abs() / refWh;
    final socAfter = (eAfter / capacityWh) * 100.0;

    return BatteryStepResult(
      energyBeforeWh: e0,
      energyAfterWh: eAfter,
      socBeforePct: socBefore,
      socAfterPct: socAfter,
      deltaEnergyWh: dEBattWh,
      solarArrayEnergyWh: eSolarWh,
      busGeneratedEnergyWh: eBusGenWh,
      demandEnergyWh: eDemandWh,
      servedEnergyWh: eServedWh,
      unservedEnergyWh: eUnservedWh,
      curtailedEnergyWh: eCurtWh,
      epsLossWh: epsLossWh,
      batteryLossWh: battLossWh,
      totalLossWh: totalLossWh,
      conservationResidualWh: residualWh,
      conservationReferenceWh: refWh,
      conservationResidualRatio: residualRatio,
      lowSocAlert: socAfter <= lowSocThresholdPct,
    );
  }
}
