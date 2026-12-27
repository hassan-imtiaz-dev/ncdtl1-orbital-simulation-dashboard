import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/comms/rf_parameters.dart';
import 'package:vector_math/vector_math_64.dart';

/// Output of one directional RF link budget evaluation (`D04-B`).
final class DirectionalLinkSnapshot {
  const DirectionalLinkSnapshot({
    required this.directionLabel,
    required this.frequencyMhz,
    required this.slantRangeKm,
    required this.rangeRateMps,
    required this.spacecraftOffAxisDeg,
    required this.groundPointingErrorDeg,
    required this.spacecraftGainDbi,
    required this.groundEffectiveGainDbi,
    required this.eirpDbm,
    required this.fsplDb,
    required this.polarizationLossDb,
    required this.groundPointingLossDb,
    required this.otherLossDb,
    required this.receivedPowerDbm,
    required this.rxSensitivityDbm,
    required this.linkMarginDb,
    required this.dopplerShiftHz,
    required this.preCompensatedTxFreqHz,
    required this.bandEvidenceVerified,
    required this.linkUsable,
    required this.blockReason,
  });

  final String directionLabel;
  final double frequencyMhz;
  final double slantRangeKm;
  final double rangeRateMps;
  final double spacecraftOffAxisDeg;
  final double groundPointingErrorDeg;
  final double spacecraftGainDbi;
  final double groundEffectiveGainDbi;
  final double eirpDbm;
  final double fsplDb;
  final double polarizationLossDb;
  final double groundPointingLossDb;
  final double otherLossDb;
  final double receivedPowerDbm;
  final double rxSensitivityDbm;
  final double linkMarginDb;
  final double dopplerShiftHz;
  final double preCompensatedTxFreqHz;
  final bool bandEvidenceVerified;
  final bool linkUsable;
  final String? blockReason;
}

/// Separate TT&C link gates for CMD uplink, HK downlink, and Image downlink (`L04 s39, s46`).
final class TtcGateDecision {
  const TtcGateDecision({
    required this.uplink,
    required this.downlink,
    required this.cmdUplinkAllowed,
    required this.hkDownlinkAllowed,
    required this.imageDownlinkAllowed,
    required this.cmdBlockReason,
    required this.hkBlockReason,
    required this.imageBlockReason,
  });

  final DirectionalLinkSnapshot uplink;
  final DirectionalLinkSnapshot downlink;
  final bool cmdUplinkAllowed;
  final bool hkDownlinkAllowed;
  final bool imageDownlinkAllowed;
  final String? cmdBlockReason;
  final String? hkBlockReason;
  final String? imageBlockReason;
}

/// Pure-Dart exact RF & link engineering equations (`L04 s13-s16, s33-s39`, `RF-01..RF-10`).
abstract final class RfLinkBudget {
  static const double speedOfLightMps = 299792458.0; // (V)
  static const double boltzmannDbWKHz = -228.6; // (V, L04)
  static const double refNoiseTempK = 290.0; // (V)
  static const double thermalNoiseDensityDbmHz = -174.0; // (V, L04 RF-04)

  /// Exact FSPL = 20 log10(4 * pi * d * f / c) (`RF-01`: 437 MHz, 1000 km -> 145.26 dB).
  static double fsplExactDb({
    required double frequencyMhz,
    required double slantRangeKm,
  }) {
    if (frequencyMhz <= 0.0 || slantRangeKm <= 0.0) {
      throw ArgumentError('Frequency and slant range must be > 0.');
    }
    final fHz = frequencyMhz * 1.0e6;
    final dM = slantRangeKm * 1.0e3;
    return 20.0 * _log10((4.0 * math.pi * dM * fHz) / speedOfLightMps);
  }

  /// Linear-to-circular polarization loss = 10 log10(2) = 3.0103 dB (`RF-08`).
  static double polarizationLossLinearToCircularDb() => 10.0 * _log10(2.0);

  /// Default Yagi side-lobe/back-lobe pointing loss ceiling (`20.0 dB`, **A**).
  ///
  /// The parabolic formula `12 * (theta / HPBW)^2` only applies inside/near the
  /// main lobe (`theta <= 1.291 * HPBW`); far off-axis angles clamp to `-20 dB`
  /// side-lobe envelope instead of producing unphysical `-280 dB` losses.
  static const double defaultSideLobeFloorLossDb = 20.0; // (A)

