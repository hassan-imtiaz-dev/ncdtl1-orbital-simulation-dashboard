/// Centralized Task 02 spacecraft, geometry, budget, and interface constants.
///
/// Every physical constant carries its unit in the identifier name (`G`, `Mm`,
/// `Mm3`, `W`, `Wh`, `B`, `Bps`, `Db`, `Dbm`, `Dbi`, `Mhz`, `Km`, `Min`, `S`).
abstract final class SpacecraftConstants {
  // ---------------------------------------------------------------------------
  // 1U Reference Envelope & Mass Targets (L02 s13, s23, s24)
  // ---------------------------------------------------------------------------
  static const double targetTotalMassG = 1300.0;
  static const double massReservePercent = 10.0;
  static const double massReserveG = targetTotalMassG * (massReservePercent / 100.0); // 130.0 g
  static const double benchmarkKnownMassG = 1193.5; // L02 fixture (C11)
  static const double adoptedC3dKnownMassG = 1268.5; // Task 04 adopted flight camera (C3D)
  static const double adoptedC3dMassBalanceG = -98.5; // 1300 - 130 - 1268.5

  static const double envelopeXMm = 100.0;
  static const double envelopeYMm = 100.0;
  static const double envelopeZMm = 113.5;
  static const double referenceEnvelopeVolumeMm3 =
      envelopeXMm * envelopeYMm * envelopeZMm; // 1,135,000 mm^3

  static const double aabbOverlapToleranceMm = 0.1;

  // ---------------------------------------------------------------------------
  // Battery Variants (L02 s13)
  // ---------------------------------------------------------------------------
  static const double batteryBaselineCapacityWh = 22.5;
  static const double batteryAlternativeCapacityWh = 28.8;

  // ---------------------------------------------------------------------------
  // Power & Energy Fixture (L02 s25)
  // ---------------------------------------------------------------------------
  static const double powerFixtureLoadW = 1.83;
  static const double powerFixturePeriodMin = 94.616;
  static const double powerFixtureEclipseMin = 35.75;
  static const double powerFixtureSunlitMin =
      powerFixturePeriodMin - powerFixtureEclipseMin; // 58.866 min
  /// Derived from L02 s25 slide result (-0.237 Wh/orbit).
  static const double powerFixtureGenW = 2.70;

  // ---------------------------------------------------------------------------
  // Data Budget Fixture (L02 s26)
  // ---------------------------------------------------------------------------
  static const int cameraPixelsX = 1280; // L02 fixture (C11: 1280x960)
  static const int cameraPixelsY = 960;
  static const int c3dPixelsX = 1280; // Adopted flight camera XCAM C3D (1280x1024)
  static const int c3dPixelsY = 1024;
  static const double c3dPeakPowerW = 0.845;
  static const int cameraBytesPerPixelB = 1;
  static const int radioBitrateBps = 9600;
  static const double radioProtocolEfficiency = 0.60;
  static const double idealPassDurationS = 300.0;

  // ---------------------------------------------------------------------------
  // RF Link Budget Fixture & D05-C Assumed Placeholders (L02 s27)
  // ---------------------------------------------------------------------------
  static const double rfFrequencyMhz = 437.0;
  static const double rfFixtureSlantRangeKm = 1000.0;
  static const double rfTxPowerDbm = 27.0; // C09
  static const double rfTxAntennaGainDbi = 0.0; // C10
  static const double rfFsplConstantDb = 32.44;
  // ASSUMED placeholders - replace with D05-C when available
  static const double rfAssumedGroundGainDbi = 12.0;
  static const double rfAssumedOtherLossesDb = 3.0;
  static const double rfAssumedRxSensitivityDbm = -115.0;

  // ---------------------------------------------------------------------------
  // Default Quantities & Acceptance Tolerances (Section 9)
  // ---------------------------------------------------------------------------
  static const int defaultReactionWheelQty = 3;
  static const double massCheckToleranceG = 0.1;
  static const double powerRelativeTolerance = 0.01; // 1%
  static const double rfMarginToleranceDb = 0.1;
}
