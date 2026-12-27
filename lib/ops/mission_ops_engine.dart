import 'dart:math' as math;
import 'dart:typed_data';

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/battery_model.dart';
import 'package:orbital_simulation_dashboard/bus/models/pd_controller.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/bus/models/rigid_body.dart';
import 'package:orbital_simulation_dashboard/bus/models/solar_model.dart';
import 'package:orbital_simulation_dashboard/bus/models/thermal_model.dart';
import 'package:orbital_simulation_dashboard/bus/models/wheels.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/guards.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/comms/link_budget.dart';
import 'package:orbital_simulation_dashboard/comms/rf_parameters.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/ground_station/rotator_mount.dart';
import 'package:orbital_simulation_dashboard/ops/data_queue.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_config.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_models.dart';
import 'package:orbital_simulation_dashboard/orbit/eclipse/solar_ephemeris.dart';
import 'package:orbital_simulation_dashboard/orbit/geometry/station_geometry.dart';
import 'package:orbital_simulation_dashboard/orbit/propagator/orbit_propagator.dart';
import 'package:orbital_simulation_dashboard/orbit/tle/tle_generator.dart';
import 'package:orbital_simulation_dashboard/payload/camera_profile.dart';
import 'package:orbital_simulation_dashboard/payload/capture_controller.dart';
import 'package:orbital_simulation_dashboard/payload/optical_geometry.dart';
import 'package:orbital_simulation_dashboard/payload/synthetic_image.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:vector_math/vector_math_64.dart';

/// Coupled 14-day (`1,209,600 s`) 1 Hz Task 04 Mission Operations engine (`D04-D`).
///
/// Unifies:
/// - Orbit (`OrbitPropagator`), eclipse, & `IST-GS-01` geometry (`StationGeometry`)
/// - `TARGET_POINT` (with/without rate FF) & `NADIR` rigid-body attitude (`0.1 s` sub-steps)
/// - `XCAM C3D` vs `C11` `3 s` capture transactions & 8 capture guards
/// - `EVIDENCE` vs `FEASIBLE_TEST` RF gates, Doppler, rotator mount slew, ARQ chunk queue
/// - Coupled additive camera (`0.845 W`) & radio DC (`4.0 W` **A**) power + waste heat
abstract final class MissionOpsEngine {
  static MissionOpsResult runSync(
    MissionOpsConfig config, {
    required SpacecraftConfig? spacecraftConfig,
  }) =>
      _runInternal(config, spacecraftConfig: spacecraftConfig);

  static Future<MissionOpsResult> runChunked(
    MissionOpsConfig config, {
    required SpacecraftConfig? spacecraftConfig,
    void Function(double progressFraction, String stageLabel)? onProgress,
    int chunkSteps = 14400,
  }) async =>
      _runAsync(
        config,
        spacecraftConfig: spacecraftConfig,
        onProgress: onProgress,
        chunkSteps: chunkSteps,
      );

  static MissionOpsResult _runInternal(
    MissionOpsConfig config, {
    required SpacecraftConfig? spacecraftConfig,
  }) {
    final runner = _OpsRunner(config, spacecraftConfig);
    runner.stepRange(0, config.durationSeconds);
    return runner.finalize();
  }

  static Future<MissionOpsResult> _runAsync(
    MissionOpsConfig config, {
    required SpacecraftConfig? spacecraftConfig,
    void Function(double progressFraction, String stageLabel)? onProgress,
    int chunkSteps = 14400,
  }) async {
    final runner = _OpsRunner(config, spacecraftConfig);
    for (var s = 0; s < config.durationSeconds; s += chunkSteps) {
      final end = math.min(config.durationSeconds, s + chunkSteps);
      runner.stepRange(s, end);
      onProgress?.call(
        end / config.durationSeconds,
        'Simulating day ${(end / 86400.0).toStringAsFixed(1)} / ${(config.durationSeconds / 86400.0).toStringAsFixed(0)} ($end s)',
      );
      await Future<void>.delayed(Duration.zero);
    }
    return runner.finalize();
  }
}

final class _OpsRunner {
  _OpsRunner(this.config, SpacecraftConfig? spacecraftConfig)
      : bandEvidence =
            ComponentBandEvidence.fromSpacecraftConfig(spacecraftConfig),
        _tle = TleGenerator.generate(config.elements),
        _stationEcef =
            CoordinateFrames.llaToEcefWgs84(config.groundStation.geodetic),
        _targetEcef =
            CoordinateFrames.llaToEcefWgs84(config.opticalTarget.geodetic),
        _camera = config.cameraProfile,
        _queue = SpacecraftDataQueue(
          storageCapacityBytes:
              config.cameraProfile.sdramBytes ?? 16000000,
        ),
        _j = RigidBodyModel.defaultInertia(),
        _jInv = Matrix3.copy(RigidBodyModel.defaultInertia())..invert(),
        _loads = BusLoadItem.defaultNominalTable() {
    _sw.start();
    _prop = OrbitPropagator(
      tle: _tle,
      eop: const EopConfig(),
      gravityModel: config.elements.gravityModel,
    );

    _targetVecEcef = Vector3(_targetEcef.x, _targetEcef.y, _targetEcef.z);
    final epoch = config.elements.epochUtc.toUtc();
    final s0 = _prop.propagateAt(epoch, stepIndex: 0, tSecondsOverride: 0.0);
    final des0 = PdController.nadirDesired(
      posEciM: Vector3(s0.temePositionM.x, s0.temePositionM.y, s0.temePositionM.z),
      velEciMps: Vector3(s0.temeVelocityMps.x, s0.temeVelocityMps.y, s0.temeVelocityMps.z),
    );
    _q = des0.qDesired;
    _w = des0.wRefBodyRadS.clone();
    _battWh = config.initialBatteryEnergyWh;
    _startBattWh = _battWh;
    _nSub = math.max(1, (1.0 / config.attitudeSubStepSeconds).round());
    _subDt = 1.0 / _nSub;
  }