  /// Parabolic main-lobe approximation `min(maxSideLobeLossDb, 12 * (theta / HPBW)^2)` dB (`RF-08`).
  static double yagiPointingLossDb({
    required double offAxisDeg,
    required double hpbwDeg,
    double maxSideLobeLossDb = defaultSideLobeFloorLossDb,
  }) {
    if (hpbwDeg <= 0.0) return 0.0;
    final ratio = offAxisDeg.abs() / hpbwDeg;
    return math.min(maxSideLobeLossDb, 12.0 * ratio * ratio);
  }

  /// Effective ground antenna gain after polarization & pointing loss (`RF-08`).
  static double effectiveGroundGainDbi({
    required double peakGainDbi,
    required double polarizationLossDb,
    required double pointingLossDb,
  }) =>
      peakGainDbi - polarizationLossDb - pointingLossDb;

  /// Downlink/received Doppler shift `df = -f0 * vr / c` (`RF-07`: 437 MHz, +7000 m/s -> -10,204 Hz).
  static double dopplerShiftHz({
    required double frequencyMhz,
    required double rangeRateMps,
  }) =>
      -(frequencyMhz * 1.0e6) * rangeRateMps / speedOfLightMps;

  /// Noise floor `N = -174 + 10 log10(B_Hz) + NF_dB` [dBm], sensitivity = `N + SNR_req` (`RF-04`).
  static ({double noiseFloorDbm, double sensitivityDbm}) receiverSensitivityDbm({
    required double bandwidthHz,
    required double noiseFigureDb,
    required double requiredSnrDb,
  }) {
    final noiseDbm =
        thermalNoiseDensityDbmHz + 10.0 * _log10(bandwidthHz) + noiseFigureDb;
    return (
      noiseFloorDbm: noiseDbm,
      sensitivityDbm: noiseDbm + requiredSnrDb,
    );
  }

  /// System noise temperature referenced to antenna port (`RF-05`):
  /// `T_sys = T_a + (L_feed - 1)*T_0 + L_feed*T_r` and `G/T = G - 10 log10(T_sys)`.
  static ({double tSysK, double gOverTDbPerK}) systemTempAndGOverT({
    required double antennaTempK,
    required double feedLossDb,
    required double rxNoiseTempK,
    required double antennaGainDbi,
  }) {
    final lFeed = math.pow(10.0, feedLossDb / 10.0).toDouble();
    final tSys = antennaTempK + (lFeed - 1.0) * refNoiseTempK + lFeed * rxNoiseTempK;
    final gOverT = antennaGainDbi - 10.0 * _log10(tSys);
    return (tSysK: tSys, gOverTDbPerK: gOverT);
  }

  /// Computes `C/N0` [dB-Hz], `Eb/N0` [dB], and `margin` [dB] (`RF-06`).
  static ({double cn0DbHz, double ebN0Db, double ebN0MarginDb}) carrierAndEbN0({
    required double eirpDbw,
    required double additionalLossesDb,
    required double fsplDb,
    required double gOverTDbPerK,
    required double bitrateBps,
    required double requiredEbN0Db,
  }) {
    final cn0 = eirpDbw - additionalLossesDb - fsplDb + gOverTDbPerK - boltzmannDbWKHz;
    final ebN0 = cn0 - 10.0 * _log10(bitrateBps);
    return (
      cn0DbHz: cn0,
      ebN0Db: ebN0,
      ebN0MarginDb: ebN0 - requiredEbN0Db,
    );
  }

  /// Cascaded RF receiver chain power `P_out = P_in + sum(stageGainsDb)` (`RF-10`).
  static double receiverChainOutputDbm(
    double inputDbm,
    List<double> stageGainsAndLossesDb,
  ) =>
      inputDbm + stageGainsAndLossesDb.fold<double>(0.0, (a, b) => a + b);

