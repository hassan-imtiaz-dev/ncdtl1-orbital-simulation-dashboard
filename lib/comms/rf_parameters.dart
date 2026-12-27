import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';

/// Strict evidence gating vs assumed compatibility test mode (`L04 s39, s46`).
enum RfEvidenceMode {
  evidence('EVIDENCE (Blocks Unverified)'),
  feasibleTest('FEASIBLE_TEST (Assumes Compatibility, A)');

  const RfEvidenceMode(this.label);
  final String label;
}

/// Modelled spacecraft antenna pattern vs off-axis boresight angle (`L04 s13-s16`).
enum SpacecraftAntennaPattern {
  dipoleZ(
    'Z-Axis Linear Dipole (A: sin^2(theta) pattern; +Z 114-180 deg nadir penalty)',
  ),
  isotropicZeroDbi(
    'Isotropic 0 dBi Assumed Pattern (A: FEASIBLE_TEST closure assumption)',
  );

  const SpacecraftAntennaPattern(this.label);
  final String label;
}

/// Hardware frequency verification evidence checked directly against `C09.json` & `C10.json`.
final class ComponentBandEvidence {
  const ComponentBandEvidence({
    required this.c09Supports145_9Mhz,
    required this.c09Supports437Mhz,
    required this.c10Supports145_9Mhz,
    required this.c10Supports437Mhz,
    required this.notes,
  });

  final bool c09Supports145_9Mhz;
  final bool c09Supports437Mhz;
  final bool c10Supports145_9Mhz;
  final bool c10Supports437Mhz;
  final List<String> notes;

  bool get uplinkVerified => c09Supports145_9Mhz && c10Supports145_9Mhz;
  bool get downlinkVerified => c09Supports437Mhz && c10Supports437Mhz;

  /// Checks Task 02 component records (`C09`, `C10`) for explicit frequency evidence.
  factory ComponentBandEvidence.fromSpacecraftConfig(SpacecraftConfig? cfg) {
    if (cfg == null) {
      return const ComponentBandEvidence(
        c09Supports145_9Mhz: false,
        c09Supports437Mhz: false,
        c10Supports145_9Mhz: false,
        c10Supports437Mhz: false,
        notes: <String>[
          'C09/C10 records not inspected; UHF 437 MHz & VHF 145.9 MHz unverified.',
        ],
      );
    }

    bool hasVhfSupport(SpacecraftComponent? c) {
      if (c == null) return false;
      final blob =
          '${c.source} ${c.notes} ${c.limits} ${c.ports.map((p) => p.voltageRange).join(' ')}';
      return blob.contains('145.9') || blob.contains('145.8-146');
    }

    bool hasUhfSupport(SpacecraftComponent? c) {
      if (c == null) return false;
      final blob =
          '${c.source} ${c.notes} ${c.limits} ${c.ports.map((p) => p.voltageRange).join(' ')}';
      return blob.contains('437') || blob.contains('435-438');
    }

    final c09 = cfg.byId('C09');
    final c10 = cfg.byId('C10');
    final c09Vhf = hasVhfSupport(c09);
    final c09Uhf = hasUhfSupport(c09);
    final c10Vhf = hasVhfSupport(c10);
    final c10Uhf = hasUhfSupport(c10);

    final notes = <String>[
      if (c09Vhf && c09Uhf)
        'C09 TRXVU (ISIS-CDP-DSH-0001): VHF uplink 145.8-146 MHz & UHF downlink 435-438 MHz (A - band option to be specified at order).',
      if (!c09Vhf || !c10Vhf)
        'VHF 145.9 MHz uplink evidence missing for: ${[if (!c09Vhf) 'C09', if (!c10Vhf) 'C10'].join(', ')} (s46).',
      if (!c09Uhf || !c10Uhf)
        'UHF 437.0 MHz downlink & connector evidence missing for: ${[if (!c09Uhf) 'C09', if (!c10Uhf) 'C10'].join(', ')} (s46, ISS-10).',
    ];
    return ComponentBandEvidence(
      c09Supports145_9Mhz: c09Vhf,
      c09Supports437Mhz: c09Uhf,
      c10Supports145_9Mhz: c10Vhf,
      c10Supports437Mhz: c10Uhf,
      notes: notes,
    );
  }
}

/// Complete RF uplink/downlink configuration (`L04 s13-s16, s33-s39`, all units explicit).
final class RfLinkConfig {
  const RfLinkConfig({
    this.evidenceMode = RfEvidenceMode.evidence,
    this.spacecraftAntennaPattern = SpacecraftAntennaPattern.dipoleZ,
    // Downlink (437 MHz UHF teaching ref, L04)
    this.downlinkFreqMhz = 437.0,
    this.dlTxPowerDbm = 30.0, // 1 W = 30 dBm (L04 ref; note C09 is 27 dBm)
    this.dlTxCableLossDb = 1.0,
    this.dlTxPeakGainDbi = 0.0,
    this.dlGroundGainDbi = 18.0,
    this.dlGroundHpbwDeg = 30.0,
    this.dlPolarizationLossDb = 3.010299956639812, // 10 log10(2)
    this.dlOtherLossDb = 2.0,
    this.dlRxSensitivityDbm = -120.0,
    this.dlBitrateBps = 9600,
    this.dlRadioDcPowerW = 4.0, // A (25% PA eff for 1 W RF; waste heat = 3.0 W)
    this.dlRadioRfPowerW = 1.0, // 30 dBm
    // Uplink (145.9 MHz VHF teaching, NOT in slides -> all A with warning)
    this.uplinkFreqMhz = 145.9,
    this.ulTxPowerDbm = 44.0, // 25 W (A)
    this.ulTxCableLossDb = 1.0, // (A)
    this.ulGroundGainDbi = 13.0, // (A)
    this.ulGroundHpbwDeg = 42.0, // (A)
    this.ulPolarizationLossDb = 3.010299956639812, // (A)
    this.ulOtherLossDb = 2.0, // (A)
    this.ulSpacecraftPeakGainDbi = 0.0, // (A)
    this.ulRxSensitivityDbm = -118.0, // (A)
    this.ulBitrateBps = 1200, // (A)
    this.overallThroughputEfficiency = 0.75, // (A; already includes packet overhead)
    this.txDutyCycle = 1.0,
  });

