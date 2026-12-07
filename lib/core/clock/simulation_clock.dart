import 'dart:async';

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';

/// Immutable snapshot of the shared simulation clock.
final class SimulationClockState {
  const SimulationClockState({
    required this.epochUtc,
    required this.durationSeconds,
    required this.elapsedSeconds,
    required this.isPlaying,
    required this.speedMultiplier,
  });

  factory SimulationClockState.initial({
    DateTime? epochUtc,
    int durationSeconds = MissionConstants.baselineDurationSeconds,
  }) =>
      SimulationClockState(
        epochUtc: (epochUtc ?? MissionConstants.defaultEpochUtc).toUtc(),
        durationSeconds: durationSeconds,
        elapsedSeconds: 0.0,
        isPlaying: false,
        speedMultiplier: MissionConstants.defaultPlaybackSpeedMultiplier,
      );

  final DateTime epochUtc;
  final int durationSeconds;
  final double elapsedSeconds;
  final bool isPlaying;
  final double speedMultiplier;

  DateTime get currentUtc => epochUtc.add(
        Duration(microseconds: (elapsedSeconds * 1.0e6).round()),
      );

  double get progress =>
      durationSeconds <= 0 ? 0.0 : (elapsedSeconds / durationSeconds).clamp(0.0, 1.0);

  SimulationClockState copyWith({
    DateTime? epochUtc,
    int? durationSeconds,
    double? elapsedSeconds,
    bool? isPlaying,
    double? speedMultiplier,
  }) =>
      SimulationClockState(
        epochUtc: epochUtc ?? this.epochUtc,
        durationSeconds: durationSeconds ?? this.durationSeconds,
        elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
        isPlaying: isPlaying ?? this.isPlaying,
        speedMultiplier: speedMultiplier ?? this.speedMultiplier,
      );
}

/// Pure-Dart shared simulation clock that future CubeSat modules (power,
/// thermal, ADCS, payload, communication, OBSW) can subscribe to.
final class SimulationClock {
  SimulationClock({SimulationClockState? initialState})
      : _state = initialState ?? SimulationClockState.initial();

  SimulationClockState _state;
  final StreamController<SimulationClockState> _controller =
      StreamController<SimulationClockState>.broadcast();

  SimulationClockState get state => _state;
  Stream<SimulationClockState> get stream => _controller.stream;

  void configure({
    required DateTime epochUtc,
    required int durationSeconds,
    bool resetToStart = false,
  }) {
    final clampedElapsed = resetToStart
        ? 0.0
        : _state.elapsedSeconds.clamp(0.0, durationSeconds.toDouble());
    _emit(
      _state.copyWith(
        epochUtc: epochUtc.toUtc(),
        durationSeconds: durationSeconds,
        elapsedSeconds: clampedElapsed.toDouble(),
      ),
    );
  }

  void play() {
    if (_state.elapsedSeconds >= _state.durationSeconds) {
      _emit(_state.copyWith(elapsedSeconds: 0.0, isPlaying: true));
      return;
    }
    _emit(_state.copyWith(isPlaying: true));
  }

  void pause() => _emit(_state.copyWith(isPlaying: false));

  void togglePlayPause() => _state.isPlaying ? pause() : play();

  void reset() => _emit(_state.copyWith(elapsedSeconds: 0.0, isPlaying: false));

  void seekSeconds(double seconds) {
    final clamped =
        seconds.clamp(0.0, _state.durationSeconds.toDouble()).toDouble();
    _emit(_state.copyWith(elapsedSeconds: clamped));
  }

  void setSpeedMultiplier(double multiplier) {
    if (multiplier <= 0.0) return;
    _emit(_state.copyWith(speedMultiplier: multiplier));
  }

  /// Advances simulation time by [realDeltaSeconds] * `speedMultiplier`.
  /// Pauses automatically when reaching the end of the simulation window.
  void advanceByRealSeconds(double realDeltaSeconds) {
    if (!_state.isPlaying || realDeltaSeconds <= 0.0) return;
    final next =
        _state.elapsedSeconds + realDeltaSeconds * _state.speedMultiplier;
    if (next >= _state.durationSeconds) {
      _emit(
        _state.copyWith(
          elapsedSeconds: _state.durationSeconds.toDouble(),
          isPlaying: false,
        ),
      );
    } else {
      _emit(_state.copyWith(elapsedSeconds: next));
    }
  }

  void _emit(SimulationClockState next) {
    _state = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  void dispose() {
    _controller.close();
  }
}
