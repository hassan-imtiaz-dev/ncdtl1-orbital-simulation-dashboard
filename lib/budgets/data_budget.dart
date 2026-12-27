import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

/// Data budget timing mode.
enum DataBudgetMode {
  fixture('Fixture (300 s ideal pass)'),
  t01Passes('T01 IST Passes');

  const DataBudgetMode(this.label);
  final String label;
}

/// Inputs for camera image sizing, pass capacity, and queue estimation (L02 s26 / L04 C3D).
final class DataBudgetInput {
  const DataBudgetInput({
    this.mode = DataBudgetMode.fixture,
    this.pixelsX = SpacecraftConstants.cameraPixelsX,
    this.pixelsY = SpacecraftConstants.cameraPixelsY,
    this.bytesPerPixel = SpacecraftConstants.cameraBytesPerPixelB,
    this.bitrateBps = SpacecraftConstants.radioBitrateBps,
    this.protocolEfficiency = SpacecraftConstants.radioProtocolEfficiency,
    this.passDurationS = SpacecraftConstants.idealPassDurationS,
    this.queuedImages = 1,
    this.queuedMessages = 10,
    this.bytesPerMessage = 256,
  });

  /// Adapts sensor pixel resolution to the active camera in [config] (`C3D` `1280x1024` vs `L02 Fixture` `C11` `1280x960`).
  factory DataBudgetInput.forSpacecraftConfig(
    SpacecraftConfig config, {
    DataBudgetInput base = const DataBudgetInput(),
  }) {
    final c3d = config.byId('C3D');
    final useC3d = c3d != null && c3d.quantity > 0;
    return base.copyWith(
      pixelsX: useC3d ? SpacecraftConstants.c3dPixelsX : SpacecraftConstants.cameraPixelsX,
      pixelsY: useC3d ? SpacecraftConstants.c3dPixelsY : SpacecraftConstants.cameraPixelsY,
    );
  }

  final DataBudgetMode mode;
  final int pixelsX;
  final int pixelsY;
  final int bytesPerPixel;
  final int bitrateBps;
  final double protocolEfficiency;
  final double passDurationS;
  final int queuedImages;
  final int queuedMessages;
  final int bytesPerMessage;

  DataBudgetInput copyWith({
    DataBudgetMode? mode,
    int? pixelsX,
    int? pixelsY,
    int? bytesPerPixel,
    int? bitrateBps,
    double? protocolEfficiency,
    double? passDurationS,
    int? queuedImages,
    int? queuedMessages,
    int? bytesPerMessage,
  }) =>
      DataBudgetInput(
        mode: mode ?? this.mode,
        pixelsX: pixelsX ?? this.pixelsX,
        pixelsY: pixelsY ?? this.pixelsY,
        bytesPerPixel: bytesPerPixel ?? this.bytesPerPixel,
        bitrateBps: bitrateBps ?? this.bitrateBps,
        protocolEfficiency: protocolEfficiency ?? this.protocolEfficiency,
        passDurationS: passDurationS ?? this.passDurationS,
        queuedImages: queuedImages ?? this.queuedImages,
        queuedMessages: queuedMessages ?? this.queuedMessages,
        bytesPerMessage: bytesPerMessage ?? this.bytesPerMessage,
      );
}

/// Pure-Dart payload data & downlink capacity budget result.
final class DataBudgetResult {
  const DataBudgetResult({
    required this.input,
    required this.rawImageBytes,
    required this.passCapacityBytes,
    required this.passEquivalentsExact,
    required this.passEquivalentsCeiling,
    required this.queuedTotalBytes,
    required this.queuePassEquivalentsCeiling,
    required this.dailyIstPassCount,
    required this.dailyIstCapacityBytes,
    required this.dailyPassesMarginBytes,
    required this.warnings,
  });

  final DataBudgetInput input;
  final int rawImageBytes;
  final double passCapacityBytes;
  final double passEquivalentsExact;
  final int passEquivalentsCeiling;
  final int queuedTotalBytes;
  final int queuePassEquivalentsCeiling;
  final int? dailyIstPassCount;
  final double? dailyIstCapacityBytes;
  final double? dailyPassesMarginBytes;
  final List<String> warnings;

