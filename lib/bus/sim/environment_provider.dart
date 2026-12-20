import 'package:orbital_simulation_dashboard/bus/models/sensors.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/eclipse/solar_ephemeris.dart';
import 'package:vector_math/vector_math_64.dart';

/// Instantaneous orbital/environmental sample consumed at each 1 s bus step (`L03 s29`).
final class EnvironmentSample {
  const EnvironmentSample({
    required this.tSeconds,
    required this.timestampUtc,
    required this.positionEciM,
    required this.velocityEciMps,
    required this.sunUnitEci,
    required this.sunlit,
    required this.bFieldEciTesla,
    required this.nadirUnitEci,
  });

  final double tSeconds;
  final DateTime timestampUtc;
  final Vector3 positionEciM;
  final Vector3 velocityEciMps;
  final Vector3 sunUnitEci;
  final bool sunlit;
  final Vector3 bFieldEciTesla;
  final Vector3 nadirUnitEci;
}

/// Abstract environment provider so coupled dynamics can run identically against
/// the Task 01 SGP4 orbit engine or deterministic unit-test fixtures (`L03 s29`).
abstract interface class EnvironmentProvider {
  String get label;
  DateTime get epochUtc;
  EnvironmentSample sampleAtSecond(int sec);
}

/// Adapter backed by the Task 01 [SimulationState] (supports both Task 01
/// baseline and Task 02 optimized candidate `REF-2037`).
final class OrbitEnvironmentProvider implements EnvironmentProvider {
  OrbitEnvironmentProvider(
    this.orbitState, {
    String? customLabel,
  }) : label = customLabel ??
            'Task 01 Orbit (${orbitState.config.elements.altitudeKm.toStringAsFixed(0)} km, '
                '${orbitState.config.elements.inclinationDeg.toStringAsFixed(1)}°)';

  final SimulationState orbitState;

  @override
  final String label;

  @override
  DateTime get epochUtc => orbitState.config.elements.epochUtc;

  @override
  EnvironmentSample sampleAtSecond(int sec) {
    final samples = orbitState.samples;
    if (samples.isEmpty) {
      throw StateError('OrbitEnvironmentProvider received empty SimulationState.');
    }
    final idx = sec.clamp(0, samples.length - 1);
    final s = samples[idx];
    final pos = Vector3(
      s.temePositionM.x,
      s.temePositionM.y,
      s.temePositionM.z,
    );
    final vel = Vector3(
      s.temeVelocityMps.x,
      s.temeVelocityMps.y,
      s.temeVelocityMps.z,
    );
    final sun = SolarEphemeris.sunUnitTeme(s.epochUtc);
    final sunUnit = Vector3(sun.x, sun.y, sun.z).normalized();
    final bEci = VirtualSensorModel.earthDipoleFieldEciTesla(pos);
    final nadir = pos.length > 0.0 ? (-pos).normalized() : Vector3(0.0, 0.0, -1.0);

    return EnvironmentSample(
      tSeconds: sec.toDouble(),
      timestampUtc: s.epochUtc,
      positionEciM: pos,
      velocityEciMps: vel,
      sunUnitEci: sunUnit,
      sunlit: orbitState.isSunlitAtIndex(idx),
      bFieldEciTesla: bEci,
      nadirUnitEci: nadir,
    );
  }
}

/// Deterministic fixed-value environment provider for step-level & fault tests.
final class FixtureEnvironmentProvider implements EnvironmentProvider {
  FixtureEnvironmentProvider({
    DateTime? epochUtc,
    Vector3? positionEciM,
    Vector3? velocityEciMps,
    Vector3? sunUnitEci,
    this.sunlit = true,
    Vector3? bFieldEciTesla,
    this.label = 'Fixture Environment',
  })  : epochUtc = (epochUtc ?? MissionConstants.defaultEpochUtc).toUtc(),
        positionEciM = positionEciM ?? Vector3(0.0, 0.0, 6878137.0),
        velocityEciMps = velocityEciMps ?? Vector3(7612.6, 0.0, 0.0),
        sunUnitEci = (sunUnitEci ?? Vector3(0.6, 0.8, 0.0)).normalized(),
        bFieldEciTesla = bFieldEciTesla ?? Vector3(0.0, 0.0, 40.0e-6);

  @override
  final String label;

  @override
  final DateTime epochUtc;

  final Vector3 positionEciM;
  final Vector3 velocityEciMps;
  final Vector3 sunUnitEci;
  final bool sunlit;
  final Vector3 bFieldEciTesla;

  @override
  EnvironmentSample sampleAtSecond(int sec) {
    final nadir = positionEciM.length > 0.0
        ? (-positionEciM).normalized()
        : Vector3(0.0, 0.0, -1.0);
    return EnvironmentSample(
      tSeconds: sec.toDouble(),
      timestampUtc: epochUtc.add(Duration(seconds: sec)),
      positionEciM: positionEciM.clone(),
      velocityEciMps: velocityEciMps.clone(),
      sunUnitEci: sunUnitEci.clone(),
      sunlit: sunlit,
      bFieldEciTesla: bFieldEciTesla.clone(),
      nadirUnitEci: nadir,
    );
  }
}
