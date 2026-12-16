import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

/// RF link evaluation mode.
enum RfBudgetMode {
  fixture('Fixture (1000 km)'),
  t01IstPass('T01 IST Slant Range');

  const RfBudgetMode(this.label);
  final String label;
}

/// Inputs for UHF/VHF downlink budget (L02 s27).
///
/// `groundGainDbi`, `otherLossesDb`, and `rxSensitivityDbm` are ASSUMED
/// placeholders pending D05-C.
final class RfBudgetInput {
  const RfBudgetInput({
    this.mode = RfBudgetMode.fixture,
    this.frequencyMhz = SpacecraftConstants.rfFrequencyMhz,
    this.slantRangeKm = SpacecraftConstants.rfFixtureSlantRangeKm,
    this.txPowerDbm = SpacecraftConstants.rfTxPowerDbm,
    this.txAntennaGainDbi = SpacecraftConstants.rfTxAntennaGainDbi,
    this.groundGainDbi = SpacecraftConstants.rfAssumedGroundGainDbi,
    this.otherLossesDb = SpacecraftConstants.rfAssumedOtherLossesDb,
    this.rxSensitivityDbm = SpacecraftConstants.rfAssumedRxSensitivityDbm,
  });

  final RfBudgetMode mode;
  final double frequencyMhz;
  final double slantRangeKm;
  final double txPowerDbm; // C09 known
  final double txAntennaGainDbi; // C10 nominal
  final double groundGainDbi; // ASSUMED - replace with D05-C
  final double otherLossesDb; // ASSUMED - replace with D05-C
  final double rxSensitivityDbm; // ASSUMED - replace with D05-C

  RfBudgetInput copyWith({
    RfBudgetMode? mode,
    double? frequencyMhz,
    double? slantRangeKm,
    double? txPowerDbm,
    double? txAntennaGainDbi,
    double? groundGainDbi,
    double? otherLossesDb,
    double? rxSensitivityDbm,
  }) =>
      RfBudgetInput(
        mode: mode ?? this.mode,
        frequencyMhz: frequencyMhz ?? this.frequencyMhz,
        slantRangeKm: slantRangeKm ?? this.slantRangeKm,
        txPowerDbm: txPowerDbm ?? this.txPowerDbm,
        txAntennaGainDbi: txAntennaGainDbi ?? this.txAntennaGainDbi,
        groundGainDbi: groundGainDbi ?? this.groundGainDbi,
        otherLossesDb: otherLossesDb ?? this.otherLossesDb,
        rxSensitivityDbm: rxSensitivityDbm ?? this.rxSensitivityDbm,
      );
}

/// RF link budget result.
final class RfBudgetResult {
  const RfBudgetResult({
    required this.input,
    required this.freeSpacePathLossDb,
    required this.receivedPowerDbm,
    required this.linkMarginDb,
    required this.tcaBestMarginDb,
    required this.usesAssumedD05cPlaceholders,
    required this.warnings,
  });

  final RfBudgetInput input;
  final double freeSpacePathLossDb;
  final double receivedPowerDbm;
  final double linkMarginDb;
  final double? tcaBestMarginDb;
  final bool usesAssumedD05cPlaceholders;
  final List<String> warnings;

  bool get isDeficit => linkMarginDb < 0.0;

  /// Never green while ASSUMED D05-C placeholders are unverified!
  String get statusLabel {
    if (isDeficit) return 'DEFICIT';
    if (usesAssumedD05cPlaceholders) return 'WARNING (ASSUMED)';
    return 'OK';
  }
}

/// Pure-Dart RF link budget calculator (`L_FS = 32.44 + 20 log10(f) + 20 log10(d)`).
abstract final class RfBudgetCalculator {
  static double computeFreeSpacePathLossDb({
    required double frequencyMhz,
    required double slantRangeKm,
  }) {
    if (frequencyMhz <= 0.0 || slantRangeKm <= 0.0) {
      throw ArgumentError('Frequency and slant range must be > 0.');
    }
    return SpacecraftConstants.rfFsplConstantDb +
        20.0 * (math.log(frequencyMhz) / math.ln10) +
        20.0 * (math.log(slantRangeKm) / math.ln10);
  }

  static RfBudgetResult compute(
    RfBudgetInput input, {
    double? t01SlantRangeKm,
    double? t01MinTcaRangeKm,
  }) {
    final effectiveRangeKm = input.mode == RfBudgetMode.t01IstPass &&
            t01SlantRangeKm != null &&
            t01SlantRangeKm > 0.0
        ? t01SlantRangeKm
        : input.slantRangeKm;

    final effectiveInput = input.copyWith(slantRangeKm: effectiveRangeKm);

    final fspl = computeFreeSpacePathLossDb(
      frequencyMhz: effectiveInput.frequencyMhz,
      slantRangeKm: effectiveInput.slantRangeKm,
    );
    final rxPowerDbm = effectiveInput.txPowerDbm +
        effectiveInput.txAntennaGainDbi +
        effectiveInput.groundGainDbi -
        fspl -
        effectiveInput.otherLossesDb;
    final marginDb = rxPowerDbm - effectiveInput.rxSensitivityDbm;

    double? tcaMargin;
    if (t01MinTcaRangeKm != null && t01MinTcaRangeKm > 0.0) {
      final fsplTca = computeFreeSpacePathLossDb(
        frequencyMhz: effectiveInput.frequencyMhz,
        slantRangeKm: t01MinTcaRangeKm,
      );
      tcaMargin = effectiveInput.txPowerDbm +
          effectiveInput.txAntennaGainDbi +
          effectiveInput.groundGainDbi -
          fsplTca -
          effectiveInput.otherLossesDb -
          effectiveInput.rxSensitivityDbm;
    }

    const usesAssumed = true; // Gr, losses, and sensitivity are D05-C placeholders
    final warnings = <String>[
      'ASSUMED - replace with D05-C: Gr=${effectiveInput.groundGainDbi.toStringAsFixed(1)} dBi, '
          'other losses=${effectiveInput.otherLossesDb.toStringAsFixed(1)} dB, '
          'sensitivity=${effectiveInput.rxSensitivityDbm.toStringAsFixed(1)} dBm.',
    ];
    if (marginDb < 0.0) {
      warnings.insert(
        0,
        'Link margin DEFICIT (${marginDb.toStringAsFixed(2)} dB) at ${effectiveRangeKm.toStringAsFixed(1)} km.',
      );
    }

    return RfBudgetResult(
      input: effectiveInput,
      freeSpacePathLossDb: fspl,
      receivedPowerDbm: rxPowerDbm,
      linkMarginDb: marginDb,
      tcaBestMarginDb: tcaMargin,
      usesAssumedD05cPlaceholders: usesAssumed,
      warnings: List<String>.unmodifiable(warnings),
    );
  }
}
