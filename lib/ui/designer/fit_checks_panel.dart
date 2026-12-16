import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_checks.dart';
import 'package:orbital_simulation_dashboard/ui/designer/budget_panels.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';

/// Fit, containment, line-of-sight, deployment, and harness clearance panel.
/// Always shows real conflicts and never hides or tunes failures away.
class FitChecksPanel extends ConsumerWidget {
  const FitChecksPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = ref.watch(fitAnalysisProvider);
    if (fit == null) return const Center(child: CircularProgressIndicator());

    return budgetCardShell(
      title: 'FIT & CLEARANCE CHECKS (SECTION 5)',
      icon: Icons.fact_check_outlined,
      statusLabel: fit.overallStatusLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Exploded view is NOT a fit check; commercial availability does not prove compatibility (L02 s09, s20).',
            style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 8),
          for (final item in fit.checks) _fitRow(item),
          if (fit.detectedConflicts.isNotEmpty) ...[
            const SizedBox(height: 8),
            warningBannerList(
              fit.detectedConflicts,
              severe: fit.hasFailures,
            ),
          ],
        ],
      ),
    );
  }

  Widget _fitRow(FitCheckItem item) {
    final color = switch (item.status) {
      FitCheckStatus.pass => const Color(0xFF22C55E),
      FitCheckStatus.warning => const Color(0xFFF59E0B),
      FitCheckStatus.incomplete => const Color(0xFFF59E0B),
      FitCheckStatus.fail => const Color(0xFFEF4444),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0A101D),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item.id}: ${item.title}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFE2E8F0),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  item.status.label,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            item.summary,
            style: TextStyle(fontSize: 11, color: color.withValues(alpha: 0.95)),
          ),
          const SizedBox(height: 2),
          Text(
            item.details,
            style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
          ),
        ],
      ),
    );
  }
}
