import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/budgets/data_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/mass_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/power_energy_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/rf_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/volume_budget.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/interfaces/issue_register.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_checks.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_layout.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

/// Loads `assets/components/*.json` via Flutter's [rootBundle] and maintains the
/// live editable [SpacecraftConfig] shared across budgets and 3D assembly.
class SpacecraftConfigNotifier extends Notifier<AsyncValue<SpacecraftConfig>> {
  @override
  AsyncValue<SpacecraftConfig> build() {
    Future<void>.microtask(_loadInitial);
    return const AsyncValue<SpacecraftConfig>.loading();
  }

  Future<void> _loadInitial() async {
    try {
      final manifestStr =
          await rootBundle.loadString('assets/components/manifest.json');
      final manifest = jsonDecode(manifestStr) as Map<String, dynamic>;
      final files = (manifest['components'] as List<dynamic>).cast<String>();
      final jsonStrings = <String>[];
      for (final file in files) {
        jsonStrings
            .add(await rootBundle.loadString('assets/components/$file'));
      }
      final cfg = ComponentLibraryLoader.loadFromJsonStrings(
        jsonStrings,
        cameraPreset: SpacecraftCameraPreset.flightC3d,
      );
      state = AsyncValue<SpacecraftConfig>.data(cfg);
    } catch (e, st) {
      state = AsyncValue<SpacecraftConfig>.error(e, st);
    }
  }

  void setCameraPreset(SpacecraftCameraPreset preset) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncValue<SpacecraftConfig>.data(current.withCameraPreset(preset));
  }

  void setComponentQuantity(String componentId, int quantity) {
    final current = state.asData?.value;
    if (current == null || quantity < 0) return;
    state = AsyncValue<SpacecraftConfig>.data(
      current.withComponentQuantity(componentId, quantity),
    );
  }

  void setBatteryVariant(BatteryVariant variant) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncValue<SpacecraftConfig>.data(
      current.withBatteryVariant(variant),
    );
  }

  void resetToDefaults() {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncValue<SpacecraftConfig>.data(current.resetToDefaults());
  }
}

final spacecraftConfigProvider =
    NotifierProvider<SpacecraftConfigNotifier, AsyncValue<SpacecraftConfig>>(
  SpacecraftConfigNotifier.new,
);

/// Live mass budget derived from [spacecraftConfigProvider].
final massBudgetProvider = Provider<MassBudgetResult?>((ref) {
  final cfg = ref.watch(spacecraftConfigProvider).asData?.value;
  if (cfg == null) return null;
  return MassBudgetCalculator.compute(cfg);
});

/// Live volume budget derived from [spacecraftConfigProvider].
final volumeBudgetProvider = Provider<VolumeBudgetResult?>((ref) {
  final cfg = ref.watch(spacecraftConfigProvider).asData?.value;
  if (cfg == null) return null;
  return VolumeBudgetCalculator.compute(cfg);
});

/// Editable Power/Energy budget inputs.
class PowerBudgetInputNotifier extends Notifier<PowerBudgetInput> {
  @override
  PowerBudgetInput build() => const PowerBudgetInput();

  void update(PowerBudgetInput next) => state = next;
  void reset() => state = const PowerBudgetInput();
}

final powerBudgetInputProvider =
    NotifierProvider<PowerBudgetInputNotifier, PowerBudgetInput>(
  PowerBudgetInputNotifier.new,
);

final powerBudgetResultProvider = Provider<PowerEnergyBudgetResult?>((ref) {
  final cfg = ref.watch(spacecraftConfigProvider).asData?.value;
  if (cfg == null) return null;
  final input = ref.watch(powerBudgetInputProvider);
  final sim = ref.watch(simulationProvider).asData?.value;

  return PowerEnergyBudgetCalculator.compute(
    config: cfg,
    input: input,
    t01PeriodMinutes: sim?.computedPeriodMinutes,
    t01EclipseMinutes: sim == null
        ? null
        : sim.eclipseSummary.meanEclipseDurationPerOrbitSeconds /
            MissionConstants.secondsPerMinute,
  );
});

