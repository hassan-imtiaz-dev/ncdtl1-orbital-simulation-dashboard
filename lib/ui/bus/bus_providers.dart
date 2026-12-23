import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/thermal_model.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/command_handler.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/event_log.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/bus/sim/bus_simulator.dart';
import 'package:orbital_simulation_dashboard/bus/sim/environment_provider.dart';
import 'package:orbital_simulation_dashboard/bus/sim/fault_injection.dart';
import 'package:orbital_simulation_dashboard/bus/sim/scenarios.dart';
import 'package:orbital_simulation_dashboard/bus/sim/telemetry_snapshot.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';
import 'package:vector_math/vector_math_64.dart';

enum BusExecutionMode {
  runScenario('Run scenario'),
  interactive('Interactive');

  const BusExecutionMode(this.label);
  final String label;
}

enum BusOrbitChoice {
  baseline('Task 01 Baseline (500 km, 97.4°)'),
  ref2037('REF-2037 Optimized (670 km, 98.5°)');

  const BusOrbitChoice(this.label);
  final String label;
}

/// Immutable UI state exposed cleanly by [BusSimulatorController].
final class BusSimulatorUiState {
  const BusSimulatorUiState({
    required this.scenarioId,
    required this.executionMode,
    required this.orbitChoice,
    required this.startAtNadir,
    required this.thermalFace,
    required this.seed,
    required this.includeActuatorPowerInLoad,
    required this.pointingFaultThresholdDeg,
    required this.isPlaying,
    required this.speedMultiplier,
    required this.cursorIndex,
    required this.config,
    required this.runResult,
    required this.environmentLabel,
    required this.lastReceipt,
    required this.interactiveSocPct,
    required this.interactiveMotorRailV,
    required this.interactivePointingFault,
    required this.interactiveThermalDisturbanceW,
    required this.interactiveExternalTorqueZNm,
    required this.loads,
    required this.isComputing,
  });

  final BusScenarioId scenarioId;
  final BusExecutionMode executionMode;
  final BusOrbitChoice orbitChoice;
  final bool startAtNadir;
  final ThermalAbsorbingFace thermalFace;
  final int seed;
  final bool includeActuatorPowerInLoad;
  final double? pointingFaultThresholdDeg;
  final bool isPlaying;
  final double speedMultiplier;
  final int cursorIndex;
  final BusSimulationConfig config;
  final BusSimulationRunResult runResult;
  final String environmentLabel;
  final ObswCommandReceipt? lastReceipt;

  // Fault-injection & load controls mirrored for UI widgets
  final double interactiveSocPct;
  final double interactiveMotorRailV;
  final bool interactivePointingFault;
  final double interactiveThermalDisturbanceW;
  final double interactiveExternalTorqueZNm;
  final List<BusLoadItem> loads;
  final bool isComputing;

  BusTelemetrySnapshot get currentSnapshot {
    final snaps = runResult.snapshots;
    if (snaps.isEmpty) {
      throw StateError('BusSimulationRunResult has zero snapshots.');
    }
    final idx = cursorIndex.clamp(0, snaps.length - 1);
    return snaps[idx];
  }

