import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/groundtrack/groundtrack_analyzer.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';
import 'package:orbital_simulation_dashboard/orbit/simulation_engine.dart';

void main() {
  group('GroundTrackAnalyzer & SimulationEngine', () {
    test('repeat cycle finds N revolutions in D days with closure error', () {
      final prop = OrbitPropagator.fromElements(OrbitalElements.baseline());
      final samples = prop.propagateSeries();
      final periodSec = prop.measureNodalPeriodSeconds(samples);

      final repeat = GroundTrackAnalyzer.computeRepeatCycle(
        elements: OrbitalElements.baseline(),
        measuredNodalPeriodSeconds: periodSec,
      );

      expect(repeat.daysD, inInclusiveRange(1, 30));
      expect(repeat.revolutionsN, greaterThan(repeat.daysD * 14));
      expect(repeat.closureErrorDeg, inInclusiveRange(0.0, 5.0));
      expect(repeat.equatorialClosureErrorKm, greaterThanOrEqualTo(0.0));
      expect(repeat.fundamentalIntervalDeg, closeTo(360.0 / repeat.revolutionsN, 1e-9));
    });

    test('7-day revisit respects elevation mask parameter', () {
      final prop = OrbitPropagator.fromElements(OrbitalElements.baseline());
      final lowMask = GroundStation.istDefault().copyWith(elevationMaskDeg: 5.0);
      final highMask = GroundStation.istDefault().copyWith(elevationMaskDeg: 25.0);

      final revLow = GroundTrackAnalyzer.computeRevisit(
        propagator: prop,
        station: lowMask,
        windowDays: 7,
      );
      final revHigh = GroundTrackAnalyzer.computeRevisit(
        propagator: prop,
        station: highMask,
        windowDays: 7,
      );

      expect(revLow.passCount, greaterThan(revHigh.passCount));
      expect(revLow.minGapSeconds, isNotNull);
      expect(revLow.meanGapSeconds, isNotNull);
      expect(revLow.maxGapSeconds, isNotNull);
      expect(revLow.minGapSeconds!, lessThanOrEqualTo(revLow.meanGapSeconds!));
      expect(revLow.meanGapSeconds!, lessThanOrEqualTo(revLow.maxGapSeconds!));
      expect(revLow.coverageFraction, greaterThan(revHigh.coverageFraction));
    });

    test('SimulationEngine.run builds complete baseline SimulationState', () {
      final state = SimulationEngine.run(SimulationConfig.baseline());

      expect(state.samples.length, MissionConstants.baselineStateCount);
      expect(state.sunlitFlags.length, MissionConstants.baselineStateCount);
      expect(state.passes, isNotEmpty);
      expect(state.eclipseSummary.events, isNotEmpty);
      expect(state.periodErrorPercent, lessThanOrEqualTo(MissionConstants.periodErrorTolerancePct));
    });
  });
}
