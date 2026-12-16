import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

/// Per-component bounding-box volume line item.
final class VolumeLineItem {
  const VolumeLineItem({
    required this.componentId,
    required this.name,
    required this.subsystem,
    required this.quantity,
    required this.unitVolumeMm3,
    required this.totalVolumeMm3,
    required this.status,
    required this.excludedAsEnvelope,
    required this.includedInParent,
    required this.source,
  });

  final String componentId;
  final String name;
  final String subsystem;
  final int quantity;
  final double? unitVolumeMm3;
  final double? totalVolumeMm3;
  final DataStatus status;
  final bool excludedAsEnvelope;
  final bool includedInParent;
  final String source;
}

/// Complete 1U CubeSat bounding-box volume budget (Section 4.2).
///
/// Note: bounding-box volume fill is NOT a 3D physical fit check.
final class VolumeBudgetResult {
  const VolumeBudgetResult({
    required this.referenceEnvelopeMm3,
    required this.knownVolumeMm3,
    required this.remainingEnvelopeMm3,
    required this.fillRatio,
    required this.isOverEnvelope,
    required this.isIncomplete,
    required this.unknownDimensionComponentIds,
    required this.lineItems,
    required this.warnings,
  });

  final double referenceEnvelopeMm3;
  final double knownVolumeMm3;
  final double remainingEnvelopeMm3;
  final double fillRatio;
  final bool isOverEnvelope;
  final bool isIncomplete;
  final List<String> unknownDimensionComponentIds;
  final List<VolumeLineItem> lineItems;
  final List<String> warnings;

  double get fillPercent => fillRatio * 100.0;

  String get statusLabel {
    if (isIncomplete && isOverEnvelope) return 'INCOMPLETE + DEFICIT';
    if (isOverEnvelope) return 'DEFICIT';
    if (isIncomplete) return 'INCOMPLETE';
    return 'OK';
  }
}

/// Pure-Dart bounding-box volume budget calculator.
abstract final class VolumeBudgetCalculator {
  static VolumeBudgetResult compute(
    SpacecraftConfig config, {
    double referenceEnvelopeMm3 = SpacecraftConstants.referenceEnvelopeVolumeMm3,
  }) {
    var knownVolumeMm3 = 0.0;
    final unknownIds = <String>[];
    final items = <VolumeLineItem>[];
    final warnings = <String>[
      'Volume fill is NOT a fit check — verify 3D bounding-box overlaps, clearances, and harness routing in Section 5.',
    ];

    for (final c in config.components) {
      final isEnvelope = c.componentId == 'C01';
      final includedInParent = c.massG.includedInParent ||
          c.dimensionsMm.status == DataStatus.includedInParent;
      final unitVol = c.dimensionsMm.volumeMm3;

      double? totalVol;
      if (isEnvelope) {
        // C01 is the 100 x 100 x 113.5 mm outer reference structure itself.
        totalVol = null;
      } else if (includedInParent) {
        totalVol = 0.0;
      } else if (unitVol == null) {
        if (c.quantity > 0) {
          unknownIds.add(c.componentId);
          warnings.add(
            '${c.componentId} (${c.name}) dimensions are ${c.dimensionsMm.status.wireName} '
            '(${c.dimensionsMm.source}); excluded from volume total.',
          );
        }
      } else {
        totalVol = unitVol * c.quantity;
        knownVolumeMm3 += totalVol;
      }

      items.add(
        VolumeLineItem(
          componentId: c.componentId,
          name: c.name,
          subsystem: c.subsystem,
          quantity: c.quantity,
          unitVolumeMm3: isEnvelope ? unitVol : unitVol,
          totalVolumeMm3: totalVol,
          status: c.dimensionsMm.status,
          excludedAsEnvelope: isEnvelope,
          includedInParent: includedInParent,
          source: c.dimensionsMm.source,
        ),
      );
    }

    final remaining = referenceEnvelopeMm3 - knownVolumeMm3;
    final fillRatio =
        referenceEnvelopeMm3 > 0 ? knownVolumeMm3 / referenceEnvelopeMm3 : 0.0;
    final isOver = remaining < 0.0;
    final isIncomplete = unknownIds.isNotEmpty;

    if (isIncomplete) {
      warnings.insert(
        0,
        'Volume budget INCOMPLETE: unknown dimensions for ${unknownIds.join(', ')}.',
      );
    }
    if (isOver) {
      warnings.insert(
        0,
        'Volume exceeds 1U reference envelope by ${(-remaining).toStringAsFixed(0)} mm^3.',
      );
    }

    return VolumeBudgetResult(
      referenceEnvelopeMm3: referenceEnvelopeMm3,
      knownVolumeMm3: knownVolumeMm3,
      remainingEnvelopeMm3: remaining,
      fillRatio: fillRatio,
      isOverEnvelope: isOver,
      isIncomplete: isIncomplete,
      unknownDimensionComponentIds: List<String>.unmodifiable(unknownIds),
      lineItems: List<VolumeLineItem>.unmodifiable(items),
      warnings: List<String>.unmodifiable(warnings),
    );
  }
}