  BusSimulatorUiState copyWith({
    BusScenarioId? scenarioId,
    BusExecutionMode? executionMode,
    BusOrbitChoice? orbitChoice,
    bool? startAtNadir,
    ThermalAbsorbingFace? thermalFace,
    int? seed,
    bool? includeActuatorPowerInLoad,
    double? Function()? pointingFaultThresholdDeg,
    bool? isPlaying,
    double? speedMultiplier,
    int? cursorIndex,
    BusSimulationConfig? config,
    BusSimulationRunResult? runResult,
    String? environmentLabel,
    ObswCommandReceipt? Function()? lastReceipt,
    double? interactiveSocPct,
    double? interactiveMotorRailV,
    bool? interactivePointingFault,
    double? interactiveThermalDisturbanceW,
    double? interactiveExternalTorqueZNm,
    List<BusLoadItem>? loads,
    bool? isComputing,
  }) =>
      BusSimulatorUiState(
        scenarioId: scenarioId ?? this.scenarioId,
        executionMode: executionMode ?? this.executionMode,
        orbitChoice: orbitChoice ?? this.orbitChoice,
        startAtNadir: startAtNadir ?? this.startAtNadir,
        thermalFace: thermalFace ?? this.thermalFace,
        seed: seed ?? this.seed,
        includeActuatorPowerInLoad:
            includeActuatorPowerInLoad ?? this.includeActuatorPowerInLoad,
        pointingFaultThresholdDeg: pointingFaultThresholdDeg != null
            ? pointingFaultThresholdDeg()
            : this.pointingFaultThresholdDeg,
        isPlaying: isPlaying ?? this.isPlaying,
        speedMultiplier: speedMultiplier ?? this.speedMultiplier,
        cursorIndex: cursorIndex ?? this.cursorIndex,
        config: config ?? this.config,
        runResult: runResult ?? this.runResult,
        environmentLabel: environmentLabel ?? this.environmentLabel,
        lastReceipt: lastReceipt != null ? lastReceipt() : this.lastReceipt,
        interactiveSocPct: interactiveSocPct ?? this.interactiveSocPct,
        interactiveMotorRailV:
            interactiveMotorRailV ?? this.interactiveMotorRailV,
        interactivePointingFault:
            interactivePointingFault ?? this.interactivePointingFault,
        interactiveThermalDisturbanceW:
            interactiveThermalDisturbanceW ?? this.interactiveThermalDisturbanceW,
        interactiveExternalTorqueZNm:
            interactiveExternalTorqueZNm ?? this.interactiveExternalTorqueZNm,
        loads: loads ?? this.loads,
        isComputing: isComputing ?? this.isComputing,
      );
}

/// Manages coupled Bus Simulator scenarios, replay cursor, live Interactive
/// session stepping, fault injections, and OBSW commands.
class BusSimulatorController extends Notifier<BusSimulatorUiState> {
  static const int _interactiveOrbitHorizonS = 11400;

  final Map<BusOrbitChoice, SimulationState> _orbitCache =
      <BusOrbitChoice, SimulationState>{};

  Timer? _playTimer;
  double _accumulatedPlaySteps = 0.0;
  BusSimulationSession? _interactiveSession;

  @override
  BusSimulatorUiState build() {
    ref.onDispose(() {
      _playTimer?.cancel();
    });

    // Build synchronous initial SCN-02 (60 s, zero-lag) or SCN-01?
    // Start on SCN-01 Nominal Orbit with lazy cached Task 01 11,400 s orbit
    // (~15 ms propagation) so the tab opens directly on Scenario 01.
    return _initializeScenarioState(
      scenarioId: BusScenarioId.s01NominalOrbit,
      executionMode: BusExecutionMode.runScenario,
      orbitChoice: BusOrbitChoice.baseline,
      startAtNadir: BusParameters.scenario01StartAtNadirDefault,
      thermalFace: ThermalAbsorbingFace.plusX,
      seed: BusParameters.defaultSeed,
      includeActuatorPowerInLoad: BusParameters.includeActuatorPowerInLoadDefault,
    );
  }

  EnvironmentProvider _resolveEnvironment(
    BusScenarioId id,
    BusOrbitChoice orbitChoice,
  ) {
    if (id != BusScenarioId.s01NominalOrbit) {
      return FixtureEnvironmentProvider(
        sunUnitEci: Vector3(0.6, 0.8, 0.0),
        sunlit: true,
        label: 'Fixture Sun [0.6, 0.8, 0] (sunlit, constant)',
      );
    }

    final orbitState = _orbitCache.putIfAbsent(orbitChoice, () {
      final base = OrbitalElements.baseline();
      final elements = switch (orbitChoice) {
        BusOrbitChoice.baseline => base,
        BusOrbitChoice.ref2037 => base.copyWith(
            altitudeKm: 670.0,
            inclinationDeg: 98.5,
            eccentricity: 0.0,
            raanDeg: 75.0,
            argPerigeeDeg: 0.0,
            meanAnomalyDeg: 285.0,
          ),
      };
      return SimulationEngine.run(
        SimulationConfig(
          elements: elements,
          station: GroundStation.istDefault(),
          durationSeconds: _interactiveOrbitHorizonS,
          stepSeconds: 1,
        ),
      );
    });
    return OrbitEnvironmentProvider(
      orbitState,
      customLabel: orbitChoice == BusOrbitChoice.baseline
          ? 'Task 01 Orbit Engine: Baseline (500 km, 97.4°, RAAN 0°)'
          : 'Task 01 Orbit Engine: REF-2037 (670 km, 98.5°, RAAN 75°)',
    );
  }