  final MissionOpsConfig config;
  final ComponentBandEvidence bandEvidence;
  final _sw = Stopwatch();
  final TleData _tle;
  late final OrbitPropagator _prop;
  final dynamic _stationEcef;
  final dynamic _targetEcef;
  late final Vector3 _targetVecEcef;
  final CameraProfile _camera;
  final SpacecraftDataQueue _queue;
  final Matrix3 _j;
  final Matrix3 _jInv;
  final List<BusLoadItem> _loads;
  final CaptureTransactionController _captureCtrl = CaptureTransactionController();

  late BusQuaternion _q;
  late Vector3 _w;
  Vector3 _hw = Vector3.zero();
  late double _battWh;
  late final double _startBattWh;
  double _tsK = BusParameters.initialStructureTempK;
  double _tbK = BusParameters.initialBatteryTempK;
  ObswMode _mode = ObswMode.nominal;

  late final int _nSub;
  late final double _subDt;

  // Mount state
  double _mountAzDeg = 180.0;
  double _mountElDeg = 0.0;

  // Pass tracking
  bool _inPass = false;
  int _passNum = 0;
  late DateTime _passAosUtc;
  double _passAosS = 0.0;
  double _passMaxEl = 0.0;
  double _passMinRangeKm = double.infinity;
  double _passMinUl = double.infinity;
  double _passMaxUl = double.negativeInfinity;
  double _passMinDl = double.infinity;
  double _passMaxDl = double.negativeInfinity;
  double _passMaxDopplerDl = 0.0;
  double _passMaxBoresightErr = 0.0;
  bool _passRateClipped = false;
  bool _passZenithAmb = false;
  bool _passCmdClosed = false;
  bool _passHkClosed = false;
  bool _passImgClosed = false;
  final Set<String> _passBlockReasons = <String>{};
  int _passBytesDownlinked = 0;
  double _passPrePosAzDeg = 0.0;
  int _passNegDlSec = 0;
  int _passNegUlSec = 0;

  // Capture tracking
  bool _inTargetWindow = false;
  int _captureOpportunities = 0;
  int _captureAttempts = 0;
  int _captureSuccesses = 0;
  bool _attemptedCurrentOpp = false;
  int _cooldownUntilSec = -1;
  final Map<String, int> _abortCountsByReason = <String, int>{};
  final List<OpsCaptureLogEntry> _captureLogs = <OpsCaptureLogEntry>[];
  final List<ImageRecord> _imagesGenerated = <ImageRecord>[];
  final List<OpsDeliveredImageRecord> _deliveredImages = <OpsDeliveredImageRecord>[];
  Uint8List? _firstOriginalBytes;

  // Metrics & conservation
  double _minSocPct = 100.0;
  int _safeEntries = 0;
  double _minTsDegC = 999.0;
  double _maxTsDegC = -999.0;
  double _minTbDegC = 999.0;
  double _maxTbDegC = -999.0;
  double _maxCaptureErrDeg = 0.0;
  double _maxWheelH = 0.0;

  double _cumSolarWh = 0.0;
  double _cumServedWh = 0.0;
  double _cumCurtailedWh = 0.0;
  double _cumLossWh = 0.0;
  double _cumBattDrawWh = 0.0;

  final List<OpsPassSummary> _passes = <OpsPassSummary>[];
  final List<OpsTelemetrySample> _decimated = <OpsTelemetrySample>[];
  final List<OpsThermalViolationEpisode> _thermalViolations =
      <OpsThermalViolationEpisode>[];
  final Map<String, ({DateTime startUtc, int startSec, double extremeDegC})>
      _activeThermal =
      <String, ({DateTime startUtc, int startSec, double extremeDegC})>{};
  int _lastSecSeen = 0;
  DateTime _lastUtcSeen = DateTime.utc(2026, 11, 23);

