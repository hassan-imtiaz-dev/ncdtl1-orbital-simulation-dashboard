import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/orbit/eclipse/eclipse_analyzer.dart';
import 'package:orbital_simulation_dashboard/orbit/eclipse/solar_ephemeris.dart';
import 'package:orbital_simulation_dashboard/orbit/geometry/station_geometry.dart';
import 'package:orbital_simulation_dashboard/orbit/passes/pass_detector.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';

void main() {
  group('StationGeometry & PassDetector (Milestone 2)', () {
    late OrbitPropagator propagator;
    late GroundStation ist;

    setUpAll(() {
      propagator = OrbitPropagator.fromElements(OrbitalElements.baseline());
      ist = GroundStation.istDefault();
    });

    test('ENU, Az/El, slant range and range-rate are physically consistent', () {
      final samples = propagator.propagateSeries(durationSeconds: 3600);
      final idx = 300;
      final trk = StationGeometry.compute(sample: samples[idx], station: ist);

      expect(trk.enuPositionM.frame, ReferenceFrame.enu);
      expect(trk.enuVelocityMps.frame, ReferenceFrame.enu);
      expect(trk.azimuthDeg, inInclusiveRange(0.0, 360.0));
      expect(trk.elevationDeg, inInclusiveRange(-90.0, 90.0));
      expect(trk.slantRangeM, greaterThan(450000.0));

      // Verify analytical range-rate against central finite difference
      final trkPrev =
          StationGeometry.compute(sample: samples[idx - 1], station: ist);
      final trkNext =
          StationGeometry.compute(sample: samples[idx + 1], station: ist);
      final fdRangeRate = (trkNext.slantRangeM - trkPrev.slantRangeM) / 2.0;
      expect((trk.rangeRateMps - fdRangeRate).abs(), lessThan(1.5));
    });

    test('detects IST-GS-01 passes over 24 h with 10 deg mask', () {
      final samples = propagator.propagateSeries();
      final passes = PassDetector.detectPasses(
        samples: samples,
        station: ist,
        propagator: propagator,
      );

      expect(passes.length, greaterThanOrEqualTo(2));
      for (final p in passes) {
        expect(p.stationId, ist.id);
        expect(p.maxElevationDeg, greaterThanOrEqualTo(ist.elevationMaskDeg));
        expect(p.durationSeconds, closeTo(p.losOffsetSeconds - p.aosOffsetSeconds, 1e-6));
        expect(p.tcaOffsetSeconds, greaterThanOrEqualTo(p.aosOffsetSeconds));
        expect(p.tcaOffsetSeconds, lessThanOrEqualTo(p.losOffsetSeconds));
        expect(p.aosAzimuthDeg, inInclusiveRange(0.0, 360.0));
        expect(p.losAzimuthDeg, inInclusiveRange(0.0, 360.0));
        expect(p.minSlantRangeM, greaterThan(490000.0));
      }
    });

    test('flags passes truncated at simulation window boundaries', () {
      final fullSamples = propagator.propagateSeries();
      final fullPasses = PassDetector.detectPasses(
        samples: fullSamples,
        station: ist,
        propagator: propagator,
      );
      expect(fullPasses, isNotEmpty);

      // Slice window right in the middle of the first pass
      final firstPass = fullPasses.first;
      final midOffset = firstPass.tcaOffsetSeconds.round();
      final sliced = fullSamples
          .where((s) => s.tSeconds >= midOffset && s.tSeconds <= midOffset + 60)
          .toList();

      final slicedPasses = PassDetector.detectPasses(
        samples: sliced,
        station: ist,
        propagator: propagator,
      );
      expect(slicedPasses, isNotEmpty);
      expect(slicedPasses.first.truncatedAtStart, isTrue);

      // Slice window ending inside the pass
      final startSlice = math.max(0, firstPass.aosOffsetSeconds.floor() - 30);
      final endSlice = firstPass.tcaOffsetSeconds.floor();
      final endSliced = fullSamples
          .where((s) => s.tSeconds >= startSlice && s.tSeconds <= endSlice)
          .toList();
      final endPasses = PassDetector.detectPasses(
        samples: endSliced,
        station: ist,
        propagator: propagator,
      );
      expect(endPasses, isNotEmpty);
      expect(endPasses.last.truncatedAtEnd, isTrue);
    });
  });

  group('SolarEphemeris & EclipseAnalyzer (Milestone 2)', () {
    test('solar position at J2000 equinoxes/epoch has ~1 AU distance', () {
      final sun = SolarEphemeris.sunPositionTemeM(MissionConstants.defaultEpochUtc);
      expect(sun.frame, ReferenceFrame.teme);
      final distAu = sun.normKm / MissionConstants.astronomicalUnitKm;
      expect(distAu, inInclusiveRange(0.98, 1.02));
    });

    test('cylindrical Earth shadow yields consistent 24 h eclipse summary', () {
      final prop = OrbitPropagator.fromElements(OrbitalElements.baseline());
      final samples = prop.propagateSeries();
      final periodSec = prop.measureNodalPeriodSeconds(samples);

      final result = EclipseAnalyzer.analyze(
        samples: samples,
        orbitalPeriodSeconds: periodSec,
        propagator: prop,
      );

      expect(result.sunlitFlags.length, MissionConstants.baselineStateCount);
      expect(result.summary.events.length, greaterThanOrEqualTo(14));
      expect(result.summary.sunlitFraction, inInclusiveRange(0.55, 0.85));
      expect(
        result.summary.meanEclipseDurationPerOrbitSeconds,
        inInclusiveRange(1200.0, 2400.0),
      );

      for (final e in result.summary.events) {
        expect(e.durationSeconds, closeTo(e.exitOffsetSeconds - e.entryOffsetSeconds, 1e-6));
        expect(e.exitUtc.isAfter(e.entryUtc), isTrue);
      }
    });
  });
}
