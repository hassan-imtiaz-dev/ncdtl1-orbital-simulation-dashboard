import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/clock/simulation_clock.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/geometry/station_geometry.dart';
import 'package:orbital_simulation_dashboard/orbit/groundtrack/groundtrack_analyzer.dart';
import 'package:orbital_simulation_dashboard/orbit/passes/pass_detector.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';

/// Shared pure-Dart [SimulationClock] instance so future subsystem modules
/// (power, thermal, ADCS, payload, communication, OBSW) can subscribe.
final sharedSimulationClockProvider = Provider<SimulationClock>((ref) {
  final clock = SimulationClock();
  ref.onDispose(clock.dispose);
  return clock;
});

/// Reactive [SimulationClockState] driven at ~30 fps while playing.
class ClockNotifier extends Notifier<SimulationClockState> {
  Timer? _ticker;
  DateTime? _lastTickUtc;
  StreamSubscription<SimulationClockState>? _sub;

  SimulationClock get _clock => ref.read(sharedSimulationClockProvider);

  @override
  SimulationClockState build() {
    _sub?.cancel();
    _sub = _clock.stream.listen((next) {
      state = next;
      _syncTimer(next.isPlaying);
    });
    ref.onDispose(() {
      _ticker?.cancel();
      _sub?.cancel();
    });
    return _clock.state;
  }

  void _syncTimer(bool isPlaying) {
    if (isPlaying && _ticker == null) {
      _lastTickUtc = DateTime.now().toUtc();
      _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) {
        final now = DateTime.now().toUtc();
        final dt = now.difference(_lastTickUtc ?? now).inMicroseconds / 1.0e6;
        _lastTickUtc = now;
        _clock.advanceByRealSeconds(dt);
      });
    } else if (!isPlaying && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
      _lastTickUtc = null;
    }
  }

  void play() => _clock.play();
  void pause() => _clock.pause();
  void togglePlayPause() => _clock.togglePlayPause();
  void reset() => _clock.reset();
  void seekSeconds(double seconds) => _clock.seekSeconds(seconds);
  void setSpeedMultiplier(double multiplier) =>
      _clock.setSpeedMultiplier(multiplier);
}

final clockProvider = NotifierProvider<ClockNotifier, SimulationClockState>(
  ClockNotifier.new,
);

/// Manages simulation configuration, execution, and incremental station updates.
class SimulationController extends Notifier<AsyncValue<SimulationState>> {
  SimulationConfig _config = SimulationConfig.baseline();

  SimulationConfig get currentConfig => _config;

  @override
  AsyncValue<SimulationState> build() {
    // Run baseline synchronously/microtasked once on startup so first frame
    // immediately transitions to data without blocking widget construction.
    Future<void>.microtask(() => _runFull(_config, resetClock: true));
    return const AsyncValue<SimulationState>.loading();
  }

  Future<void> updateElements(
    OrbitalElements elements, {
    EopConfig? eop,
  }) async {
    _config = _config.copyWith(
      elements: elements,
      eop: eop ?? _config.eop,
    );
    await _runFull(_config, resetClock: true);
  }

  Future<void> updateStation(
    GroundStation station, {
    int? revisitWindowDays,
  }) async {
    final prevState = state.asData?.value;
    _config = _config.copyWith(
      station: station,
      revisitWindowDays: revisitWindowDays ?? _config.revisitWindowDays,
    );
    if (prevState == null) {
      await _runFull(_config, resetClock: false);
      return;
    }

    // Fast path: reuse all 86,401 propagated states & eclipses, only recompute
    // passes + multi-day revisit for the newly selected ground location.
    final sw = Stopwatch()..start();
    await Future<void>.delayed(Duration.zero);
    final propagator = OrbitPropagator(
      tle: prevState.tle,
      eop: _config.eop,
      gravityModel: _config.elements.gravityModel,
    );
    final passes = PassDetector.detectPasses(
      samples: prevState.samples,
      station: station,
      propagator: propagator,
    );
    final revisit = GroundTrackAnalyzer.computeRevisit(
      propagator: propagator,
      station: station,
      windowDays: _config.revisitWindowDays,
    );
    sw.stop();

    state = AsyncValue<SimulationState>.data(
      SimulationState(
        config: _config,
        tle: prevState.tle,
        samples: prevState.samples,
        passes: passes,
        eclipseSummary: prevState.eclipseSummary,
        sunlitFlags: prevState.sunlitFlags,
        repeatCycle: prevState.repeatCycle,
        revisitAnalysis: revisit,
        computedPeriodSeconds: prevState.computedPeriodSeconds,
        periodErrorPercent: prevState.periodErrorPercent,
        computationElapsedMs: sw.elapsedMicroseconds / 1000.0,
      ),
    );
  }

