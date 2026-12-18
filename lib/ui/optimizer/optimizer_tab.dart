import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/file_picker_helper.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_models.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_providers.dart';
import 'package:orbital_simulation_dashboard/ui/optimizer/pakistan_gap_map_widget.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

enum _CandidateSortField {
  rank,
  altitude,
  inclination,
  raan,
  meanAnomaly,
  worstGap,
  medianGap,
  p95Gap,
  coverage,
  istPasses,
  istCapacity,
  feasible,
}

/// Milestone 7 Optimizer Tab displaying ranked candidates, baseline vs optimized
/// comparison (L02 s07), 2D Pakistan revisit map, settings/assumptions, and
/// "Apply candidate to simulator" integration.
class OptimizerTab extends ConsumerStatefulWidget {
  const OptimizerTab({
    super.key,
    required this.onCandidateApplied,
  });

  /// Called after updating `simulationProvider` so the parent shell can switch
  /// to the Orbit Simulation tab to display passes, eclipse, and ground track.
  final VoidCallback onCandidateApplied;

  @override
  ConsumerState<OptimizerTab> createState() => _OptimizerTabState();
}

enum _SensitivitySweepView {
  gateBest,
  gateBaseline,
  robustness,
}

class _OptimizerTabState extends ConsumerState<OptimizerTab> {
  bool _showRefined = true;
  _CandidateSortField _sortField = _CandidateSortField.rank;
  bool _sortAscending = true;
  int _pageIndex = 0;
  _SensitivitySweepView _sensitivityView = _SensitivitySweepView.robustness;
  static const int _rowsPerPage = 25;