/// Editable Data budget inputs.
class DataBudgetInputNotifier extends Notifier<DataBudgetInput> {
  @override
  DataBudgetInput build() => const DataBudgetInput();

  void update(DataBudgetInput next) => state = next;
  void reset() => state = const DataBudgetInput();
}

final dataBudgetInputProvider =
    NotifierProvider<DataBudgetInputNotifier, DataBudgetInput>(
  DataBudgetInputNotifier.new,
);

final dataBudgetResultProvider = Provider<DataBudgetResult>((ref) {
  final cfg = ref.watch(spacecraftConfigProvider).asData?.value;
  final rawInput = ref.watch(dataBudgetInputProvider);
  final effectiveInput = cfg == null
      ? rawInput
      : DataBudgetInput.forSpacecraftConfig(cfg, base: rawInput);
  final sim = ref.watch(simulationProvider).asData?.value;
  final durations =
      sim?.passes.map((p) => p.durationSeconds).toList(growable: false);

  return DataBudgetCalculator.compute(
    effectiveInput,
    t01PassDurationsS: durations,
  );
});

/// Editable RF budget inputs.
class RfBudgetInputNotifier extends Notifier<RfBudgetInput> {
  @override
  RfBudgetInput build() => const RfBudgetInput();

  void update(RfBudgetInput next) => state = next;
  void reset() => state = const RfBudgetInput();
}

final rfBudgetInputProvider =
    NotifierProvider<RfBudgetInputNotifier, RfBudgetInput>(
  RfBudgetInputNotifier.new,
);

final rfBudgetResultProvider = Provider<RfBudgetResult>((ref) {
  final input = ref.watch(rfBudgetInputProvider);
  final sim = ref.watch(simulationProvider).asData?.value;
  final tracking = ref.watch(currentTrackingProvider);

  double? minTcaKm;
  if (sim != null && sim.passes.isNotEmpty) {
    final minM = sim.passes
        .map((p) => p.minSlantRangeM)
        .reduce((a, b) => a < b ? a : b);
    minTcaKm = minM / MissionConstants.metersPerKm;
  }

  return RfBudgetCalculator.compute(
    input,
    t01SlantRangeKm: tracking?.slantRangeKm,
    t01MinTcaRangeKm: minTcaKm,
  );
});

/// Live 3D placed component instances derived from [spacecraftConfigProvider].
final placedInstancesProvider = Provider<List<PlacedInstance>>((ref) {
  final cfg = ref.watch(spacecraftConfigProvider).asData?.value;
  if (cfg == null) return const <PlacedInstance>[];
  return AssemblyLayoutBuilder.build(cfg);
});

/// Live geometric fit & clearance check results derived from [placedInstancesProvider].
final fitAnalysisProvider = Provider<FitAnalysisResult?>((ref) {
  final instances = ref.watch(placedInstancesProvider);
  if (instances.isEmpty) return null;
  return AssemblyFitChecker.evaluate(instances);
});

/// Loads seeded issues from `docs/issue_register.csv` via Flutter's asset bundle.
final seededIssuesProvider = FutureProvider<List<IssueRegisterItem>>((ref) async {
  final csvStr = await rootBundle.loadString('docs/issue_register.csv');
  return IssueRegisterService.parseCsv(csvStr);
});

/// Combined live issue register (12 seeded items + auto-generated fit/test issues).
final issueRegisterProvider = Provider<List<IssueRegisterItem>>((ref) {
  final seeded = ref.watch(seededIssuesProvider).asData?.value ??
      const <IssueRegisterItem>[];
  final fit = ref.watch(fitAnalysisProvider);
  return IssueRegisterService.buildCombined(seeded: seeded, fit: fit);
});

/// Resets spacecraft component quantities plus all budget inputs to defaults.
void resetAllSpacecraftAndBudgets(WidgetRef ref) {
  ref.read(spacecraftConfigProvider.notifier).resetToDefaults();
  ref.read(powerBudgetInputProvider.notifier).reset();
  ref.read(dataBudgetInputProvider.notifier).reset();
  ref.read(rfBudgetInputProvider.notifier).reset();
}
