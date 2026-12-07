import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/core/time/time_utils.dart';

void main() {
  group('TimeUtils', () {
    test('J2000.0 UTC produces exact JD 2451545.0', () {
      final jd = TimeUtils.julianDateFromUtc(DateTime.utc(2000, 1, 1, 12, 0, 0));
      expect(jd, closeTo(2451545.0, 1e-12));
    });

    test('GMST responds to configurable UT1-UTC', () {
      final t = MissionConstants.defaultEpochUtc;
      final gmst0 = TimeUtils.gmstRad(t, ut1UtcSeconds: 0.0);
      final gmst1 = TimeUtils.gmstRad(t, ut1UtcSeconds: 0.5);
      final delta = (gmst1 - gmst0).abs();
      // 0.5 s of UT1 shifts GMST by ~0.5 * 7.292115e-5 * 1.0027379 rad
      expect(delta, closeTo(0.5 * 7.292115e-5, 1e-6));
    });
  });

  group('CoordinateFrames', () {
    test('WGS84 LLA <-> ECEF round-trip across global latitudes', () {
      const testPoints = <GeodeticPoint>[
        GeodeticPoint(
          latitudeDeg: MissionConstants.defaultStationLatDeg,
          longitudeDeg: MissionConstants.defaultStationLonDeg,
          altitudeM: MissionConstants.defaultStationAltM,
        ),
        GeodeticPoint(latitudeDeg: 0.0, longitudeDeg: 0.0, altitudeM: 0.0),
        GeodeticPoint(
          latitudeDeg: -45.123456,
          longitudeDeg: -122.654321,
          altitudeM: 500000.0,
        ),
        GeodeticPoint(latitudeDeg: 89.999, longitudeDeg: 179.999, altitudeM: 520000.0),
        GeodeticPoint(latitudeDeg: -89.999, longitudeDeg: -179.999, altitudeM: 1200.0),
        GeodeticPoint(latitudeDeg: 90.0, longitudeDeg: 0.0, altitudeM: 500000.0),
      ];

      for (final p in testPoints) {
        final ecef = CoordinateFrames.llaToEcefWgs84(p);
        expect(ecef.frame, ReferenceFrame.itrs);
        final roundTrip = CoordinateFrames.ecefToLlaWgs84(ecef);

        expect(roundTrip.latitudeDeg, closeTo(p.latitudeDeg, 1e-10));
        if (p.latitudeDeg.abs() < 89.9999) {
          expect(roundTrip.longitudeDeg, closeTo(p.longitudeDeg, 1e-10));
        }
        expect(roundTrip.altitudeM, closeTo(p.altitudeM, 1e-6));
      }
    });

    test('TEME <-> ITRS round-trip preserves position and velocity', () {
      final utc = DateTime.utc(2026, 11, 23, 6, 30, 15);
      const posTeme = FramedVector3(
        x: 5123456.78,
        y: -3456789.12,
        z: 3123456.45,
        frame: ReferenceFrame.teme,
      );
      const velTeme = FramedVector3(
        x: -4123.45,
        y: -5123.67,
        z: 3890.12,
        frame: ReferenceFrame.teme,
        quantity: VectorQuantity.velocityMetersPerSecond,
      );
      const eop = EopConfig(ut1UtcSeconds: 0.12, xpArcsec: 0.15, ypArcsec: 0.25);

      final itrs = CoordinateFrames.temeToItrs(
        utc: utc,
        positionTeme: posTeme,
        velocityTeme: velTeme,
        eop: eop,
      );
      expect(itrs.position.frame, ReferenceFrame.itrs);
      expect(itrs.velocity.frame, ReferenceFrame.itrs);

      final back = CoordinateFrames.itrsToTeme(
        utc: utc,
        positionItrs: itrs.position,
        velocityItrs: itrs.velocity,
        eop: eop,
      );
      expect(back.position.frame, ReferenceFrame.teme);
      expect(back.position.distanceTo(posTeme), lessThan(1e-7));
      expect(back.velocity.distanceTo(velTeme), lessThan(1e-9));
    });

    test('Frame tag mismatch throws ArgumentError', () {
      const teme = FramedVector3(x: 1, y: 2, z: 3, frame: ReferenceFrame.teme);
      const itrs = FramedVector3(x: 1, y: 2, z: 3, frame: ReferenceFrame.itrs);
      expect(() => teme + itrs, throwsArgumentError);
      expect(
        () => CoordinateFrames.ecefToLlaWgs84(teme),
        throwsArgumentError,
      );
    });
  });
}
