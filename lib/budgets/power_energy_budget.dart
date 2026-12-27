import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

/// Power & energy calculation mode (Section 4.3).
enum PowerBudgetMode {
  fixture('Fixture (L02 s25)'),
  t01Orbit('T01 Orbit Engine');

  const PowerBudgetMode(this.label);
  final String label;
}

/// Inputs for the static orbit-average energy balance.
final class PowerBudgetInput {
  const PowerBudgetInput({
    this.mode = PowerBudgetMode.fixture,
    this.orbitalPeriodMin = SpacecraftConstants.powerFixturePeriodMin,
    this.eclipseDurationMin = SpacecraftConstants.powerFixtureEclipseMin,
    this.pGenW = SpacecraftConstants.powerFixtureGenW,
    this.pLoadW = SpacecraftConstants.powerFixtureLoadW,
  });

  final PowerBudgetMode mode;
  final double orbitalPeriodMin;
  final double eclipseDurationMin;
  final double pGenW;
  final double pLoadW;

  double get sunlitDurationMin =>
      (orbitalPeriodMin - eclipseDurationMin).clamp(0.0, orbitalPeriodMin);

  PowerBudgetInput copyWith({
    PowerBudgetMode? mode,
    double? orbitalPeriodMin,
    double? eclipseDurationMin,
    double? pGenW,
    double? pLoadW,
  }) =>
      PowerBudgetInput(
        mode: mode ?? this.mode,
        orbitalPeriodMin: orbitalPeriodMin ?? this.orbitalPeriodMin,
        eclipseDurationMin: eclipseDurationMin ?? this.eclipseDurationMin,
        pGenW: pGenW ?? this.pGenW,
        pLoadW: pLoadW ?? this.pLoadW,
      );
}

/// Per-component average power status row.
final class ComponentPowerRow {
  const ComponentPowerRow({
    required this.componentId,
    required this.name,
    required this.quantity,
    required this.avgPowerW,
    required this.status,
    required this.source,
  });

  final String componentId;
  final String name;
  final int quantity;
  final double? avgPowerW;
  final DataStatus status;
  final String source;
}

/// Static orbit-average power/energy balance result (L02 s25).
final class PowerEnergyBudgetResult {
  const PowerEnergyBudgetResult({
    required this.input,
    required this.batteryVariant,
    required this.sunlitMinutes,
    required this.generatedEnergyWh,
    required this.consumedEnergyWh,
    required this.netEnergyWhPerOrbit,
    required this.eclipseEnergyWh,
    required this.eclipseDepthOfDischargePct,
    required this.knownComponentPowerSumW,
    required this.missingPowerComponentIds,
    required this.componentRows,
    required this.isDeficit,
    required this.isLoadBreakdownIncomplete,
    required this.isBatteryVariantUnresolved,
    required this.warnings,
  });

  final PowerBudgetInput input;
  final BatteryVariant batteryVariant;
  final double sunlitMinutes;
  final double generatedEnergyWh;
  final double consumedEnergyWh;
  final double netEnergyWhPerOrbit;
  final double eclipseEnergyWh;
  final double eclipseDepthOfDischargePct;
  final double knownComponentPowerSumW;
  final List<String> missingPowerComponentIds;
  final List<ComponentPowerRow> componentRows;
  final bool isDeficit;
  final bool isLoadBreakdownIncomplete;
  final bool isBatteryVariantUnresolved;
  final List<String> warnings;

  bool get isIncomplete =>
      isLoadBreakdownIncomplete || isBatteryVariantUnresolved;

  String get statusLabel {
    if (isDeficit && isIncomplete) return 'INCOMPLETE + DEFICIT';
    if (isDeficit) return 'DEFICIT';
    if (isIncomplete) return 'INCOMPLETE';
    return 'OK';
  }
}

