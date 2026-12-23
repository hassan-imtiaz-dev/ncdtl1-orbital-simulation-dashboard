import 'dart:async';
import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/battery_model.dart';
import 'package:orbital_simulation_dashboard/bus/models/magnetorquer.dart';
import 'package:orbital_simulation_dashboard/bus/models/pd_controller.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/bus/models/rigid_body.dart';
import 'package:orbital_simulation_dashboard/bus/models/sensors.dart';
import 'package:orbital_simulation_dashboard/bus/models/solar_model.dart';
import 'package:orbital_simulation_dashboard/bus/models/thermal_model.dart';
import 'package:orbital_simulation_dashboard/bus/models/wheels.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/command_handler.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/event_log.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/guards.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/bus/sim/environment_provider.dart';
import 'package:orbital_simulation_dashboard/bus/sim/scenarios.dart';
import 'package:orbital_simulation_dashboard/bus/sim/telemetry_snapshot.dart';
import 'package:vector_math/vector_math_64.dart';

/// Stateful 1 s coupled bus simulation session shared by batch [BusSimulator.run]
/// ("Run scenario" mode) and live single-step interactive execution ("Interactive"
/// mode, allowing runtime fault injections & immediate ACK/NACK commands).
final class BusSimulationSession {
  BusSimulationSession({
    required this.config,
    required this.environment,
    this.emitSnapshotsToStream = false,
    this.snapshotSink,
  })  : _prng = DeterministicPrng(config.seed),
        _j = RigidBodyModel.defaultInertia(),
        _jInv = Matrix3.copy(RigidBodyModel.defaultInertia())..invert(),
        loads = config.loads.map((l) => l.copyWith()).toList(),
        _includeActuatorPowerInLoad = config.includeActuatorPowerInLoad,
        _thermalAbsorbingFace = config.thermalAbsorbingFace {
    final env0 = environment.sampleAtSecond(0);
    if (config.targetMode == AttitudeTargetMode.nadirTracking &&
        config.startAtNadir) {
      final des0 = PdController.nadirDesired(
        posEciM: env0.positionEciM,
        velEciMps: env0.velocityEciMps,
      );
      _q = des0.qDesired;
      _w = des0.wRefBodyRadS.clone();
    } else {
      _q = config.initialQuaternion.normalized();
      _w = config.initialOmegaBodyRadS.clone();
    }
    _batteryWh = config.initialBatteryEnergyWh
        .clamp(0.0, config.batteryCapacityWh)
        .toDouble();
    _startBatteryWh = _batteryWh;
    _tsK = config.initialStructureTempK;
    _tbK = config.initialBatteryTempK;
    _wheelsEnabled = config.wheelsEnabled;
    _nSub = math.max(1, (1.0 / config.attitudeSubStepSeconds).round());
    _subDt = 1.0 / _nSub;

    final sensor0 = VirtualSensorModel.sample(
      trueQuaternion: _q,
      trueOmegaBodyRadS: _w,
      sunUnitEci: env0.sunUnitEci,
      bFieldEciTesla: env0.bFieldEciTesla,
      sunlit: env0.sunlit,
      prng: _prng,
      gyroBiasRadS: config.zeroSensorNoise ? Vector3.zero() : null,
      gyroNoiseSigmaRadS:
          config.zeroSensorNoise ? 0.0 : BusParameters.gyroDefaultSigmaRadS,
      magNoiseSigmaTesla: config.zeroSensorNoise ? 0.0 : 2.0e-7,
      sunSensorNoiseSigma: config.zeroSensorNoise ? 0.0 : 0.002,
      estimatorNoiseSigmaRad: config.zeroSensorNoise ? 0.0 : 0.001,
    );
    final solar0 = SolarModel.evaluateEci(
      sunEciUnit: env0.sunUnitEci,
      bodyToEci: _q.toRotationMatrix(),
      sunlit: env0.sunlit,
    );
    final pointErr0 = _computePointingError(
      config: config,
      q: _q,
      w: _w,
      posEci: env0.positionEciM,
      velEci: env0.velocityEciMps,
    );
    final load0 = loads
        .where((l) => l.enabled && !(_mode == ObswMode.safe && !l.essential))
        .fold<double>(0.0, (s, l) => s + l.powerW);
    final snap0 = BusTelemetrySnapshot(
      stepIndex: 0,
      tSeconds: 0.0,
      timestampUtc: env0.timestampUtc,
      sunlit: env0.sunlit,
      sunUnitEci: env0.sunUnitEci,
      sunUnitBody: solar0.sunBodyUnit,
      bFieldEciTesla: env0.bFieldEciTesla,
      positionEciM: env0.positionEciM,
      velocityEciMps: env0.velocityEciMps,
      nadirUnitEci: env0.nadirUnitEci,
      facePlusXW: solar0.plusXPowerW,
      faceMinusXW: solar0.minusXPowerW,
      facePlusYW: solar0.plusYPowerW,
      faceMinusYW: solar0.minusYPowerW,
      arrayPowerW: solar0.arrayPowerW,
      busGenPowerW: solar0.busPowerW,
      epsLossW: solar0.epsLossW,
      enabledLoadW: load0,
      servedLoadW: load0,
      batteryEnergyWh: _batteryWh,
      batterySocPct: (_batteryWh / config.batteryCapacityWh) * 100.0,
      deltaBatteryEnergyWh: 0.0,
      curtailedEnergyCumWh: 0.0,
      unservedEnergyCumWh: 0.0,
      batteryLossWh: 0.0,
      conservationResidualRatio: 0.0,
      lowSocAlert: (_batteryWh / config.batteryCapacityWh) * 100.0 <=
          BusParameters.safeEntrySocPct,
      structureTempK: _tsK,
      structureTempDegC: _tsK - BusParameters.kelvinOffset,
      batteryTempK: _tbK,
      batteryTempDegC: _tbK - BusParameters.kelvinOffset,
      qSolarW: 0.0,
      qRadW: 0.0,
      qCondStructureToBatteryW: 0.0,
      qInternalStructureW: BusParameters.structureInternalHeatW,
      qInternalBatteryW: BusParameters.batteryInternalHeatW,
      qDisturbanceW: 0.0,
      thermalLimitWarnings: const <String>[],
      quaternion: _q,
      attitudeEstimateProxy: sensor0.attitudeEstimateProxy,
      omegaBodyRadS: _w.clone(),
      pointingErrorDeg: pointErr0,
      gyroMeasRadS: sensor0.gyroMeasRadS,
      magnetometerBodyTesla: sensor0.magnetometerBodyTesla,
      sunSensorValid: sensor0.sunSensorValid,
      wheelMomentumNms: _hw.clone(),
      wheelCommandTorqueNm: Vector3.zero(),
      busReactionTorqueNm: Vector3.zero(),
      wheelPowerW: 0.0,
      wheelSaturatedAxes: const <String>[],
      wheelRailRejected: false,
      rodTorqueNm: Vector3.zero(),
      rodPowerW: 0.0,
      totalAngularMomentumEciNms: RigidBodyModel.totalAngularMomentumEci(
        quaternion: _q,
        inertiaBody: _j,
        omegaBodyRadS: _w,
        wheelMomentumNms: _hw,
      ),
      mode: _mode,
      motorRailV: config.motorRailV,
      wheelsEnabled: _wheelsEnabled,
      healthGood: true,
      pointingFaultFlagged: false,
      inhibitedLoadIds: const <String>[],
    );
    snapshots.add(snap0);
    if (emitSnapshotsToStream) snapshotSink?.add(snap0);
  }

