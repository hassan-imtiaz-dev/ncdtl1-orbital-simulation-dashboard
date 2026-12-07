import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';
import 'package:orbital_simulation_dashboard/orbit/tle/tle_generator.dart';

import 'astropy_reference_harness.dart';

void main() {
  group('TleGenerator & OrbitPropagator (Milestone 1)', () {
    test('generates valid synthetic TLE with exact modulo-10 checksums', () {
      final baseline = OrbitalElements.baseline();
      final tle = TleGenerator.generate(baseline);

      expect(tle.line1.length, 69);
      expect(tle.line2.length, 69);
      expect(TleGenerator.verifyChecksum(tle.line1), isTrue);
      expect(TleGenerator.verifyChecksum(tle.line2), isTrue);
      expect(tle.line1.substring(18, 32), '26327.00000000');
      expect(tle.line2.substring(8, 16).trim(), '97.4000');
    });

    test('baseline orbital period matches 94.616 min within <= 0.1%', () {
      final baseline = OrbitalElements.baseline();
      final prop = OrbitPropagator.fromElements(baseline);

      final tlePeriodMin = prop.tlePeriodSeconds / 60.0;
      final errPct =
          ((tlePeriodMin - MissionConstants.expectedPeriodMinutes).abs() /
                  MissionConstants.expectedPeriodMinutes) *
              100.0;
      expect(errPct, lessThanOrEqualTo(MissionConstants.periodErrorTolerancePct));

      // Also check propagated ascending-node period across 24h (86,401 states)
      final samples = prop.propagateSeries();
      expect(samples.length, MissionConstants.baselineStateCount);

      final nodalPeriodMin = prop.measureNodalPeriodSeconds(samples) / 60.0;
      final nodalErrPct =
          ((nodalPeriodMin - MissionConstants.expectedPeriodMinutes).abs() /
                  MissionConstants.expectedPeriodMinutes) *
              100.0;
      expect(nodalErrPct, lessThanOrEqualTo(MissionConstants.periodErrorTolerancePct));
    });

    test('86,401 baseline states have explicit frame tags and are deterministic', () {
      final prop1 = OrbitPropagator.fromElements(OrbitalElements.baseline());
      final prop2 = OrbitPropagator.fromElements(OrbitalElements.baseline());

      final s1 = prop1.propagateSeries();
      final s2 = prop2.propagateSeries();

      expect(s1.length, 86401);
      expect(s1.first.tSeconds, 0.0);
      expect(s1.last.tSeconds, 86400.0);
      expect(s1.first.temePositionM.frame, ReferenceFrame.teme);
      expect(s1.first.itrsPositionM.frame, ReferenceFrame.itrs);
      expect(s1.first.altitudeKm, closeTo(500.0, 15.0));

      for (final idx in <int>[0, 1000, 43200, 86400]) {
        expect(s1[idx].temePositionM, s2[idx].temePositionM);
        expect(s1[idx].itrsPositionM, s2[idx].itrsPositionM);
        expect(s1[idx].geodetic, s2[idx].geodetic);
      }
    });

    test('Astropy reference CSV harness parses and validates tolerances', () async {
      final prop = OrbitPropagator.fromElements(OrbitalElements.baseline());
      final sample0 = prop.propagateAt(MissionConstants.defaultEpochUtc);
      final sample60 = prop.propagateAt(
        MissionConstants.defaultEpochUtc.add(const Duration(seconds: 60)),
      );

      final csv = '''
t_utc,x_teme_m,y_teme_m,z_teme_m,vx_teme_mps,vy_teme_mps,vz_teme_mps,x_itrs_m,y_itrs_m,z_itrs_m,lat_deg,lon_deg,alt_m
${sample0.epochUtc.toIso8601String()},${sample0.temePositionM.x},${sample0.temePositionM.y},${sample0.temePositionM.z},${sample0.temeVelocityMps.x},${sample0.temeVelocityMps.y},${sample0.temeVelocityMps.z},${sample0.itrsPositionM.x},${sample0.itrsPositionM.y},${sample0.itrsPositionM.z},${sample0.latitudeDeg},${sample0.longitudeDeg},${sample0.altitudeM}
${sample60.epochUtc.toIso8601String()},${sample60.temePositionM.x},${sample60.temePositionM.y},${sample60.temePositionM.z},${sample60.temeVelocityMps.x},${sample60.temeVelocityMps.y},${sample60.temeVelocityMps.z},${sample60.itrsPositionM.x},${sample60.itrsPositionM.y},${sample60.itrsPositionM.z},${sample60.latitudeDeg},${sample60.longitudeDeg},${sample60.altitudeM}
''';

      final rows = AstropyReferenceHarness.parseCsv(
        csv,
        epochUtc: MissionConstants.defaultEpochUtc,
      );
      final report = AstropyReferenceHarness.compare(
        propagator: prop,
        rows: rows,
      );
      expect(report.rowCount, 2);
      expect(report.passesAcceptance, isTrue);

      // Optional external reference file hook: if test/fixtures/astropy_reference.csv
      // is provided by the user later, validate it automatically.
      final externalFile = File('test/fixtures/astropy_reference.csv');
      if (await externalFile.exists()) {
        final extRows = await AstropyReferenceHarness.loadCsvFile(
          externalFile.path,
          epochUtc: MissionConstants.defaultEpochUtc,
        );
        final extReport = AstropyReferenceHarness.compare(
          propagator: prop,
          rows: extRows,
        );
        expect(extReport.passesAcceptance, isTrue);
      }
    });
  });
}
