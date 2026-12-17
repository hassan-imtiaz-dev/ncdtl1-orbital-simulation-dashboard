import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_loader.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_models.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_parser.dart';

/// Loads bundled `optimizer/results/` assets and supports overlaying custom
/// CSV/JSON result files picked by the user.
class OptimizerBundleNotifier extends Notifier<AsyncValue<OptimizerBundle>> {
  @override
  AsyncValue<OptimizerBundle> build() {
    Future<void>.microtask(_loadBundled);
    return const AsyncValue<OptimizerBundle>.loading();
  }

  Future<void> _loadBundled() async {
    state = const AsyncValue<OptimizerBundle>.loading();
    try {
      final bundle = await OptimizerLoader.loadBundled();
      state = AsyncValue<OptimizerBundle>.data(bundle);
    } catch (e, st) {
      state = AsyncValue<OptimizerBundle>.error(e, st);
    }
  }

  Future<void> resetToBundled() => _loadBundled();

  void loadCustomFiles(Map<String, String> filesByName) {
    final current = state.asData?.value;
    if (current == null) return;
    final updated = OptimizerParser.applyCustomFiles(current, filesByName);
    state = AsyncValue<OptimizerBundle>.data(updated);
  }
}

final optimizerBundleProvider =
    NotifierProvider<OptimizerBundleNotifier, AsyncValue<OptimizerBundle>>(
  OptimizerBundleNotifier.new,
);
