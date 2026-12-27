import 'dart:convert';

import 'package:orbital_simulation_dashboard/budgets/data_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/mass_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/power_energy_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/rf_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/volume_budget.dart';
import 'package:orbital_simulation_dashboard/interfaces/issue_register.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';

/// Pure-Dart BOM CSV, Spacecraft Config JSON, Budgets CSV, and Issue Register
/// CSV serializers.
abstract final class SpacecraftExporter {
  static String bomToCsv(
    SpacecraftConfig config,
    MassBudgetResult massBudget,
  ) {
    final buf = StringBuffer()
      ..writeln('# mission=NCDTL-1')
      ..writeln('# camera_preset=${config.cameraPreset.name}')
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
        'camera_preset': config.cameraPreset.name,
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

  /// Exports all 5 live spacecraft budgets (Mass, Volume, Power, Data, RF)
  /// with explicit units, statuses, margins, and warnings.
  static String budgetsToCsv({
    required MassBudgetResult mass,
    required VolumeBudgetResult volume,
    required PowerEnergyBudgetResult power,
    required DataBudgetResult data,
    required RfBudgetResult rf,
  }) {
    final buf = StringBuffer()
      ..writeln('# mission=NCDTL-1')
      ..writeln('# note=Includes incomplete, derived, provisional, and assumed warnings')
      ..writeln('budget,metric,value,unit,target_or_limit,margin,status,notes');

    void row(
      String budget,
      String metric,
      String value,
      String unit,
      String target,
      String margin,
      String status,
      String notes,
    ) {
      buf.writeln(
        '${_csvCell(budget)},${_csvCell(metric)},${_csvCell(value)},'
        '${_csvCell(unit)},${_csvCell(target)},${_csvCell(margin)},'
        '${_csvCell(status)},${_csvCell(notes)}',
      );
    }

    row(
      'Mass',
      'Known Mass',
      mass.knownMassG.toStringAsFixed(2),
      'g',
      '${mass.targetMassG.toStringAsFixed(1)} g (10% reserve ${mass.reserveMassG.toStringAsFixed(1)} g)',
      mass.reserveAdjustedBalanceG.toStringAsFixed(2),
      mass.statusLabel,
      'Unresolved: ${mass.unresolvedComponentIds.join(';')}',
    );
    row(
      'Volume',
      'Known Bounding-Box Volume',
      volume.knownVolumeMm3.toStringAsFixed(2),
      'mm^3',
      volume.referenceEnvelopeMm3.toStringAsFixed(0),
      volume.remainingEnvelopeMm3.toStringAsFixed(2),
      volume.statusLabel,
      'Fill ${volume.fillPercent.toStringAsFixed(2)}%; NOT a fit check; unknown: ${volume.unknownDimensionComponentIds.join(';')}',
    );
    row(
      'Power',
      'Orbit Net Energy (${power.input.mode.label})',
      power.netEnergyWhPerOrbit.toStringAsFixed(4),
      'Wh/orbit',
      '>= 0.0 Wh/orbit',
      power.netEnergyWhPerOrbit.toStringAsFixed(4),
      power.statusLabel,
      'P_gen=${power.input.pGenW.toStringAsFixed(2)} W (derived), P_load=${power.input.pLoadW.toStringAsFixed(2)} W (D05-C), Battery=${power.batteryVariant.label}; static balance only',
    );
    row(
      'Data',
      'Image Size vs Pass Capacity (${data.input.mode.label})',
      '${data.rawImageBytes} / ${data.passCapacityBytes.toStringAsFixed(0)}',
      'B',
      '<= 1 pass ideal',
      '${data.passEquivalentsCeiling} pass-equivalents (exact ${data.passEquivalentsExact.toStringAsFixed(3)})',
      data.statusLabel,
      'Queue ${data.queuedTotalBytes} B (${data.queuePassEquivalentsCeiling} passes)',
    );
    row(
      'RF',
      'Link Margin (${rf.input.mode.label})',
      rf.linkMarginDb.toStringAsFixed(2),
      'dB',
      '>= 0.0 dB',
      rf.linkMarginDb.toStringAsFixed(2),
      rf.statusLabel,
      'L_FS=${rf.freeSpacePathLossDb.toStringAsFixed(2)} dB at ${rf.input.frequencyMhz.toStringAsFixed(2)} MHz, ${rf.input.slantRangeKm.toStringAsFixed(2)} km; ASSUMED - replace with D05-C',
    );
    return buf.toString();
  }

  /// Exports the combined Issue Register (seeded CSV + live fit/test issues).
  static String issueRegisterToCsv(List<IssueRegisterItem> issues) {
    final buf = StringBuffer()
      ..writeln('# mission=NCDTL-1')
      ..writeln('# total_issues=${issues.length}')
      ..writeln('id,severity,source,owner,description,status,action,auto_generated');
    for (final i in issues) {
      buf.writeln(
        '${_csvCell(i.id)},${_csvCell(i.severity.label)},${_csvCell(i.source)},'
        '${_csvCell(i.owner)},${_csvCell(i.description)},${_csvCell(i.status)},'
        '${_csvCell(i.action)},${i.autoGenerated}',
      );
    }
    return buf.toString();
  }

  static String _csvCell(String raw) {
    if (raw.contains(',') || raw.contains('"') || raw.contains('\n')) {
      return '"${raw.replaceAll('"', '""')}"';
    }
    return raw;
  }
}