  final RfEvidenceMode evidenceMode;
  final SpacecraftAntennaPattern spacecraftAntennaPattern;

  final double downlinkFreqMhz;
  final double dlTxPowerDbm;
  final double dlTxCableLossDb;
  final double dlTxPeakGainDbi;
  final double dlGroundGainDbi;
  final double dlGroundHpbwDeg;
  final double dlPolarizationLossDb;
  final double dlOtherLossDb;
  final double dlRxSensitivityDbm;
  final int dlBitrateBps;
  final double dlRadioDcPowerW;
  final double dlRadioRfPowerW;

  final double uplinkFreqMhz;
  final double ulTxPowerDbm;
  final double ulTxCableLossDb;
  final double ulGroundGainDbi;
  final double ulGroundHpbwDeg;
  final double ulPolarizationLossDb;
  final double ulOtherLossDb;
  final double ulSpacecraftPeakGainDbi;
  final double ulRxSensitivityDbm;
  final int ulBitrateBps;

  final double overallThroughputEfficiency;
  final double txDutyCycle;

  double get dlPeakEirpDbm => dlTxPowerDbm - dlTxCableLossDb + dlTxPeakGainDbi;
  double get dlRadioWasteHeatW =>
      (dlRadioDcPowerW - dlRadioRfPowerW).clamp(0.0, dlRadioDcPowerW);

  List<String> get provenanceWarnings => <String>[
        'Teaching frequencies 437.0 MHz (DL) / 145.9 MHz (UL) are NOT licensed flight assignments.',
        'ASSUMED UPLINK INPUTS (L04 silent): Pt=44 dBm, Gr_gs=13 dBi, HPBW=42 deg, S/C sens=-118 dBm, rate=1200 bps.',
        'Spacecraft antenna assumption: ${spacecraftAntennaPattern.label}.',
        'Radio DC electrical power ${dlRadioDcPowerW.toStringAsFixed(2)} W (${dlRadioRfPowerW.toStringAsFixed(2)} W RF + ${dlRadioWasteHeatW.toStringAsFixed(2)} W heat) is ASSUMED and added above 1.83 W baseline load.',
      ];

  RfLinkConfig copyWith({
    RfEvidenceMode? evidenceMode,
    SpacecraftAntennaPattern? spacecraftAntennaPattern,
    double? dlTxPowerDbm,
    double? dlRxSensitivityDbm,
    int? dlBitrateBps,
    double? dlRadioDcPowerW,
    double? ulTxPowerDbm,
    double? ulRxSensitivityDbm,
    int? ulBitrateBps,
  }) =>
      RfLinkConfig(
        evidenceMode: evidenceMode ?? this.evidenceMode,
        spacecraftAntennaPattern:
            spacecraftAntennaPattern ?? this.spacecraftAntennaPattern,
        downlinkFreqMhz: downlinkFreqMhz,
        dlTxPowerDbm: dlTxPowerDbm ?? this.dlTxPowerDbm,
        dlTxCableLossDb: dlTxCableLossDb,
        dlTxPeakGainDbi: dlTxPeakGainDbi,
        dlGroundGainDbi: dlGroundGainDbi,
        dlGroundHpbwDeg: dlGroundHpbwDeg,
        dlPolarizationLossDb: dlPolarizationLossDb,
        dlOtherLossDb: dlOtherLossDb,
        dlRxSensitivityDbm: dlRxSensitivityDbm ?? this.dlRxSensitivityDbm,
        dlBitrateBps: dlBitrateBps ?? this.dlBitrateBps,
        dlRadioDcPowerW: dlRadioDcPowerW ?? this.dlRadioDcPowerW,
        dlRadioRfPowerW: dlRadioRfPowerW,
        uplinkFreqMhz: uplinkFreqMhz,
        ulTxPowerDbm: ulTxPowerDbm ?? this.ulTxPowerDbm,
        ulTxCableLossDb: ulTxCableLossDb,
        ulGroundGainDbi: ulGroundGainDbi,
        ulGroundHpbwDeg: ulGroundHpbwDeg,
        ulPolarizationLossDb: ulPolarizationLossDb,
        ulOtherLossDb: ulOtherLossDb,
        ulSpacecraftPeakGainDbi: ulSpacecraftPeakGainDbi,
        ulRxSensitivityDbm: ulRxSensitivityDbm ?? this.ulRxSensitivityDbm,
        ulBitrateBps: ulBitrateBps ?? this.ulBitrateBps,
        overallThroughputEfficiency: overallThroughputEfficiency,
        txDutyCycle: txDutyCycle,
      );

  factory RfLinkConfig.feasibleTestDefault({
    SpacecraftAntennaPattern pattern = SpacecraftAntennaPattern.isotropicZeroDbi,
  }) =>
      RfLinkConfig(
        evidenceMode: RfEvidenceMode.feasibleTest,
        spacecraftAntennaPattern: pattern,
      );
}
