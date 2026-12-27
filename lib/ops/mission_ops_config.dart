import 'package:orbital_simulation_dashboard/comms/rf_parameters.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/payload/camera_profile.dart';

/// Pakistan optical target definition for Task 04 captures (`D04-A`, `D04-D`).
final class OpticalTargetSpec {
  const OpticalTargetSpec({
    required this.id,
    required this.name,
    required this.latitudeDeg,
    required this.longitudeDeg,
    this.altitudeM = 500.0,
  });

  final String id;
  final String name;
  final double latitudeDeg;
  final double longitudeDeg;
  final double altitudeM;

  GeodeticPoint get geodetic => GeodeticPoint(
        latitudeDeg: latitudeDeg,
        longitudeDeg: longitudeDeg,
        altitudeM: altitudeM,
      );

  /// Recommended primary target: Islamabad / IST area (`33.6844° N, 73.0479° E`, **A**).
  static const OpticalTargetSpec islamabadDefault = OpticalTargetSpec(
    id: 'PK-IST-TGT',
    name: 'Islamabad / IST Area (PK)',
    latitudeDeg: 33.6844,
    longitudeDeg: 73.0479,
    altitudeM: 500.0,
  );
}

/// Complete single-configuration definition for a Task 04 mission operations run (`14 days` @ `1 s`).
final class MissionOpsConfig {
  MissionOpsConfig({
    this.durationSeconds = 14 * 86400, // 1,209,600 s (14 days)
    OrbitalElements? elements,
    GroundStation? groundStation,
    this.opticalTarget = OpticalTargetSpec.islamabadDefault,
    this.cameraProfileId = CameraProfileId.xcamC3d,
    RfLinkConfig? rfConfig,
    this.enableTargetPointFeedForward = true,
    this.attitudeSubStepSeconds = 0.1,
    this.decimationStrideSeconds = 120,
    this.maxImagesPerRun = 12,
    this.captureCooldownSeconds = 60,
    this.capturePreSlewOffNadirDeg = 42.0,
    this.initialBatteryEnergyWh = 18.0,
    this.batteryCapacityWh = 22.5,
  })  : elements = elements ?? OrbitalElements.baseline(),
        groundStation = groundStation ?? GroundStation.istDefault(),
        rfConfig = rfConfig ?? const RfLinkConfig();

  final int durationSeconds;
  final OrbitalElements elements;
  final GroundStation groundStation;
  final OpticalTargetSpec opticalTarget;
  final CameraProfileId cameraProfileId;
  final RfLinkConfig rfConfig;
  final bool enableTargetPointFeedForward;
  final double attitudeSubStepSeconds;
  final int decimationStrideSeconds;
  final int maxImagesPerRun;
  final int captureCooldownSeconds;
  final double capturePreSlewOffNadirDeg;
  final double initialBatteryEnergyWh;
  final double batteryCapacityWh;

  CameraProfile get cameraProfile => CameraProfile.byId(cameraProfileId);

  factory MissionOpsConfig.evidenceBaseline({
    int durationSeconds = 14 * 86400,
    OrbitalElements? elements,
  }) =>
      MissionOpsConfig(
        durationSeconds: durationSeconds,
        elements: elements,
        rfConfig: const RfLinkConfig(evidenceMode: RfEvidenceMode.evidence),
      );

  factory MissionOpsConfig.feasibleTest({
    int durationSeconds = 14 * 86400,
    OrbitalElements? elements,
    SpacecraftAntennaPattern antennaPattern =
        SpacecraftAntennaPattern.isotropicZeroDbi,
  }) =>
      MissionOpsConfig(
        durationSeconds: durationSeconds,
        elements: elements,
        rfConfig: RfLinkConfig.feasibleTestDefault(pattern: antennaPattern),
      );

  MissionOpsConfig copyWith({
    int? durationSeconds,
    OrbitalElements? elements,
    GroundStation? groundStation,
    OpticalTargetSpec? opticalTarget,
    CameraProfileId? cameraProfileId,
    RfLinkConfig? rfConfig,
    bool? enableTargetPointFeedForward,
    int? decimationStrideSeconds,
  }) =>
      MissionOpsConfig(
        durationSeconds: durationSeconds ?? this.durationSeconds,
        elements: elements ?? this.elements,
        groundStation: groundStation ?? this.groundStation,
        opticalTarget: opticalTarget ?? this.opticalTarget,
        cameraProfileId: cameraProfileId ?? this.cameraProfileId,
        rfConfig: rfConfig ?? this.rfConfig,
        enableTargetPointFeedForward:
            enableTargetPointFeedForward ?? this.enableTargetPointFeedForward,
        attitudeSubStepSeconds: attitudeSubStepSeconds,
        decimationStrideSeconds:
            decimationStrideSeconds ?? this.decimationStrideSeconds,
        maxImagesPerRun: maxImagesPerRun,
        captureCooldownSeconds: captureCooldownSeconds,
        capturePreSlewOffNadirDeg: capturePreSlewOffNadirDeg,
        initialBatteryEnergyWh: initialBatteryEnergyWh,
        batteryCapacityWh: batteryCapacityWh,
      );
}