  final BusSimulationConfig config;
  final EnvironmentProvider environment;
  final bool emitSnapshotsToStream;
  final StreamController<BusTelemetrySnapshot>? snapshotSink;

  final DeterministicPrng _prng;
  final Matrix3 _j;
  final Matrix3 _jInv;
  final List<BusLoadItem> loads;
  final ObswEventLog eventLog = ObswEventLog();
  final List<BusTelemetrySnapshot> snapshots = <BusTelemetrySnapshot>[];

  late BusQuaternion _q;
  late Vector3 _w;
  Vector3 _hw = Vector3.zero();
  late double _batteryWh;
  late double _startBatteryWh;
  late double _tsK;
  late double _tbK;
  ObswMode _mode = ObswMode.nominal;
  late bool _wheelsEnabled;
  bool _prevPointingFault = false;
  bool _prevSafeEntered = false;

  final Set<int> _executedCmdIndices = <int>{};
  bool _injectedSocApplied = false;

  late final int _nSub;
  late final double _subDt;

  int _sec = 0;
  double _cumSolarWh = 0.0;
  double _cumBusGenWh = 0.0;
  double _cumDemandWh = 0.0;
  double _cumServedWh = 0.0;
  double _cumUnservedWh = 0.0;
  double _cumCurtailedWh = 0.0;
  double _cumEpsLossWh = 0.0;
  double _cumBatteryLossWh = 0.0;
  double _cumLossWh = 0.0;
  double _cumBattDrawWh = 0.0;