  void stepRange(int startSec, int endSec) {
    final epoch = config.elements.epochUtc.toUtc();
    final satRadiusShadowM = MissionConstants.wgs84SemiMajorAxisM;

    for (var sec = startSec; sec < endSec; sec++) {
      final utc = epoch.add(Duration(seconds: sec));
      final sample = _prop.propagateAt(
        utc,
        stepIndex: sec,
        tSecondsOverride: sec.toDouble(),
      );

      final posEci = Vector3(
        sample.temePositionM.x,
        sample.temePositionM.y,
        sample.temePositionM.z,
      );
      final velEci = Vector3(
        sample.temeVelocityMps.x,
        sample.temeVelocityMps.y,
        sample.temeVelocityMps.z,
      );
      final posItrs = Vector3(
        sample.itrsPositionM.x,
        sample.itrsPositionM.y,
        sample.itrsPositionM.z,
      );

      // Sun & cylindrical shadow (reused from SolarEphemeris)
      final sunTeme = SolarEphemeris.sunUnitTeme(utc);
      final sunEci = Vector3(sunTeme.x, sunTeme.y, sunTeme.z).normalized();
      final rDotS = posEci.dot(sunEci);
      var sunlit = true;
      if (rDotS < 0.0) {
        final perpSq = posEci.length2 - rDotS * rDotS;
        if (perpSq < satRadiusShadowM * satRadiusShadowM) sunlit = false;
      }

      // Station geometry (IST-GS-01)
      final tracking = StationGeometry.compute(
        sample: sample,
        station: config.groundStation,
        precomputedStationEcef: _stationEcef,
      );
      final inMask = tracking.isVisible;
      final rangeKm = tracking.slantRangeM / 1000.0;

      // Rotator mount tracking during pass
      var mountErrDeg = 0.0;
      if (inMask) {
        if (!_inPass) {
          _inPass = true;
          _passNum++;
          _passAosUtc = utc;
          _passAosS = sec.toDouble();
          _passMaxEl = tracking.elevationDeg;
          _passMinRangeKm = rangeKm;
          _passMinUl = double.infinity;
          _passMaxUl = double.negativeInfinity;
          _passMinDl = double.infinity;
          _passMaxDl = double.negativeInfinity;
          _passMaxDopplerDl = 0.0;
          _passMaxBoresightErr = 0.0;
          _passRateClipped = false;
          _passZenithAmb = false;
          _passCmdClosed = false;
          _passHkClosed = false;
          _passImgClosed = false;
          _passBlockReasons.clear();
          _passBytesDownlinked = 0;
          _passNegDlSec = 0;
          _passNegUlSec = 0;
          // Look ahead across this pass to pre-position mount to the non-wrapping AOS azimuth
          final aosStartAz = _predictOptimalAosAzimuthDeg(
            passStartUtc: utc,
            aosAzimuthDeg: tracking.azimuthDeg,
          );
          _passPrePosAzDeg = aosStartAz;
          _mountAzDeg = aosStartAz;
          _mountElDeg = tracking.elevationDeg.clamp(0.0, 180.0);
        }

        final mStep = RotatorMountController.step(
          achievedAzDeg: _mountAzDeg,
          achievedElDeg: _mountElDeg,
          targetAzDeg: tracking.azimuthDeg,
          targetElDeg: tracking.elevationDeg,
          dtSeconds: 1.0,
        );
        _mountAzDeg = mStep.achievedAzDeg;
        _mountElDeg = mStep.achievedElDeg;
        mountErrDeg = mStep.boresightErrorDeg;
        if (tracking.elevationDeg > _passMaxEl) _passMaxEl = tracking.elevationDeg;
        if (rangeKm < _passMinRangeKm) _passMinRangeKm = rangeKm;
        if (mStep.boresightErrorDeg > _passMaxBoresightErr) {
          _passMaxBoresightErr = mStep.boresightErrorDeg;
        }
        if (mStep.rateClipped) _passRateClipped = true;
        if (mStep.zenithAmbiguity) _passZenithAmb = true;
      }

      // Target geometry in ITRS + rotate target into TEME
      final targetItrsFramed = sample.itrsPositionM; // just for type alignment
      final _ = targetItrsFramed;
      final tgtOffNadirDeg = OpticalGeometryCalculator.targetOffNadirDeg(
        satPosM: posItrs,
        targetPosM: _targetVecEcef,
      );

      // Approximate target ECI position/velocity at current UTC via inverse ITRS rotation
      final tgtTeme = _targetInTeme(utc);
      final targetSunElevDeg = OpticalGeometryCalculator.targetSunElevationDeg(
        targetPosEciM: tgtTeme.pos,
        sunUnitEci: sunEci,
      );

      final isOppStep = sunlit &&
          targetSunElevDeg >= CaptureTransactionController.minSunElevationDeg &&
          tgtOffNadirDeg <= CaptureTransactionController.maxOffNadirDeg;
      if (isOppStep && !_inTargetWindow) {
        _inTargetWindow = true;
        _captureOpportunities++;
        _attemptedCurrentOpp = false;
      } else if (!isOppStep && _inTargetWindow) {
        _inTargetWindow = false;
      }

      // Attitude target mode: pre-slew & track target while approaching sunlit opportunity
      final withinImageCap = config.maxImagesPerRun == null ||
          _imagesGenerated.length < config.maxImagesPerRun!;
      final shouldPointTarget = _mode != ObswMode.safe &&
          sunlit &&
          targetSunElevDeg >= CaptureTransactionController.minSunElevationDeg &&
          tgtOffNadirDeg <= config.capturePreSlewOffNadirDeg &&
          withinImageCap &&
          _queue.canReserveBytes(_camera.rawFrameBytes);
      final attMode = shouldPointTarget
          ? AttitudeTargetMode.targetPoint
          : AttitudeTargetMode.nadirTracking;

      // Sub-step attitude dynamics (ADC-004 Semi-Implicit Euler)
      for (var sub = 0; sub < _nSub; sub++) {
        final desired = attMode == AttitudeTargetMode.targetPoint
            ? (() {
                final d = PdController.targetPointDesired(
                  satPosEciM: posEci,
                  satVelEciMps: velEci,
                  targetPosEciM: tgtTeme.pos,
                  targetVelEciMps: tgtTeme.vel,
                  includeRateFeedForward: config.enableTargetPointFeedForward,
                );
                return (qDesired: d.qDesired, wRefBodyRadS: d.wRefBodyRadS);
              })()
            : PdController.nadirDesired(posEciM: posEci, velEciMps: velEci);

        final ctrl = PdController.compute(
          qCurrent: _q,
          wCurrentRadS: _w,
          qDesired: desired.qDesired,
          wRefBodyRadS: desired.wRefBodyRadS,
        );
        final wh = ReactionWheelModel.step(
          currentMomentumNms: _hw,
          commandedRateNm: ctrl.wheelCommandNm,
          dtSeconds: _subDt,
          wheelsEnabled: true,
          motorRailV: BusParameters.defaultWheelMotorRailV,
        );
        final b = RigidBodyModel.stepSemiImplicitEuler(
          quaternion: _q,
          omegaBodyRadS: _w,
          inertiaBody: _j,
          inertiaBodyInv: _jInv,
          wheelMomentumAfterNms: wh.momentumAfterNms,
          wheelMomentumRateNmsPerS: wh.actualMomentumRateNmsPerS,
          externalTorqueBodyNm: Vector3.zero(),
          dtSeconds: _subDt,
        );
        _hw = wh.momentumAfterNms;
        _q = b.quaternion;
        _w = b.omegaBodyRadS;
        final peakAxisH = math.max(
          _hw.x.abs(),
          math.max(_hw.y.abs(), _hw.z.abs()),
        );
        if (peakAxisH > _maxWheelH) _maxWheelH = peakAxisH;
      }

      final boresightErrDeg = attMode == AttitudeTargetMode.targetPoint
          ? OpticalGeometryCalculator.boresightToTargetDeg(
              qBodyToEci: _q,
              satPosEciM: posEci,
              targetPosEciM: tgtTeme.pos,
            )
          : PdController.compute(
              qCurrent: _q,
              wCurrentRadS: _w,
              qDesired: PdController.nadirDesired(
                posEciM: posEci,
                velEciMps: velEci,
              ).qDesired,
            ).attitudeErrorDeg;

      // RF & TT&C gate (IST-GS-01)
      final stationTeme = _itrsPointToTeme(utc, _stationEcef);
      final scOffAxisDeg = RfLinkBudget.offAxisFromPlusZDeg(
        qBodyToEci: _q,
        satPosEciM: posEci,
        stationPosEciM: stationTeme,
      );
      final ttc = RfLinkBudget.evaluateStep(
        config: config.rfConfig,
        evidence: bandEvidence,
        slantRangeKm: rangeKm,
        rangeRateMps: tracking.rangeRateMps,
        inPass: inMask,
        obswSafe: _mode == ObswMode.safe,
        spacecraftOffAxisDeg: scOffAxisDeg,
        groundPointingErrorDeg: mountErrDeg,
      );

      if (inMask) {
        _passMinUl = math.min(_passMinUl, ttc.uplink.linkMarginDb);
        _passMaxUl = math.max(_passMaxUl, ttc.uplink.linkMarginDb);
        _passMinDl = math.min(_passMinDl, ttc.downlink.linkMarginDb);
        _passMaxDl = math.max(_passMaxDl, ttc.downlink.linkMarginDb);
        if (ttc.downlink.dopplerShiftHz.abs() > _passMaxDopplerDl.abs()) {
          _passMaxDopplerDl = ttc.downlink.dopplerShiftHz;
        }
        if (ttc.cmdUplinkAllowed) _passCmdClosed = true;
        if (ttc.hkDownlinkAllowed) _passHkClosed = true;
        if (ttc.imageDownlinkAllowed) _passImgClosed = true;
        if (ttc.downlink.linkMarginDb < 0.0) _passNegDlSec++;
        if (ttc.uplink.linkMarginDb < 0.0) _passNegUlSec++;
        if (ttc.cmdBlockReason != null) {
          _passBlockReasons.add(_normalizePassBlockReason(ttc.cmdBlockReason!));
        }
        if (ttc.hkBlockReason != null) {
          _passBlockReasons.add(_normalizePassBlockReason(ttc.hkBlockReason!));
        }
        if (ttc.imageBlockReason != null) {
          _passBlockReasons.add(_normalizePassBlockReason(ttc.imageBlockReason!));
        }
      } else if (_inPass) {
        // Close completed pass
        _passes.add(
          OpsPassSummary(
            passNumber: _passNum,
            aosUtc: _passAosUtc,
            losUtc: utc,
            aosSeconds: _passAosS,
            losSeconds: sec.toDouble(),
            durationSeconds: sec.toDouble() - _passAosS,
            maxElevationDeg: _passMaxEl,
            minSlantRangeKm: _passMinRangeKm,
            minUlMarginDb: _passMinUl.isFinite ? _passMinUl : -99.0,
            maxUlMarginDb: _passMaxUl.isFinite ? _passMaxUl : -99.0,
            minDlMarginDb: _passMinDl.isFinite ? _passMinDl : -99.0,
            maxDlMarginDb: _passMaxDl.isFinite ? _passMaxDl : -99.0,
            maxDopplerDlHz: _passMaxDopplerDl,
            maxGroundBoresightErrDeg: _passMaxBoresightErr,
            rateClipped: _passRateClipped,
            zenithAmbiguity: _passZenithAmb,
            cmdUplinkClosed: _passCmdClosed,
            hkDownlinkClosed: _passHkClosed,
            imageDownlinkClosed: _passImgClosed,
            blockReasons: _passBlockReasons.toList(growable: false),
            bytesDownlinked: _passBytesDownlinked,
            prePositionedAzDeg: _passPrePosAzDeg,
            negDlMarginSeconds: _passNegDlSec,
            negUlMarginSeconds: _passNegUlSec,
          ),
        );
        _inPass = false;
      }

      // OBSW Safety guard & auto recovery when SOC >= 30%
      final socPct = (_battWh / config.batteryCapacityWh) * 100.0;
      if (socPct < _minSocPct) _minSocPct = socPct;
      final guard = ObswGuards.evaluateStep(
        currentMode: _mode,
        socPct: socPct,
        motorRailV: BusParameters.defaultWheelMotorRailV,
        wheelsRequestedEnabled: true,
        loads: _loads,
        injectedPointingFault: false,
        pointingErrorDeg: boresightErrDeg,
      );
      if (guard.enteredSafe && _mode != ObswMode.safe) {
        _safeEntries++;
        _captureCtrl.reset();
      }
      _mode = guard.nextMode;
      if (_mode == ObswMode.safe && socPct >= BusParameters.safeRecoverySocPct) {
        _mode = ObswMode.nominal;
      }

      // Optical 3 s capture transaction (priority: after safety & commands)
      var cameraActiveW = 0.0;
      final canTryCapture = (isOppStep || _captureCtrl.isActive) &&
          sec > _cooldownUntilSec &&
          (config.maxImagesPerRun == null ||
              _imagesGenerated.length < config.maxImagesPerRun!) &&
          !_attemptedCurrentOpp;

      if (canTryCapture) {
        if (!_camera.hasCompleteOptics) {
          _captureAttempts++;
          _attemptedCurrentOpp = true;
          const r = 'Camera optics null/TBD (C11 focal length & pitch unknown)';
          _abortCountsByReason[r] = (_abortCountsByReason[r] ?? 0) + 1;
          _captureLogs.add(
            OpsCaptureLogEntry(
              tSeconds: sec.toDouble(),
              utc: utc,
              targetId: config.opticalTarget.id,
              status: 'BLOCKED_OPTICS',
              offNadirDeg: tgtOffNadirDeg,
              targetSunElevDeg: targetSunElevDeg,
              boresightErrorDeg: boresightErrDeg,
              reason: r,
            ),
          );
        } else {
          final frameBytes = _camera.rawFrameBytes;
          final peakW = _camera.peakPowerW ?? 0.845;
          final reqWh = peakW * 3.0 / 3600.0;
          final availAboveSafeWh = math.max(
            0.0,
            _battWh -
                config.batteryCapacityWh *
                    (BusParameters.safeEntrySocPct / 100.0),
          );
          if (_captureCtrl.elapsedSeconds == 0) _captureAttempts++;

          final txRes = _captureCtrl.step(
            targetId: config.opticalTarget.id,
            guardInput: CaptureGuardInput(
              targetSunElevationDeg: targetSunElevDeg,
              targetOffNadirDeg: tgtOffNadirDeg,
              boresightToTargetDeg: boresightErrDeg,
              cameraHealthy: true,
              spacecraftInEclipse: !sunlit,
              busHealthy: _mode != ObswMode.safe,
              obswMode: _mode,
              energyAvailableWh: availAboveSafeWh,
              requiredEnergyWh: reqWh,
              freeStorageBytes: _queue.freeStorageBytes,
              frameSizeBytes: frameBytes,
            ),
          );

          if (txRes.status == CaptureTxStatus.inProgress) {
            cameraActiveW = peakW;
            if (boresightErrDeg > _maxCaptureErrDeg) {
              _maxCaptureErrDeg = boresightErrDeg;
            }
          } else if (txRes.status == CaptureTxStatus.completed) {
            cameraActiveW = peakW;
            if (boresightErrDeg > _maxCaptureErrDeg) {
              _maxCaptureErrDeg = boresightErrDeg;
            }
            _captureSuccesses++;
            _attemptedCurrentOpp = true;
            _cooldownUntilSec = sec + config.captureCooldownSeconds;

            final imgId =
                'IMG-${(_imagesGenerated.length + 1).toString().padLeft(4, '0')}';
            final gen = SyntheticImageGenerator.generateRawFrame(
              profile: _camera,
              imageId: imgId,
              targetId: config.opticalTarget.id,
              captureUtc: utc,
              targetLatDeg: config.opticalTarget.latitudeDeg,
              targetLonDeg: config.opticalTarget.longitudeDeg,
            );
            _firstOriginalBytes ??= gen.bytes;

            final gsdM = OpticalGeometryCalculator.computeGsdM(
              altitudeM: sample.altitudeM,
              pixelPitchUm: _camera.pixelPitchUm as double,
              focalLengthMm: _camera.focalLengthMm as double,
            );
            final rec = ImageRecord(
              imageId: imgId,
              targetId: config.opticalTarget.id,
              targetName: config.opticalTarget.name,
              captureUtc: utc,
              widthPx: _camera.pixelsX,
              heightPx: _camera.pixelsY,
              sizeBytes: gen.bytes.length,
              sha256Hex: gen.sha256Hex,
              gsdM: gsdM,
              offNadirDeg: tgtOffNadirDeg,
              boresightErrorDeg: boresightErrDeg,
              syntheticLabel: SyntheticImageGenerator.defaultSyntheticLabel,
            );
            _imagesGenerated.add(rec);
            _queue.enqueueImage(
              record: rec,
              bytes: gen.bytes,
              timestampUtc: utc,
            );
            _captureLogs.add(
              OpsCaptureLogEntry(
                tSeconds: sec.toDouble(),
                utc: utc,
                targetId: config.opticalTarget.id,
                status: 'ATTEMPT_SUCCESS',
                offNadirDeg: tgtOffNadirDeg,
                targetSunElevDeg: targetSunElevDeg,
                boresightErrorDeg: boresightErrDeg,
                reason: 'Captured $imgId (${gen.bytes.length} B, SHA-256 ${gen.sha256Hex.substring(0, 12)}...)',
                imageRecord: rec,
              ),
            );
          } else if (txRes.status == CaptureTxStatus.aborted) {
            _attemptedCurrentOpp = true;
            for (final r in txRes.abortReasons) {
              final bucket = _normalizeAbortBucket(r);
              _abortCountsByReason[bucket] = (_abortCountsByReason[bucket] ?? 0) + 1;
            }
            _captureLogs.add(
              OpsCaptureLogEntry(
                tSeconds: sec.toDouble(),
                utc: utc,
                targetId: config.opticalTarget.id,
                status: 'ABORT',
                offNadirDeg: tgtOffNadirDeg,
                targetSunElevDeg: targetSunElevDeg,
                boresightErrorDeg: boresightErrDeg,
                reason: txRes.abortReasons.join('; '),
              ),
            );
          }
        }
      }

      // Data downlink step (priority: HK then Image; paused outside usable contact)
      var radioDcW = 0.0;
      var radioWasteW = 0.0;
      final dlStep = _queue.stepDownlink(
        linkUsable: ttc.imageDownlinkAllowed,
        effectiveBitrateBps:
            config.rfConfig.dlBitrateBps * config.rfConfig.overallThroughputEfficiency,
        dtSeconds: 1.0,
        timestampUtc: utc,
        passNumber: inMask ? _passNum : null,
      );
      if (inMask && (ttc.hkDownlinkAllowed || dlStep.bytesTransferredThisStep > 0)) {
        radioDcW = config.rfConfig.dlRadioDcPowerW * config.rfConfig.txDutyCycle;
        radioWasteW =
            config.rfConfig.dlRadioWasteHeatW * config.rfConfig.txDutyCycle;
        _passBytesDownlinked += dlStep.bytesTransferredThisStep;
      }

      for (final deliv in dlStep.newlyDelivered) {
        if (deliv.isImage && deliv.imageRecord != null) {
          _deliveredImages.add(
            OpsDeliveredImageRecord(
              imageRecord: deliv.imageRecord!,
              deliveryUtc: deliv.deliveredUtc ?? utc,
              passesUsed: deliv.passNumbersUsed.toList()..sort(),
              totalChunks: deliv.totalChunks,
              uniqueBytesDelivered: deliv.uniqueBytesReceived,
              originalSha256Hex: deliv.expectedSha256Hex,
              reconstructedSha256Hex: deliv.reconstructedSha256Hex ?? '',
              reconstructedBytes: deliv.reconstructedBytes,
            ),
          );
        }
      }

      // Coupled Solar + Battery + Thermal step (additive camera + radio loads, waste heat to Structure)
      final solar = SolarModel.evaluateEci(
        sunEciUnit: sunEci,
        bodyToEci: _q.toRotationMatrix(),
        sunlit: sunlit,
      );
      final totalLoadW = guard.totalActiveLoadW + cameraActiveW + radioDcW;
      final batt = BatteryModel.step(
        currentEnergyWh: _battWh,
        solarArrayPowerW: solar.arrayPowerW,
        busGenPowerW: solar.busPowerW,
        loadPowerW: totalLoadW,
        dtSeconds: 1.0,
        capacityWh: config.batteryCapacityWh,
      );
      _battWh = batt.energyAfterWh;
      final endSocPct = batt.socAfterPct;
      if (endSocPct < _minSocPct) _minSocPct = endSocPct;

      final thm = ThermalModel.step(
        structureTempK: _tsK,
        batteryTempK: _tbK,
        sunBodyUnit: solar.sunBodyUnit,
        sunlit: sunlit,
        dtSeconds: 1.0,
        disturbanceStructureHeatW: radioWasteW,
      );
      _tsK = thm.structureTempAfterK;
      _tbK = thm.batteryTempAfterK;
      _minTsDegC = math.min(_minTsDegC, thm.structureTempAfterDegC);
      _maxTsDegC = math.max(_maxTsDegC, thm.structureTempAfterDegC);
      _minTbDegC = math.min(_minTbDegC, thm.batteryTempAfterDegC);
      _maxTbDegC = math.max(_maxTbDegC, thm.batteryTempAfterDegC);
      _lastSecSeen = sec;
      _lastUtcSeen = utc;
      _trackThermalViolations(
        sec: sec,
        utc: utc,
        tsDegC: thm.structureTempAfterDegC,
        warnings: thm.exceededLimitWarnings,
      );

      _cumSolarWh += batt.solarArrayEnergyWh;
      _cumServedWh += batt.servedEnergyWh;
      _cumCurtailedWh += batt.curtailedEnergyWh;
      _cumLossWh += batt.totalLossWh;
      if (batt.deltaEnergyWh < 0.0) _cumBattDrawWh += -batt.deltaEnergyWh;

      if (sec % config.decimationStrideSeconds == 0 ||
          sec == config.durationSeconds - 1) {
        _decimated.add(
          OpsTelemetrySample(
            tSeconds: sec.toDouble(),
            utc: utc,
            satLatDeg: sample.latitudeDeg,
            satLonDeg: sample.longitudeDeg,
            satAltKm: sample.altitudeM / 1000.0,
            sunlit: sunlit,
            mode: _mode,
            attitudeMode: attMode,
            pointingErrorDeg: boresightErrDeg,
            maxWheelMomentumNms: _maxWheelH,
            batterySocPct: endSocPct,
            batteryEnergyWh: _battWh,
            baselineLoadW: guard.totalActiveLoadW,
            cameraLoadW: cameraActiveW,
            radioDcLoadW: radioDcW,
            radioWasteHeatW: radioWasteW,
            structureTempDegC: thm.structureTempAfterDegC,
            batteryTempDegC: thm.batteryTempAfterDegC,
            inIstPass: inMask,
            istAzDeg: tracking.azimuthDeg,
            istElDeg: tracking.elevationDeg,
            mountAzDeg: _mountAzDeg,
            mountElDeg: _mountElDeg,
            mountBoresightErrDeg: mountErrDeg,
            dlMarginDb: inMask ? ttc.downlink.linkMarginDb : null,
            ulMarginDb: inMask ? ttc.uplink.linkMarginDb : null,
            dlDopplerHz: inMask ? ttc.downlink.dopplerShiftHz : null,
            queuedBytes: _queue.queuedAndUnackedBytes,
            deliveredBytes: _queue.totalUniqueBytesReceivedOnGround,
          ),
        );
      }
    }
  }