  BusSimulatorUiState _initializeScenarioState({
    required BusScenarioId scenarioId,
    required BusExecutionMode executionMode,
    required BusOrbitChoice orbitChoice,
    required bool startAtNadir,
    required ThermalAbsorbingFace thermalFace,
    required int seed,
    required bool includeActuatorPowerInLoad,
    double? pointingFaultThresholdDeg,
  }) {
    _stopTimer();
    final scConfig = ref.read(spacecraftConfigProvider).asData?.value;
    final batteryCapacityWh =
        scConfig?.batteryVariant.capacityWh ?? BusParameters.batteryCapacityWh;
    final wheelCount =
        scConfig?.byId('C06')?.quantity ?? 3;

    var cfg = BusSimulationConfig.forScenario(
      scenarioId,
      batteryCapacityWh: batteryCapacityWh,
      wheelCount: wheelCount,
      seed: seed,
      startAtNadir: startAtNadir,
    ).copyWith(
      thermalAbsorbingFace: thermalFace,
      includeActuatorPowerInLoad: includeActuatorPowerInLoad,
      faultProfile: null,
    );
    if (pointingFaultThresholdDeg != null) {
      cfg = cfg.copyWith(
        faultProfile: cfg.faultProfile.copyWith(
          pointingFaultThresholdDeg: pointingFaultThresholdDeg,
        ),
      );
    }

    final env = _resolveEnvironment(scenarioId, orbitChoice);

    if (executionMode == BusExecutionMode.runScenario) {
      _interactiveSession = null;
      final runRes = BusSimulator.run(cfg, environment: env);
      return BusSimulatorUiState(
        scenarioId: scenarioId,
        executionMode: executionMode,
        orbitChoice: orbitChoice,
        startAtNadir: startAtNadir,
        thermalFace: thermalFace,
        seed: seed,
        includeActuatorPowerInLoad: includeActuatorPowerInLoad,
        pointingFaultThresholdDeg: pointingFaultThresholdDeg,
        isPlaying: false,
        speedMultiplier: scenarioId == BusScenarioId.s01NominalOrbit ? 50.0 : 1.0,
        cursorIndex: 0,
        config: cfg,
        runResult: runRes,
        environmentLabel: env.label,
        lastReceipt: null,
        interactiveSocPct: BusParameters.batteryInitialSocPct,
        interactiveMotorRailV: cfg.motorRailV,
        interactivePointingFault: false,
        interactiveThermalDisturbanceW: cfg.faultProfile.thermalDisturbanceW,
        interactiveExternalTorqueZNm:
            cfg.constantExternalTorqueBodyNm?.z ?? 0.0,
        loads: List<BusLoadItem>.from(cfg.loads),
        isComputing: false,
      );
    } else {
      final session = BusSimulationSession(config: cfg, environment: env);
      _interactiveSession = session;
      final runRes = session.toRunResult();
      return BusSimulatorUiState(
        scenarioId: scenarioId,
        executionMode: executionMode,
        orbitChoice: orbitChoice,
        startAtNadir: startAtNadir,
        thermalFace: thermalFace,
        seed: seed,
        includeActuatorPowerInLoad: includeActuatorPowerInLoad,
        pointingFaultThresholdDeg: pointingFaultThresholdDeg,
        isPlaying: false,
        speedMultiplier: 1.0,
        cursorIndex: 0,
        config: cfg,
        runResult: runRes,
        environmentLabel: env.label,
        lastReceipt: null,
        interactiveSocPct: session.currentSocPct,
        interactiveMotorRailV: session.activeMotorRailV,
        interactivePointingFault: false,
        interactiveThermalDisturbanceW: 0.0,
        interactiveExternalTorqueZNm: 0.0,
        loads: List<BusLoadItem>.from(session.loads),
        isComputing: false,
      );
    }
  }

