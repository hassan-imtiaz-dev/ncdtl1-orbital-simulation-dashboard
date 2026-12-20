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
    final epochUtc = environment.epochUtc;

    final prng = DeterministicPrng(config.seed);
    final j = RigidBodyModel.defaultInertia();
    final jInv = Matrix3.copy(j)..invert();
    final loads = config.loads.map((l) => l.copyWith()).toList();
    final eventLog = ObswEventLog();

    final env0 = environment.sampleAtSecond(0);
    late BusQuaternion q;
    late Vector3 w;
    if (config.targetMode == AttitudeTargetMode.nadirTracking &&
        config.startAtNadir) {
      final des0 = PdController.nadirDesired(
        posEciM: env0.positionEciM,
        velEciMps: env0.velocityEciMps,
      );
      q = des0.qDesired;
      w = des0.wRefBodyRadS.clone();
    } else {
      q = config.initialQuaternion.normalized();
      w = config.initialOmegaBodyRadS.clone();
    }

    var hw = Vector3.zero();
    var batteryWh = config.initialBatteryEnergyWh
        .clamp(0.0, config.batteryCapacityWh)
        .toDouble();
    var tsK = config.initialStructureTempK;
    var tbK = config.initialBatteryTempK;
    var mode = ObswMode.nominal;
    var wheelsEnabled = config.wheelsEnabled;
    var prevPointingFault = false;
    var prevSafeEntered = false;

    final scheduledCmds = config.faultProfile.scheduledCommands;
    final executedCmdIndices = <int>{};
    var injectedSocApplied = false;

    double cumSolarWh = 0.0;
    double cumBusGenWh = 0.0;
    double cumDemandWh = 0.0;
    double cumServedWh = 0.0;
    double cumUnservedWh = 0.0;
    double cumCurtailedWh = 0.0;
    double cumEpsLossWh = 0.0;
    double cumBatteryLossWh = 0.0;
    double cumLossWh = 0.0;
    double cumBattDrawWh = 0.0;
    final startBatteryWh = batteryWh;

    final snapshots = <BusTelemetrySnapshot>[];

    // Step 0 snapshot (initial condition t = 0 s)
    {
      final sensor0 = VirtualSensorModel.sample(
        trueQuaternion: q,
        trueOmegaBodyRadS: w,
        sunUnitEci: env0.sunUnitEci,
        bFieldEciTesla: env0.bFieldEciTesla,
        sunlit: env0.sunlit,
        prng: prng,
        gyroBiasRadS: config.zeroSensorNoise ? Vector3.zero() : null,
        gyroNoiseSigmaRadS:
            config.zeroSensorNoise ? 0.0 : BusParameters.gyroDefaultSigmaRadS,
        magNoiseSigmaTesla: config.zeroSensorNoise ? 0.0 : 2.0e-7,
        sunSensorNoiseSigma: config.zeroSensorNoise ? 0.0 : 0.002,
        estimatorNoiseSigmaRad: config.zeroSensorNoise ? 0.0 : 0.001,
      );
      final solar0 = SolarModel.evaluateEci(
        sunEciUnit: env0.sunUnitEci,
        bodyToEci: q.toRotationMatrix(),
        sunlit: env0.sunlit,
      );
      final pointErr0 = _computePointingError(
        config: config,
        q: q,
        w: w,
        posEci: env0.positionEciM,
        velEci: env0.velocityEciMps,
      );
      final load0 = loads
          .where((l) => l.enabled && !(mode == ObswMode.safe && !l.essential))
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
        batteryEnergyWh: batteryWh,
        batterySocPct: (batteryWh / config.batteryCapacityWh) * 100.0,
        deltaBatteryEnergyWh: 0.0,
        curtailedEnergyCumWh: 0.0,
        unservedEnergyCumWh: 0.0,
        batteryLossWh: 0.0,
        conservationResidualRatio: 0.0,
        lowSocAlert: (batteryWh / config.batteryCapacityWh) * 100.0 <=
            BusParameters.safeEntrySocPct,
        structureTempK: tsK,
        structureTempDegC: tsK - BusParameters.kelvinOffset,
        batteryTempK: tbK,
        batteryTempDegC: tbK - BusParameters.kelvinOffset,
        qSolarW: 0.0,
        qRadW: 0.0,
        qCondStructureToBatteryW: 0.0,
        qInternalStructureW: BusParameters.structureInternalHeatW,
        qInternalBatteryW: BusParameters.batteryInternalHeatW,
        qDisturbanceW: 0.0,
        thermalLimitWarnings: const <String>[],
        quaternion: q,
        attitudeEstimateProxy: sensor0.attitudeEstimateProxy,
        omegaBodyRadS: w.clone(),
        pointingErrorDeg: pointErr0,
        gyroMeasRadS: sensor0.gyroMeasRadS,
        magnetometerBodyTesla: sensor0.magnetometerBodyTesla,
        sunSensorValid: sensor0.sunSensorValid,
        wheelMomentumNms: hw.clone(),
        wheelCommandTorqueNm: Vector3.zero(),
        busReactionTorqueNm: Vector3.zero(),
        wheelPowerW: 0.0,
        wheelSaturatedAxes: const <String>[],
        wheelRailRejected: false,
        rodTorqueNm: Vector3.zero(),
        rodPowerW: 0.0,
        totalAngularMomentumEciNms: RigidBodyModel.totalAngularMomentumEci(
          quaternion: q,
          inertiaBody: j,
          omegaBodyRadS: w,
          wheelMomentumNms: hw,
        ),
        mode: mode,
        motorRailV: config.motorRailV,
        wheelsEnabled: wheelsEnabled,
        healthGood: true,
        pointingFaultFlagged: false,
        inhibitedLoadIds: const <String>[],
      );
      snapshots.add(snap0);
      if (emitSnapshotsToStream) _snapshotController.add(snap0);
    }

    final nSub = math.max(1, (1.0 / config.attitudeSubStepSeconds).round());
    final subDt = 1.0 / nSub;

    for (var sec = 0; sec < config.durationSeconds; sec++) {
      final tStartS = sec.toDouble();
      final tEndS = (sec + 1).toDouble();

      // (1) Environment at t_k
      final env = environment.sampleAtSecond(sec);
      final utcEnd = epochUtc.add(Duration(seconds: sec + 1));

      // Fault injection checks
      if (!injectedSocApplied &&
          config.faultProfile.injectSocAtTimeS != null &&
          tStartS >= config.faultProfile.injectSocAtTimeS!) {
        injectedSocApplied = true;
        final pct =
            (config.faultProfile.injectedSocPct ?? 20.0).clamp(0.0, 100.0);
        batteryWh = config.batteryCapacityWh * (pct / 100.0);
        eventLog.record(
          ObswEventEntry(
            tSeconds: tStartS,
            timestampUtc: env.timestampUtc,
            mode: mode,
            commandId: 'FAULT-INJ-SOC',
            kind: ObswEventKind.fault,
            reason: 'Injected battery SOC = ${pct.toStringAsFixed(1)}%',
            inhibitedLoads: const <String>[],
          ),
        );
      }

      final motorRailV = _activeMotorRailV(config, tStartS);
      final faultPointingActive =
          config.faultProfile.pointingFaultStartS != null &&
              tStartS >= config.faultProfile.pointingFaultStartS! &&
              (config.faultProfile.pointingFaultEndS == null ||
                  tStartS <= config.faultProfile.pointingFaultEndS!);

      final disturbanceW =
          config.faultProfile.thermalDisturbanceStartS != null &&
                  tStartS >= config.faultProfile.thermalDisturbanceStartS! &&
                  (config.faultProfile.thermalDisturbanceEndS == null ||
                      tStartS < config.faultProfile.thermalDisturbanceEndS!)
              ? config.faultProfile.thermalDisturbanceW
              : 0.0;

      final activeExtTorque = _activeExternalTorque(config, tStartS);

      // (2) Sensors
      final sensor = VirtualSensorModel.sample(
        trueQuaternion: q,
        trueOmegaBodyRadS: w,
        sunUnitEci: env.sunUnitEci,
        bFieldEciTesla: env.bFieldEciTesla,
        sunlit: env.sunlit,
        prng: prng,
        gyroBiasRadS: config.zeroSensorNoise ? Vector3.zero() : null,
        gyroNoiseSigmaRadS:
            config.zeroSensorNoise ? 0.0 : BusParameters.gyroDefaultSigmaRadS,
        magNoiseSigmaTesla: config.zeroSensorNoise ? 0.0 : 2.0e-7,
        sunSensorNoiseSigma: config.zeroSensorNoise ? 0.0 : 0.002,
        estimatorNoiseSigmaRad: config.zeroSensorNoise ? 0.0 : 0.001,
      );

      final currentSocPct = (batteryWh / config.batteryCapacityWh) * 100.0;
      final currentErrDeg = _computePointingError(
        config: config,
        q: q,
        w: w,
        posEci: env.positionEciM,
        velEci: env.velocityEciMps,
      );

      // (3) Scheduled OBSW commands & guards
      for (var cIdx = 0; cIdx < scheduledCmds.length; cIdx++) {
        if (executedCmdIndices.contains(cIdx)) continue;
        final sched = scheduledCmds[cIdx];
        if (tStartS >= sched.atTimeS) {
          executedCmdIndices.add(cIdx);
          final receipt = ObswCommandHandler.execute(
            command: sched.command,
            tSeconds: tStartS,
            timestampUtc: env.timestampUtc,
            currentMode: mode,
            socPct: currentSocPct,
            healthGood: !faultPointingActive &&
                currentSocPct > BusParameters.safeEntrySocPct,
            motorRailV: motorRailV,
            wheelsEnabled: wheelsEnabled,
            loads: loads,
            eventLog: eventLog,
          );
          mode = receipt.resultingMode;
          wheelsEnabled = receipt.resultingWheelsEnabled;
        }
      }

      final guard = ObswGuards.evaluateStep(
        currentMode: mode,
        socPct: currentSocPct,
        motorRailV: motorRailV,
        wheelsRequestedEnabled: wheelsEnabled,
        loads: loads,
        injectedPointingFault: faultPointingActive,
        pointingErrorDeg: currentErrDeg,
        pointingFaultThresholdDeg:
            config.faultProfile.pointingFaultThresholdDeg,
      );
      mode = guard.nextMode;
      if (guard.enteredSafe && !prevSafeEntered) {
        eventLog.record(
          ObswEventEntry(
            tSeconds: tStartS,
            timestampUtc: env.timestampUtc,
            mode: mode,
            commandId: 'AUTO-SAFE',
            kind: ObswEventKind.autoTransition,
            reason:
                'SOC ${currentSocPct.toStringAsFixed(2)}% <= ${BusParameters.safeEntrySocPct.toStringAsFixed(0)}%; nonessential loads inhibited',
            inhibitedLoads: guard.inhibitedLoadIds,
          ),
        );
      }
      prevSafeEntered = guard.enteredSafe;
      if (guard.pointingFaultFlagged && !prevPointingFault) {
        eventLog.record(
          ObswEventEntry(
            tSeconds: tStartS,
            timestampUtc: env.timestampUtc,
            mode: mode,
            commandId: 'FAULT-POINTING',
            kind: ObswEventKind.fault,
            reason:
                'Pointing fault flagged (err=${currentErrDeg.toStringAsFixed(2)} deg)',
            inhibitedLoads: guard.inhibitedLoadIds,
          ),
        );
      }
      prevPointingFault = guard.pointingFaultFlagged;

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

      for (var sub = 0; sub < nSub; sub++) {
        final ctrl = PdController.compute(
          qCurrent: q,
          wCurrentRadS: w,
          qDesired: desired.qDesired,
          wRefBodyRadS: desired.wRefBodyRadS,
        );
        final wh = ReactionWheelModel.step(
          currentMomentumNms: hw,
          commandedRateNm: ctrl.wheelCommandNm,
          dtSeconds: subDt,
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
                bFieldBodyTesla: q.rotateEciToBody(env.bFieldEciTesla),
              )
            : MagnetorquerModel.evaluateFromDipole(
                commandedDipoleAm2: Vector3.zero(),
                bFieldBodyTesla: q.rotateEciToBody(env.bFieldEciTesla),
              );
        rodPowerSum += rodOut.totalPowerW;
        rodTorqueLast = rodOut.torqueNm;

        final tauExt = activeExtTorque + rodOut.torqueNm;
        final body = RigidBodyModel.stepSemiImplicitEuler(
          quaternion: q,
          omegaBodyRadS: w,
          inertiaBody: j,
          inertiaBodyInv: jInv,
          wheelMomentumAfterNms: wh.momentumAfterNms,
          wheelMomentumRateNmsPerS: wh.actualMomentumRateNmsPerS,
          externalTorqueBodyNm: tauExt,
          dtSeconds: subDt,
        );
        hw = wh.momentumAfterNms;
        q = body.quaternion;
        w = body.omegaBodyRadS;
      }

      final wheelPowerAvgW = wheelPowerSum / nSub;
      final rodPowerAvgW = rodPowerSum / nSub;
      wheelCmdAvg = wheelCmdAvg / nSub.toDouble();
      busTorqueAvg = busTorqueAvg / nSub.toDouble();

      final totalDemandW = guard.totalActiveLoadW +
          (config.includeActuatorPowerInLoad
              ? (wheelPowerAvgW + rodPowerAvgW)
              : 0.0);

      // Solar + Battery + Thermal (1 s cadence)
      final solar = SolarModel.evaluateEci(
        sunEciUnit: env.sunUnitEci,
        bodyToEci: q.toRotationMatrix(),
        sunlit: env.sunlit,
      );
      final batt = BatteryModel.step(
        currentEnergyWh: batteryWh,
        solarArrayPowerW: solar.arrayPowerW,
        busGenPowerW: solar.busPowerW,
        loadPowerW: totalDemandW,
        dtSeconds: 1.0,
        capacityWh: config.batteryCapacityWh,
        lowSocThresholdPct: BusParameters.safeEntrySocPct,
      );
      batteryWh = batt.energyAfterWh;

      final thm = ThermalModel.step(
        structureTempK: tsK,
        batteryTempK: tbK,
        sunBodyUnit: solar.sunBodyUnit,
        sunlit: env.sunlit,
        dtSeconds: 1.0,
        absorbingFace: config.thermalAbsorbingFace,
        disturbanceStructureHeatW: disturbanceW,
      );
      tsK = thm.structureTempAfterK;
      tbK = thm.batteryTempAfterK;

      cumSolarWh += batt.solarArrayEnergyWh;
      cumBusGenWh += batt.busGeneratedEnergyWh;
      cumDemandWh += batt.demandEnergyWh;
      cumServedWh += batt.servedEnergyWh;
      cumUnservedWh += batt.unservedEnergyWh;
      cumCurtailedWh += batt.curtailedEnergyWh;
      cumEpsLossWh += batt.epsLossWh;
      cumBatteryLossWh += batt.batteryLossWh;
      cumLossWh += batt.totalLossWh;
      if (batt.deltaEnergyWh < 0.0) {
        cumBattDrawWh += -batt.deltaEnergyWh;
      }

      final endErrDeg = _computePointingError(
        config: config,
        q: q,
        w: w,
        posEci: env.positionEciM,
        velEci: env.velocityEciMps,
      );

      // (6) Publish immutable snapshot
      final snap = BusTelemetrySnapshot(
        stepIndex: sec + 1,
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
        batteryEnergyWh: batteryWh,
        batterySocPct: batt.socAfterPct,
        deltaBatteryEnergyWh: batt.deltaEnergyWh,
        curtailedEnergyCumWh: cumCurtailedWh,
        unservedEnergyCumWh: cumUnservedWh,
        batteryLossWh: batt.batteryLossWh,
        conservationResidualRatio: batt.conservationResidualRatio,
        lowSocAlert: batt.lowSocAlert,
        structureTempK: tsK,
        structureTempDegC: thm.structureTempAfterDegC,
        batteryTempK: tbK,
        batteryTempDegC: thm.batteryTempAfterDegC,
        qSolarW: thm.qSolarW,
        qRadW: thm.qRadW,
        qCondStructureToBatteryW: thm.qCondStructureToBatteryW,
        qInternalStructureW: thm.qInternalStructureW,
        qInternalBatteryW: thm.qInternalBatteryW,
        qDisturbanceW: disturbanceW,
        thermalLimitWarnings: thm.exceededLimitWarnings,
        quaternion: q,
        attitudeEstimateProxy: sensor.attitudeEstimateProxy,
        omegaBodyRadS: w.clone(),
        pointingErrorDeg: endErrDeg,
        gyroMeasRadS: sensor.gyroMeasRadS,
        magnetometerBodyTesla: sensor.magnetometerBodyTesla,
        sunSensorValid: sensor.sunSensorValid,
        wheelMomentumNms: hw.clone(),
        wheelCommandTorqueNm: wheelCmdAvg,
        busReactionTorqueNm: busTorqueAvg,
        wheelPowerW: wheelPowerAvgW,
        wheelSaturatedAxes: lastWheelSat,
        wheelRailRejected: anyRailReject,
        rodTorqueNm: rodTorqueLast,
        rodPowerW: rodPowerAvgW,
        totalAngularMomentumEciNms: RigidBodyModel.totalAngularMomentumEci(
          quaternion: q,
          inertiaBody: j,
          omegaBodyRadS: w,
          wheelMomentumNms: hw,
        ),
        mode: mode,
        motorRailV: motorRailV,
        wheelsEnabled: guard.wheelsPermitted,
        healthGood: guard.healthGood,
        pointingFaultFlagged: guard.pointingFaultFlagged,
        inhibitedLoadIds: guard.inhibitedLoadIds,
      );
      snapshots.add(snap);
      if (emitSnapshotsToStream) _snapshotController.add(snap);
    }

    final cumDeltaBattWh = batteryWh - startBatteryWh;
    final totalResidualWh = cumSolarWh -
        (cumServedWh + cumDeltaBattWh + cumLossWh + cumCurtailedWh);
    final refWh = math.max(1e-12, cumSolarWh + cumBattDrawWh);
    final residualRatio = totalResidualWh.abs() / refWh;

    sw.stop();

    return BusSimulationRunResult(
      scenarioId: config.scenarioId.code,
      scenarioTitle: config.scenarioTitle,
      seed: config.seed,
      durationSeconds: config.durationSeconds,
      outputStepSeconds: BusParameters.outputStepSeconds,
      attitudeSubStepSeconds: subDt,
      integratorName: attitudeIntegratorName,
      targetMode: config.targetMode,
      orbitSourceLabel: environment.label,
      snapshots: snapshots,
      eventLog: eventLog.entries,
      cumSolarArrayWh: cumSolarWh,
      cumBusGenWh: cumBusGenWh,
      cumDemandWh: cumDemandWh,
      cumServedWh: cumServedWh,
      cumUnservedWh: cumUnservedWh,
      cumCurtailedWh: cumCurtailedWh,
      cumEpsLossWh: cumEpsLossWh,
      cumBatteryLossWh: cumBatteryLossWh,
      cumLossWh: cumLossWh,
      cumDeltaBatteryWh: cumDeltaBattWh,
      conservationReferenceWh: refWh,
      conservationResidualRatio: residualRatio,
      elapsedComputeMs: sw.elapsedMicroseconds / 1000.0,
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