  bool get isSinglePassDeficit => passCapacityBytes < rawImageBytes;
  bool get isDailyQueueDeficit =>
      dailyIstCapacityBytes != null && dailyIstCapacityBytes! < queuedTotalBytes;

  String get statusLabel {
    if (isDailyQueueDeficit || (input.mode == DataBudgetMode.t01Passes && dailyIstPassCount == 0)) {
      return 'DEFICIT';
    }
    if (isSinglePassDeficit) {
      return 'WARNING'; // Requires multi-pass store-and-forward
    }
    return 'OK';
  }
}

/// Pure-Dart data budget calculator (`B = Nx * Ny * b`, `C = R * eta * t / 8`).
abstract final class DataBudgetCalculator {
  static DataBudgetResult compute(
    DataBudgetInput input, {
    List<double>? t01PassDurationsS,
  }) {
    final rawBytes = input.pixelsX * input.pixelsY * input.bytesPerPixel;

    double effectiveDurationS = input.passDurationS;
    int? dailyPassCount;
    double? dailyCapacityBytes;

    if (input.mode == DataBudgetMode.t01Passes && t01PassDurationsS != null) {
      dailyPassCount = t01PassDurationsS.length;
      final totalDurationS = t01PassDurationsS.fold<double>(0.0, (a, b) => a + b);
      effectiveDurationS =
          dailyPassCount > 0 ? totalDurationS / dailyPassCount : 0.0;
      dailyCapacityBytes =
          input.bitrateBps * input.protocolEfficiency * totalDurationS / 8.0;
    }

    final effectiveInput = input.copyWith(passDurationS: effectiveDurationS);
    final passCapacity =
        input.bitrateBps * input.protocolEfficiency * effectiveDurationS / 8.0;

    final ratio = passCapacity > 0.0 ? rawBytes / passCapacity : double.infinity;
    final ceilPasses = ratio.isFinite ? ratio.ceil() : 0;

    final queuedBytes =
        input.queuedImages * rawBytes + input.queuedMessages * input.bytesPerMessage;
    final queueRatio =
        passCapacity > 0.0 ? queuedBytes / passCapacity : double.infinity;
    final queueCeilPasses = queueRatio.isFinite ? queueRatio.ceil() : 0;

    final dailyMargin =
        dailyCapacityBytes != null ? dailyCapacityBytes - queuedBytes : null;

    final warnings = <String>[];
    if (rawBytes > passCapacity) {
      warnings.add(
        'One uncompressed ${input.pixelsX}x${input.pixelsY} frame (${_fmtBytes(rawBytes)}) '
        'exceeds a single pass (${_fmtBytes(passCapacity.round())}); requires $ceilPasses passes (store-and-forward).',
      );
    }
    if (dailyCapacityBytes != null && dailyCapacityBytes < queuedBytes) {
      warnings.add(
        'Queued payload (${_fmtBytes(queuedBytes)}) exceeds 24 h IST downlink capacity '
        '(${_fmtBytes(dailyCapacityBytes.round())} across $dailyPassCount passes).',
      );
    }
    if (input.mode == DataBudgetMode.t01Passes && (dailyPassCount ?? 0) == 0) {
      warnings.add('No IST-GS-01 passes found in T01 window — downlink capacity is 0 B.');
    }

    return DataBudgetResult(
      input: effectiveInput,
      rawImageBytes: rawBytes,
      passCapacityBytes: passCapacity,
      passEquivalentsExact: ratio,
      passEquivalentsCeiling: ceilPasses,
      queuedTotalBytes: queuedBytes,
      queuePassEquivalentsCeiling: queueCeilPasses,
      dailyIstPassCount: dailyPassCount,
      dailyIstCapacityBytes: dailyCapacityBytes,
      dailyPassesMarginBytes: dailyMargin,
      warnings: List<String>.unmodifiable(warnings),
    );
  }

  static String _fmtBytes(int bytes) {
    if (bytes >= 1000000) return '${(bytes / 1000000).toStringAsFixed(2)} MB';
    if (bytes >= 1000) return '${(bytes / 1000).toStringAsFixed(1)} KB';
    return '$bytes B';
  }
}
