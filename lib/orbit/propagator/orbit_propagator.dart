import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/tle/tle_generator.dart';
import 'package:satellite_observer/satellite_observer.dart'
    show GpElements, GravityModel, Sgp4Engine;

/// Pure-Dart SGP4 propagator producing tagged TEME, ITRS (ECEF), and WGS84
/// geodetic states over a configured simulation window.
final class OrbitPropagator {
  OrbitPropagator({
    required this.tle,
    this.eop = const EopConfig(),
    this.gravityModel = GravityModel.wgs72,
  })  : gpElements = TleGenerator.toGpElements(tle),
        _engine = Sgp4Engine(
          TleGenerator.toGpElements(tle),
          gravity: gravityModel,
        );

  factory OrbitPropagator.fromElements(
    OrbitalElements elements, {
    EopConfig eop = const EopConfig(),
  }) {
    final tle = TleGenerator.generate(elements);
    return OrbitPropagator(
      tle: tle,
      eop: eop,
      gravityModel: elements.gravityModel,
    );
  }

  final TleData tle;
  final EopConfig eop;
  final GravityModel gravityModel;
  final GpElements gpElements;
  final Sgp4Engine _engine;

  DateTime get epochUtc => gpElements.epoch;

  /// Orbital period derived from TLE Kozai mean motion (seconds).
  double get tlePeriodSeconds =>
      (MissionConstants.twoPi / gpElements.meanMotionRadPerMin) *
      MissionConstants.secondsPerMinute;

  /// Propagates a single state at [utc] and transforms it into TEME, ITRS, and
  /// WGS84 geodetic coordinates.
  PropagationSample propagateAt(
    DateTime utc, {
    int stepIndex = 0,
    double? tSecondsOverride,
  }) {
    final utcNorm = utc.toUtc();
    final eci = _engine.propagate(utcNorm);

    final temePos = FramedVector3.fromKm(
      xKm: eci.position.x,
      yKm: eci.position.y,
      zKm: eci.position.z,
      frame: ReferenceFrame.teme,
    );
    final temeVel = FramedVector3.fromKmPerSec(
      vxKmS: eci.velocity.x,
      vyKmS: eci.velocity.y,
      vzKmS: eci.velocity.z,
      frame: ReferenceFrame.teme,
    );

    final itrs = CoordinateFrames.temeToItrs(
      utc: utcNorm,
      positionTeme: temePos,
      velocityTeme: temeVel,
      eop: eop,
    );
    final geodetic = CoordinateFrames.ecefToLlaWgs84(itrs.position);

    final tSec = tSecondsOverride ??
        utcNorm.difference(epochUtc).inMicroseconds / 1.0e6;

    return PropagationSample(
      stepIndex: stepIndex,
      tSeconds: tSec,
      epochUtc: utcNorm,
      temePositionM: temePos,
      temeVelocityMps: temeVel,
      itrsPositionM: itrs.position,
      itrsVelocityMps: itrs.velocity,
      geodetic: geodetic,
    );
  }

  /// Propagates all discrete states from `t = 0` to `durationSeconds` inclusive
  /// at `stepSeconds` cadence (default: 86,401 states).
  List<PropagationSample> propagateSeries({
    int durationSeconds = MissionConstants.baselineDurationSeconds,
    int stepSeconds = MissionConstants.baselineStepSeconds,
  }) {
    if (durationSeconds < 0 || stepSeconds <= 0) {
      throw ArgumentError(
        'Invalid window: durationSeconds=$durationSeconds, stepSeconds=$stepSeconds',
      );
    }

    final count = (durationSeconds ~/ stepSeconds) + 1;
    return List<PropagationSample>.generate(count, (i) {
      final tSec = i * stepSeconds;
      final utc = epochUtc.add(Duration(seconds: tSec));
      return propagateAt(
        utc,
        stepIndex: i,
        tSecondsOverride: tSec.toDouble(),
      );
    }, growable: false);
  }

  /// Measures mean nodal orbital period (seconds) from consecutive ascending
  /// equatorial crossings in the propagated [samples] when available, falling
  /// back to [tlePeriodSeconds].
  double measureNodalPeriodSeconds(List<PropagationSample> samples) {
    final crossings = <double>[];
    for (var i = 1; i < samples.length; i++) {
      final zPrev = samples[i - 1].temePositionM.z;
      final zCurr = samples[i].temePositionM.z;
      if (zPrev < 0.0 && zCurr >= 0.0) {
        final frac = -zPrev / (zCurr - zPrev);
        final tCross = samples[i - 1].tSeconds +
            frac * (samples[i].tSeconds - samples[i - 1].tSeconds);
        crossings.add(tCross);
      }
    }
    if (crossings.length >= 2) {
      return (crossings.last - crossings.first) / (crossings.length - 1);
    }
    return tlePeriodSeconds;
  }
}