  Future<void> resetToMissionBaseline() async {
    _config = SimulationConfig.baseline();
    await _runFull(_config, resetClock: true);
  }

  Future<void> _runFull(
    SimulationConfig config, {
    required bool resetClock,
  }) async {
    state = const AsyncValue<SimulationState>.loading();
    await Future<void>.delayed(const Duration(milliseconds: 16));
    try {
      final result = SimulationEngine.run(config);
      ref.read(sharedSimulationClockProvider).configure(
            epochUtc: config.elements.epochUtc,
            durationSeconds: config.durationSeconds,
            resetToStart: resetClock,
          );
      state = AsyncValue<SimulationState>.data(result);
    } catch (err, st) {
      state = AsyncValue<SimulationState>.error(err, st);
    }
  }
}

final simulationProvider =
    NotifierProvider<SimulationController, AsyncValue<SimulationState>>(
  SimulationController.new,
);

/// Toggle state for the 3D Globe view frame (`TEME` ECI vs `ITRS` ECEF).
class GlobeFrameNotifier extends Notifier<ReferenceFrame> {
  @override
  ReferenceFrame build() => ReferenceFrame.teme;

  void setFrame(ReferenceFrame frame) {
    if (frame == ReferenceFrame.teme || frame == ReferenceFrame.itrs) {
      state = frame;
    }
  }

  void toggle() {
    state = state == ReferenceFrame.teme
        ? ReferenceFrame.itrs
        : ReferenceFrame.teme;
  }
}

final globeFrameProvider =
    NotifierProvider<GlobeFrameNotifier, ReferenceFrame>(
  GlobeFrameNotifier.new,
);

/// Pre-decimated trajectory samples for 60 fps 2D/3D canvas rendering.
final decimatedOrbitProvider = Provider<List<PropagationSample>>((ref) {
  final sim = ref.watch(simulationProvider).asData?.value;
  if (sim == null || sim.samples.isEmpty) return const <PropagationSample>[];

  final samples = sim.samples;
  final maxPts = MissionConstants.uiGroundTrackMaxPoints;
  if (samples.length <= maxPts) return samples;

  final step = (samples.length / maxPts).ceil();
  final decimated = <PropagationSample>[];
  for (var i = 0; i < samples.length; i += step) {
    decimated.add(samples[i]);
  }
  if (decimated.last.stepIndex != samples.last.stepIndex) {
    decimated.add(samples.last);
  }
  return decimated;
});

/// Single-orbit decimated samples in TEME (used in ECI 3D globe mode so the
/// inertial orbit ellipse renders crisply without 15 overlapping loops).
final singleOrbitDecimatedProvider = Provider<List<PropagationSample>>((ref) {
  final sim = ref.watch(simulationProvider).asData?.value;
  if (sim == null || sim.samples.isEmpty) return const <PropagationSample>[];

  final periodSamples = sim.computedPeriodSeconds.ceil() + 30;
  final count = periodSamples.clamp(1, sim.samples.length);
  final step = (count / 360).ceil().clamp(1, 60);
  final out = <PropagationSample>[];
  for (var i = 0; i < count; i += step) {
    out.add(sim.samples[i]);
  }
  out.add(sim.samples[count - 1]);
  return out;
});

/// Current instantaneous sample + sunlit status at the shared clock's time.
final currentInstantProvider =
    Provider<({PropagationSample sample, bool isSunlit})?>((ref) {
  final sim = ref.watch(simulationProvider).asData?.value;
  if (sim == null || sim.samples.isEmpty) return null;

  final elapsed = ref.watch(clockProvider.select((c) => c.elapsedSeconds));
  final idx = (elapsed / sim.config.stepSeconds)
      .round()
      .clamp(0, sim.samples.length - 1);
  return (
    sample: sim.samples[idx],
    isSunlit: sim.isSunlitAtIndex(idx),
  );
});

/// Current topocentric tracking telemetry for the active ground station.
final currentTrackingProvider = Provider<StationTrackingSample?>((ref) {
  final sim = ref.watch(simulationProvider).asData?.value;
  final instant = ref.watch(currentInstantProvider);
  if (sim == null || instant == null) return null;

  return StationGeometry.compute(
    sample: instant.sample,
    station: sim.config.station,
  );
});
