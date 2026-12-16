import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

/// Per-component mass budget line item.
final class MassLineItem {
  const MassLineItem({
    required this.componentId,
    required this.name,
    required this.subsystem,
    required this.quantity,
    required this.unitMassG,
    required this.totalMassG,
    required this.status,
    required this.includedInParent,
    required this.source,
  });

  final String componentId;
  final String name;
  final String subsystem;
  final int quantity;
  final double? unitMassG;
  final double? totalMassG;
  final DataStatus status;
  final bool includedInParent;
  final String source;
}

/// Complete 1U CubeSat mass budget summary (L02 s23, s24).
final class MassBudgetResult {
  const MassBudgetResult({
    required this.targetMassG,
    required this.reserveMassG,
    required this.knownMassG,
    required this.remainingBeforeReserveG,
    required this.reserveAdjustedBalanceG,
    required this.isDeficit,
    required this.isIncomplete,
    required this.unresolvedComponentIds,
    required this.provisionalOrDerivedIds,
    required this.subsystemBreakdownG,
    required this.lineItems,
    required this.warnings,
  });

  final double targetMassG;
  final double reserveMassG;
  final double knownMassG;
  final double remainingBeforeReserveG;
  final double reserveAdjustedBalanceG;
  final bool isDeficit;
  final bool isIncomplete;
  final List<String> unresolvedComponentIds;
  final List<String> provisionalOrDerivedIds;
  final Map<String, double> subsystemBreakdownG;
  final List<MassLineItem> lineItems;
  final List<String> warnings;

  String get statusLabel {
    if (isIncomplete && isDeficit) return 'INCOMPLETE + DEFICIT';
    if (isDeficit) return 'DEFICIT';
    if (isIncomplete) return 'INCOMPLETE';
    return 'WITHIN TARGET';
  }
}

/// Pure-Dart mass budget calculator.
abstract final class MassBudgetCalculator {
  static MassBudgetResult compute(
    SpacecraftConfig config, {
    double targetMassG = SpacecraftConstants.targetTotalMassG,
    double reserveMassG = SpacecraftConstants.massReserveG,
  }) {
    var knownMassG = 0.0;
    final unresolved = <String>[];
    final uncertain = <String>[];
    final subsystemTotals = <String, double>{};
    final items = <MassLineItem>[];
    final warnings = <String>[];

    for (final c in config.components) {
      final qty = c.quantity;
      final mass = c.massG;

      double? totalForComp;
      if (mass.includedInParent) {
        totalForComp = 0.0; // Integrated in parent (e.g. C03 inside C02)
      } else if (mass.value == null) {
        if (qty > 0) {
          unresolved.add(c.componentId);
          warnings.add(
            '${c.componentId} (${c.name}) mass is ${mass.status.wireName} (excluded from sum; not counted as 0 g).',
          );
        }
      } else {
        totalForComp = mass.value! * qty;
        knownMassG += totalForComp;
        subsystemTotals[c.subsystem] =
            (subsystemTotals[c.subsystem] ?? 0.0) + totalForComp;
        if (qty > 0 && mass.status.isUncertain) {
          uncertain.add(c.componentId);
          warnings.add(
            '${c.componentId} mass (${mass.value!.toStringAsFixed(1)} g) is ${mass.status.wireName}: ${mass.source}',
          );
        }
      }

      items.add(
        MassLineItem(
          componentId: c.componentId,
          name: c.name,
          subsystem: c.subsystem,
          quantity: qty,
          unitMassG: mass.value,
          totalMassG: totalForComp,
          status: mass.status,
          includedInParent: mass.includedInParent,
          source: mass.source,
        ),
      );
    }

    final remainingBeforeReserve = targetMassG - knownMassG;
    final reserveAdjustedBalance = targetMassG - reserveMassG - knownMassG;
    final isDeficit = reserveAdjustedBalance < 0.0;
    final isIncomplete = unresolved.isNotEmpty;

    if (isDeficit) {
      warnings.insert(
        0,
        'Mass reserve deficit: ${reserveAdjustedBalance.toStringAsFixed(1)} g '
        '(${reserveMassG.toStringAsFixed(1)} g reserve on ${targetMassG.toStringAsFixed(1)} g target).',
      );
    }
    if (isIncomplete) {
      warnings.insert(
        0,
        'Mass budget INCOMPLETE: unresolved mass for ${unresolved.join(', ')}.',
      );
    }

    return MassBudgetResult(
      targetMassG: targetMassG,
      reserveMassG: reserveMassG,
      knownMassG: knownMassG,
      remainingBeforeReserveG: remainingBeforeReserve,
      reserveAdjustedBalanceG: reserveAdjustedBalance,
      isDeficit: isDeficit,
      isIncomplete: isIncomplete,
      unresolvedComponentIds: List<String>.unmodifiable(unresolved),
      provisionalOrDerivedIds: List<String>.unmodifiable(uncertain),
      subsystemBreakdownG: Map<String, double>.unmodifiable(subsystemTotals),
      lineItems: List<MassLineItem>.unmodifiable(items),
      warnings: List<String>.unmodifiable(warnings),
    );
  }
}