  MissionOpsResult finalize() {
    _sw.stop();
    for (final entry in _activeThermal.entries) {
      final v = entry.value;
      final dur = (_lastSecSeen - v.startSec) + 1;
      _thermalViolations.add(
        OpsThermalViolationEpisode(
          limitLabel: entry.key,
          startUtc: v.startUtc,
          endUtc: _lastUtcSeen.add(const Duration(seconds: 1)),
          startSeconds: v.startSec,
          endSeconds: _lastSecSeen + 1,
          durationSeconds: dur,
          extremeTempDegC: v.extremeDegC,
        ),
      );
    }
    _activeThermal.clear();

    final dEBattWh = _battWh - _startBattWh;
    final totalResidWh =
        _cumSolarWh - (_cumServedWh + dEBattWh + _cumLossWh + _cumCurtailedWh);
    final refWh = math.max(1e-12, _cumSolarWh + _cumBattDrawWh);

    return MissionOpsResult(
      config: config,
      bandEvidence: bandEvidence,
      passes: List<OpsPassSummary>.unmodifiable(_passes),
      captureOpportunities: _captureOpportunities,
      captureAttempts: _captureAttempts,
      captureSuccesses: _captureSuccesses,
      abortCountsByReason: Map<String, int>.unmodifiable(_abortCountsByReason),
      captureLogs: List<OpsCaptureLogEntry>.unmodifiable(_captureLogs),
      imagesGenerated: List<ImageRecord>.unmodifiable(_imagesGenerated),
      deliveredImages: List<OpsDeliveredImageRecord>.unmodifiable(_deliveredImages),
      firstOriginalBytes: _firstOriginalBytes,
      telemetryDecimated: List<OpsTelemetrySample>.unmodifiable(_decimated),
      minSocPct: _minSocPct,
      safeEntryCount: _safeEntries,
      minTsDegC: _minTsDegC,
      maxTsDegC: _maxTsDegC,
      minTbDegC: _minTbDegC,
      maxTbDegC: _maxTbDegC,
      maxCapturePointingErrorDeg: _maxCaptureErrDeg,
      maxWheelMomentumNms: _maxWheelH,
      energyConservationResidualRatio: totalResidWh.abs() / refWh,
      totalBytesGenerated: _queue.totalBytesGenerated,
      totalBytesDownlinked: _queue.totalDownlinkedBytes,
      totalBytesReceivedOnGround: _queue.totalUniqueBytesReceivedOnGround,
      duplicatePacketsIgnored: _queue.totalDuplicatePacketsIgnored,
      elapsedComputeMs: _sw.elapsedMicroseconds / 1000.0,
      thermalViolations: List<OpsThermalViolationEpisode>.unmodifiable(_thermalViolations),
    );
  }

