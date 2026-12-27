import 'dart:convert';
import 'dart:io';

import 'package:orbital_simulation_dashboard/ops/mission_ops_config.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_engine.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_models.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';

/// Pure-Dart command-line runner for the 14-day (`1,209,600 s`) Task 04 coupled
/// mission operations simulation in both `EVIDENCE` and `FEASIBLE_TEST` modes.
Future<void> main(List<String> args) async {
  final outDir = Directory('docs/submission_task04/logs');
  if (!outDir.existsSync()) {
    outDir.createSync(recursive: true);
  }

  final spacecraftConfig =
      await ComponentLibraryLoader.loadFromDirectory('assets/components');

  stdout.writeln('=== NCDTL-1 Task 04 14-Day Coupled Mission Runner ===');
  stdout.writeln('Epoch: 2026-11-23T00:00:00Z | Duration: 14 days (1,209,600 s @ 1 s)');
  stdout.writeln('');

  // Run 1: EVIDENCE mode
  stdout.writeln('Running EVIDENCE mode (14 days)...');
  final evidenceCfg = MissionOpsConfig.evidenceBaseline();
  final evidenceRes = MissionOpsEngine.runSync(
    evidenceCfg,
    spacecraftConfig: spacecraftConfig,
  );
  _writeRunArtifacts('evidence', evidenceRes, outDir);
  _printSummary('EVIDENCE', evidenceRes);

  // Run 2: FEASIBLE_TEST mode
  stdout.writeln('Running FEASIBLE_TEST mode (14 days)...');
  final feasibleCfg = MissionOpsConfig.feasibleTest();
  final feasibleRes = MissionOpsEngine.runSync(
    feasibleCfg,
    spacecraftConfig: spacecraftConfig,
  );
  _writeRunArtifacts('feasible', feasibleRes, outDir);
  _printSummary('FEASIBLE_TEST', feasibleRes);

  final c09 = spacecraftConfig.byId('C09');
  final c10 = spacecraftConfig.byId('C10');
  final combinedSummary = <String, dynamic>{
    'c09_c10_evidence': <String, dynamic>{
      'c09_notes': c09?.notes,
      'c09_limits': c09?.limits,
      'c09_supports_437_mhz': evidenceRes.bandEvidence.c09Supports437Mhz,
      'c09_supports_145_9_mhz': evidenceRes.bandEvidence.c09Supports145_9Mhz,
      'c10_notes': c10?.notes,
      'c10_limits': c10?.limits,
      'c10_supports_437_mhz': evidenceRes.bandEvidence.c10Supports437Mhz,
      'c10_supports_145_9_mhz': evidenceRes.bandEvidence.c10Supports145_9Mhz,
      'evidence_notes': evidenceRes.bandEvidence.notes,
    },
    'evidence': _summaryToJson(evidenceRes),
    'feasible_test': _summaryToJson(feasibleRes),
  };
  File('${outDir.path}/mission_ops_summary.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(combinedSummary),
  );
  stdout.writeln('Wrote submission logs to ${outDir.path}/');
}