/// Pure-Dart orbit-average energy balance calculator (`dE = P_gen*t_sun - P_load*T`).
abstract final class PowerEnergyBudgetCalculator {
  static PowerEnergyBudgetResult compute({
    required SpacecraftConfig config,
    required PowerBudgetInput input,
    double? t01PeriodMinutes,
    double? t01EclipseMinutes,
  }) {
    final effectivePeriodMin = input.mode == PowerBudgetMode.t01Orbit &&
            t01PeriodMinutes != null
        ? t01PeriodMinutes
        : input.orbitalPeriodMin;
    final effectiveEclipseMin = input.mode == PowerBudgetMode.t01Orbit &&
            t01EclipseMinutes != null
        ? t01EclipseMinutes
        : input.eclipseDurationMin;

    final effectiveInput = input.copyWith(
      orbitalPeriodMin: effectivePeriodMin,
      eclipseDurationMin: effectiveEclipseMin,
    );

    final tSunMin = effectiveInput.sunlitDurationMin;
    final generatedWh = effectiveInput.pGenW * (tSunMin / 60.0);
    final consumedWh = effectiveInput.pLoadW * (effectivePeriodMin / 60.0);
    final netWh = generatedWh - consumedWh;
    final eclipseWh = effectiveInput.pLoadW * (effectiveEclipseMin / 60.0);
    final dodPct = config.batteryVariant.capacityWh > 0
        ? (eclipseWh / config.batteryVariant.capacityWh) * 100.0
        : 0.0;

    var knownSumW = 0.0;
    final missingPowerIds = <String>[];
    final rows = <ComponentPowerRow>[];

    for (final c in config.components) {
      final avgW = c.power.avgW;
      if (avgW != null && c.quantity > 0) {
        knownSumW += avgW * c.quantity;
      } else if (c.quantity > 0 && c.power.status != DataStatus.notApplicable) {
        missingPowerIds.add(c.componentId);
      }
      rows.add(
        ComponentPowerRow(
          componentId: c.componentId,
          name: c.name,
          quantity: c.quantity,
          avgPowerW: avgW == null ? null : avgW * c.quantity,
          status: c.power.status,
          source: c.power.source,
        ),
      );
    }

    final isDeficit = netWh < 0.0;
    final isLoadIncomplete = missingPowerIds.isNotEmpty;
    final isBatteryUnresolved =
        config.batteryVariant.status == DataStatus.unresolved;
    final c3d = config.byId('C3D');
    final c3dActive = c3d != null && c3d.quantity > 0;

    final warnings = <String>[
      'Static orbit-average energy balance only — NOT a propagated dynamic EPS simulation (deferred to Week 03).',
      'P_load (${effectiveInput.pLoadW.toStringAsFixed(2)} W) comes from the D05-C fixture, not from summing component powers '
          '(only C05 = ${knownSumW.toStringAsFixed(2)} W is known; ${missingPowerIds.length} active components lack average W).',
      'P_gen (${effectiveInput.pGenW.toStringAsFixed(2)} W) is DERIVED from the L02 s25 slide result (-0.237 Wh/orbit).',
      if (c3dActive)
        'XCAM C3D adopted: +${SpacecraftConstants.c3dPeakPowerW.toStringAsFixed(3)} W peak capture load (L04 s4-s12) is NOT included in the L02 1.83 W baseline (2.675 W peak before radio TX); continuous orbit-average power remains unresolved.',
    ];

    if (isDeficit) {
      warnings.insert(
        0,
        'Orbit energy DEFICIT: ${netWh.toStringAsFixed(4)} Wh/orbit (eclipse ${effectiveEclipseMin.toStringAsFixed(2)} min).',
      );
    }
    if (isBatteryUnresolved) {
      warnings.add(
        'Battery variant ${config.batteryVariant.label} is UNRESOLVED (L02 s13).',
      );
    }

    return PowerEnergyBudgetResult(
      input: effectiveInput,
      batteryVariant: config.batteryVariant,
      sunlitMinutes: tSunMin,
      generatedEnergyWh: generatedWh,
      consumedEnergyWh: consumedWh,
      netEnergyWhPerOrbit: netWh,
      eclipseEnergyWh: eclipseWh,
      eclipseDepthOfDischargePct: dodPct,
      knownComponentPowerSumW: knownSumW,
      missingPowerComponentIds: List<String>.unmodifiable(missingPowerIds),
      componentRows: List<ComponentPowerRow>.unmodifiable(rows),
      isDeficit: isDeficit,
      isLoadBreakdownIncomplete: isLoadIncomplete,
      isBatteryVariantUnresolved: isBatteryUnresolved,
      warnings: List<String>.unmodifiable(warnings),
    );
  }
}