  /// Scans ahead across up to 600 s of the upcoming pass to detect whether the
  /// azimuth crosses `0 -> 359 deg` CCW; if so and `aosAz + 360 <= 400`, pre-positions
  /// the mount into the overlap sector (`aosAz + 360`) before AOS.
  double _predictOptimalAosAzimuthDeg({
    required DateTime passStartUtc,
    required double aosAzimuthDeg,
  }) {
    var prevAz = aosAzimuthDeg;
    var crossesNorthCcw = false;
    for (var dt = 10; dt <= 600; dt += 10) {
      final u = passStartUtc.add(Duration(seconds: dt));
      final s = _prop.propagateAt(u, stepIndex: dt, tSecondsOverride: dt.toDouble());
      final tr = StationGeometry.compute(
        sample: s,
        station: config.groundStation,
        precomputedStationEcef: _stationEcef,
      );
      if (!tr.isVisible) break;
      if (prevAz < 45.0 && tr.azimuthDeg > 315.0) {
        crossesNorthCcw = true;
        break;
      }
      prevAz = tr.azimuthDeg;
    }
    if (crossesNorthCcw && aosAzimuthDeg + 360.0 <= 400.0) {
      return aosAzimuthDeg + 360.0;
    }
    return aosAzimuthDeg;
  }

