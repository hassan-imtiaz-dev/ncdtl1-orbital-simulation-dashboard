import 'dart:typed_data';

import 'package:orbital_simulation_dashboard/bus/models/pd_controller.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/comms/rf_parameters.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_config.dart';
import 'package:orbital_simulation_dashboard/payload/synthetic_image.dart';

/// Per-pass RF, rotator, and transfer accounting summary (`D04-B/C/D`).
final class OpsPassSummary {
  const OpsPassSummary({
    required this.passNumber,
    required this.aosUtc,
    required this.losUtc,
    required this.aosSeconds,
    required this.losSeconds,
    required this.durationSeconds,
    required this.maxElevationDeg,
    required this.minSlantRangeKm,
    required this.minUlMarginDb,
    required this.maxUlMarginDb,
    required this.minDlMarginDb,
    required this.maxDlMarginDb,
    required this.maxDopplerDlHz,
    required this.maxGroundBoresightErrDeg,
    required this.rateClipped,
    required this.zenithAmbiguity,
    required this.cmdUplinkClosed,
    required this.hkDownlinkClosed,
    required this.imageDownlinkClosed,
    required this.blockReasons,
    required this.bytesDownlinked,
    this.prePositionedAzDeg = 0.0,
    this.negDlMarginSeconds = 0,
    this.negUlMarginSeconds = 0,
  });

  final int passNumber;
  final DateTime aosUtc;
  final DateTime losUtc;
  final double aosSeconds;
  final double losSeconds;
  final double durationSeconds;
  final double maxElevationDeg;
  final double minSlantRangeKm;
  final double minUlMarginDb;
  final double maxUlMarginDb;
  final double minDlMarginDb;
  final double maxDlMarginDb;
  final double maxDopplerDlHz;
  final double maxGroundBoresightErrDeg;
  final bool rateClipped;
  final bool zenithAmbiguity;
  final bool cmdUplinkClosed;
  final bool hkDownlinkClosed;
  final bool imageDownlinkClosed;
  final List<String> blockReasons;
  final int bytesDownlinked;
  final double prePositionedAzDeg;
  final int negDlMarginSeconds;
  final int negUlMarginSeconds;
}

/// Logged contiguous thermal operating limit violation episode (`A2`).
final class OpsThermalViolationEpisode {
  const OpsThermalViolationEpisode({
    required this.limitLabel,
    required this.startUtc,
    required this.endUtc,
    required this.startSeconds,
    required this.endSeconds,
    required this.durationSeconds,
    required this.extremeTempDegC,
  });

  final String limitLabel;
  final DateTime startUtc;
  final DateTime endUtc;
  final int startSeconds;
  final int endSeconds;
  final int durationSeconds;
  final double extremeTempDegC;
}

/// Logged optical capture attempt (success or abort with reason).
final class OpsCaptureLogEntry {
  const OpsCaptureLogEntry({
    required this.tSeconds,
    required this.utc,
    required this.targetId,
    required this.status,
    required this.offNadirDeg,
    required this.targetSunElevDeg,
    required this.boresightErrorDeg,
    required this.reason,
    this.imageRecord,
  });

  final double tSeconds;
  final DateTime utc;
  final String targetId;
  final String status; // ATTEMPT_SUCCESS / ABORT / BLOCKED_OPTICS
  final double offNadirDeg;
  final double targetSunElevDeg;
  final double boresightErrorDeg;
  final String reason;
  final ImageRecord? imageRecord;
}

/// Complete record for a ground-delivered, SHA-256 verified image.
final class OpsDeliveredImageRecord {
  const OpsDeliveredImageRecord({
    required this.imageRecord,
    required this.deliveryUtc,
    required this.passesUsed,
    required this.totalChunks,
    required this.uniqueBytesDelivered,
    required this.originalSha256Hex,
    required this.reconstructedSha256Hex,
    required this.reconstructedBytes,
  });

  final ImageRecord imageRecord;
  final DateTime deliveryUtc;
  final List<int> passesUsed;
  final int totalChunks;
  final int uniqueBytesDelivered;
  final String originalSha256Hex;
  final String reconstructedSha256Hex;
  final Uint8List reconstructedBytes;

  bool get digestMatches =>
      originalSha256Hex == reconstructedSha256Hex &&
      uniqueBytesDelivered == imageRecord.sizeBytes;
}