  Future<void> _pickCustomFiles(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await pickOptimizerFiles(context);
      if (picked == null || picked.isEmpty) return;
      ref.read(optimizerBundleProvider.notifier).loadCustomFiles(picked);
      setState(() => _pageIndex = 0);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Loaded custom file(s): ${picked.keys.join(', ')}'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to load custom optimizer file: $e')),
      );
    }
  }

  Future<void> _applyElementsToSimulator({
    required BuildContext context,
    required String label,
    required OrbitalElements Function(OrbitalElements current) builder,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(simulationProvider.notifier);
    final current = controller.currentConfig.elements;
    final next = builder(current);
    await controller.updateElements(next);
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Applied $label (${next.altitudeKm.toStringAsFixed(1)} km, '
          '${next.inclinationDeg.toStringAsFixed(2)}°, RAAN ${next.raanDeg.toStringAsFixed(1)}°, '
          'M ${next.meanAnomalyDeg.toStringAsFixed(1)}°) to Task 01 simulator.',
        ),
      ),
    );
    widget.onCandidateApplied();
  }

  List<OptimizerCandidateRow> _sortedRows(List<OptimizerCandidateRow> input) {
    final list = List<OptimizerCandidateRow>.from(input);
    int cmp(OptimizerCandidateRow a, OptimizerCandidateRow b) {
      final raw = switch (_sortField) {
        _CandidateSortField.rank => a.rank.compareTo(b.rank),
        _CandidateSortField.altitude => a.altitudeKm.compareTo(b.altitudeKm),
        _CandidateSortField.inclination =>
          a.inclinationDeg.compareTo(b.inclinationDeg),
        _CandidateSortField.raan => a.raanDeg.compareTo(b.raanDeg),
        _CandidateSortField.meanAnomaly =>
          a.meanAnomalyDeg.compareTo(b.meanAnomalyDeg),
        _CandidateSortField.worstGap => a.worstGapS.compareTo(b.worstGapS),
        _CandidateSortField.medianGap => a.medianGapS.compareTo(b.medianGapS),
        _CandidateSortField.p95Gap => a.p95GapS.compareTo(b.p95GapS),
        _CandidateSortField.coverage => a.coveragePct.compareTo(b.coveragePct),
        _CandidateSortField.istPasses =>
          a.istPassesPerDay.compareTo(b.istPassesPerDay),
        _CandidateSortField.istCapacity =>
          a.istDailyCapacityBytes.compareTo(b.istDailyCapacityBytes),
        _CandidateSortField.feasible =>
          (a.feasible ? 0 : 1).compareTo(b.feasible ? 0 : 1),
      };
      return _sortAscending ? raw : -raw;
    }

    list.sort(cmp);
    return list;
  }

  void _onSort(_CandidateSortField field) {
    setState(() {
      if (_sortField == field) {
        _sortAscending = !_sortAscending;
      } else {
        _sortField = field;
        _sortAscending = true;
      }
      _pageIndex = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final asyncBundle = ref.watch(optimizerBundleProvider);
    return asyncBundle.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Failed to load optimizer results: $err',
            style: const TextStyle(color: Color(0xFFF87171)),
          ),
        ),
      ),
      data: (bundle) {
        final activeRows = _showRefined
            ? bundle.refinedCandidates
            : bundle.coarseCandidates;
        final sorted = _sortedRows(activeRows);
        final pageCount = math.max(1, (sorted.length / _rowsPerPage).ceil());
        final safePage = _pageIndex.clamp(0, pageCount - 1);
        final start = safePage * _rowsPerPage;
        final end = math.min(sorted.length, start + _rowsPerPage);
        final pageRows = sorted.sublist(start, end);

        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _buildTopBar(context, bundle),
            const SizedBox(height: 12),
            _buildComparisonCard(context, bundle),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 1040;
                final mapWidget = PakistanGapMapWidget(
                  boundary: bundle.boundary,
                  baselineGaps: bundle.baselineTargetGaps,
                  bestGaps: bundle.bestTargetGaps,
                  settings: bundle.settings,
                );
                final settingsCard = _buildSettingsCard(
                  bundle.settings,
                  bundle.sensitivityRows,
                );
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: mapWidget),
                      const SizedBox(width: 12),
                      Expanded(flex: 5, child: settingsCard),
                    ],
                  );
                }
                return Column(
                  children: [
                    mapWidget,
                    const SizedBox(height: 12),
                    settingsCard,
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            _buildRankedTableCard(
              context: context,
              bundle: bundle,
              totalCount: sorted.length,
              pageIndex: safePage,
              pageCount: pageCount,
              pageRows: pageRows,
            ),
          ],
        );
      },
    );
  }

  Widget _buildTopBar(BuildContext context, OptimizerBundle bundle) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.auto_graph, size: 18, color: Color(0xFF38BDF8)),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pakistan Optical Revisit Orbit Optimizer',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF8FAFC),
                    ),
                  ),
                  Text(
                    'Source: ${bundle.sourceLabel} • '
                    '${bundle.settings.coarseCandidatesEvaluated} coarse + '
                    '${bundle.settings.neighborhoodScreenedCount} fine screened → '
                    '${bundle.settings.refinedCandidatesEvaluated} verified @ ${bundle.settings.refineHorizonDays} d',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                key: const Key('optimizer-load-custom-btn'),
                onPressed: () => _pickCustomFiles(context),
                icon: const Icon(Icons.folder_open, size: 15),
                label: const Text('Load CSV/JSON'),
              ),
              if (bundle.customLoadedFiles.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () {
                    ref.read(optimizerBundleProvider.notifier).resetToBundled();
                    setState(() => _pageIndex = 0);
                  },
                  icon: const Icon(Icons.restart_alt, size: 15),
                  label: const Text('Reset Bundled'),
                ),
              FilledButton.icon(
                key: const Key('apply-best-candidate-btn'),
                onPressed: () => _applyElementsToSimulator(
                  context: context,
                  label: bundle.best.candidateId,
                  builder: bundle.best.toOrbitalElements,
                ),
                icon: const Icon(Icons.rocket_launch, size: 15),
                label: Text('Apply Best (${bundle.best.candidateId}) to Simulator'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonCard(BuildContext context, OptimizerBundle bundle) {
    final b = bundle.baseline;
    final opt = bundle.best;
    final violations = <String>[];
    if (!b.feasible) violations.add('Baseline infeasible: ${b.rejectionReason}');
    if (!opt.feasible) {
      violations.add('Best candidate infeasible: ${opt.rejectionReason}');
    }
    if (b.unobservedTargets.isNotEmpty) {
      violations.add(
        'Baseline unobserved targets (${b.unobservedTargets.length}): ${b.unobservedTargets.join(', ')}',
      );
    }
    if (opt.unobservedTargets.isNotEmpty) {
      violations.add(
        'Optimized unobserved targets (${opt.unobservedTargets.length}): ${opt.unobservedTargets.join(', ')}',
      );
    }
    violations.add(
      'NOTE: Finite grid search only (${bundle.settings.coarseCandidatesEvaluated} coarse + '
      '${bundle.settings.neighborhoodScreenedCount} neighbors); not a proof of global optimum.',
    );

    final metrics = <(String, String, String, String)>[
      (
        'Orbit (h / i / RAAN / M₀)',
        '${b.altitudeKm.toStringAsFixed(1)} km / ${b.inclinationDeg.toStringAsFixed(2)}° / '
            '${b.raanDeg.toStringAsFixed(1)}° / ${b.meanAnomalyDeg.toStringAsFixed(1)}°',
        '${opt.altitudeKm.toStringAsFixed(1)} km / ${opt.inclinationDeg.toStringAsFixed(2)}° / '
            '${opt.raanDeg.toStringAsFixed(1)}° / ${opt.meanAnomalyDeg.toStringAsFixed(1)}°',
        'e=0, ω=0°',
      ),
      (
        'Worst Revisit Gap',
        '${b.worstGapHr.toStringAsFixed(2)} hr (${b.worstGapS.toStringAsFixed(0)} s)',
        '${opt.worstGapHr.toStringAsFixed(2)} hr (${opt.worstGapS.toStringAsFixed(0)} s)',
        '+${opt.improvementVsBaselinePct.toStringAsFixed(2)}%',
      ),
      (
        'Median Revisit Gap',
        '${b.medianGapHr.toStringAsFixed(2)} hr (${b.medianGapS.toStringAsFixed(0)} s)',
        '${opt.medianGapHr.toStringAsFixed(2)} hr (${opt.medianGapS.toStringAsFixed(0)} s)',
        '${((b.medianGapS - opt.medianGapS) / b.medianGapS * 100.0).toStringAsFixed(1)}% shorter',
      ),
      (
        '95th Percentile Gap (P95)',
        '${b.p95GapHr.toStringAsFixed(2)} hr (${b.p95GapS.toStringAsFixed(0)} s)',
        '${opt.p95GapHr.toStringAsFixed(2)} hr (${opt.p95GapS.toStringAsFixed(0)} s)',
        '${((b.p95GapS - opt.p95GapS) / b.p95GapS * 100.0).toStringAsFixed(1)}% shorter',
      ),
      (
        'Pakistan Coverage (${bundle.settings.nePovDataset})',
        '${b.coveragePct.toStringAsFixed(1)}% (${b.observedTargets}/${b.totalTargets})',
        '${opt.coveragePct.toStringAsFixed(1)}% (${opt.observedTargets}/${opt.totalTargets})',
        '${opt.unobservedTargets.length} unobserved',
      ),
      (
        'IST Passes (${b.horizonDays} d)',
        '${b.istPassCount} (${b.istPassesPerDay.toStringAsFixed(3)}/day)',
        '${opt.istPassCount} (${opt.istPassesPerDay.toStringAsFixed(3)}/day)',
        'Mask ${bundle.settings.istElevationMaskDeg.toStringAsFixed(0)}°',
      ),
      (
        'IST Contact Duration',
        '${b.istTotalContactS.toStringAsFixed(1)} s total (mean ${b.istMeanDurationS.toStringAsFixed(1)} s)',
        '${opt.istTotalContactS.toStringAsFixed(1)} s total (mean ${opt.istMeanDurationS.toStringAsFixed(1)} s)',
        'Δ ${(opt.istTotalContactS - b.istTotalContactS).toStringAsFixed(0)} s',
      ),
      (
        'IST Min Slant Range',
        '${b.istMinSlantRangeKm.toStringAsFixed(2)} km',
        '${opt.istMinSlantRangeKm.toStringAsFixed(2)} km',
        'Min slant range',
      ),
      (
        'IST Daily Downlink Capacity',
        '${b.istDailyCapacityBytes.toStringAsFixed(0)} B/day',
        '${opt.istDailyCapacityBytes.toStringAsFixed(0)} B/day',
        'Min ${bundle.settings.minIstDailyCapacityBytes.toStringAsFixed(0)} B/d',
      ),
      (
        'Max IST Contact Latency',
        '${b.istMaxContactGapHr.toStringAsFixed(2)} hr (${b.istMaxContactGapS.toStringAsFixed(0)} s)',
        '${opt.istMaxContactGapHr.toStringAsFixed(2)} hr (${opt.istMaxContactGapS.toStringAsFixed(0)} s)',
        'Worst pass gap',
      ),
      (
        'Feasibility Status',
        b.feasible ? 'FEASIBLE' : 'REJECTED: ${b.rejectionReason}',
        opt.feasible ? 'FEASIBLE' : 'REJECTED: ${opt.rejectionReason}',
        '${bundle.settings.coarseRejectedCount}/${bundle.settings.coarseCandidatesEvaluated} coarse rejected',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.compare_arrows, size: 16, color: Color(0xFF38BDF8)),
                  SizedBox(width: 6),
                  Text(
                    'Baseline vs Optimized Comparison (L02 s07)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF8FAFC),
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                key: const Key('apply-baseline-candidate-btn'),
                onPressed: () => _applyElementsToSimulator(
                  context: context,
                  label: b.candidateId,
                  builder: b.toOrbitalElements,
                ),
                icon: const Icon(Icons.restore, size: 14),
                label: Text('Apply ${b.candidateId}'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 34,
              columnSpacing: 22,
              columns: [
                const DataColumn(label: Text('Metric')),
                DataColumn(label: Text('Baseline (${b.candidateId})')),
                DataColumn(label: Text('Optimized (${opt.candidateId})')),
                const DataColumn(label: Text('Delta / Constraint')),
              ],
              rows: metrics
                  .map(
                    (row) => DataRow(
                      cells: [
                        DataCell(
                          Text(
                            row.$1,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                              color: Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            row.$2,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            row.$3,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Color(0xFF38BDF8),
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            row.$4,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: Color(0xFFFBBF24),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF172554).withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: (!b.feasible || !opt.feasible || b.unobservedTargets.isNotEmpty || opt.unobservedTargets.isNotEmpty)
                    ? const Color(0xFFEF4444)
                    : const Color(0xFFF59E0B),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: violations
                  .map(
                    (v) => Text(
                      '• $v',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFFDE68A),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsCard(
    OptimizerSettings s,
    List<SensitivityRow> sensitivityRows,
  ) {
    final entries = <(String, String)>[
      ('Epoch (UTC)', s.epochUtcIso),
      (
        'Ground Station',
        '${s.stationId} (${s.stationLatDeg.toStringAsFixed(5)}°N, '
            '${s.stationLonDeg.toStringAsFixed(5)}°E, ${s.stationAltKm * 1000} m, mask ${s.istElevationMaskDeg}°)',
      ),
      (
        'Boundary Versions (Target Counts)',
        'POV (${s.nePovDataset} v${s.neVersion} ${s.neScale}): ${s.povTargetCount} targets | '
            'Default de facto (${s.neDefactoDataset}): ${s.defactoTargetCount} targets @ ${s.gridSpacingDeg}°',
      ),
      ('POV SHA-256', s.nePovZipSha256),
      ('De Facto SHA-256', s.neDefactoZipSha256),
      (
        'Imaging Gate (ASSUMED)',
        'Off-nadir <= ${s.maxOffNadirDeg}° • Sun elevation >= ${s.minSunElevDeg}°',
      ),
      (
        'IST Link Feasibility (ASSUMED)',
        '${s.radioBitrateBps} bps * ${s.radioEfficiency} • Min ${s.minIstPassesPerDay}/day & '
            '${s.minIstDailyCapacityBytes.toStringAsFixed(0)} B/day',
      ),
      (
        'Horizons & Sampling',
        'Coarse ${s.coarseHorizonDays} d @ ${s.coarseStepS} s • Refine top-${s.refineTopK} '
            '→ ${s.refineHorizonDays} d @ ${s.refineCoarseStepS} s (IST bisection ${s.refineBisectionTolS} s)',
      ),
      (
        'Coarse Rejections',
        '${s.coarseRejectedCount} / ${s.coarseCandidatesEvaluated} rejected',
      ),
      ('Measured Python Runtime', '${s.runtimeSeconds.toStringAsFixed(2)} s'),
    ];

    final sweepKey = switch (_sensitivityView) {
      _SensitivitySweepView.gateBest => 'gate_best',
      _SensitivitySweepView.gateBaseline => 'gate_baseline',
      _SensitivitySweepView.robustness => 'robustness_alt_inc',
    };
    final filteredSens = sensitivityRows
        .where((r) => r.sweepType == sweepKey)
        .toList(growable: false);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.settings_suggest, size: 16, color: Color(0xFF38BDF8)),
              SizedBox(width: 6),
              Text(
                'Optimizer Settings & Assumptions (settings.json)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFF8FAFC),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF451A03).withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFF59E0B)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, size: 15, color: Color(0xFFFBBF24)),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Optimum is narrow; grid search, not proof of global optimum; assumptions marked ASSUMED',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFDE68A),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ...entries.map(
            (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 175,
                    child: Text(
                      e.$1,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SelectableText(
                      e.$2,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 16, color: Color(0xFF1E293B)),
          Text(
            s.assumptionsNote,
            style: const TextStyle(fontSize: 11, color: Color(0xFFFBBF24)),
          ),
          const Divider(height: 18, color: Color(0xFF1E293B)),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Sensitivity & Robustness (sensitivity.csv • ${filteredSens.length} rows)',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFF8FAFC),
                ),
              ),
              SegmentedButton<_SensitivitySweepView>(
                segments: const [
                  ButtonSegment<_SensitivitySweepView>(
                    value: _SensitivitySweepView.robustness,
                    label: Text('Alt × Inc', key: Key('sens-robust-btn')),
                  ),
                  ButtonSegment<_SensitivitySweepView>(
                    value: _SensitivitySweepView.gateBest,
                    label: Text('Gate (Best)', key: Key('sens-gate-best-btn')),
                  ),
                  ButtonSegment<_SensitivitySweepView>(
                    value: _SensitivitySweepView.gateBaseline,
                    label: Text('Gate (Base)', key: Key('sens-gate-base-btn')),
                  ),
                ],
                selected: <_SensitivitySweepView>{_sensitivityView},
                onSelectionChanged: (sel) =>
                    setState(() => _sensitivityView = sel.first),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStateProperty.all(
                    const TextStyle(fontSize: 10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 210,
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowHeight: 30,
                  dataRowMinHeight: 26,
                  dataRowMaxHeight: 30,
                  columnSpacing: 12,
                  columns: const [
                    DataColumn(label: Text('Alt/Inc', style: TextStyle(fontSize: 10))),
                    DataColumn(label: Text('OffNadir/Sun', style: TextStyle(fontSize: 10))),
                    DataColumn(label: Text('Worst (hr)', style: TextStyle(fontSize: 10))),
                    DataColumn(label: Text('Median (hr)', style: TextStyle(fontSize: 10))),
                    DataColumn(label: Text('Cov % (Unobs)', style: TextStyle(fontSize: 10))),
                    DataColumn(label: Text('IST/d', style: TextStyle(fontSize: 10))),
                  ],
                  rows: filteredSens.map((r) {
                    final hasUnobs = r.unobservedCount > 0;
                    return DataRow(
                      cells: [
                        DataCell(
                          Text(
                            '${r.altitudeKm.toInt()} / ${r.inclinationDeg.toStringAsFixed(1)}°',
                            style: _monoStyle,
                          ),
                        ),
                        DataCell(
                          Text(
                            '${r.maxOffNadirDeg.toInt()}° / ${r.minSunElevDeg.toInt()}°',
                            style: _monoStyle,
                          ),
                        ),
                        DataCell(
                          Text(
                            r.worstGapHr.toStringAsFixed(2),
                            style: _monoStyle,
                          ),
                        ),
                        DataCell(
                          Text(
                            (r.medianGapS / 3600.0).toStringAsFixed(2),
                            style: _monoStyle,
                          ),
                        ),
                        DataCell(
                          Text(
                            '${r.coveragePct.toStringAsFixed(1)}% (${r.unobservedCount})',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: hasUnobs
                                  ? const Color(0xFFF87171)
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            r.istPassesPerDay.toStringAsFixed(2),
                            style: _monoStyle,
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRankedTableCard({
    required BuildContext context,
    required OptimizerBundle bundle,
    required int totalCount,
    required int pageIndex,
    required int pageCount,
    required List<OptimizerCandidateRow> pageRows,
  }) {
    final columns = <(String, _CandidateSortField?)>[
      ('Rank', _CandidateSortField.rank),
      ('ID', null),
      ('Alt (km)', _CandidateSortField.altitude),
      ('Inc (°)', _CandidateSortField.inclination),
      ('RAAN (°)', _CandidateSortField.raan),
      ('MA (°)', _CandidateSortField.meanAnomaly),
      ('Worst (hr)', _CandidateSortField.worstGap),
      ('Median (hr)', _CandidateSortField.medianGap),
      ('P95 (hr)', _CandidateSortField.p95Gap),
      ('Cov (%)', _CandidateSortField.coverage),
      ('IST / d', _CandidateSortField.istPasses),
      ('IST Cap (kB/d)', _CandidateSortField.istCapacity),
      ('Feasible', _CandidateSortField.feasible),
      ('Rejection Reason', null),
      ('Action', null),
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.table_rows, size: 16, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 6),
                  Text(
                    'Ranked Candidates ($totalCount)',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF8FAFC),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment<bool>(
                        value: true,
                        label: Text(
                          'Refined (${bundle.refinedCandidates.length})',
                          key: const Key('view-refined-btn'),
                        ),
                      ),
                      ButtonSegment<bool>(
                        value: false,
                        label: Text(
                          'Coarse (${bundle.coarseCandidates.length})',
                          key: const Key('view-coarse-btn'),
                        ),
                      ),
                    ],
                    selected: <bool>{_showRefined},
                    onSelectionChanged: (s) => setState(() {
                      _showRefined = s.first;
                      _pageIndex = 0;
                    }),
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      textStyle: WidgetStateProperty.all(
                        const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Previous page',
                    onPressed: pageIndex > 0
                        ? () => setState(() => _pageIndex = pageIndex - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left, size: 18),
                  ),
                  Text(
                    'Page ${pageIndex + 1} / $pageCount',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next page',
                    onPressed: pageIndex + 1 < pageCount
                        ? () => setState(() => _pageIndex = pageIndex + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right, size: 18),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 32,
              dataRowMaxHeight: 38,
              columnSpacing: 14,
              sortAscending: _sortAscending,
              columns: columns.map((c) {
                final sortField = c.$2;
                final isSorted = sortField != null && sortField == _sortField;
                return DataColumn(
                  onSort: sortField == null ? null : (_, _) => _onSort(sortField),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c.$1, style: const TextStyle(fontSize: 11)),
                      if (isSorted) ...[
                        const SizedBox(width: 2),
                        Icon(
                          _sortAscending
                              ? Icons.arrow_upward
                              : Icons.arrow_downward,
                          size: 12,
                          color: const Color(0xFF38BDF8),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
              rows: pageRows.map((r) {
                return DataRow(
                  cells: [
                    DataCell(Text('${r.rank}', style: _monoStyle)),
                    DataCell(Text(r.candidateId, style: _monoStyle)),
                    DataCell(Text(r.altitudeKm.toStringAsFixed(1), style: _monoStyle)),
                    DataCell(Text(r.inclinationDeg.toStringAsFixed(1), style: _monoStyle)),
                    DataCell(Text(r.raanDeg.toStringAsFixed(1), style: _monoStyle)),
                    DataCell(Text(r.meanAnomalyDeg.toStringAsFixed(1), style: _monoStyle)),
                    DataCell(
                      Text((r.worstGapS / 3600.0).toStringAsFixed(2), style: _monoStyle),
                    ),
                    DataCell(
                      Text((r.medianGapS / 3600.0).toStringAsFixed(2), style: _monoStyle),
                    ),
                    DataCell(
                      Text((r.p95GapS / 3600.0).toStringAsFixed(2), style: _monoStyle),
                    ),
                    DataCell(Text(r.coveragePct.toStringAsFixed(1), style: _monoStyle)),
                    DataCell(Text(r.istPassesPerDay.toStringAsFixed(2), style: _monoStyle)),
                    DataCell(
                      Text(
                        (r.istDailyCapacityBytes / 1000.0).toStringAsFixed(1),
                        style: _monoStyle,
                      ),
                    ),
                    DataCell(
                      Text(
                        r.feasible ? 'YES' : 'NO',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: r.feasible
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFFEF4444),
                        ),
                      ),
                    ),
                    DataCell(Text(r.rejectionReason, style: _monoStyle)),
                    DataCell(
                      TextButton(
                        key: Key('apply-row-${r.candidateId}'),
                        onPressed: () => _applyElementsToSimulator(
                          context: context,
                          label: r.candidateId,
                          builder: r.toOrbitalElements,
                        ),
                        child: const Text('Apply', style: TextStyle(fontSize: 11)),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  static const TextStyle _monoStyle = TextStyle(
    fontFamily: 'monospace',
    fontSize: 11,
    color: Color(0xFFE2E8F0),
  );
}