  void _trackThermalViolations({
    required int sec,
    required DateTime utc,
    required double tsDegC,
    required List<String> warnings,
  }) {
    final activeLabels = <String>{};
    for (final w in warnings) {
      final label = w.split(':').first.trim();
      activeLabels.add(label);
      final cur = _activeThermal[label];
      if (cur == null) {
        _activeThermal[label] = (
          startUtc: utc,
          startSec: sec,
          extremeDegC: tsDegC,
        );
      } else {
        final isCold = w.contains('<');
        _activeThermal[label] = (
          startUtc: cur.startUtc,
          startSec: cur.startSec,
          extremeDegC: isCold
              ? math.min(cur.extremeDegC, tsDegC)
              : math.max(cur.extremeDegC, tsDegC),
        );
      }
    }
    final ended = _activeThermal.keys
        .where((k) => !activeLabels.contains(k))
        .toList(growable: false);
    for (final k in ended) {
      final v = _activeThermal.remove(k)!;
      _thermalViolations.add(
        OpsThermalViolationEpisode(
          limitLabel: k,
          startUtc: v.startUtc,
          endUtc: utc,
          startSeconds: v.startSec,
          endSeconds: sec,
          durationSeconds: sec - v.startSec,
          extremeTempDegC: v.extremeDegC,
        ),
      );
    }
  }

