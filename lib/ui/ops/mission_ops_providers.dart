import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/comms/rf_parameters.dart';
import 'package:orbital_simulation_dashboard/ground_station/facility_config.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_config.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_engine.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_models.dart';
import 'package:orbital_simulation_dashboard/payload/camera_profile.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';

/// Selectable simulation horizon options for the Task 04 Mission Ops tab.
enum MissionOpsHorizon {
  day1(86400, '1 Day (86,400 s)'),
  day3(3 * 86400, '3 Days (259,200 s)'),
  day14(14 * 86400, '14 Days (1,209,600 s)');

  const MissionOpsHorizon(this.seconds, this.label);
  final int seconds;
  final String label;
}

final class MissionOpsUiState {
  const MissionOpsUiState({
    required this.evidenceMode,
    required this.antennaPattern,
    required this.cameraProfileId,
    required this.feedForwardEnabled,
    required this.horizon,
    required this.selectedEquipment,
    required this.isRunning,
    required this.progressFraction,
    required this.progressStage,
    required this.result,
    this.errorMessage,
  });

  final RfEvidenceMode evidenceMode;
  final SpacecraftAntennaPattern antennaPattern;
  final CameraProfileId cameraProfileId;
  final bool feedForwardEnabled;
  final MissionOpsHorizon horizon;
  final GroundStationEquipmentId selectedEquipment;
  final bool isRunning;
  final double progressFraction;
  final String progressStage;
  final MissionOpsResult? result;
  final String? errorMessage;

  MissionOpsConfig buildConfig() {
    final rf = evidenceMode == RfEvidenceMode.evidence
        ? RfLinkConfig(
            evidenceMode: RfEvidenceMode.evidence,
            spacecraftAntennaPattern: antennaPattern,
          )
        : RfLinkConfig.feasibleTestDefault(pattern: antennaPattern);
    return MissionOpsConfig(
      durationSeconds: horizon.seconds,
      cameraProfileId: cameraProfileId,
      rfConfig: rf,
      enableTargetPointFeedForward: feedForwardEnabled,
      decimationStrideSeconds: horizon == MissionOpsHorizon.day14 ? 120 : 30,
    );
  }

  MissionOpsUiState copyWith({
    RfEvidenceMode? evidenceMode,
    SpacecraftAntennaPattern? antennaPattern,
    CameraProfileId? cameraProfileId,
    bool? feedForwardEnabled,
    MissionOpsHorizon? horizon,
    GroundStationEquipmentId? selectedEquipment,
    bool? isRunning,
    double? progressFraction,
    String? progressStage,
    MissionOpsResult? result,
    String? errorMessage,
  }) =>
      MissionOpsUiState(
        evidenceMode: evidenceMode ?? this.evidenceMode,
        antennaPattern: antennaPattern ?? this.antennaPattern,
        cameraProfileId: cameraProfileId ?? this.cameraProfileId,
        feedForwardEnabled: feedForwardEnabled ?? this.feedForwardEnabled,
        horizon: horizon ?? this.horizon,
        selectedEquipment: selectedEquipment ?? this.selectedEquipment,
        isRunning: isRunning ?? this.isRunning,
        progressFraction: progressFraction ?? this.progressFraction,
        progressStage: progressStage ?? this.progressStage,
        result: result ?? this.result,
        errorMessage: errorMessage,
      );
}

class MissionOpsNotifier extends Notifier<MissionOpsUiState> {
  @override
  MissionOpsUiState build() {
    return const MissionOpsUiState(
      evidenceMode: RfEvidenceMode.feasibleTest,
      antennaPattern: SpacecraftAntennaPattern.isotropicZeroDbi,
      cameraProfileId: CameraProfileId.xcamC3d,
      feedForwardEnabled: true,
      horizon: MissionOpsHorizon.day14,
      selectedEquipment: GroundStationEquipmentId.antenna,
      isRunning: false,
      progressFraction: 0.0,
      progressStage: 'Ready — click Run Simulation',
      result: null,
    );
  }

  void setEvidenceMode(RfEvidenceMode mode) {
    final pat = mode == RfEvidenceMode.evidence
        ? SpacecraftAntennaPattern.dipoleZ
        : state.antennaPattern;
    state = state.copyWith(evidenceMode: mode, antennaPattern: pat);
  }

  void setAntennaPattern(SpacecraftAntennaPattern pat) =>
      state = state.copyWith(antennaPattern: pat);

  void setCameraProfile(CameraProfileId id) =>
      state = state.copyWith(cameraProfileId: id);

  void setFeedForward(bool enabled) =>
      state = state.copyWith(feedForwardEnabled: enabled);

  void setHorizon(MissionOpsHorizon h) =>
      state = state.copyWith(horizon: h);

  void selectEquipment(GroundStationEquipmentId id) =>
      state = state.copyWith(selectedEquipment: id);

  Future<void> runSimulation({bool syncFastForTest = false}) async {
    if (state.isRunning) return;
    final sc = ref.read(spacecraftConfigProvider).asData?.value;
    final cfg = state.buildConfig();
    if (syncFastForTest) {
      final res = MissionOpsEngine.runSync(cfg, spacecraftConfig: sc);
      state = state.copyWith(
        isRunning: false,
        progressFraction: 1.0,
        progressStage: 'Completed (${res.elapsedComputeMs.toStringAsFixed(0)} ms)',
        result: res,
      );
      return;
    }

    state = state.copyWith(
      isRunning: true,
      progressFraction: 0.0,
      progressStage: 'Starting ${state.horizon.label}...',
      errorMessage: null,
    );
    try {
      final res = await MissionOpsEngine.runChunked(
        cfg,
        spacecraftConfig: sc,
        chunkSteps: state.horizon == MissionOpsHorizon.day14 ? 28800 : 14400,
        onProgress: (frac, stage) {
          state = state.copyWith(
            progressFraction: frac,
            progressStage: stage,
          );
        },
      );
      state = state.copyWith(
        isRunning: false,
        progressFraction: 1.0,
        progressStage: 'Completed in ${res.elapsedComputeMs.toStringAsFixed(0)} ms',
        result: res,
      );
    } catch (e) {
      state = state.copyWith(
        isRunning: false,
        progressStage: 'Failed',
        errorMessage: '$e',
      );
    }
  }
}

final missionOpsProvider =
    NotifierProvider<MissionOpsNotifier, MissionOpsUiState>(
  MissionOpsNotifier.new,
);
