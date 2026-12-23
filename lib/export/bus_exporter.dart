import 'dart:convert';

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/event_log.dart';
import 'package:orbital_simulation_dashboard/bus/sim/scenarios.dart';
import 'package:orbital_simulation_dashboard/bus/sim/telemetry_snapshot.dart';

/// Deterministic CSV and JSON serializers for Task 03 Bus Simulator telemetry,
/// configuration, OBSW event log, and Verification Matrix rows (`L03 s33`).
abstract final class BusExporter {
  /// Exports full 1 s bus telemetry CSV with explicit units in every header name.
  static String telemetryToCsv(BusSimulationRunResult run) {
    final buf = StringBuffer()
      ..writeln('# mission=NCDTL-1')
      ..writeln('# scenario=${run.scenarioId} (${run.scenarioTitle})')
      ..writeln('# orbit=${run.orbitSourceLabel}')
      ..writeln('# target_mode=${run.targetMode.label}')
      ..writeln('# integrator=${run.integratorName}')
      ..writeln('# seed=${run.seed}')
      ..writeln('# output_step_s=${run.outputStepSeconds.toStringAsFixed(2)}')
      ..writeln('# attitude_substep_s=${run.attitudeSubStepSeconds.toStringAsFixed(4)}')
      ..writeln(
        '# energy_conservation_residual_ratio=${run.conservationResidualRatio.toStringAsExponential(4)}',
      )
      ..writeln(
        'step,t_s,utc,mode,eclipse,'
        'p_plus_x_w,p_minus_x_w,p_plus_y_w,p_minus_y_w,p_array_w,p_bus_gen_w,'
        'p_load_demanded_w,p_load_served_w,p_wheel_w,p_rod_w,p_actuator_total_w,'
        'e_batt_wh,soc_pct,e_curtailed_cum_wh,e_unserved_cum_wh,conservation_residual,'
        'ts_k,tb_k,ts_degC,tb_degC,q_solar_w,q_cond_s_to_b_w,q_rad_w,'
        'q_internal_s_w,q_internal_b_w,q_disturb_w,limit_flags,'
        'q0_w,q1_x,q2_y,q3_z,wx_rad_s,wy_rad_s,wz_rad_s,'
        'gyro_meas_x_rad_s,gyro_meas_y_rad_s,gyro_meas_z_rad_s,'
        'hw_x_nms,hw_y_nms,hw_z_nms,'
        'wheel_torque_x_nm,wheel_torque_y_nm,wheel_torque_z_nm,'
        'bus_torque_x_nm,bus_torque_y_nm,bus_torque_z_nm,'
        'pointing_error_deg,motor_rail_v,wheels_enabled,health_good,pointing_fault',
      );

    for (final s in run.snapshots) {
      final limitFlags = s.thermalLimitWarnings.isEmpty
          ? 'NONE'
          : s.thermalLimitWarnings.join(' | ');
      buf
        ..write(s.stepIndex)
        ..write(',')
        ..write(s.tSeconds.toStringAsFixed(1))
        ..write(',')
        ..write(s.timestampUtc.toIso8601String())
        ..write(',')
        ..write(s.mode.label)
        ..write(',')
        ..write(s.eclipse ? 1 : 0)
        ..write(',')
        ..write(s.facePlusXW.toStringAsFixed(4))
        ..write(',')
        ..write(s.faceMinusXW.toStringAsFixed(4))
        ..write(',')
        ..write(s.facePlusYW.toStringAsFixed(4))
        ..write(',')
        ..write(s.faceMinusYW.toStringAsFixed(4))
        ..write(',')
        ..write(s.arrayPowerW.toStringAsFixed(4))
        ..write(',')
        ..write(s.busGenPowerW.toStringAsFixed(4))
        ..write(',')
        ..write(s.enabledLoadW.toStringAsFixed(4))
        ..write(',')
        ..write(s.servedLoadW.toStringAsFixed(4))
        ..write(',')
        ..write(s.wheelPowerW.toStringAsFixed(4))
        ..write(',')
        ..write(s.rodPowerW.toStringAsFixed(4))
        ..write(',')
        ..write(s.actuatorTotalPowerW.toStringAsFixed(4))
        ..write(',')
        ..write(s.batteryEnergyWh.toStringAsFixed(7))
        ..write(',')
        ..write(s.batterySocPct.toStringAsFixed(5))
        ..write(',')
        ..write(s.curtailedEnergyCumWh.toStringAsExponential(5))
        ..write(',')
        ..write(s.unservedEnergyCumWh.toStringAsExponential(5))
        ..write(',')
        ..write(s.conservationResidualRatio.toStringAsExponential(3))
        ..write(',')
        ..write(s.structureTempK.toStringAsFixed(4))
        ..write(',')
        ..write(s.batteryTempK.toStringAsFixed(4))
        ..write(',')
        ..write(s.structureTempDegC.toStringAsFixed(4))
        ..write(',')
        ..write(s.batteryTempDegC.toStringAsFixed(4))
        ..write(',')
        ..write(s.qSolarW.toStringAsFixed(4))
        ..write(',')
        ..write(s.qCondStructureToBatteryW.toStringAsFixed(4))
        ..write(',')
        ..write(s.qRadW.toStringAsFixed(4))
        ..write(',')
        ..write(s.qInternalStructureW.toStringAsFixed(4))
        ..write(',')
        ..write(s.qInternalBatteryW.toStringAsFixed(4))
        ..write(',')
        ..write(s.qDisturbanceW.toStringAsFixed(4))
        ..write(',')
        ..write(_csvCell(limitFlags))
        ..write(',')
        ..write(s.quaternion.w.toStringAsFixed(6))
        ..write(',')
        ..write(s.quaternion.x.toStringAsFixed(6))
        ..write(',')
        ..write(s.quaternion.y.toStringAsFixed(6))
        ..write(',')
        ..write(s.quaternion.z.toStringAsFixed(6))
        ..write(',')
        ..write(s.omegaBodyRadS.x.toStringAsFixed(6))
        ..write(',')
        ..write(s.omegaBodyRadS.y.toStringAsFixed(6))
        ..write(',')
        ..write(s.omegaBodyRadS.z.toStringAsFixed(6))
        ..write(',')
        ..write(s.gyroMeasRadS.x.toStringAsFixed(6))
        ..write(',')
        ..write(s.gyroMeasRadS.y.toStringAsFixed(6))
        ..write(',')
        ..write(s.gyroMeasRadS.z.toStringAsFixed(6))
        ..write(',')
        ..write(s.wheelMomentumNms.x.toStringAsExponential(5))
        ..write(',')
        ..write(s.wheelMomentumNms.y.toStringAsExponential(5))
        ..write(',')
        ..write(s.wheelMomentumNms.z.toStringAsExponential(5))
        ..write(',')
        ..write(s.wheelCommandTorqueNm.x.toStringAsExponential(5))
        ..write(',')
        ..write(s.wheelCommandTorqueNm.y.toStringAsExponential(5))
        ..write(',')
        ..write(s.wheelCommandTorqueNm.z.toStringAsExponential(5))
        ..write(',')
        ..write(s.busReactionTorqueNm.x.toStringAsExponential(5))
        ..write(',')
        ..write(s.busReactionTorqueNm.y.toStringAsExponential(5))
        ..write(',')
        ..write(s.busReactionTorqueNm.z.toStringAsExponential(5))
        ..write(',')
        ..write(s.pointingErrorDeg.toStringAsFixed(4))
        ..write(',')
        ..write(s.motorRailV.toStringAsFixed(2))
        ..write(',')
        ..write(s.wheelsEnabled ? 1 : 0)
        ..write(',')
        ..write(s.healthGood ? 1 : 0)
        ..write(',')
        ..writeln(s.pointingFaultFlagged ? 1 : 0);
    }

    return buf.toString();
  }