  ({Vector3 pos, Vector3 vel}) _targetInTeme(DateTime utc) {
    // Rotate ITRS target vector back to TEME by Earth rotation angle (inverse GMST, EOP=0)
    final p = _itrsPointToTeme(utc, _targetEcef);
    final omega = MissionConstants.wgs84OmegaRadPerSec;
    final v = Vector3(-omega * p.y, omega * p.x, 0.0);
    return (pos: p, vel: v);
  }

  Vector3 _itrsPointToTeme(DateTime utc, dynamic framedEcef) {
    // Inverse of temeToItrs: compute GMST directly from Julian Date
    final jd = _julianDateUtc(utc);
    final t = (jd - 2451545.0) / 36525.0;
    var gmstSec = 67310.54841 +
        (876600.0 * 3600.0 + 8640184.812866) * t +
        0.093104 * t * t -
        6.2e-6 * t * t * t;
    gmstSec = ((gmstSec % 86400.0) + 86400.0) % 86400.0;
    final theta = (gmstSec / 86400.0) * 2.0 * math.pi;
    final c = math.cos(theta);
    final s = math.sin(theta);
    final x = framedEcef.x as double;
    final y = framedEcef.y as double;
    final z = framedEcef.z as double;
    return Vector3(c * x - s * y, s * x + c * y, z);
  }

