import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/bus/models/pd_controller.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/bus/models/rigid_body.dart';
import 'package:orbital_simulation_dashboard/bus/models/wheels.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/payload/camera_profile.dart';
import 'package:orbital_simulation_dashboard/payload/capture_controller.dart';
import 'package:orbital_simulation_dashboard/payload/optical_geometry.dart';
import 'package:orbital_simulation_dashboard/payload/synthetic_image.dart';
import 'package:vector_math/vector_math_64.dart';

void main() {
  group('D04-A Optical Payload & TARGET_POINT Verification (OPT-01..06)', () {
    const profile = CameraProfile.xcamC3d;

    test('OPT-01..04: GSD, footprint, FOV, curved-Earth corners, and motion blur', () {
      final geom = OpticalGeometryCalculator.evaluate(
        profile: profile,
        altitudeM: 500000.0,
        groundSpeedMps: 7000.0,
        exposureMs: 10.0,
        satPosItrsM: Vector3(6878137.0, 0.0, 0.0),
        qBodyToItrs: BusQuaternion.fromBasis(
          xBodyInEci: Vector3(0.0, 1.0, 0.0),
          yBodyInEci: Vector3(0.0, 0.0, 1.0),
          zBodyInEci: Vector3(1.0, 0.0, 0.0), // -Z nadir
        ),
      );

      expect(geom.isAvailable, isTrue);
      // OPT-01: 276.04 m (tol 0.1 m)
      expect((geom.gsdM! - 276.04).abs(), lessThanOrEqualTo(0.1));
      // OPT-02: 353.33 x 282.67 km (tol 0.1 km)
      expect((geom.flatFootprintWidthKm! - 353.33).abs(), lessThanOrEqualTo(0.1));
      expect((geom.flatFootprintHeightKm! - 282.67).abs(), lessThanOrEqualTo(0.1));
      // Curved-Earth WGS84 4 corners all intersect Earth
      expect(geom.curvedCenter?.hit, isTrue);
      expect(geom.curvedCorners, hasLength(4));
      expect(geom.curvedCorners.every((c) => c.hit), isTrue);
      expect(geom.curvedFootprintWidthKm!, greaterThan(geom.flatFootprintWidthKm!));
      // OPT-03: 38.92 / 31.57 deg (tol 0.01)
      expect((geom.hfovDeg! - 38.92).abs(), lessThanOrEqualTo(0.01));
      expect((geom.vfovDeg! - 31.57).abs(), lessThanOrEqualTo(0.01));
      // OPT-04: 0.254 px blur; max t = 19.72 ms (tol 0.001, 0.01)
      expect((geom.motionBlurPx! - 0.254).abs(), lessThanOrEqualTo(0.001));
      expect((geom.maxExposureMsForHalfPixel! - 19.72).abs(), lessThanOrEqualTo(0.01));

      // C11 KissCAM V2.0 blocks optical calculation honestly instead of inventing focal length
      final c11Geom = OpticalGeometryCalculator.evaluate(
        profile: CameraProfile.kissCamC11,
        altitudeM: 500000.0,
      );
      expect(c11Geom.isAvailable, isFalse);
      expect(c11Geom.blockedReason, contains('TBD'));

      // Camera mass swap math: C11 (10 g) -> XCAM C3D (85 g) = 1268.5 g (-98.5 g balance)
      final swap = CameraSwapMassImpact.evaluateC3dSwap();
      expect(swap.swappedKnownMassG, closeTo(1268.5, 1e-6));
      expect(swap.reserveAdjustedBalanceG, closeTo(-98.5, 1e-6));

      debugPrint(
        '[OPT-01..04] GSD=${geom.gsdM!.toStringAsFixed(2)} m | '
        'Footprint=${geom.flatFootprintWidthKm!.toStringAsFixed(2)}x${geom.flatFootprintHeightKm!.toStringAsFixed(2)} km | '
        'FOV=${geom.hfovDeg!.toStringAsFixed(2)}/${geom.vfovDeg!.toStringAsFixed(2)} deg | '
        'Blur=${geom.motionBlurPx!.toStringAsFixed(3)} px, MaxExp=${geom.maxExposureMsForHalfPixel!.toStringAsFixed(2)} ms',
      );
    });

    test('OPT-05: raw frame 1,310,720 B, 12 frames in 16e6 B, SHA-256 deterministic', () {
      expect(profile.rawFrameBytes, equals(1310720));
      expect(profile.maxFramesInSdram, equals(12));

      final t = DateTime.utc(2026, 11, 23, 5, 12, 0);
      final f1 = SyntheticImageGenerator.generateRawFrame(
        profile: profile,
        imageId: 'IMG-0001',
        targetId: 'PK-IST',
        captureUtc: t,
      );
      final f2 = SyntheticImageGenerator.generateRawFrame(
        profile: profile,
        imageId: 'IMG-0001',
        targetId: 'PK-IST',
        captureUtc: t,
      );
      expect(f1.bytes.length, equals(1310720));
      expect(f1.sha256Hex.length, equals(64));
      expect(f1.sha256Hex, equals(f2.sha256Hex));
    });

    test('OPT-06: all 8 capture guards pass across 3 s, and each individual false guard aborts with reason', () {
      const baseInput = CaptureGuardInput(
        targetSunElevationDeg: 25.0,
        targetOffNadirDeg: 15.0,
        boresightToTargetDeg: 0.25,
        cameraHealthy: true,
        spacecraftInEclipse: false,
        busHealthy: true,
        obswMode: ObswMode.nominal,
        energyAvailableWh: 18.0,
        requiredEnergyWh: 0.01,
        freeStorageBytes: 16000000,
        frameSizeBytes: 1310720,
      );

      final ctrl = CaptureTransactionController();
      expect(ctrl.step(targetId: 'PK-1', guardInput: baseInput).status, CaptureTxStatus.inProgress);
      expect(ctrl.step(targetId: 'PK-1', guardInput: baseInput).status, CaptureTxStatus.inProgress);
      expect(ctrl.step(targetId: 'PK-1', guardInput: baseInput).status, CaptureTxStatus.completed);

      // Interrupting at second 2 aborts cleanly and logs reason
      expect(ctrl.step(targetId: 'PK-1', guardInput: baseInput).status, CaptureTxStatus.inProgress);
      final abortCases = <String, CaptureGuardInput>{
        'Sun elevation': const CaptureGuardInput(
          targetSunElevationDeg: 9.5,
          targetOffNadirDeg: 15.0,
          boresightToTargetDeg: 0.25,
          cameraHealthy: true,
          spacecraftInEclipse: false,
          busHealthy: true,
          obswMode: ObswMode.nominal,
          energyAvailableWh: 18.0,
          requiredEnergyWh: 0.01,
          freeStorageBytes: 16000000,
          frameSizeBytes: 1310720,
        ),
        'off-nadir': const CaptureGuardInput(
          targetSunElevationDeg: 25.0,
          targetOffNadirDeg: 31.0,
          boresightToTargetDeg: 0.25,
          cameraHealthy: true,
          spacecraftInEclipse: false,
          busHealthy: true,
          obswMode: ObswMode.nominal,
          energyAvailableWh: 18.0,
          requiredEnergyWh: 0.01,
          freeStorageBytes: 16000000,
          frameSizeBytes: 1310720,
        ),
        'Boresight': const CaptureGuardInput(
          targetSunElevationDeg: 25.0,
          targetOffNadirDeg: 15.0,
          boresightToTargetDeg: 1.2,
          cameraHealthy: true,
          spacecraftInEclipse: false,
          busHealthy: true,
          obswMode: ObswMode.nominal,
          energyAvailableWh: 18.0,
          requiredEnergyWh: 0.01,
          freeStorageBytes: 16000000,
          frameSizeBytes: 1310720,
        ),
        'Camera health': const CaptureGuardInput(
          targetSunElevationDeg: 25.0,
          targetOffNadirDeg: 15.0,
          boresightToTargetDeg: 0.25,
          cameraHealthy: false,
          spacecraftInEclipse: false,
          busHealthy: true,
          obswMode: ObswMode.nominal,
          energyAvailableWh: 18.0,
          requiredEnergyWh: 0.01,
          freeStorageBytes: 16000000,
          frameSizeBytes: 1310720,
        ),
        'eclipse': const CaptureGuardInput(
          targetSunElevationDeg: 25.0,
          targetOffNadirDeg: 15.0,
          boresightToTargetDeg: 0.25,
          cameraHealthy: true,
          spacecraftInEclipse: true,
          busHealthy: true,
          obswMode: ObswMode.nominal,
          energyAvailableWh: 18.0,
          requiredEnergyWh: 0.01,
          freeStorageBytes: 16000000,
          frameSizeBytes: 1310720,
        ),
        'Bus health': const CaptureGuardInput(
          targetSunElevationDeg: 25.0,
          targetOffNadirDeg: 15.0,
          boresightToTargetDeg: 0.25,
          cameraHealthy: true,
          spacecraftInEclipse: false,
          busHealthy: false,
          obswMode: ObswMode.nominal,
          energyAvailableWh: 18.0,
          requiredEnergyWh: 0.01,
          freeStorageBytes: 16000000,
          frameSizeBytes: 1310720,
        ),
        'SAFE': const CaptureGuardInput(
          targetSunElevationDeg: 25.0,
          targetOffNadirDeg: 15.0,
          boresightToTargetDeg: 0.25,
          cameraHealthy: true,
          spacecraftInEclipse: false,
          busHealthy: true,
          obswMode: ObswMode.safe,
          energyAvailableWh: 18.0,
          requiredEnergyWh: 0.01,
          freeStorageBytes: 16000000,
          frameSizeBytes: 1310720,
        ),
        'energy': const CaptureGuardInput(
          targetSunElevationDeg: 25.0,
          targetOffNadirDeg: 15.0,
          boresightToTargetDeg: 0.25,
          cameraHealthy: true,
          spacecraftInEclipse: false,
          busHealthy: true,
          obswMode: ObswMode.nominal,
          energyAvailableWh: 0.001,
          requiredEnergyWh: 0.01,
          freeStorageBytes: 16000000,
          frameSizeBytes: 1310720,
        ),
        'storage': const CaptureGuardInput(
          targetSunElevationDeg: 25.0,
          targetOffNadirDeg: 15.0,
          boresightToTargetDeg: 0.25,
          cameraHealthy: true,
          spacecraftInEclipse: false,
          busHealthy: true,
          obswMode: ObswMode.nominal,
          energyAvailableWh: 18.0,
          requiredEnergyWh: 0.01,
          freeStorageBytes: 1000,
          frameSizeBytes: 1310720,
        ),
      };

      for (final entry in abortCases.entries) {
        final stepRes = ctrl.step(targetId: 'PK-1', guardInput: entry.value);
        expect(stepRes.status, CaptureTxStatus.aborted);
        expect(stepRes.abortReasons.join(' '), contains(entry.key));
        expect(ctrl.elapsedSeconds, equals(0));
      }
    });

    test('TARGET_POINT PD tracking: lags ~7 deg without rate FF (fails 1 deg guard) vs < 1 deg with rate FF', () {
      // Simulate overhead pass at 500 km (r = 6878.137 km, v_circ = 7612.6 m/s)
      // LOS rate overhead = v / h = 7612.6 / 500000 * 180/pi = 0.872 deg/s
      const rOrbit = MissionConstants.wgs84SemiMajorAxisM + 500000.0;
      const vOrbit = 7612.6;
      const omegaOrbit = vOrbit / rOrbit;
      final rTarget = Vector3(MissionConstants.wgs84SemiMajorAxisM, 0.0, 0.0);

      double runOverheadPass({required bool withFeedForward}) {
        final j = RigidBodyModel.defaultInertia();
        final jInv = Matrix3.copy(j)..invert();

        // Start 20 s before overhead zenith pass, initially aligned with target
        Vector3 satPosAt(double t) {
          final ang = (t - 20.0) * omegaOrbit;
          return Vector3(rOrbit * math.cos(ang), rOrbit * math.sin(ang), 0.0);
        }

        Vector3 satVelAt(double t) {
          final ang = (t - 20.0) * omegaOrbit;
          return Vector3(-vOrbit * math.sin(ang), vOrbit * math.cos(ang), 0.0);
        }

        final des0 = PdController.targetPointDesired(
          satPosEciM: satPosAt(0.0),
          satVelEciMps: satVelAt(0.0),
          targetPosEciM: rTarget,
          targetVelEciMps: Vector3.zero(),
          includeRateFeedForward: withFeedForward,
        );
        var q = des0.qDesired;
        var w = withFeedForward
            ? des0.wRefBodyRadS.clone()
            : PdController.targetPointDesired(
                satPosEciM: satPosAt(0.0),
                satVelEciMps: satVelAt(0.0),
                targetPosEciM: rTarget,
                targetVelEciMps: Vector3.zero(),
                includeRateFeedForward: true,
              ).wRefBodyRadS;
        var hw = Vector3.zero();

        var errOverhead = 0.0;
        const dt = 0.1;
        for (var k = 0; k < 200; k++) {
          final t = k * dt;
          final des = PdController.targetPointDesired(
            satPosEciM: satPosAt(t),
            satVelEciMps: satVelAt(t),
            targetPosEciM: rTarget,
            targetVelEciMps: Vector3.zero(),
            includeRateFeedForward: withFeedForward,
          );
          final ctrl = PdController.compute(
            qCurrent: q,
            wCurrentRadS: w,
            qDesired: des.qDesired,
            wRefBodyRadS: des.wRefBodyRadS,
          );
          final wh = ReactionWheelModel.step(
            currentMomentumNms: hw,
            commandedRateNm: ctrl.wheelCommandNm,
            dtSeconds: dt,
            wheelsEnabled: true,
            motorRailV: 7.2,
          );
          final body = RigidBodyModel.stepSemiImplicitEuler(
            quaternion: q,
            omegaBodyRadS: w,
            inertiaBody: j,
            inertiaBodyInv: jInv,
            wheelMomentumAfterNms: wh.momentumAfterNms,
            wheelMomentumRateNmsPerS: wh.actualMomentumRateNmsPerS,
            externalTorqueBodyNm: Vector3.zero(),
            dtSeconds: dt,
          );
          hw = wh.momentumAfterNms;
          q = body.quaternion;
          w = body.omegaBodyRadS;
          errOverhead = ctrl.attitudeErrorDeg;
        }
        return errOverhead;
      }

      // Check peak LOS rate at overhead is ~0.87 deg/s
      final desOverhead = PdController.targetPointDesired(
        satPosEciM: Vector3(rOrbit, 0.0, 0.0),
        satVelEciMps: Vector3(0.0, vOrbit, 0.0),
        targetPosEciM: rTarget,
        targetVelEciMps: Vector3.zero(),
      );
      expect(desOverhead.losRateDegPerS, closeTo(0.872, 0.02));

      final lagNoFf = runOverheadPass(withFeedForward: false);
      final errWithFf = runOverheadPass(withFeedForward: true);

      expect(lagNoFf, greaterThan(4.0)); // fails 1 deg capture guard cleanly
      expect(errWithFf, lessThanOrEqualTo(1.0)); // passes 1 deg guard cleanly

      // Also keep CoordinateFrames import clean via a quick target-to-ECEF sanity call
      final ecefSample = CoordinateFrames.llaToEcefWgs84(
        const GeodeticPoint(latitudeDeg: 33.6844, longitudeDeg: 73.0479, altitudeM: 500.0),
      );
      expect(ecefSample.norm, greaterThan(6350000.0));

      debugPrint(
        '[TARGET_POINT] LOS_rate=${desOverhead.losRateDegPerS.toStringAsFixed(3)} deg/s | '
        'no_FF_lag=${lagNoFf.toStringAsFixed(2)} deg (FAIL 1 deg) | '
        'with_FF_err=${errWithFf.toStringAsFixed(4)} deg (PASS <= 1 deg)',
      );
    });
  });
}
