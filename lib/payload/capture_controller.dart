import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';

/// Instantaneous state inputs checked at every second of a 3 s capture transaction.
final class CaptureGuardInput {
  const CaptureGuardInput({
    required this.targetSunElevationDeg,
    required this.targetOffNadirDeg,
    required this.boresightToTargetDeg,
    required this.cameraHealthy,
    required this.spacecraftInEclipse,
    required this.busHealthy,
    required this.obswMode,
    required this.energyAvailableWh,
    required this.requiredEnergyWh,
    required this.freeStorageBytes,
    required this.frameSizeBytes,
  });

  final double targetSunElevationDeg;
  final double targetOffNadirDeg;
  final double boresightToTargetDeg;
  final bool cameraHealthy;
  final bool spacecraftInEclipse;
  final bool busHealthy;
  final ObswMode obswMode;
  final double energyAvailableWh;
  final double requiredEnergyWh;
  final int freeStorageBytes;
  final int frameSizeBytes;
}

/// Evaluation of all 8 capture guards (`L04 s8-s12` + `off-nadir <= 30 deg` A).
final class CaptureGuardEvaluation {
  const CaptureGuardEvaluation({
    required this.allPassed,
    required this.failedReasons,
  });

  final bool allPassed;
  final List<String> failedReasons;
}

enum CaptureTxStatus {
  idle('IDLE'),
  inProgress('IN_PROGRESS'),
  completed('COMPLETED'),
  aborted('ABORTED');

  const CaptureTxStatus(this.label);
  final String label;
}

/// Enforces all 8 capture guards across a strict 3-second transaction (`L04 s8-s12`).
final class CaptureTransactionController {
  static const double minSunElevationDeg = 10.0; // (A)
  static const double maxOffNadirDeg = 30.0; // (A, Task 02)
  static const double maxBoresightErrorDeg = 1.0; // (V/A, L04)
  static const int requiredConsecutiveSeconds = 3; // (V/A, L04)

  int _elapsedSeconds = 0;
  String? _activeTargetId;

  int get elapsedSeconds => _elapsedSeconds;
  String? get activeTargetId => _activeTargetId;
  bool get isActive => _elapsedSeconds > 0;

  static CaptureGuardEvaluation evaluateGuards(CaptureGuardInput input) {
    final fails = <String>[];
    if (input.targetSunElevationDeg < minSunElevationDeg) {
      fails.add(
        'Target Sun elevation ${input.targetSunElevationDeg.toStringAsFixed(2)} deg < $minSunElevationDeg deg',
      );
    }
    if (input.targetOffNadirDeg > maxOffNadirDeg) {
      fails.add(
        'Target off-nadir ${input.targetOffNadirDeg.toStringAsFixed(2)} deg > $maxOffNadirDeg deg',
      );
    }
    if (input.boresightToTargetDeg > maxBoresightErrorDeg) {
      fails.add(
        'Boresight-to-target ${input.boresightToTargetDeg.toStringAsFixed(2)} deg > $maxBoresightErrorDeg deg',
      );
    }
    if (!input.cameraHealthy) {
      fails.add('Camera health flag false');
    }
    if (input.spacecraftInEclipse) {
      fails.add('Spacecraft is in Earth eclipse');
    }
    if (!input.busHealthy) {
      fails.add('Bus health flag false');
    }
    if (input.obswMode == ObswMode.safe) {
      fails.add('OBSW in SAFE mode (imaging inhibited)');
    }
    if (input.energyAvailableWh < input.requiredEnergyWh) {
      fails.add(
        'Insufficient energy margin (${input.energyAvailableWh.toStringAsFixed(4)} Wh < ${input.requiredEnergyWh.toStringAsFixed(4)} Wh)',
      );
    }
    if (input.freeStorageBytes < input.frameSizeBytes) {
      fails.add(
        'Insufficient storage (${input.freeStorageBytes} B < ${input.frameSizeBytes} B)',
      );
    }
    return CaptureGuardEvaluation(
      allPassed: fails.isEmpty,
      failedReasons: List<String>.unmodifiable(fails),
    );
  }

  /// Advances a `3 s` capture transaction for [targetId] by one 1 s step.
  ///
  /// Any failed guard during any of the 3 seconds immediately aborts and resets
  /// the transaction, logging exact abort reason(s).
  ({CaptureTxStatus status, int progressSeconds, List<String> abortReasons})
      step({
    required String targetId,
    required CaptureGuardInput guardInput,
  }) {
    final eval = evaluateGuards(guardInput);
    if (!eval.allPassed) {
      _elapsedSeconds = 0;
      _activeTargetId = null;
      return (
        status: CaptureTxStatus.aborted,
        progressSeconds: 0,
        abortReasons: eval.failedReasons,
      );
    }

    if (_activeTargetId != targetId) {
      _activeTargetId = targetId;
      _elapsedSeconds = 0;
    }
    _elapsedSeconds++;

    if (_elapsedSeconds >= requiredConsecutiveSeconds) {
      _elapsedSeconds = 0;
      _activeTargetId = null;
      return (
        status: CaptureTxStatus.completed,
        progressSeconds: requiredConsecutiveSeconds,
        abortReasons: const <String>[],
      );
    }

    return (
      status: CaptureTxStatus.inProgress,
      progressSeconds: _elapsedSeconds,
      abortReasons: const <String>[],
    );
  }

  void reset() {
    _elapsedSeconds = 0;
    _activeTargetId = null;
  }
}