  // Interactive overrides (null = follow scenario faultProfile/config)
  double? _interactiveMotorRailV;
  bool _interactivePointingFault = false;
  double _interactiveThermalDisturbW = 0.0;
  Vector3? _interactiveExternalTorqueNm;
  double? _interactivePointingThresholdDeg;
  bool _includeActuatorPowerInLoad;
  ThermalAbsorbingFace _thermalAbsorbingFace;

  int get currentSecond => _sec;
  BusTelemetrySnapshot get latestSnapshot => snapshots.last;
  ObswMode get currentMode => _mode;
  bool get wheelsEnabled => _wheelsEnabled;
  double get currentSocPct => (_batteryWh / config.batteryCapacityWh) * 100.0;
  double get activeMotorRailV =>
      _interactiveMotorRailV ?? _activeMotorRailV(config, _sec.toDouble());
  bool get interactivePointingFault => _interactivePointingFault;
  double get interactiveThermalDisturbW => _interactiveThermalDisturbW;
  Vector3? get interactiveExternalTorqueNm => _interactiveExternalTorqueNm;
  bool get includeActuatorPowerInLoad => _includeActuatorPowerInLoad;
  ThermalAbsorbingFace get thermalAbsorbingFace => _thermalAbsorbingFace;

  /// Interactive fault setter: updates battery SOC immediately at current step.
  void injectSocPct(double socPct) {
    final pct = socPct.clamp(0.0, 100.0).toDouble();
    final newEnergyWh = config.batteryCapacityWh * (pct / 100.0);
    // Account for manual fault injection cleanly in energy delta reference
    _startBatteryWh += newEnergyWh - _batteryWh;
    _batteryWh = newEnergyWh;
    final utc = environment.epochUtc.add(Duration(seconds: _sec));
    eventLog.record(
      ObswEventEntry(
        tSeconds: _sec.toDouble(),
        timestampUtc: utc,
        mode: _mode,
        commandId: 'FAULT-INJ-SOC',
        kind: ObswEventKind.fault,
        reason: 'Interactive SOC injected = ${pct.toStringAsFixed(1)}%',
        inhibitedLoads: const <String>[],
      ),
    );
  }

  void setMotorRailV(double? railV) {
    _interactiveMotorRailV = railV;
  }

  void setPointingFaultActive(bool active) {
    _interactivePointingFault = active;
  }

  void setThermalDisturbanceW(double watts) {
    _interactiveThermalDisturbW = watts;
  }

  void setExternalTorqueBodyNm(Vector3? torqueNm) {
    _interactiveExternalTorqueNm = torqueNm?.clone();
  }

  void setPointingFaultThresholdDeg(double? thresholdDeg) {
    _interactivePointingThresholdDeg = thresholdDeg;
  }

  void setLoadEnabled(String loadId, bool enabled) {
    for (var i = 0; i < loads.length; i++) {
      if (loads[i].id == loadId) {
        loads[i] = loads[i].copyWith(enabled: enabled);
      }
    }
  }

  void setIncludeActuatorPowerInLoad(bool include) {
    _includeActuatorPowerInLoad = include;
  }

  void setThermalAbsorbingFace(ThermalAbsorbingFace face) {
    _thermalAbsorbingFace = face;
  }

