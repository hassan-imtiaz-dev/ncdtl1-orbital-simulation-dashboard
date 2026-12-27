import 'dart:convert';

import 'package:orbital_simulation_dashboard/ops/mission_ops_models.dart';

/// Deterministic fixed-precision CSV & JSON serializers for Task 04 Mission Ops.
abstract final class MissionOpsExporter {
  static String passesToCsv(MissionOpsResult res) {
    final buf = StringBuffer()
      ..writeln('# mission=NCDTL-1-Task04')
      ..writeln('# evidence_mode=${res.config.rfConfig.evidenceMode.name}')
      ..writeln('# antenna_pattern=${res.config.rfConfig.spacecraftAntennaPattern.name}')
      ..writeln(
        'pass_no,aos_utc,los_utc,duration_s,max_el_deg,min_range_km,prepos_az_deg,'
        'neg_ul_margin_s,neg_dl_margin_s,'
        'min_ul_margin_db,max_ul_margin_db,min_dl_margin_db,max_dl_margin_db,'
        'max_dl_doppler_hz,max_ground_boresight_err_deg,rate_clipped,zenith_ambiguity,'
        'cmd_ul_closed,hk_dl_closed,img_dl_closed,bytes_downlinked,block_reasons',
      );
    for (final p in res.passes) {
      buf.writeln(
        '${p.passNumber},${p.aosUtc.toIso8601String()},${p.losUtc.toIso8601String()},'
        '${p.durationSeconds.toStringAsFixed(2)},${p.maxElevationDeg.toStringAsFixed(3)},'
        '${p.minSlantRangeKm.toStringAsFixed(3)},${p.prePositionedAzDeg.toStringAsFixed(2)},'
        '${p.negUlMarginSeconds},${p.negDlMarginSeconds},'
        '${p.minUlMarginDb.toStringAsFixed(2)},${p.maxUlMarginDb.toStringAsFixed(2)},'
        '${p.minDlMarginDb.toStringAsFixed(2)},${p.maxDlMarginDb.toStringAsFixed(2)},'
        '${p.maxDopplerDlHz.toStringAsFixed(2)},${p.maxGroundBoresightErrDeg.toStringAsFixed(3)},'
        '${p.rateClipped},${p.zenithAmbiguity},'
        '${p.cmdUplinkClosed},${p.hkDownlinkClosed},${p.imageDownlinkClosed},'
        '${p.bytesDownlinked},"${p.blockReasons.join('; ').replaceAll('"', '""')}"',
      );
    }
    return buf.toString();
  }

  static String capturesToCsv(MissionOpsResult res) {
    final buf = StringBuffer()
      ..writeln('# camera=${res.config.cameraProfile.id.code}')
      ..writeln(
        't_s,utc,target_id,status,off_nadir_deg,target_sun_elev_deg,'
        'boresight_error_deg,image_id,size_bytes,sha256,reason',
      );
    for (final c in res.captureLogs) {
      buf.writeln(
        '${c.tSeconds.toStringAsFixed(0)},${c.utc.toIso8601String()},${c.targetId},'
        '${c.status},${c.offNadirDeg.toStringAsFixed(3)},'
        '${c.targetSunElevDeg.toStringAsFixed(3)},${c.boresightErrorDeg.toStringAsFixed(4)},'
        '${c.imageRecord?.imageId ?? ''},${c.imageRecord?.sizeBytes ?? 0},'
        '${c.imageRecord?.sha256Hex ?? ''},"${c.reason.replaceAll('"', '""')}"',
      );
    }
    return buf.toString();
  }

  static String thermalViolationsToCsv(MissionOpsResult res) {
    final buf = StringBuffer()
      ..writeln('# total_episodes=${res.thermalViolations.length}')
      ..writeln('# total_violation_s=${res.totalThermalViolationSeconds}')
      ..writeln('limit_label,start_utc,end_utc,start_s,end_s,duration_s,extreme_temp_degC');
    for (final v in res.thermalViolations) {
      buf.writeln(
        '${v.limitLabel},${v.startUtc.toIso8601String()},${v.endUtc.toIso8601String()},'
        '${v.startSeconds},${v.endSeconds},${v.durationSeconds},'
        '${v.extremeTempDegC.toStringAsFixed(3)}',
      );
    }
    return buf.toString();
  }