  /// Evaluates spacecraft off-axis antenna gain relative to `+Z` zenith axis (`A`, L04 s15).
  ///
  /// Note: in nadir attitude (`+Z` outward zenith), IST-GS-01 lies `114-180 deg`
  /// off `+Z`. A `Z-axis dipole` has pattern `sin^2(theta)` (`-20 dB` floor at
  /// `theta = 180 deg`), whereas `isotropicZeroDbi` assumes `0 dBi` (`A`).
  static double spacecraftPatternGainDbi({
    required SpacecraftAntennaPattern pattern,
    required double peakGainDbi,
    required double offAxisFromPlusZDeg,
  }) {
    switch (pattern) {
      case SpacecraftAntennaPattern.isotropicZeroDbi:
        return peakGainDbi;
      case SpacecraftAntennaPattern.dipoleZ:
        final rad = offAxisFromPlusZDeg * (math.pi / 180.0);
        final sinVal = math.sin(rad).abs();
        final pwrRatio = (sinVal * sinVal).clamp(0.01, 1.0); // floor -20 dB
        return peakGainDbi + 10.0 * _log10(pwrRatio);
    }
  }

  /// Angle between spacecraft `+Z` antenna axis and line-of-sight vector to IST.
  static double offAxisFromPlusZDeg({
    required BusQuaternion qBodyToEci,
    required Vector3 satPosEciM,
    required Vector3 stationPosEciM,
  }) {
    final los = stationPosEciM - satPosEciM;
    if (los.length <= 0.0) return 0.0;
    final plusZEci = qBodyToEci.rotateBodyToEci(Vector3(0.0, 0.0, 1.0)).normalized();
    final c = plusZEci.dot(los.normalized()).clamp(-1.0, 1.0);
    return math.acos(c) * (180.0 / math.pi);
  }