  /// Sends an immediate telecommand at the current simulation time and logs ACK/NACK.
  ObswCommandReceipt sendCommand(ObswCommand command) {
    final tNowS = _sec.toDouble();
    final utc = environment.epochUtc.add(Duration(seconds: _sec));
    final railV = activeMotorRailV;
    final errDeg = latestSnapshot.pointingErrorDeg;
    final threshold =
        _interactivePointingThresholdDeg ??
        config.faultProfile.pointingFaultThresholdDeg;
    final errFault = threshold != null && errDeg > threshold;
    final healthy =
        !_interactivePointingFault &&
        !errFault &&
        currentSocPct > BusParameters.safeEntrySocPct;
    final receipt = ObswCommandHandler.execute(
      command: command,
      tSeconds: tNowS,
      timestampUtc: utc,
      currentMode: _mode,
      socPct: currentSocPct,
      healthGood: healthy,
      motorRailV: railV,
      wheelsEnabled: _wheelsEnabled,
      loads: loads,
      eventLog: eventLog,
    );
    _mode = receipt.resultingMode;
    _wheelsEnabled = receipt.resultingWheelsEnabled;
    return receipt;
  }

  /// Advances the coupled simulation by exactly 1 output second (`0.1 s` attitude sub-steps).
  BusTelemetrySnapshot stepOneSecond({double? computeElapsedMsSink}) {
    final tStartS = _sec.toDouble();
    final tEndS = (_sec + 1).toDouble();

    // (1) Environment at t_k
    final env = environment.sampleAtSecond(_sec);
    final utcEnd = environment.epochUtc.add(Duration(seconds: _sec + 1));

    // Scheduled fault injection checks
    if (!_injectedSocApplied &&
        config.faultProfile.injectSocAtTimeS != null &&
        tStartS >= config.faultProfile.injectSocAtTimeS!) {
      _injectedSocApplied = true;
      final pct =
          (config.faultProfile.injectedSocPct ?? 20.0).clamp(0.0, 100.0);
      final newEnergyWh = config.batteryCapacityWh * (pct / 100.0);
      _startBatteryWh += newEnergyWh - _batteryWh;
      _batteryWh = newEnergyWh;
      eventLog.record(
        ObswEventEntry(
          tSeconds: tStartS,
          timestampUtc: env.timestampUtc,
          mode: _mode,
          commandId: 'FAULT-INJ-SOC',
          kind: ObswEventKind.fault,
          reason: 'Injected battery SOC = ${pct.toStringAsFixed(1)}%',
          inhibitedLoads: const <String>[],
        ),
      );
    }

    final motorRailV =
        _interactiveMotorRailV ?? _activeMotorRailV(config, tStartS);
    final faultPointingActive =
        _interactivePointingFault ||
        (config.faultProfile.pointingFaultStartS != null &&
            tStartS >= config.faultProfile.pointingFaultStartS! &&
            (config.faultProfile.pointingFaultEndS == null ||
                tStartS <= config.faultProfile.pointingFaultEndS!));

    final scheduledDisturbW =
        config.faultProfile.thermalDisturbanceStartS != null &&
                tStartS >= config.faultProfile.thermalDisturbanceStartS! &&
                (config.faultProfile.thermalDisturbanceEndS == null ||
                    tStartS < config.faultProfile.thermalDisturbanceEndS!)
            ? config.faultProfile.thermalDisturbanceW
            : 0.0;
    final disturbanceW = scheduledDisturbW + _interactiveThermalDisturbW;

    final activeExtTorque =
        _interactiveExternalTorqueNm ?? _activeExternalTorque(config, tStartS);

    // (2) Sensors
    final sensor = VirtualSensorModel.sample(
      trueQuaternion: _q,
      trueOmegaBodyRadS: _w,
      sunUnitEci: env.sunUnitEci,
      bFieldEciTesla: env.bFieldEciTesla,
      sunlit: env.sunlit,
      prng: _prng,
      gyroBiasRadS: config.zeroSensorNoise ? Vector3.zero() : null,
      gyroNoiseSigmaRadS:
          config.zeroSensorNoise ? 0.0 : BusParameters.gyroDefaultSigmaRadS,
      magNoiseSigmaTesla: config.zeroSensorNoise ? 0.0 : 2.0e-7,
      sunSensorNoiseSigma: config.zeroSensorNoise ? 0.0 : 0.002,
      estimatorNoiseSigmaRad: config.zeroSensorNoise ? 0.0 : 0.001,
    );

    final socBeforePct = (_batteryWh / config.batteryCapacityWh) * 100.0;
    final currentErrDeg = _computePointingError(
      config: config,
      q: _q,
      w: _w,
      posEci: env.positionEciM,
      velEci: env.velocityEciMps,
    );

    // (3) Scheduled OBSW commands & guards
    final scheduledCmds = config.faultProfile.scheduledCommands;
    for (var cIdx = 0; cIdx < scheduledCmds.length; cIdx++) {
      if (_executedCmdIndices.contains(cIdx)) continue;
      final sched = scheduledCmds[cIdx];
      if (tStartS >= sched.atTimeS) {
        _executedCmdIndices.add(cIdx);
        final receipt = ObswCommandHandler.execute(
          command: sched.command,
          tSeconds: tStartS,
          timestampUtc: env.timestampUtc,
          currentMode: _mode,
          socPct: socBeforePct,
          healthGood: !faultPointingActive &&
              socBeforePct > BusParameters.safeEntrySocPct,
          motorRailV: motorRailV,
          wheelsEnabled: _wheelsEnabled,
          loads: loads,
          eventLog: eventLog,
        );
        _mode = receipt.resultingMode;
        _wheelsEnabled = receipt.resultingWheelsEnabled;
      }
    }

    final guard = ObswGuards.evaluateStep(
      currentMode: _mode,
      socPct: socBeforePct,
      motorRailV: motorRailV,
      wheelsRequestedEnabled: _wheelsEnabled,
      loads: loads,
      injectedPointingFault: faultPointingActive,
      pointingErrorDeg: currentErrDeg,
      pointingFaultThresholdDeg:
          _interactivePointingThresholdDeg ??
          config.faultProfile.pointingFaultThresholdDeg,
    );
    _mode = guard.nextMode;
    if (guard.enteredSafe && !_prevSafeEntered) {
      eventLog.record(
        ObswEventEntry(
          tSeconds: tStartS,
          timestampUtc: env.timestampUtc,
          mode: _mode,
          commandId: 'AUTO-SAFE',
          kind: ObswEventKind.autoTransition,
          reason:
              'SOC ${socBeforePct.toStringAsFixed(2)}% <= ${BusParameters.safeEntrySocPct.toStringAsFixed(0)}%; nonessential loads inhibited',
          inhibitedLoads: guard.inhibitedLoadIds,
        ),
      );
    }
    _prevSafeEntered = guard.enteredSafe;
    if (guard.pointingFaultFlagged && !_prevPointingFault) {
      eventLog.record(
        ObswEventEntry(
          tSeconds: tStartS,
          timestampUtc: env.timestampUtc,
          mode: _mode,
          commandId: 'FAULT-POINTING',
          kind: ObswEventKind.fault,
          reason:
              'Pointing fault flagged (err=${currentErrDeg.toStringAsFixed(2)} deg)',
          inhibitedLoads: guard.inhibitedLoadIds,
        ),
      );
    }
    _prevPointingFault = guard.pointingFaultFlagged;

    // (4) & (5) Torque allocation + Attitude sub-step integration (Semi-Implicit Euler)
    final desired = config.targetMode == AttitudeTargetMode.nadirTracking
        ? PdController.nadirDesired(
            posEciM: env.positionEciM,
            velEciMps: env.velocityEciMps,
          )
        : (qDesired: BusQuaternion.identity(), wRefBodyRadS: Vector3.zero());

    var lastWheelSat = const <String>[];
    var anyRailReject = guard.wheelRejectReason != null;
    var wheelPowerSum = 0.0;
    var rodPowerSum = 0.0;
    var rodTorqueLast = Vector3.zero();
    var wheelCmdAvg = Vector3.zero();
    var busTorqueAvg = Vector3.zero();

    for (var sub = 0; sub < _nSub; sub++) {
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
        wheelsEnabled: guard.wheelsPermitted,
        motorRailV: motorRailV,
        wheelCount: config.wheelCount,
      );
      if (wh.rejectedByRailOrGuard) anyRailReject = true;
      lastWheelSat = wh.saturatedAxes;
      wheelPowerSum += wh.wheelPowerW;
      wheelCmdAvg += ctrl.wheelCommandNm;
      busTorqueAvg += wh.busReactionTorqueNm;

      final rodOut = config.enableMomentumDumpRods
          ? MagnetorquerModel.momentumDumpStep(
              wheelMomentumNms: wh.momentumAfterNms,
              bFieldBodyTesla: _q.rotateEciToBody(env.bFieldEciTesla),
            )
          : MagnetorquerModel.evaluateFromDipole(
              commandedDipoleAm2: Vector3.zero(),
              bFieldBodyTesla: _q.rotateEciToBody(env.bFieldEciTesla),
            );
      rodPowerSum += rodOut.totalPowerW;
      rodTorqueLast = rodOut.torqueNm;

      final tauExt = activeExtTorque + rodOut.torqueNm;
      final body = RigidBodyModel.stepSemiImplicitEuler(
        quaternion: _q,
        omegaBodyRadS: _w,
        inertiaBody: _j,
        inertiaBodyInv: _jInv,
        wheelMomentumAfterNms: wh.momentumAfterNms,
        wheelMomentumRateNmsPerS: wh.actualMomentumRateNmsPerS,
        externalTorqueBodyNm: tauExt,
        dtSeconds: _subDt,
      );
      _hw = wh.momentumAfterNms;
      _q = body.quaternion;
      _w = body.omegaBodyRadS;
    }