  /// Exports active bus simulation configuration + all tagged parameters JSON.
  static String configToJson({
    required BusSimulationConfig config,
    required BusSimulationRunResult run,
  }) =>
      const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
        'mission': 'NCDTL-1',
        'scenario_id': config.scenarioId.code,
        'scenario_title': config.scenarioTitle,
        'duration_s': config.durationSeconds,
        'output_step_s': run.outputStepSeconds,
        'attitude_substep_s': run.attitudeSubStepSeconds,
        'integrator': run.integratorName,
        'seed': config.seed,
        'orbit_source': run.orbitSourceLabel,
        'target_mode': config.targetMode.name,
        'start_at_nadir': config.startAtNadir,
        'include_actuator_power_in_load': config.includeActuatorPowerInLoad,
        'initial_conditions': <String, dynamic>{
          'quaternion': config.initialQuaternion.toList(),
          'omega_body_rad_s': <double>[
            config.initialOmegaBodyRadS.x,
            config.initialOmegaBodyRadS.y,
            config.initialOmegaBodyRadS.z,
          ],
          'battery_energy_wh': config.initialBatteryEnergyWh,
          'battery_capacity_wh': config.batteryCapacityWh,
          'structure_temp_k': config.initialStructureTempK,
          'battery_temp_k': config.initialBatteryTempK,
          'thermal_absorbing_face': config.thermalAbsorbingFace.label,
          'motor_rail_v': config.motorRailV,
          'wheels_enabled': config.wheelsEnabled,
          'wheel_count': config.wheelCount,
        },
        'summary_energy_ledger_wh': <String, dynamic>{
          'solar_array_wh': run.cumSolarArrayWh,
          'bus_gen_wh': run.cumBusGenWh,
          'demand_wh': run.cumDemandWh,
          'served_wh': run.cumServedWh,
          'unserved_wh': run.cumUnservedWh,
          'curtailed_wh': run.cumCurtailedWh,
          'eps_loss_wh': run.cumEpsLossWh,
          'battery_loss_wh': run.cumBatteryLossWh,
          'losses_wh': run.cumLossWh,
          'delta_battery_wh': run.cumDeltaBatteryWh,
          'conservation_reference_wh': run.conservationReferenceWh,
          'conservation_residual_ratio': run.conservationResidualRatio,
        },
        'parameters': BusParameters.catalog
            .map(
              (p) => <String, dynamic>{
                'id': p.id,
                'group': p.group,
                'name': p.name,
                'value': p.value,
                'display_value': p.displayValue,
                'unit': p.unit,
                'tag': p.tag.code,
                'qualifier': p.qualifier,
                'slide': p.slideRef,
              },
            )
            .toList(),
      });

  /// Exports OBSW command & guard event log CSV (`L03 s27–s28`).
  static String eventLogToCsv(List<ObswEventEntry> entries) {
    final buf = StringBuffer()
      ..writeln('# mission=NCDTL-1')
      ..writeln('# obsw_events=${entries.length}')
      ..writeln('t_s,utc,mode,command_id,decision,reason,inhibited_loads');
    for (final e in entries) {
      buf.writeln(
        '${e.tSeconds.toStringAsFixed(1)},'
        '${e.timestampUtc.toIso8601String()},'
        '${e.mode.label},'
        '${_csvCell(e.commandId)},'
        '${e.kind.label},'
        '${_csvCell(e.reason)},'
        '${_csvCell(e.inhibitedLoads.join(';'))}',
      );
    }
    return buf.toString();
  }

  /// Exports Verification Matrix (`VT-ID` rows) CSV.
  static String vtResultsToCsv(List<Map<String, String>> rows) {
    final buf = StringBuffer()
      ..writeln('# mission=NCDTL-1 Task 03 Verification Matrix')
      ..writeln('vt_id,condition,expected,actual,error,tolerance,status');
    for (final r in rows) {
      buf.writeln(
        '${_csvCell(r['vt_id'] ?? '')},'
        '${_csvCell(r['condition'] ?? '')},'
        '${_csvCell(r['expected'] ?? '')},'
        '${_csvCell(r['actual'] ?? '')},'
        '${_csvCell(r['error'] ?? '')},'
        '${_csvCell(r['tolerance'] ?? '')},'
        '${_csvCell(r['status'] ?? '')}',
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
