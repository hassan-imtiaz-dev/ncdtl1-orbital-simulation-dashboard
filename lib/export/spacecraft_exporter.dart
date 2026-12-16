import 'dart:convert';

import 'package:orbital_simulation_dashboard/budgets/mass_budget.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';

/// Pure-Dart BOM CSV and spacecraft configuration JSON serializers.
abstract final class SpacecraftExporter {
  static String bomToCsv(
    SpacecraftConfig config,
    MassBudgetResult massBudget,
  ) {
    final buf = StringBuffer()
      ..writeln('# mission=NCDTL-1')
      ..writeln('# status=${massBudget.statusLabel}')
      ..writeln('# target_mass_g=${massBudget.targetMassG.toStringAsFixed(1)}')
      ..writeln('# reserve_mass_g=${massBudget.reserveMassG.toStringAsFixed(1)}')
      ..writeln('# known_mass_g=${massBudget.knownMassG.toStringAsFixed(1)}')
      ..writeln(
        '# remaining_before_reserve_g=${massBudget.remainingBeforeReserveG.toStringAsFixed(1)}',
      )
      ..writeln(
        '# reserve_adjusted_balance_g=${massBudget.reserveAdjustedBalanceG.toStringAsFixed(1)}',
      )
      ..writeln(
        '# unresolved_components=${massBudget.unresolvedComponentIds.join(';')}',
      )
      ..writeln(
        'component_id,name,subsystem,quantity,instance_ids,parent_id,'
        'unit_mass_g,total_mass_g,mass_status,dim_x_mm,dim_y_mm,dim_z_mm,'
        'dim_status,avg_power_w,power_status,source',
      );

    for (final c in config.components) {
      final line = massBudget.lineItems.firstWhere(
        (l) => l.componentId == c.componentId,
      );
      final unitMassStr = line.includedInParent
          ? 'included_in_parent'
          : (line.unitMassG?.toStringAsFixed(2) ?? 'null');
      final totalMassStr = line.includedInParent
          ? '0.00_parent'
          : (line.totalMassG?.toStringAsFixed(2) ?? 'null');

      buf.writeln(
        '${_csvCell(c.componentId)},'
        '${_csvCell(c.name)},'
        '${_csvCell(c.subsystem)},'
        '${c.quantity},'
        '${_csvCell(c.instanceIds.join(';'))},'
        '${_csvCell(c.parentId ?? '')},'
        '${_csvCell(unitMassStr)},'
        '${_csvCell(totalMassStr)},'
        '${_csvCell(c.massG.status.wireName)},'
        '${c.dimensionsMm.x?.toStringAsFixed(2) ?? 'null'},'
        '${c.dimensionsMm.y?.toStringAsFixed(2) ?? 'null'},'
        '${c.dimensionsMm.z?.toStringAsFixed(2) ?? 'null'},'
        '${_csvCell(c.dimensionsMm.status.wireName)},'
        '${c.power.avgW?.toStringAsFixed(3) ?? 'null'},'
        '${_csvCell(c.power.status.wireName)},'
        '${_csvCell(c.source)}',
      );
    }
    return buf.toString();
  }

  static String configToJson(
    SpacecraftConfig config,
    MassBudgetResult massBudget,
  ) =>
      const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
        'mission': 'NCDTL-1',
        'battery_variant': <String, dynamic>{
          'capacity_wh': config.batteryVariant.capacityWh,
          'label': config.batteryVariant.label,
          'status': config.batteryVariant.status.wireName,
        },
        'mass_budget_summary': <String, dynamic>{
          'status': massBudget.statusLabel,
          'target_mass_g': massBudget.targetMassG,
          'reserve_mass_g': massBudget.reserveMassG,
          'known_mass_g': massBudget.knownMassG,
          'remaining_before_reserve_g': massBudget.remainingBeforeReserveG,
          'reserve_adjusted_balance_g': massBudget.reserveAdjustedBalanceG,
          'is_deficit': massBudget.isDeficit,
          'is_incomplete': massBudget.isIncomplete,
          'unresolved_component_ids': massBudget.unresolvedComponentIds,
          'warnings': massBudget.warnings,
        },
        'components': config.components.map((c) => c.toJson()).toList(),
      });

  static String _csvCell(String raw) {
    if (raw.contains(',') || raw.contains('"') || raw.contains('\n')) {
      return '"${raw.replaceAll('"', '""')}"';
    }
    return raw;
  }
}