    final wheelPowerAvgW = wheelPowerSum / _nSub;
    final rodPowerAvgW = rodPowerSum / _nSub;
    wheelCmdAvg = wheelCmdAvg / _nSub.toDouble();
    busTorqueAvg = busTorqueAvg / _nSub.toDouble();

    final totalDemandW = guard.totalActiveLoadW +
        (_includeActuatorPowerInLoad ? (wheelPowerAvgW + rodPowerAvgW) : 0.0);

    // Solar + Battery + Thermal (1 s cadence)
    final solar = SolarModel.evaluateEci(
      sunEciUnit: env.sunUnitEci,
      bodyToEci: _q.toRotationMatrix(),
      sunlit: env.sunlit,
    );
    final batt = BatteryModel.step(
      currentEnergyWh: _batteryWh,
      solarArrayPowerW: solar.arrayPowerW,
      busGenPowerW: solar.busPowerW,
      loadPowerW: totalDemandW,
      dtSeconds: 1.0,
      capacityWh: config.batteryCapacityWh,
      lowSocThresholdPct: BusParameters.safeEntrySocPct,
    );
    _batteryWh = batt.energyAfterWh;

    final thm = ThermalModel.step(
      structureTempK: _tsK,
      batteryTempK: _tbK,
      sunBodyUnit: solar.sunBodyUnit,
      sunlit: env.sunlit,
      dtSeconds: 1.0,
      absorbingFace: _thermalAbsorbingFace,
      disturbanceStructureHeatW: disturbanceW,
    );
    _tsK = thm.structureTempAfterK;
    _tbK = thm.batteryTempAfterK;