  static String telemetryDecimatedToCsv(MissionOpsResult res) {
    final buf = StringBuffer()
      ..writeln('# stride_s=${res.config.decimationStrideSeconds}')
      ..writeln(
        't_s,utc,lat_deg,lon_deg,alt_km,sunlit,obsw_mode,att_mode,'
        'pointing_err_deg,max_hw_nms,soc_pct,e_batt_wh,base_load_w,cam_load_w,'
        'radio_dc_w,radio_heat_w,ts_degC,tb_degC,in_pass,ist_az_deg,ist_el_deg,'
        'mount_az_deg,mount_el_deg,mount_err_deg,dl_margin_db,ul_margin_db,'
        'dl_doppler_hz,queued_B,delivered_B',
      );
    for (final s in res.telemetryDecimated) {
      buf.writeln(
        '${s.tSeconds.toStringAsFixed(0)},${s.utc.toIso8601String()},'
        '${s.satLatDeg.toStringAsFixed(4)},${s.satLonDeg.toStringAsFixed(4)},'
        '${s.satAltKm.toStringAsFixed(3)},${s.sunlit},${s.mode.name},${s.attitudeMode.name},'
        '${s.pointingErrorDeg.toStringAsFixed(4)},${s.maxWheelMomentumNms.toStringAsExponential(4)},'
        '${s.batterySocPct.toStringAsFixed(3)},${s.batteryEnergyWh.toStringAsFixed(4)},'
        '${s.baselineLoadW.toStringAsFixed(3)},${s.cameraLoadW.toStringAsFixed(3)},'
        '${s.radioDcLoadW.toStringAsFixed(3)},${s.radioWasteHeatW.toStringAsFixed(3)},'
        '${s.structureTempDegC.toStringAsFixed(3)},${s.batteryTempDegC.toStringAsFixed(3)},'
        '${s.inIstPass},${s.istAzDeg.toStringAsFixed(2)},${s.istElDeg.toStringAsFixed(2)},'
        '${s.mountAzDeg.toStringAsFixed(2)},${s.mountElDeg.toStringAsFixed(2)},'
        '${s.mountBoresightErrDeg.toStringAsFixed(3)},'
        '${s.dlMarginDb?.toStringAsFixed(2) ?? ''},'
        '${s.ulMarginDb?.toStringAsFixed(2) ?? ''},'
        '${s.dlDopplerHz?.toStringAsFixed(2) ?? ''},'
        '${s.queuedBytes},${s.deliveredBytes}',
      );
    }
    return buf.toString();
  }

  static String summaryToJson(MissionOpsResult res) {
    final first = res.deliveredImages.isEmpty ? null : res.deliveredImages.first;
    final map = <String, dynamic>{
      'runtime_ms': res.elapsedComputeMs,
      'duration_s': res.config.durationSeconds,
      'evidence_mode': res.config.rfConfig.evidenceMode.name,
      'sc_antenna_pattern': res.config.rfConfig.spacecraftAntennaPattern.name,
      'camera_profile': res.config.cameraProfile.id.code,
      'feed_forward_enabled': res.config.enableTargetPointFeedForward,
      'ist_passes': res.passes.length,
      'cmd_uplink_closed_passes': res.cmdUplinkClosedPassCount,
      'hk_downlink_closed_passes': res.hkDownlinkClosedPassCount,
      'img_downlink_closed_passes': res.imageDownlinkClosedPassCount,
      'capture_opportunities': res.captureOpportunities,
      'capture_attempts': res.captureAttempts,
      'capture_successes': res.captureSuccesses,
      'abort_counts_by_reason': res.abortCountsByReason,
      'images_generated': res.imagesGenerated.length,
      'images_delivered': res.deliveredImages.length,
      'first_delivered_image': first == null
          ? null
          : <String, dynamic>{
              'image_id': first.imageRecord.imageId,
              'capture_utc': first.imageRecord.captureUtc.toIso8601String(),
              'delivery_utc': first.deliveryUtc.toIso8601String(),
              'passes_used': first.passesUsed,
              'unique_bytes': first.uniqueBytesDelivered,
              'total_chunks': first.totalChunks,
              'original_sha256': first.originalSha256Hex,
              'reconstructed_sha256': first.reconstructedSha256Hex,
              'digest_matches': first.digestMatches,
            },
      'min_soc_pct': res.minSocPct,
      'safe_entries': res.safeEntryCount,
      'min_ts_degC': res.minTsDegC,
      'max_ts_degC': res.maxTsDegC,
      'min_tb_degC': res.minTbDegC,
      'max_tb_degC': res.maxTbDegC,
      'thermal_violation_episodes': res.thermalViolations.length,
      'thermal_violation_total_s': res.totalThermalViolationSeconds,
      'max_capture_pointing_error_deg': res.maxCapturePointingErrorDeg,
      'max_wheel_momentum_nms': res.maxWheelMomentumNms,
      'energy_conservation_residual_ratio': res.energyConservationResidualRatio,
      'total_bytes_generated': res.totalBytesGenerated,
      'total_bytes_downlinked': res.totalBytesDownlinked,
      'total_bytes_received_on_ground': res.totalBytesReceivedOnGround,
      'duplicate_packets_ignored': res.duplicatePacketsIgnored,
      'byte_balance_ok': res.byteBalanceOk,
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }
}
