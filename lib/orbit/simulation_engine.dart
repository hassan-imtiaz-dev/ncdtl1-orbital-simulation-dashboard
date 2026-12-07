import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/eclipse/eclipse_analyzer.dart';
import 'package:orbital_simulation_dashboard/orbit/groundtrack/groundtrack_analyzer.dart';
import 'package:orbital_simulation_dashboard/orbit/passes/pass_detector.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';
import 'package:orbital_simulation_dashboard/orbit/tle/tle_generator.dart';

/// Top-level pure-Dart simulation orchestrator producing a [SimulationState].
abstract final class SimulationEngine {
  /// Runs the full simulation pipeline (TLE generation, SGP4 propagation,
  /// ground-station passes, cylindrical eclipse, repeat cycle, and multi-day
  /// revisit statistics).
  static SimulationState run(SimulationConfig config) {
    final sw = Stopwatch()..start();

    final tle = TleGenerator.generate(config.elements);
    final propagator = OrbitPropagator(
      tle: tle,
      eop: config.eop,
      gravityModel: config.elements.gravityModel,
    );

    final samples = propagator.propagateSeries(
      durationSeconds: config.durationSeconds,
      stepSeconds: config.stepSeconds,
    );

    final measuredPeriodSec = propagator.measureNodalPeriodSeconds(samples);
    final periodErrorPct =
        ((measuredPeriodSec / MissionConstants.secondsPerMinute -
                        MissionConstants.expectedPeriodMinutes)
                    .abs() /
                MissionConstants.expectedPeriodMinutes) *
            100.0;

    final passes = PassDetector.detectPasses(
      samples: samples,
      station: config.station,
      propagator: propagator,
    );

    final eclipseResult = EclipseAnalyzer.analyze(
      samples: samples,
      orbitalPeriodSeconds: measuredPeriodSec,
      propagator: propagator,
    );

    final repeatCycle = GroundTrackAnalyzer.computeRepeatCycle(
      elements: config.elements,
      measuredNodalPeriodSeconds: measuredPeriodSec,
    );

    final revisitAnalysis = GroundTrackAnalyzer.computeRevisit(
      propagator: propagator,
      station: config.station,
      windowDays: config.revisitWindowDays,
    );

    sw.stop();

    return SimulationState(
      config: config,
      tle: tle,
      samples: samples,
      passes: passes,
      eclipseSummary: eclipseResult.summary,
      sunlitFlags: eclipseResult.sunlitFlags,
      repeatCycle: repeatCycle,
      revisitAnalysis: revisitAnalysis,
      computedPeriodSeconds: measuredPeriodSec,
      periodErrorPercent: periodErrorPct,
      computationElapsedMs: sw.elapsedMicroseconds / 1000.0,
    );
  }
}