    _cumSolarWh += batt.solarArrayEnergyWh;
    _cumBusGenWh += batt.busGeneratedEnergyWh;
    _cumDemandWh += batt.demandEnergyWh;
    _cumServedWh += batt.servedEnergyWh;
    _cumUnservedWh += batt.unservedEnergyWh;
    _cumCurtailedWh += batt.curtailedEnergyWh;
    _cumEpsLossWh += batt.epsLossWh;
    _cumBatteryLossWh += batt.batteryLossWh;
    _cumLossWh += batt.totalLossWh;
    if (batt.deltaEnergyWh < 0.0) {
      _cumBattDrawWh += -batt.deltaEnergyWh;
    }

    final endErrDeg = _computePointingError(
      config: config,
      q: _q,
      w: _w,
      posEci: env.positionEciM,
      velEci: env.velocityEciMps,
    );

    // (6) Publish immutable snapshot
    final snap = BusTelemetrySnapshot(
      stepIndex: _sec + 1,
      tSeconds: tEndS,
      timestampUtc: utcEnd,
      sunlit: env.sunlit,
      sunUnitEci: env.sunUnitEci,
      sunUnitBody: solar.sunBodyUnit,
      bFieldEciTesla: env.bFieldEciTesla,
      positionEciM: env.positionEciM,
      velocityEciMps: env.velocityEciMps,
      nadirUnitEci: env.nadirUnitEci,
      facePlusXW: solar.plusXPowerW,
      faceMinusXW: solar.minusXPowerW,
      facePlusYW: solar.plusYPowerW,
      faceMinusYW: solar.minusYPowerW,
      arrayPowerW: solar.arrayPowerW,
      busGenPowerW: solar.busPowerW,
      epsLossW: solar.epsLossW,
      enabledLoadW: totalDemandW,
      servedLoadW: batt.servedEnergyWh * BusParameters.secondsPerHour,
      batteryEnergyWh: _batteryWh,
      batterySocPct: batt.socAfterPct,
      deltaBatteryEnergyWh: batt.deltaEnergyWh,
      curtailedEnergyCumWh: _cumCurtailedWh,
      unservedEnergyCumWh: _cumUnservedWh,
      batteryLossWh: batt.batteryLossWh,
      conservationResidualRatio: batt.conservationResidualRatio,
      lowSocAlert: batt.lowSocAlert,
      structureTempK: _tsK,
      structureTempDegC: thm.structureTempAfterDegC,
      batteryTempK: _tbK,
      batteryTempDegC: thm.batteryTempAfterDegC,
      qSolarW: thm.qSolarW,
      qRadW: thm.qRadW,
      qCondStructureToBatteryW: thm.qCondStructureToBatteryW,
      qInternalStructureW: thm.qInternalStructureW,
      qInternalBatteryW: thm.qInternalBatteryW,
      qDisturbanceW: disturbanceW,
      thermalLimitWarnings: thm.exceededLimitWarnings,
      quaternion: _q,
      attitudeEstimateProxy: sensor.attitudeEstimateProxy,
      omegaBodyRadS: _w.clone(),
      pointingErrorDeg: endErrDeg,
      gyroMeasRadS: sensor.gyroMeasRadS,
      magnetometerBodyTesla: sensor.magnetometerBodyTesla,
      sunSensorValid: sensor.sunSensorValid,
      wheelMomentumNms: _hw.clone(),
      wheelCommandTorqueNm: wheelCmdAvg,
      busReactionTorqueNm: busTorqueAvg,
      wheelPowerW: wheelPowerAvgW,
      wheelSaturatedAxes: lastWheelSat,
      wheelRailRejected: anyRailReject,
      rodTorqueNm: rodTorqueLast,
      rodPowerW: rodPowerAvgW,
      totalAngularMomentumEciNms: RigidBodyModel.totalAngularMomentumEci(
        quaternion: _q,
        inertiaBody: _j,
        omegaBodyRadS: _w,
        wheelMomentumNms: _hw,
      ),
      mode: _mode,
      motorRailV: motorRailV,
      wheelsEnabled: guard.wheelsPermitted,
      healthGood: guard.healthGood,
      pointingFaultFlagged: guard.pointingFaultFlagged,
      inhibitedLoadIds: guard.inhibitedLoadIds,
    );
    snapshots.add(snap);
    _sec++;
    if (emitSnapshotsToStream) snapshotSink?.add(snap);
    return snap;
  }

  BusSimulationRunResult toRunResult({double elapsedComputeMs = 0.0}) {
    final cumDeltaBattWh = _batteryWh - _startBatteryWh;
    final totalResidualWh = _cumSolarWh -
        (_cumServedWh + cumDeltaBattWh + _cumLossWh + _cumCurtailedWh);
    final refWh = math.max(1e-12, _cumSolarWh + _cumBattDrawWh);
    final residualRatio = totalResidualWh.abs() / refWh;

    return BusSimulationRunResult(
      scenarioId: config.scenarioId.code,
      scenarioTitle: config.scenarioTitle,
      seed: config.seed,
      durationSeconds: _sec,
      outputStepSeconds: BusParameters.outputStepSeconds,
      attitudeSubStepSeconds: _subDt,
      integratorName: BusSimulator.attitudeIntegratorName,
      targetMode: config.targetMode,
      orbitSourceLabel: environment.label,
      snapshots: List<BusTelemetrySnapshot>.unmodifiable(snapshots),
      eventLog: eventLog.entries,
      cumSolarArrayWh: _cumSolarWh,
      cumBusGenWh: _cumBusGenWh,
      cumDemandWh: _cumDemandWh,
      cumServedWh: _cumServedWh,
      cumUnservedWh: _cumUnservedWh,
      cumCurtailedWh: _cumCurtailedWh,
      cumEpsLossWh: _cumEpsLossWh,
      cumBatteryLossWh: _cumBatteryLossWh,
      cumLossWh: _cumLossWh,
      cumDeltaBatteryWh: cumDeltaBattWh,
      conservationReferenceWh: refWh,
      conservationResidualRatio: residualRatio,
      elapsedComputeMs: elapsedComputeMs,
    );
  }

  static double _computePointingError({
    required BusSimulationConfig config,
    required BusQuaternion q,
    required Vector3 w,
    required Vector3 posEci,
    required Vector3 velEci,
  }) {
    final desired = config.targetMode == AttitudeTargetMode.nadirTracking
        ? PdController.nadirDesired(posEciM: posEci, velEciMps: velEci)
        : (qDesired: BusQuaternion.identity(), wRefBodyRadS: Vector3.zero());
    return PdController.compute(
      qCurrent: q,
      wCurrentRadS: w,
      qDesired: desired.qDesired,
      wRefBodyRadS: desired.wRefBodyRadS,
    ).attitudeErrorDeg;
  }

  static double _activeMotorRailV(BusSimulationConfig cfg, double tS) {
    final p = cfg.faultProfile;
    if (p.motorRailOverrideStartS != null &&
        tS >= p.motorRailOverrideStartS! &&
        (p.motorRailOverrideEndS == null || tS <= p.motorRailOverrideEndS!) &&
        p.overriddenMotorRailV != null) {
      return p.overriddenMotorRailV!;
    }
    return cfg.motorRailV;
  }

  static Vector3 _activeExternalTorque(BusSimulationConfig cfg, double tS) {
    final p = cfg.faultProfile;
    if (p.externalTorqueBodyNm != null) {
      final afterStart =
          p.externalTorqueStartS == null || tS >= p.externalTorqueStartS!;
      final beforeEnd =
          p.externalTorqueEndS == null || tS <= p.externalTorqueEndS!;
      if (afterStart && beforeEnd) {
        return p.externalTorqueBodyNm!;
      }
    }
    return cfg.constantExternalTorqueBodyNm ?? Vector3.zero();
  }
}

