import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

/// Selectable payload optical profiles (`L04 s4-s12, s45`).
enum CameraProfileId {
  xcamC3d('XCAM-C3D', 'XCAM C3D Reference Optics (A)'),
  kissCamC11('C11-KISSCAM', 'C11 MVP KissCAM V2.0 (T02 BOM)');

  const CameraProfileId(this.code, this.label);
  final String code;
  final String label;
}

/// Optical payload specification with explicit units and `V / D / A / TBD` tags.
final class CameraProfile {
  const CameraProfile({
    required this.id,
    required this.name,
    required this.pixelsX,
    required this.pixelsY,
    required this.pixelPitchUm,
    required this.focalLengthMm,
    required this.fNumber,
    required this.bitDepth,
    required this.spectralBandNm,
    required this.massG,
    required this.peakPowerW,
    required this.dimensionsMm,
    required this.sdramBytes,
    required this.flashBytes,
    required this.tempMinDegC,
    required this.tempMaxDegC,
    required this.interfaceBus,
    required this.defaultExposureMs,
    required this.provenanceTag,
    required this.notes,
  });

  final CameraProfileId id;
  final String name;
  final int pixelsX;
  final int pixelsY;
  final double? pixelPitchUm; // [um]
  final double? focalLengthMm; // [mm]
  final double? fNumber; // f/#
  final int bitDepth; // [bits/px]
  final String? spectralBandNm;
  final double massG; // [g]
  final double? peakPowerW; // [W]
  final (double x, double y, double z) dimensionsMm; // [mm]
  final int? sdramBytes; // [B]
  final int? flashBytes; // [B]
  final double? tempMinDegC; // [degC]
  final double? tempMaxDegC; // [degC]
  final String interfaceBus;
  final double defaultExposureMs; // [ms] (A)
  final String provenanceTag;
  final String notes;

  int get bytesPerPixel => (bitDepth / 8.0).ceil();
  int get rawFrameBytes => pixelsX * pixelsY * bytesPerPixel;
  bool get hasCompleteOptics =>
      pixelPitchUm != null && focalLengthMm != null;

  int? get maxFramesInSdram =>
      sdramBytes == null ? null : sdramBytes! ~/ rawFrameBytes;

  /// Reference optics (`A`: XCAM C3D default per L04 s4-s12).
  static const CameraProfile xcamC3d = CameraProfile(
    id: CameraProfileId.xcamC3d,
    name: 'XCAM C3D Reference Optical Payload',
    pixelsX: 1280,
    pixelsY: 1024,
    pixelPitchUm: 5.3,
    focalLengthMm: 9.6,
    fNumber: 3.0,
    bitDepth: 8,
    spectralBandNm: '400-650 nm',
    massG: 85.0,
    peakPowerW: 0.845,
    dimensionsMm: (95.0, 91.0, 27.0),
    sdramBytes: 16000000, // 16 MB decimal -> 12 raw frames (OPT-05)
    flashBytes: 8000000,
    tempMinDegC: -25.0,
    tempMaxDegC: 65.0,
    interfaceBus: 'I2C/SPI',
    defaultExposureMs: 10.0, // 10 ms (A, yields 0.254 px blur at 7 km/s)
    provenanceTag: 'A (L04 reference optics)',
    notes:
        'Not approved flight BOM; swapping C11 (10 g) -> XCAM C3D (85 g) yields 1268.5 g known mass (-98.5 g balance).',
  );

  /// Task 02 BOM hardware (`C11.json`): focal length, pitch & power remain TBD.
  static const CameraProfile kissCamC11 = CameraProfile(
    id: CameraProfileId.kissCamC11,
    name: 'C11 MVP Aerospace KissCAM V2.0',
    pixelsX: SpacecraftConstants.cameraPixelsX,
    pixelsY: SpacecraftConstants.cameraPixelsY,
    pixelPitchUm: null, // TBD
    focalLengthMm: null, // TBD
    fNumber: null, // TBD
    bitDepth: 8,
    spectralBandNm: null, // TBD
    massG: 10.0,
    peakPowerW: null, // TBD
    dimensionsMm: (38.0, 20.0, 17.0),
    sdramBytes: null, // TBD
    flashBytes: null, // TBD
    tempMinDegC: null, // TBD
    tempMaxDegC: null, // TBD
    interfaceBus: 'RS422/485',
    defaultExposureMs: 10.0,
    provenanceTag: 'V (L02 s17 / C11.json; optics TBD)',
    notes:
        'Task 02 flight candidate; M12 focal length and pixel pitch are unknown (TBD), so optical GSD/FOV checks stay blocked until D05-A/D05-B.',
  );

  static CameraProfile byId(CameraProfileId id) => switch (id) {
        CameraProfileId.xcamC3d => xcamC3d,
        CameraProfileId.kissCamC11 => kissCamC11,
      };
}

/// Mass-budget impact of swapping Task 02 C11 (10 g) for XCAM C3D (85 g) (`D`).
final class CameraSwapMassImpact {
  const CameraSwapMassImpact({
    required this.baselineKnownMassG,
    required this.swappedKnownMassG,
    required this.deltaMassG,
    required this.targetMassG,
    required this.reserveMassG,
    required this.reserveAdjustedBalanceG,
  });

  final double baselineKnownMassG;
  final double swappedKnownMassG;
  final double deltaMassG;
  final double targetMassG;
  final double reserveMassG;
  final double reserveAdjustedBalanceG;

  static CameraSwapMassImpact evaluateC3dSwap({
    double baselineKnownMassG = SpacecraftConstants.benchmarkKnownMassG,
    double targetMassG = SpacecraftConstants.targetTotalMassG,
    double reserveMassG = SpacecraftConstants.massReserveG,
  }) {
    final delta = CameraProfile.xcamC3d.massG - CameraProfile.kissCamC11.massG;
    final swapped = baselineKnownMassG + delta;
    final balance = targetMassG - reserveMassG - swapped;
    return CameraSwapMassImpact(
      baselineKnownMassG: baselineKnownMassG,
      swappedKnownMassG: swapped,
      deltaMassG: delta,
      targetMassG: targetMassG,
      reserveMassG: reserveMassG,
      reserveAdjustedBalanceG: balance,
    );
  }
}