  /// Full instantaneous evaluation of Downlink, Uplink, and separate TT&C gates.
  static TtcGateDecision evaluateStep({
    required RfLinkConfig config,
    required ComponentBandEvidence evidence,
    required double slantRangeKm,
    required double rangeRateMps,
    required bool inPass,
    required bool obswSafe,
    double spacecraftOffAxisDeg = 90.0,
    double groundPointingErrorDeg = 0.0,
  }) {
    final scDlGain = spacecraftPatternGainDbi(
      pattern: config.spacecraftAntennaPattern,
      peakGainDbi: config.dlTxPeakGainDbi,
      offAxisFromPlusZDeg: spacecraftOffAxisDeg,
    );
    final dlEirp = config.dlTxPowerDbm - config.dlTxCableLossDb + scDlGain;
    final dlFspl = fsplExactDb(
      frequencyMhz: config.downlinkFreqMhz,
      slantRangeKm: slantRangeKm,
    );
    final dlPtLoss = yagiPointingLossDb(
      offAxisDeg: groundPointingErrorDeg,
      hpbwDeg: config.dlGroundHpbwDeg,
    );
    final dlEffGr = effectiveGroundGainDbi(
      peakGainDbi: config.dlGroundGainDbi,
      polarizationLossDb: config.dlPolarizationLossDb,
      pointingLossDb: dlPtLoss,
    );
    final dlPr = dlEirp + dlEffGr - dlFspl - config.dlOtherLossDb;
    final dlMargin = dlPr - config.dlRxSensitivityDbm;
    final dlDoppler = dopplerShiftHz(
      frequencyMhz: config.downlinkFreqMhz,
      rangeRateMps: rangeRateMps,
    );

    final dlVerified = config.evidenceMode == RfEvidenceMode.feasibleTest ||
        evidence.downlinkVerified;
    String? dlBlock;
    if (!inPass) {
      dlBlock = 'Station out of visibility mask';
    } else if (!dlVerified) {
      dlBlock = 'EVIDENCE blocked: 437 MHz compatibility unverified in C09/C10 (s46)';
    } else if (dlMargin < 0.0) {
      dlBlock = 'Negative downlink margin (${dlMargin.toStringAsFixed(2)} dB < 0 dB)';
    }

    final dlSnap = DirectionalLinkSnapshot(
      directionLabel: 'DOWNLINK',
      frequencyMhz: config.downlinkFreqMhz,
      slantRangeKm: slantRangeKm,
      rangeRateMps: rangeRateMps,
      spacecraftOffAxisDeg: spacecraftOffAxisDeg,
      groundPointingErrorDeg: groundPointingErrorDeg,
      spacecraftGainDbi: scDlGain,
      groundEffectiveGainDbi: dlEffGr,
      eirpDbm: dlEirp,
      fsplDb: dlFspl,
      polarizationLossDb: config.dlPolarizationLossDb,
      groundPointingLossDb: dlPtLoss,
      otherLossDb: config.dlOtherLossDb,
      receivedPowerDbm: dlPr,
      rxSensitivityDbm: config.dlRxSensitivityDbm,
      linkMarginDb: dlMargin,
      dopplerShiftHz: dlDoppler,
      preCompensatedTxFreqHz: config.downlinkFreqMhz * 1.0e6,
      bandEvidenceVerified: dlVerified,
      linkUsable: dlBlock == null,
      blockReason: dlBlock,
    );

    // Uplink
    final scUlGain = spacecraftPatternGainDbi(
      pattern: config.spacecraftAntennaPattern,
      peakGainDbi: config.ulSpacecraftPeakGainDbi,
      offAxisFromPlusZDeg: spacecraftOffAxisDeg,
    );
    final ulPtLoss = yagiPointingLossDb(
      offAxisDeg: groundPointingErrorDeg,
      hpbwDeg: config.ulGroundHpbwDeg,
    );
    final ulEffGt = effectiveGroundGainDbi(
      peakGainDbi: config.ulGroundGainDbi,
      polarizationLossDb: config.ulPolarizationLossDb,
      pointingLossDb: ulPtLoss,
    );
    final ulEirp = config.ulTxPowerDbm - config.ulTxCableLossDb + ulEffGt;
    final ulFspl = fsplExactDb(
      frequencyMhz: config.uplinkFreqMhz,
      slantRangeKm: slantRangeKm,
    );
    final ulPr = ulEirp + scUlGain - ulFspl - config.ulOtherLossDb;
    final ulMargin = ulPr - config.ulRxSensitivityDbm;
    final ulDopplerAtSc = dopplerShiftHz(
      frequencyMhz: config.uplinkFreqMhz,
      rangeRateMps: rangeRateMps,
    );
    final ulPreCompHz = config.uplinkFreqMhz * 1.0e6 - ulDopplerAtSc;

    final ulVerified = config.evidenceMode == RfEvidenceMode.feasibleTest ||
        evidence.uplinkVerified;
    String? ulBlock;
    if (!inPass) {
      ulBlock = 'Station out of visibility mask';
    } else if (!ulVerified) {
      ulBlock = 'EVIDENCE blocked: 145.9 MHz compatibility unverified in C09/C10 (s46)';
    } else if (ulMargin < 0.0) {
      ulBlock = 'Negative uplink margin (${ulMargin.toStringAsFixed(2)} dB < 0 dB)';
    }

    final ulSnap = DirectionalLinkSnapshot(
      directionLabel: 'UPLINK',
      frequencyMhz: config.uplinkFreqMhz,
      slantRangeKm: slantRangeKm,
      rangeRateMps: rangeRateMps,
      spacecraftOffAxisDeg: spacecraftOffAxisDeg,
      groundPointingErrorDeg: groundPointingErrorDeg,
      spacecraftGainDbi: scUlGain,
      groundEffectiveGainDbi: ulEffGt,
      eirpDbm: ulEirp,
      fsplDb: ulFspl,
      polarizationLossDb: config.ulPolarizationLossDb,
      groundPointingLossDb: ulPtLoss,
      otherLossDb: config.ulOtherLossDb,
      receivedPowerDbm: ulPr,
      rxSensitivityDbm: config.ulRxSensitivityDbm,
      linkMarginDb: ulMargin,
      dopplerShiftHz: ulDopplerAtSc,
      preCompensatedTxFreqHz: ulPreCompHz,
      bandEvidenceVerified: ulVerified,
      linkUsable: ulBlock == null,
      blockReason: ulBlock,
    );

    final cmdAllowed = ulSnap.linkUsable;
    final hkAllowed = dlSnap.linkUsable;
    final imgAllowed = dlSnap.linkUsable && !obswSafe;

    return TtcGateDecision(
      uplink: ulSnap,
      downlink: dlSnap,
      cmdUplinkAllowed: cmdAllowed,
      hkDownlinkAllowed: hkAllowed,
      imageDownlinkAllowed: imgAllowed,
      cmdBlockReason: ulSnap.blockReason,
      hkBlockReason: dlSnap.blockReason,
      imageBlockReason: dlSnap.blockReason ??
          (obswSafe ? 'OBSW SAFE mode inhibits image downlink' : null),
    );
  }

  static double _log10(double x) => math.log(x) / math.ln10;
}