void _writeRunArtifacts(String prefix, MissionOpsResult res, Directory outDir) {
  // 1. Pass table CSV
  final passBuf = StringBuffer()
    ..writeln(
      'pass_no,aos_utc,los_utc,duration_s,max_el_deg,min_range_km,prepos_az_deg,'
      'neg_ul_margin_s,neg_dl_margin_s,'
      'min_ul_margin_db,max_ul_margin_db,min_dl_margin_db,max_dl_margin_db,'
      'max_dl_doppler_hz,max_ground_boresight_err_deg,rate_clipped,zenith_ambiguity,'
      'cmd_ul_closed,hk_dl_closed,img_dl_closed,bytes_downlinked,block_reasons',
    );
  for (final p in res.passes) {
    passBuf.writeln(
      '${p.passNumber},${p.aosUtc.toIso8601String()},${p.losUtc.toIso8601String()},'
      '${p.durationSeconds.toStringAsFixed(2)},${p.maxElevationDeg.toStringAsFixed(3)},'
      '${p.minSlantRangeKm.toStringAsFixed(3)},${p.prePositionedAzDeg.toStringAsFixed(2)},'
      '${p.negUlMarginSeconds},${p.negDlMarginSeconds},'
      '${p.minUlMarginDb.toStringAsFixed(2)},${p.maxUlMarginDb.toStringAsFixed(2)},'
      '${p.minDlMarginDb.toStringAsFixed(2)},${p.maxDlMarginDb.toStringAsFixed(2)},'
      '${p.maxDopplerDlHz.toStringAsFixed(2)},${p.maxGroundBoresightErrDeg.toStringAsFixed(3)},'
      '${p.rateClipped},${p.zenithAmbiguity},'
      '${p.cmdUplinkClosed},${p.hkDownlinkClosed},${p.imageDownlinkClosed},'
      '${p.bytesDownlinked},"${p.blockReasons.join('; ')}"',
    );
  }
  File('${outDir.path}/${prefix}_passes.csv')
      .writeAsStringSync(passBuf.toString());

  // 1b. Thermal limit violation episodes CSV
  final thmBuf = StringBuffer()
    ..writeln('limit_label,start_utc,end_utc,start_s,end_s,duration_s,extreme_temp_degC');
  for (final v in res.thermalViolations) {
    thmBuf.writeln(
      '${v.limitLabel},${v.startUtc.toIso8601String()},${v.endUtc.toIso8601String()},'
      '${v.startSeconds},${v.endSeconds},${v.durationSeconds},'
      '${v.extremeTempDegC.toStringAsFixed(3)}',
    );
  }
  File('${outDir.path}/${prefix}_thermal_violations.csv')
      .writeAsStringSync(thmBuf.toString());

  // 2. Capture log CSV
  final capBuf = StringBuffer()
    ..writeln(
      't_s,utc,target_id,status,off_nadir_deg,target_sun_elev_deg,'
      'boresight_error_deg,image_id,size_bytes,sha256,reason',
    );
  for (final c in res.captureLogs) {
    capBuf.writeln(
      '${c.tSeconds.toStringAsFixed(0)},${c.utc.toIso8601String()},${c.targetId},'
      '${c.status},${c.offNadirDeg.toStringAsFixed(3)},'
      '${c.targetSunElevDeg.toStringAsFixed(3)},${c.boresightErrorDeg.toStringAsFixed(4)},'
      '${c.imageRecord?.imageId ?? ''},${c.imageRecord?.sizeBytes ?? 0},'
      '${c.imageRecord?.sha256Hex ?? ''},"${c.reason}"',
    );
  }
  File('${outDir.path}/${prefix}_captures.csv')
      .writeAsStringSync(capBuf.toString());

  // 3. Decimated telemetry CSV
  final telBuf = StringBuffer()
    ..writeln(
      't_s,utc,lat_deg,lon_deg,alt_km,sunlit,obsw_mode,att_mode,'
      'pointing_err_deg,max_hw_nms,soc_pct,e_batt_wh,base_load_w,cam_load_w,'
      'radio_dc_w,radio_heat_w,ts_degC,tb_degC,in_pass,ist_az_deg,ist_el_deg,'
      'mount_az_deg,mount_el_deg,mount_err_deg,dl_margin_db,ul_margin_db,'
      'dl_doppler_hz,queued_B,delivered_B',
    );
  for (final s in res.telemetryDecimated) {
    telBuf.writeln(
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
  File('${outDir.path}/${prefix}_telemetry_decimated.csv')
      .writeAsStringSync(telBuf.toString());

  // 4. First delivered image binaries (if present)
  if (res.firstOriginalBytes != null) {
    File('${outDir.path}/${prefix}_first_original.bin')
        .writeAsBytesSync(res.firstOriginalBytes!);
  }
  if (res.deliveredImages.isNotEmpty) {
    File('${outDir.path}/${prefix}_first_reconstructed.bin')
        .writeAsBytesSync(res.deliveredImages.first.reconstructedBytes);
  }
}

void _printSummary(String label, MissionOpsResult res) {
  stdout.writeln('--- $label RESULTS ---');
  stdout.writeln('Runtime: ${res.elapsedComputeMs.toStringAsFixed(1)} ms');
  stdout.writeln(
    'Antenna pattern: ${res.config.rfConfig.spacecraftAntennaPattern.label}',
  );
  stdout.writeln('1) IST Passes: ${res.passes.length}');
  stdout.writeln('   Cmd uplink closed: ${res.cmdUplinkClosedPassCount}');
  stdout.writeln('   HK downlink closed: ${res.hkDownlinkClosedPassCount}');
  stdout.writeln('   Img downlink closed: ${res.imageDownlinkClosedPassCount}');
  final reasonHist = <String, int>{};
  for (final p in res.passes) {
    for (final r in p.blockReasons) {
      reasonHist[r] = (reasonHist[r] ?? 0) + 1;
    }
  }
  stdout.writeln('   Pass block reasons (pass count): $reasonHist');
  if (res.passes.isNotEmpty) {
    final minPassUl = res.passes.map((p) => p.minUlMarginDb).reduce((a, b) => a < b ? a : b);
    final maxPassUl = res.passes.map((p) => p.maxUlMarginDb).reduce((a, b) => a > b ? a : b);
    final minPassDl = res.passes.map((p) => p.minDlMarginDb).reduce((a, b) => a < b ? a : b);
    final maxPassDl = res.passes.map((p) => p.maxDlMarginDb).reduce((a, b) => a > b ? a : b);
    stdout.writeln(
      '   Pass margins across all ${res.passes.length} passes: '
      'UL=[${minPassUl.toStringAsFixed(2)}, ${maxPassUl.toStringAsFixed(2)}] dB, '
      'DL=[${minPassDl.toStringAsFixed(2)}, ${maxPassDl.toStringAsFixed(2)}] dB',
    );
    final negPasses = res.passes
        .where((p) => p.negDlMarginSeconds > 0 || p.negUlMarginSeconds > 0)
        .toList();
    stdout.writeln('   Passes with neg-margin seconds (${negPasses.length}):');
    for (final p in negPasses) {
      stdout.writeln(
        '     Pass ${p.passNumber}: negDL=${p.negDlMarginSeconds} s, '
        'negUL=${p.negUlMarginSeconds} s, '
        'minDL=${p.minDlMarginDb.toStringAsFixed(2)} dB, '
        'minUL=${p.minUlMarginDb.toStringAsFixed(2)} dB, '
        'prePosAz=${p.prePositionedAzDeg.toStringAsFixed(1)} deg',
      );
    }
  }
  stdout.writeln(
    '2) C09/C10 145.9 & 437 MHz evidence: '
    'C09=${res.bandEvidence.c09Supports145_9Mhz}/${res.bandEvidence.c09Supports437Mhz}, '
    'C10=${res.bandEvidence.c10Supports145_9Mhz}/${res.bandEvidence.c10Supports437Mhz}',
  );
  for (final n in res.bandEvidence.notes) {
    stdout.writeln('   Note: $n');
  }
  stdout.writeln(
    '3) Capture opportunities: ${res.captureOpportunities}, '
    'attempts: ${res.captureAttempts}, successes: ${res.captureSuccesses}, '
    'delivered: ${res.deliveredImages.length}',
  );
  stdout.writeln('   Aborts by reason: ${res.abortCountsByReason}');
  stdout.writeln(
    '   Thermal violations: ${res.thermalViolations.length} episodes, '
    'total=${res.totalThermalViolationSeconds} s',
  );
  if (res.deliveredImages.isNotEmpty) {
    final first = res.deliveredImages.first;
    stdout.writeln(
      '4) First delivered image: id=${first.imageRecord.imageId}, '
      'captureUtc=${first.imageRecord.captureUtc.toIso8601String()}, '
      'deliveryUtc=${first.deliveryUtc.toIso8601String()}, '
      'passesUsed=${first.passesUsed}, '
      'bytes=${first.uniqueBytesDelivered}, '
      'chunks=${first.totalChunks}, '
      'digestMatches=${first.digestMatches}',
    );
    stdout.writeln('   Original SHA-256:      ${first.originalSha256Hex}');
    stdout.writeln('   Reconstructed SHA-256: ${first.reconstructedSha256Hex}');
  } else {
    stdout.writeln('4) First delivered image: NONE (0 delivered)');
  }
  stdout.writeln(
    '5) Min SOC=${res.minSocPct.toStringAsFixed(3)} %, '
    'SAFE entries=${res.safeEntryCount}, '
    'Ts=[${res.minTsDegC.toStringAsFixed(2)}, ${res.maxTsDegC.toStringAsFixed(2)}] degC, '
    'Tb=[${res.minTbDegC.toStringAsFixed(2)}, ${res.maxTbDegC.toStringAsFixed(2)}] degC, '
    'Max capture pointing err=${res.maxCapturePointingErrorDeg.toStringAsFixed(4)} deg, '
    'Max wheel h=${res.maxWheelMomentumNms.toStringAsExponential(4)} N m s',
  );
  stdout.writeln(
    '6) Energy conservation residual ratio='
    '${res.energyConservationResidualRatio.toStringAsExponential(4)}, '
    'Bytes generated=${res.totalBytesGenerated}, '
    'downlinked=${res.totalBytesDownlinked}, '
    'received=${res.totalBytesReceivedOnGround}, '
    'dupsIgnored=${res.duplicatePacketsIgnored}, '
    'byteBalanceOk=${res.byteBalanceOk}',
  );
  stdout.writeln('');
}

Map<String, dynamic> _summaryToJson(MissionOpsResult res) {
  final blockHist = <String, int>{};
  for (final p in res.passes) {
    for (final r in p.blockReasons) {
      blockHist[r] = (blockHist[r] ?? 0) + 1;
    }
  }
  final first = res.deliveredImages.isEmpty ? null : res.deliveredImages.first;
  return <String, dynamic>{
    'runtime_ms': res.elapsedComputeMs,
    'evidence_mode': res.config.rfConfig.evidenceMode.name,
    'sc_antenna_pattern': res.config.rfConfig.spacecraftAntennaPattern.name,
    'ist_passes': res.passes.length,
    'cmd_uplink_closed_passes': res.cmdUplinkClosedPassCount,
    'hk_downlink_closed_passes': res.hkDownlinkClosedPassCount,
    'img_downlink_closed_passes': res.imageDownlinkClosedPassCount,
    'pass_block_reasons': blockHist,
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
    'thermal_violations': res.thermalViolations
        .map(
          (v) => <String, dynamic>{
            'limit_label': v.limitLabel,
            'start_utc': v.startUtc.toIso8601String(),
            'end_utc': v.endUtc.toIso8601String(),
            'duration_s': v.durationSeconds,
            'extreme_temp_degC': v.extremeTempDegC,
          },
        )
        .toList(growable: false),
    'max_capture_pointing_error_deg': res.maxCapturePointingErrorDeg,
    'max_wheel_momentum_nms': res.maxWheelMomentumNms,
    'energy_conservation_residual_ratio': res.energyConservationResidualRatio,
    'total_bytes_generated': res.totalBytesGenerated,
    'total_bytes_downlinked': res.totalBytesDownlinked,
    'total_bytes_received_on_ground': res.totalBytesReceivedOnGround,
    'duplicate_packets_ignored': res.duplicatePacketsIgnored,
    'byte_balance_ok': res.byteBalanceOk,
  };
}