/// Decimated telemetry snapshot for plots & CSV export (playback reads committed results only).
final class OpsTelemetrySample {
  const OpsTelemetrySample({
    required this.tSeconds,
    required this.utc,
    required this.satLatDeg,
    required this.satLonDeg,
    required this.satAltKm,
    required this.sunlit,
    required this.mode,
    required this.attitudeMode,
    required this.pointingErrorDeg,
    required this.maxWheelMomentumNms,
    required this.batterySocPct,
    required this.batteryEnergyWh,
    required this.baselineLoadW,
    required this.cameraLoadW,
    required this.radioDcLoadW,
    required this.radioWasteHeatW,
    required this.structureTempDegC,
    required this.batteryTempDegC,
    required this.inIstPass,
    required this.istAzDeg,
    required this.istElDeg,
    required this.mountAzDeg,
    required this.mountElDeg,
    required this.mountBoresightErrDeg,
    required this.dlMarginDb,
    required this.ulMarginDb,
    required this.dlDopplerHz,
    required this.queuedBytes,
    required this.deliveredBytes,
  });

  final double tSeconds;
  final DateTime utc;
  final double satLatDeg;
  final double satLonDeg;
  final double satAltKm;
  final bool sunlit;
  final ObswMode mode;
  final AttitudeTargetMode attitudeMode;
  final double pointingErrorDeg;
  final double maxWheelMomentumNms;
  final double batterySocPct;
  final double batteryEnergyWh;
  final double baselineLoadW;
  final double cameraLoadW;
  final double radioDcLoadW;
  final double radioWasteHeatW;
  final double structureTempDegC;
  final double batteryTempDegC;
  final bool inIstPass;
  final double istAzDeg;
  final double istElDeg;
  final double mountAzDeg;
  final double mountElDeg;
  final double mountBoresightErrDeg;
  final double? dlMarginDb;
  final double? ulMarginDb;
  final double? dlDopplerHz;
  final int queuedBytes;
  final int deliveredBytes;
}

/// Complete immutable output of a Task 04 14-day coupled mission simulation (`s43`).
final class MissionOpsResult {
  const MissionOpsResult({
    required this.config,
    required this.bandEvidence,
    required this.passes,
    required this.captureOpportunities,
    required this.captureAttempts,
    required this.captureSuccesses,
    required this.abortCountsByReason,
    required this.captureLogs,
    required this.imagesGenerated,
    required this.deliveredImages,
    required this.firstOriginalBytes,
    required this.telemetryDecimated,
    required this.minSocPct,
    required this.safeEntryCount,
    required this.minTsDegC,
    required this.maxTsDegC,
    required this.minTbDegC,
    required this.maxTbDegC,
    required this.maxCapturePointingErrorDeg,
    required this.maxWheelMomentumNms,
    required this.energyConservationResidualRatio,
    required this.totalBytesGenerated,
    required this.totalBytesDownlinked,
    required this.totalBytesReceivedOnGround,
    required this.duplicatePacketsIgnored,
    required this.elapsedComputeMs,
    this.thermalViolations = const <OpsThermalViolationEpisode>[],
  });

  final MissionOpsConfig config;
  final ComponentBandEvidence bandEvidence;
  final List<OpsPassSummary> passes;
  final int captureOpportunities;
  final int captureAttempts;
  final int captureSuccesses;
  final Map<String, int> abortCountsByReason;
  final List<OpsCaptureLogEntry> captureLogs;
  final List<ImageRecord> imagesGenerated;
  final List<OpsDeliveredImageRecord> deliveredImages;
  final Uint8List? firstOriginalBytes;
  final List<OpsTelemetrySample> telemetryDecimated;
  final double minSocPct;
  final int safeEntryCount;
  final double minTsDegC;
  final double maxTsDegC;
  final double minTbDegC;
  final double maxTbDegC;
  final double maxCapturePointingErrorDeg;
  final double maxWheelMomentumNms;
  final double energyConservationResidualRatio;
  final int totalBytesGenerated;
  final int totalBytesDownlinked;
  final int totalBytesReceivedOnGround;
  final int duplicatePacketsIgnored;
  final double elapsedComputeMs;
  final List<OpsThermalViolationEpisode> thermalViolations;

  int get totalThermalViolationSeconds =>
      thermalViolations.fold<int>(0, (s, v) => s + v.durationSeconds);

  int get cmdUplinkClosedPassCount => passes.where((p) => p.cmdUplinkClosed).length;
  int get hkDownlinkClosedPassCount => passes.where((p) => p.hkDownlinkClosed).length;
  int get imageDownlinkClosedPassCount => passes.where((p) => p.imageDownlinkClosed).length;
  bool get byteBalanceOk =>
      totalBytesDownlinked == totalBytesReceivedOnGround &&
      totalBytesReceivedOnGround <= totalBytesGenerated;
}