/// Coupled 1U spacecraft bus simulator orchestrating the fixed 1 s output cadence
/// with internal 0.1 s attitude sub-stepping via [RigidBodyModel.stepSemiImplicitEuler]
/// (identical to `ADC-004`, `L03 s29`).
final class BusSimulator {
  BusSimulator._();

  static const String attitudeIntegratorName =
      'Semi-Implicit Euler + Discrete dq Kinematics (dt_sub = 0.1 s, matches ADC-004)';

  /// Optional live snapshot stream published during simulation runs so UI
  /// components read immutable snapshots passively without stepping physics.
  static Stream<BusTelemetrySnapshot> get snapshotStream =>
      _snapshotController.stream;

  static final StreamController<BusTelemetrySnapshot> _snapshotController =
      StreamController<BusTelemetrySnapshot>.broadcast();

  /// Deterministic coupled execution across `[0, config.durationSeconds]`.
  static BusSimulationRunResult run(
    BusSimulationConfig config, {
    required EnvironmentProvider environment,
    bool emitSnapshotsToStream = false,
  }) {
    final sw = Stopwatch()..start();
    final session = BusSimulationSession(
      config: config,
      environment: environment,
      emitSnapshotsToStream: emitSnapshotsToStream,
      snapshotSink: _snapshotController,
    );
    for (var sec = 0; sec < config.durationSeconds; sec++) {
      session.stepOneSecond();
    }
    sw.stop();
    return session.toRunResult(
      elapsedComputeMs: sw.elapsedMicroseconds / 1000.0,
    );
  }
}