  void _stopTimer() {
    _playTimer?.cancel();
    _playTimer = null;
    _accumulatedPlaySteps = 0.0;
  }

  void _startTimer() {
    _playTimer?.cancel();
    _accumulatedPlaySteps = 0.0;
    _playTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!state.isPlaying) {
        _stopTimer();
        return;
      }
      _accumulatedPlaySteps += state.speedMultiplier * 0.05;
      final wholeSteps = _accumulatedPlaySteps.floor();
      if (wholeSteps <= 0) return;
      _accumulatedPlaySteps -= wholeSteps;

      if (state.executionMode == BusExecutionMode.interactive) {
        stepInteractive(wholeSteps.clamp(1, 25));
      } else {
        final maxIdx = state.runResult.snapshots.length - 1;
        final nextIdx = state.cursorIndex + wholeSteps;
        if (nextIdx >= maxIdx) {
          state = state.copyWith(cursorIndex: maxIdx, isPlaying: false);
          _stopTimer();
        } else {
          state = state.copyWith(cursorIndex: nextIdx);
        }
      }
    });
  }

  void selectScenario(BusScenarioId id) {
    state = _initializeScenarioState(
      scenarioId: id,
      executionMode: state.executionMode,
      orbitChoice: state.orbitChoice,
      startAtNadir: state.startAtNadir,
      thermalFace: state.thermalFace,
      seed: state.seed,
      includeActuatorPowerInLoad: state.includeActuatorPowerInLoad,
      pointingFaultThresholdDeg: state.pointingFaultThresholdDeg,
    );
  }

  void setExecutionMode(BusExecutionMode mode) {
    state = _initializeScenarioState(
      scenarioId: state.scenarioId,
      executionMode: mode,
      orbitChoice: state.orbitChoice,
      startAtNadir: state.startAtNadir,
      thermalFace: state.thermalFace,
      seed: state.seed,
      includeActuatorPowerInLoad: state.includeActuatorPowerInLoad,
      pointingFaultThresholdDeg: state.pointingFaultThresholdDeg,
    );
  }

  void selectOrbitChoice(BusOrbitChoice choice) {
    state = _initializeScenarioState(
      scenarioId: state.scenarioId,
      executionMode: state.executionMode,
      orbitChoice: choice,
      startAtNadir: state.startAtNadir,
      thermalFace: state.thermalFace,
      seed: state.seed,
      includeActuatorPowerInLoad: state.includeActuatorPowerInLoad,
      pointingFaultThresholdDeg: state.pointingFaultThresholdDeg,
    );
  }

  void setStartAtNadir(bool startAtNadir) {
    state = _initializeScenarioState(
      scenarioId: state.scenarioId,
      executionMode: state.executionMode,
      orbitChoice: state.orbitChoice,
      startAtNadir: startAtNadir,
      thermalFace: state.thermalFace,
      seed: state.seed,
      includeActuatorPowerInLoad: state.includeActuatorPowerInLoad,
      pointingFaultThresholdDeg: state.pointingFaultThresholdDeg,
    );
  }

  void setThermalFace(ThermalAbsorbingFace face) {
    final session = _interactiveSession;
    if (state.executionMode == BusExecutionMode.interactive && session != null) {
      session.setThermalAbsorbingFace(face);
      state = state.copyWith(thermalFace: face);
    } else {
      state = _initializeScenarioState(
        scenarioId: state.scenarioId,
        executionMode: state.executionMode,
        orbitChoice: state.orbitChoice,
        startAtNadir: state.startAtNadir,
        thermalFace: face,
        seed: state.seed,
        includeActuatorPowerInLoad: state.includeActuatorPowerInLoad,
        pointingFaultThresholdDeg: state.pointingFaultThresholdDeg,
      );
    }
  }

  void setSeed(int seed) {
    state = _initializeScenarioState(
      scenarioId: state.scenarioId,
      executionMode: state.executionMode,
      orbitChoice: state.orbitChoice,
      startAtNadir: state.startAtNadir,
      thermalFace: state.thermalFace,
      seed: seed,
      includeActuatorPowerInLoad: state.includeActuatorPowerInLoad,
      pointingFaultThresholdDeg: state.pointingFaultThresholdDeg,
    );
  }

  void runOrReplayScenario() {
    if (state.executionMode == BusExecutionMode.interactive) {
      stepInteractive(1);
      return;
    }
    final nextCfg = _applyManualOverridesToConfig(state.config);
    final env = _resolveEnvironment(state.scenarioId, state.orbitChoice);
    final runRes = BusSimulator.run(nextCfg, environment: env);
    state = state.copyWith(
      config: nextCfg,
      runResult: runRes,
      environmentLabel: env.label,
      cursorIndex: 0,
      isPlaying: false,
      lastReceipt: () => null,
    );
  }

  void replayFromStart() {
    _stopTimer();
    if (state.executionMode == BusExecutionMode.interactive) {
      reset();
      state = state.copyWith(isPlaying: true);
      _startTimer();
      return;
    }
    state = state.copyWith(cursorIndex: 0, isPlaying: true);
    _startTimer();
  }

  void togglePlayPause() {
    if (state.isPlaying) {
      _stopTimer();
      state = state.copyWith(isPlaying: false);
    } else {
      if (state.executionMode == BusExecutionMode.runScenario &&
          state.cursorIndex >= state.runResult.snapshots.length - 1) {
        state = state.copyWith(cursorIndex: 0);
      }
      state = state.copyWith(isPlaying: true);
      _startTimer();
    }
  }

  void pause() {
    _stopTimer();
    state = state.copyWith(isPlaying: false);
  }

  void reset() {
    state = _initializeScenarioState(
      scenarioId: state.scenarioId,
      executionMode: state.executionMode,
      orbitChoice: state.orbitChoice,
      startAtNadir: state.startAtNadir,
      thermalFace: state.thermalFace,
      seed: state.seed,
      includeActuatorPowerInLoad: state.includeActuatorPowerInLoad,
      pointingFaultThresholdDeg: state.pointingFaultThresholdDeg,
    );
  }

  void seekStep(int index) {
    final maxIdx = state.runResult.snapshots.length - 1;
    state = state.copyWith(
      cursorIndex: index.clamp(0, maxIdx),
      isPlaying: false,
    );
    _stopTimer();
  }

  void stepSeconds(int deltaSeconds) {
    if (state.executionMode == BusExecutionMode.interactive) {
      stepInteractive(deltaSeconds.clamp(1, 600));
    } else {
      final maxIdx = state.runResult.snapshots.length - 1;
      state = state.copyWith(
        cursorIndex: (state.cursorIndex + deltaSeconds).clamp(0, maxIdx),
        isPlaying: false,
      );
      _stopTimer();
    }
  }

  void stepInteractive(int steps) {
    var session = _interactiveSession;
    if (session == null) {
      final env = _resolveEnvironment(state.scenarioId, state.orbitChoice);
      session = BusSimulationSession(config: state.config, environment: env);
      _interactiveSession = session;
    }
    final clamped = math.max(1, steps);
    for (var i = 0; i < clamped; i++) {
      session.stepOneSecond();
    }
    final runRes = session.toRunResult();
    state = state.copyWith(
      runResult: runRes,
      cursorIndex: runRes.snapshots.length - 1,
      interactiveSocPct: session.latestSnapshot.batterySocPct,
      interactiveMotorRailV: session.activeMotorRailV,
      loads: List<BusLoadItem>.from(session.loads),
    );
  }

  void setSpeedMultiplier(double speed) {
    state = state.copyWith(speedMultiplier: speed);
  }

  // ---------------------------------------------------------------------------
  // Fault Injection & Load Toggles (both Interactive live and Scenario rerun)
  // ---------------------------------------------------------------------------
  void injectSocPct(double socPct) {
    final pct = socPct.clamp(0.0, 100.0).toDouble();
    final session = _interactiveSession;
    if (state.executionMode == BusExecutionMode.interactive && session != null) {
      session.injectSocPct(pct);
      final runRes = session.toRunResult();
      state = state.copyWith(
        interactiveSocPct: pct,
        runResult: runRes,
      );
    } else {
      final tCursor = state.currentSnapshot.tSeconds;
      final nextCfg = state.config.copyWith(
        faultProfile: state.config.faultProfile.copyWith(
          injectSocAtTimeS: tCursor,
          injectedSocPct: pct,
        ),
      );
      state = state.copyWith(interactiveSocPct: pct, config: nextCfg);
    }
  }

  void setMotorRailV(double railV) {
    final session = _interactiveSession;
    if (state.executionMode == BusExecutionMode.interactive && session != null) {
      session.setMotorRailV(railV);
      state = state.copyWith(interactiveMotorRailV: railV);
    } else {
      final nextCfg = state.config.copyWith(motorRailV: railV);
      state = state.copyWith(interactiveMotorRailV: railV, config: nextCfg);
    }
  }

  void setPointingFaultActive(bool active) {
    final session = _interactiveSession;
    if (state.executionMode == BusExecutionMode.interactive && session != null) {
      session.setPointingFaultActive(active);
      state = state.copyWith(interactivePointingFault: active);
    } else {
      final nextProfile = active
          ? state.config.faultProfile.copyWith(
              pointingFaultStartS: state.currentSnapshot.tSeconds,
              pointingFaultEndS: null,
            )
          : BusFaultProfile(
              injectSocAtTimeS: state.config.faultProfile.injectSocAtTimeS,
              injectedSocPct: state.config.faultProfile.injectedSocPct,
              pointingFaultThresholdDeg:
                  state.config.faultProfile.pointingFaultThresholdDeg,
              thermalDisturbanceStartS:
                  state.config.faultProfile.thermalDisturbanceStartS,
              thermalDisturbanceEndS:
                  state.config.faultProfile.thermalDisturbanceEndS,
              thermalDisturbanceW:
                  state.config.faultProfile.thermalDisturbanceW,
              motorRailOverrideStartS:
                  state.config.faultProfile.motorRailOverrideStartS,
              motorRailOverrideEndS:
                  state.config.faultProfile.motorRailOverrideEndS,
              overriddenMotorRailV:
                  state.config.faultProfile.overriddenMotorRailV,
              externalTorqueStartS:
                  state.config.faultProfile.externalTorqueStartS,
              externalTorqueEndS: state.config.faultProfile.externalTorqueEndS,
              externalTorqueBodyNm:
                  state.config.faultProfile.externalTorqueBodyNm,
              scheduledCommands: state.config.faultProfile.scheduledCommands,
            );
      state = state.copyWith(
        interactivePointingFault: active,
        config: state.config.copyWith(faultProfile: nextProfile),
      );
    }
  }

  void setThermalDisturbanceW(double watts) {
    final session = _interactiveSession;
    if (state.executionMode == BusExecutionMode.interactive && session != null) {
      session.setThermalDisturbanceW(watts);
      state = state.copyWith(interactiveThermalDisturbanceW: watts);
    } else {
      final tStart = state.currentSnapshot.tSeconds;
      final nextCfg = state.config.copyWith(
        faultProfile: state.config.faultProfile.copyWith(
          thermalDisturbanceStartS: tStart,
          thermalDisturbanceEndS: tStart + BusParameters.scenario04ThermalDurationS,
          thermalDisturbanceW: watts,
        ),
      );
      state = state.copyWith(
        interactiveThermalDisturbanceW: watts,
        config: nextCfg,
      );
    }
  }

  void setExternalTorqueZNm(double torqueZNm) {
    final vec = torqueZNm.abs() > 0.0 ? Vector3(0.0, 0.0, torqueZNm) : null;
    final session = _interactiveSession;
    if (state.executionMode == BusExecutionMode.interactive && session != null) {
      session.setExternalTorqueBodyNm(vec);
      state = state.copyWith(interactiveExternalTorqueZNm: torqueZNm);
    } else {
      final nextCfg = state.config.copyWith(
        constantExternalTorqueBodyNm: vec ?? Vector3.zero(),
      );
      state = state.copyWith(
        interactiveExternalTorqueZNm: torqueZNm,
        config: nextCfg,
      );
    }
  }

  void toggleLoadEnabled(String loadId, bool enabled) {
    final updatedLoads = state.loads
        .map((l) => l.id == loadId ? l.copyWith(enabled: enabled) : l)
        .toList();
    final session = _interactiveSession;
    if (state.executionMode == BusExecutionMode.interactive && session != null) {
      session.setLoadEnabled(loadId, enabled);
    }
    state = state.copyWith(
      loads: updatedLoads,
      config: state.config.copyWith(loads: updatedLoads),
    );
  }

  void setIncludeActuatorPowerInLoad(bool include) {
    final session = _interactiveSession;
    if (state.executionMode == BusExecutionMode.interactive && session != null) {
      session.setIncludeActuatorPowerInLoad(include);
    }
    state = state.copyWith(
      includeActuatorPowerInLoad: include,
      config: state.config.copyWith(includeActuatorPowerInLoad: include),
    );
  }

  void sendCommand(ObswCommandType type) {
    final cmd = ObswCommand(
      commandId: '${type.defaultId}-${state.currentSnapshot.stepIndex}',
      type: type,
    );
    final session = _interactiveSession;
    if (state.executionMode == BusExecutionMode.interactive && session != null) {
      final receipt = session.sendCommand(cmd);
      final runRes = session.toRunResult();
      state = state.copyWith(
        lastReceipt: () => receipt,
        runResult: runRes,
        loads: List<BusLoadItem>.from(session.loads),
      );
    } else {
      // Schedule command at cursor time and execute a fresh deterministic scenario run
      final atS = state.currentSnapshot.tSeconds;
      final existing = List<({double atTimeS, ObswCommand command})>.from(
        state.config.faultProfile.scheduledCommands,
      )..add((atTimeS: atS, command: cmd));
      final nextCfg = _applyManualOverridesToConfig(
        state.config.copyWith(
          faultProfile:
              state.config.faultProfile.copyWith(scheduledCommands: existing),
        ),
      );
      final env = _resolveEnvironment(state.scenarioId, state.orbitChoice);
      final runRes = BusSimulator.run(nextCfg, environment: env);
      // Locate receipt event
      final matched = runRes.eventLog
          .where((e) => e.commandId == cmd.commandId)
          .toList();
      final snapIdx = state.cursorIndex.clamp(0, runRes.snapshots.length - 1);
      final snapAt = runRes.snapshots[snapIdx];
      final receipt = matched.isNotEmpty
          ? ObswCommandReceipt(
              commandId: cmd.commandId,
              tSeconds: matched.last.tSeconds,
              timestampUtc: matched.last.timestampUtc,
              accepted: matched.last.kind == ObswEventKind.commandAck,
              resultingMode: snapAt.mode,
              resultingWheelsEnabled: snapAt.wheelsEnabled,
              reason: matched.last.reason,
              inhibitedLoads: matched.last.inhibitedLoads,
            )
          : null;
      state = state.copyWith(
        config: nextCfg,
        runResult: runRes,
        cursorIndex: snapIdx,
        lastReceipt: () => receipt,
      );
    }
  }

  BusSimulationConfig _applyManualOverridesToConfig(BusSimulationConfig base) =>
      base.copyWith(
        thermalAbsorbingFace: state.thermalFace,
        includeActuatorPowerInLoad: state.includeActuatorPowerInLoad,
        loads: List<BusLoadItem>.from(state.loads),
      );
}

final busSimulatorProvider =
    NotifierProvider<BusSimulatorController, BusSimulatorUiState>(
  BusSimulatorController.new,
);