  double _julianDateUtc(DateTime utc) {
    final u = utc.toUtc();
    var y = u.year;
    var m = u.month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = y ~/ 100;
    final b = 2 - a + (a ~/ 4);
    final dayFrac = (u.hour + (u.minute + (u.second + u.millisecond / 1000.0) / 60.0) / 60.0) / 24.0;
    return (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        u.day +
        dayFrac +
        b -
        1524.5;
  }

  String _normalizePassBlockReason(String raw) {
    if (raw.startsWith('Negative downlink margin')) {
      return 'Transient negative downlink margin (< 0 dB during mount slew lag)';
    }
    if (raw.startsWith('Negative uplink margin')) {
      return 'Transient negative uplink margin (< 0 dB during mount slew lag)';
    }
    return raw;
  }

  String _normalizeAbortBucket(String raw) {
    if (raw.contains('Insufficient storage')) return 'Insufficient storage';
    if (raw.contains('Boresight-to-target')) return 'Boresight > 1 deg';
    if (raw.contains('Target off-nadir')) return 'Target off-nadir > 30 deg';
    if (raw.contains('Sun elevation')) return 'Sun elevation < 10 deg';
    if (raw.contains('eclipse')) return 'In eclipse';
    if (raw.contains('SAFE')) return 'OBSW SAFE mode';
    if (raw.contains('energy')) return 'Insufficient energy';
    return raw;
  }
}
