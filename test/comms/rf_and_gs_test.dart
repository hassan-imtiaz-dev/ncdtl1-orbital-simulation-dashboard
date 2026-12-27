import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/comms/link_budget.dart';
import 'package:orbital_simulation_dashboard/comms/packet_protocol.dart';
import 'package:orbital_simulation_dashboard/comms/rf_parameters.dart';
import 'package:orbital_simulation_dashboard/ground_station/facility_config.dart';
import 'package:orbital_simulation_dashboard/ground_station/gs_pass_service.dart';
import 'package:orbital_simulation_dashboard/ground_station/rotator_mount.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';
import 'package:vector_math/vector_math_64.dart';

void main() {
  group('D04-B RF / TT&C Verification (RF-01..10)', () {
    test('RF-01..03: exact-c FSPL, EIRP/margin at 1000 & 2000 km, and negative-margin block', () {
      final fspl1000 = RfLinkBudget.fsplExactDb(
        frequencyMhz: 437.0,
        slantRangeKm: 1000.0,
      );
      expect((fspl1000 - 145.26).abs(), lessThanOrEqualTo(0.1));

      // RF-02 uses the L04 reference parameters (Pt=30 dBm, cable 1 dB -> EIRP=29 dBm;
      // Gr=18 dBi, otherLoss=2 dB, pol=3.01 dB, sensitivity=-120 dBm)
      // Look at EIRP=29, Gr=18, other=2, sens=-120, FSPL=145.26 => 29 + 18 - 145.26 - 2 - (-120) = 19.74 dB
      const refCfg = RfLinkConfig(
        evidenceMode: RfEvidenceMode.feasibleTest,
        spacecraftAntennaPattern: SpacecraftAntennaPattern.isotropicZeroDbi,
        dlPolarizationLossDb: 0.0, // RF-02 compares baseline without pol loss first
      );
      expect(refCfg.dlPeakEirpDbm, closeTo(29.0, 1e-9));

      const verified = ComponentBandEvidence(
        c09Supports145_9Mhz: true,
        c09Supports437Mhz: true,
        c10Supports145_9Mhz: true,
        c10Supports437Mhz: true,
        notes: <String>[],
      );

      final at1000 = RfLinkBudget.evaluateStep(
        config: refCfg,
        evidence: verified,
        slantRangeKm: 1000.0,
        rangeRateMps: 0.0,
        inPass: true,
        obswSafe: false,
      );
      expect((at1000.downlink.linkMarginDb - 19.74).abs(), lessThanOrEqualTo(0.1));
      expect(at1000.downlink.linkUsable, isTrue);

      final at2000 = RfLinkBudget.evaluateStep(
        config: refCfg,
        evidence: verified,
        slantRangeKm: 2000.0,
        rangeRateMps: 0.0,
        inPass: true,
        obswSafe: false,
      );
      expect((at2000.downlink.linkMarginDb - 13.72).abs(), lessThanOrEqualTo(0.1));

      // RF-03: Negative margin blocks link cleanly
      final blockedNeg = RfLinkBudget.evaluateStep(
        config: refCfg.copyWith(dlTxPowerDbm: 0.0), // force negative margin
        evidence: verified,
        slantRangeKm: 2000.0,
        rangeRateMps: 0.0,
        inPass: true,
        obswSafe: false,
      );
      expect(blockedNeg.downlink.linkMarginDb, lessThan(0.0));
      expect(blockedNeg.downlink.linkUsable, isFalse);
      expect(blockedNeg.hkDownlinkAllowed, isFalse);
      expect(blockedNeg.downlink.blockReason, contains('Negative downlink margin'));
    });

    test('RF-04..10: noise, G/T, C/N0, Eb/N0, Doppler, losses, packet timing & Rx chain', () {
      // RF-04: 12.5 kHz, NF 3 dB, SNR 10 dB -> -130.03 / -120.03 dBm
      final rx = RfLinkBudget.receiverSensitivityDbm(
        bandwidthHz: 12500.0,
        noiseFigureDb: 3.0,
        requiredSnrDb: 10.0,
      );
      expect((rx.noiseFloorDbm - (-130.03)).abs(), lessThanOrEqualTo(0.01));
      expect((rx.sensitivityDbm - (-120.03)).abs(), lessThanOrEqualTo(0.01));

      // RF-05: Ta 150, feed 1 dB, Tr 80, G 22 -> Tsys 325.8 K, G/T -3.13 dB/K
      final gt = RfLinkBudget.systemTempAndGOverT(
        antennaTempK: 150.0,
        feedLossDb: 1.0,
        rxNoiseTempK: 80.0,
        antennaGainDbi: 22.0,
      );
      expect((gt.tSysK - 325.8).abs(), lessThanOrEqualTo(0.1));
      expect((gt.gOverTDbPerK - (-3.13)).abs(), lessThanOrEqualTo(0.01));

      // RF-06: EIRP -1 dBW, loss 5 dB, FSPL 145.26, G/T -3.13, 9600 bps, req 8 dB -> 74.21, 34.39, 26.39
      final cn0 = RfLinkBudget.carrierAndEbN0(
        eirpDbw: -1.0,
        additionalLossesDb: 5.0,
        fsplDb: 145.26,
        gOverTDbPerK: -3.13,
        bitrateBps: 9600.0,
        requiredEbN0Db: 8.0,
      );
      expect((cn0.cn0DbHz - 74.21).abs(), lessThanOrEqualTo(0.01));
      expect((cn0.ebN0Db - 34.39).abs(), lessThanOrEqualTo(0.01));
      expect((cn0.ebN0MarginDb - 26.39).abs(), lessThanOrEqualTo(0.01));

      // RF-07: Doppler vr = +7000 m/s at 437 MHz -> -10,204 Hz (tol 2 Hz)
      final dopp = RfLinkBudget.dopplerShiftHz(
        frequencyMhz: 437.0,
        rangeRateMps: 7000.0,
      );
      expect((dopp - (-10204.0)).abs(), lessThanOrEqualTo(2.0));

      // RF-08: polarization 3.01, pointing 5 deg (HPBW 30) -> 0.333, eff gain 14.66 dBi
      final pol = RfLinkBudget.polarizationLossLinearToCircularDb();
      final pt = RfLinkBudget.yagiPointingLossDb(offAxisDeg: 5.0, hpbwDeg: 30.0);
      final effG = RfLinkBudget.effectiveGroundGainDbi(
        peakGainDbi: 18.0,
        polarizationLossDb: pol,
        pointingLossDb: pt,
      );
      expect((pol - 3.01).abs(), lessThanOrEqualTo(0.01));
      expect((pt - 0.333).abs(), lessThanOrEqualTo(0.01));
      expect((effG - 14.66).abs(), lessThanOrEqualTo(0.01));

      // RF-09: packet time 0.06167 s, efficiency 86.49%
      final pktTime = PacketProtocol.packetDurationSeconds(9600);
      final pktEff = PacketProtocol.packetEfficiencyPercent();
      expect((pktTime - 0.06167).abs(), lessThanOrEqualTo(1e-4));
      expect((pktEff - 86.49).abs(), lessThanOrEqualTo(0.01));
      // Overall 0.75 efficiency must not apply 64/74 again
      expect(PacketProtocol.effectivePayloadBytesPerSecond(bitrateBps: 9600), closeTo(900.0, 1e-9));

      // RF-10: receiver chain -110 dBm - 2 + 20 - 1 = -93 dBm (exact)
      final pOut = RfLinkBudget.receiverChainOutputDbm(-110.0, const [-2.0, 20.0, -1.0]);
      expect(pOut, closeTo(-93.0, 1e-12));

      debugPrint(
        '[RF-04..10] Sens=${rx.sensitivityDbm.toStringAsFixed(2)} dBm | '
        'Tsys=${gt.tSysK.toStringAsFixed(1)} K G/T=${gt.gOverTDbPerK.toStringAsFixed(2)} dB/K | '
        'C/N0=${cn0.cn0DbHz.toStringAsFixed(2)} Eb/N0=${cn0.ebN0Db.toStringAsFixed(2)} | '
        'Dopp=${dopp.toStringAsFixed(1)} Hz | EffG=${effG.toStringAsFixed(2)} dBi | PktT=${pktTime.toStringAsFixed(5)} s',
      );
    });

    test('EVIDENCE blocks unverified C09/C10 frequencies; FEASIBLE_TEST permits with antenna disclosure + CRC separation', () async {
      final scCfg =
          await ComponentLibraryLoader.loadFromDirectory('assets/components');
      final evidence = ComponentBandEvidence.fromSpacecraftConfig(scCfg);
      expect(evidence.downlinkVerified, isFalse);
      expect(evidence.uplinkVerified, isFalse);

      // EVIDENCE mode blocks both CMD uplink and HK/Image downlink
      const evCfg = RfLinkConfig(evidenceMode: RfEvidenceMode.evidence);
      final evGate = RfLinkBudget.evaluateStep(
        config: evCfg,
        evidence: evidence,
        slantRangeKm: 1000.0,
        rangeRateMps: 0.0,
        inPass: true,
        obswSafe: false,
      );
      expect(evGate.cmdUplinkAllowed, isFalse);
      expect(evGate.hkDownlinkAllowed, isFalse);
      expect(evGate.imageDownlinkAllowed, isFalse);

      // FEASIBLE_TEST mode discloses assumed pattern; dipoleZ has nadir 180 deg attenuation
      final feasOmni = RfLinkBudget.evaluateStep(
        config: RfLinkConfig.feasibleTestDefault(
          pattern: SpacecraftAntennaPattern.isotropicZeroDbi,
        ),
        evidence: evidence,
        slantRangeKm: 1000.0,
        rangeRateMps: -5000.0,
        inPass: true,
        obswSafe: false,
        spacecraftOffAxisDeg: 150.0,
      );
      expect(feasOmni.cmdUplinkAllowed, isTrue);
      expect(feasOmni.hkDownlinkAllowed, isTrue);
      expect(feasOmni.imageDownlinkAllowed, isTrue);

      final feasDipole = RfLinkBudget.evaluateStep(
        config: RfLinkConfig.feasibleTestDefault(
          pattern: SpacecraftAntennaPattern.dipoleZ,
        ),
        evidence: evidence,
        slantRangeKm: 1000.0,
        rangeRateMps: 0.0,
        inPass: true,
        obswSafe: false,
        spacecraftOffAxisDeg: 175.0, // near-nadir along -Z axis
      );
      expect(feasDipole.downlink.spacecraftGainDbi, lessThan(-10.0));

      // Telecommand ACK vs Execution separation test
      final goodPkt = PacketProtocol.encodePacket(
        packetType: 1,
        seqNum: 1,
        offsetOrChunkIndex: 0,
        payload: const <int>[1, 2, 3],
      );
      final badPkt = Uint8List.fromList(goodPkt)..[10] ^= 0xFF;

      final nackCrc = TelecommandTransaction.evaluate(
        commandId: 'TC-1',
        opcode: 'RECOVER',
        timestampUtc: DateTime.utc(2026, 11, 23),
        uplinkAllowed: true,
        uplinkBlockReason: null,
        packetBytes: badPkt,
        modeAndSafetyPassed: true,
        safetyReason: 'OK',
      );
      expect(nackCrc.linkAck, isFalse);
      expect(nackCrc.executionStatus, equals('NACK_CRC'));

      final ackRejectSafety = TelecommandTransaction.evaluate(
        commandId: 'TC-2',
        opcode: 'RECOVER',
        timestampUtc: DateTime.utc(2026, 11, 23),
        uplinkAllowed: true,
        uplinkBlockReason: null,
        packetBytes: goodPkt,
        modeAndSafetyPassed: false,
        safetyReason: 'SOC < 30%',
      );
      expect(ackRejectSafety.linkAck, isTrue);
      expect(ackRejectSafety.executionStatus, equals('REJECTED_SAFETY'));
    });
  });

  group('D04-C Ground Station & Rotator Mount Verification (GS-01..04)', () {
    test('GS-01: ENU (240, 320, 300) km -> rho 500 km, az 36.87 deg, el 36.87 deg', () {
      final res = GroundStationPassService.lookAnglesFromEnuKm(
        Vector3(240.0, 320.0, 300.0),
      );
      expect((res.slantRangeKm - 500.0).abs(), lessThanOrEqualTo(0.01));
      expect((res.azimuthDeg - 36.87).abs(), lessThanOrEqualTo(0.01));
      expect((res.elevationDeg - 36.87).abs(), lessThanOrEqualTo(0.01));
    });

    test('GS-02: mask crossing interpolation gives AOS 30 s, LOS 450 s', () {
      // Elevation trace rising linearly across 10 deg at t=30 s and falling at t=450 s
      final t = <double>[0, 20, 40, 240, 440, 460, 480];
      final el = <double>[0, 5, 15, 65, 15, 5, 0];
      final wins = GroundStationPassService.detectFromElevationTrace(
        timeSeconds: t,
        elevationDeg: el,
        elevationMaskDeg: 10.0,
      );
      expect(wins, hasLength(1));
      expect((wins.first.aosSeconds - 30.0).abs(), lessThanOrEqualTo(1.0));
      expect((wins.first.losSeconds - 450.0).abs(), lessThanOrEqualTo(1.0));
    });

    test('GS-03 & GS-04: mount rate clamp (100,30)->(110,34) gives (106, 32.77), err 3.56 deg; stops & north crossing never violated', () {
      final step = RotatorMountController.step(
        achievedAzDeg: 100.0,
        achievedElDeg: 30.0,
        targetAzDeg: 110.0,
        targetElDeg: 34.0,
        dtSeconds: 1.0,
      );
      expect((step.achievedAzDeg - 106.0).abs(), lessThanOrEqualTo(0.1));
      expect((step.achievedElDeg - 32.77).abs(), lessThanOrEqualTo(0.1));
      expect((step.boresightErrorDeg - 3.56).abs(), lessThanOrEqualTo(0.1));
      expect(step.rateClipped, isTrue);

      // GS-04: Continuous north crossing 359 -> 1 deg unwraps smoothly to 361 deg (within 400 deg stop)
      final north = RotatorMountController.step(
        achievedAzDeg: 359.0,
        achievedElDeg: 45.0,
        targetAzDeg: 1.0,
        targetElDeg: 46.0,
        dtSeconds: 1.0,
      );
      expect(north.achievedAzDeg, closeTo(361.0, 1e-6));
      expect(north.azRateDegPerS, closeTo(2.0, 1e-6));
      expect(north.achievedAzDeg, lessThanOrEqualTo(400.0));

      // Mechanical stops & rate limits never violated even on extreme targets
      final extreme = RotatorMountController.step(
        achievedAzDeg: 398.0,
        achievedElDeg: 179.0,
        targetAzDeg: 10.0, // nearest branch is either 370 (diff -28) or 10 (wraps back, clipped at 6 deg/s)
        targetElDeg: 185.0,
        dtSeconds: 1.0,
      );
      expect(extreme.achievedAzDeg, inInclusiveRange(0.0, 400.0));
      expect(extreme.achievedElDeg, inInclusiveRange(0.0, 180.0));
      expect(extreme.azRateDegPerS.abs(), lessThanOrEqualTo(6.0 + 1e-9));
      expect(extreme.elRateDegPerS.abs(), lessThanOrEqualTo(2.77 + 1e-9));
      expect(GroundStationEquipmentId.values, hasLength(6));

      debugPrint(
        '[GS-03] achieved=(${step.achievedAzDeg.toStringAsFixed(2)}, ${step.achievedElDeg.toStringAsFixed(2)}) deg | '
        'boresight_err=${step.boresightErrorDeg.toStringAsFixed(2)} deg | '
        '[GS-04] north_cross=359->${north.achievedAzDeg.toStringAsFixed(1)} deg',
      );
    });
  });
}
