import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/command_handler.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/event_log.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/guards.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/ops/data_queue.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_config.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_engine.dart';
import 'package:orbital_simulation_dashboard/payload/synthetic_image.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';

void main() {
  final epoch = DateTime.utc(2026, 11, 23, 0, 0, 0);

  group('Task 04 Mission Operations Verification Matrix (MIS-01..05)', () {
    test('MIS-01: 1,000,000 B at 7200 bit/s over 420 s passes', () {
      final res = StreamPassScheduleResult.simulate(
        totalBytes: 1000000.0,
        effectiveBitrateBps: 7200.0,
        passDurationsSeconds: const <double>[420.0, 420.0, 420.0],
      );

      expect(res.bytesPerPass.length, 3);
      expect(res.bytesPerPass[0], closeTo(378000.0, 1e-9));
      expect(res.bytesPerPass[1], closeTo(378000.0, 1e-9));
      expect(res.bytesPerPass[2], closeTo(244000.0, 1e-9));
      expect(res.totalTransferredBytes, closeTo(1000000.0, 1e-9));
      expect(res.lastPassActiveDurationSeconds, closeTo(271.1111, 0.01));
    });

    test('MIS-02: 4 x 64 B chunk arrival order [2, 0, 2, 3] then [1]', () {
      final payload = Uint8List.fromList(List<int>.generate(256, (i) => i & 0xFF));
      final sha = crypto.sha256.convert(payload).toString();
      final obj = QueuedTransferObject(
        objectId: 'IMG-MIS02',
        isImage: true,
        originalBytes: payload,
        expectedSha256Hex: sha,
        chunkSizeBytes: 64,
        enqueuedUtc: epoch,
      );

      expect(obj.totalChunks, 4);
      expect(obj.totalBytes, 256);

      expect(obj.receiveChunk(chunkIndex: 2, chunkBytes: obj.sliceSourceChunk(2), passNumber: 1), isTrue);
      expect(obj.receiveChunk(chunkIndex: 0, chunkBytes: obj.sliceSourceChunk(0), passNumber: 1), isTrue);
      // Duplicate chunk 2 ignored
      expect(obj.receiveChunk(chunkIndex: 2, chunkBytes: obj.sliceSourceChunk(2), passNumber: 1), isFalse);
      expect(obj.receiveChunk(chunkIndex: 3, chunkBytes: obj.sliceSourceChunk(3), passNumber: 1), isTrue);

      expect(obj.uniqueBytesReceived, 192);
      expect(obj.progressPercent, closeTo(75.0, 1e-9));
      expect(obj.firstMissingChunkIndex, 1);
      expect(obj.firstMissingByteOffset, 64);
      expect(obj.duplicatePacketsIgnored, 1);
      expect(obj.allChunksReceived, isFalse);

      // Arrival of missing chunk 1 completes transfer & SHA-256 verification
      expect(
        obj.receiveChunk(
          chunkIndex: 1,
          chunkBytes: obj.sliceSourceChunk(1),
          timestampUtc: epoch.add(const Duration(seconds: 10)),
          passNumber: 2,
        ),
        isTrue,
      );
      expect(obj.uniqueBytesReceived, 256);
      expect(obj.progressPercent, closeTo(100.0, 1e-9));
      expect(obj.allChunksReceived, isTrue);
      expect(obj.verifyAndAckDelivery(ackUtc: epoch.add(const Duration(seconds: 10))), isTrue);
      expect(obj.digestVerified, isTrue);
      expect(obj.reconstructedSha256Hex, sha);
    });

    test('MIS-03: SOC 4.05 / 22.5 Wh (18 %) triggers SAFE and inhibits payloads', () {
      const socPct = (4.05 / 22.5) * 100.0;
      expect(socPct, closeTo(18.0, 1e-9));

      final loads = BusLoadItem.defaultNominalTable();
      final guard = ObswGuards.evaluateStep(
        currentMode: ObswMode.nominal,
        socPct: socPct,
        motorRailV: 7.2,
        wheelsRequestedEnabled: true,
        loads: loads,
        injectedPointingFault: false,
        pointingErrorDeg: 0.1,
      );

      expect(guard.nextMode, ObswMode.safe);
      expect(guard.enteredSafe, isTrue);
      expect(guard.inhibitedLoadIds, isNotEmpty);
      expect(guard.wheelsPermitted, isFalse);
    });

    test('MIS-04: SAFE recovery rejected at 28 %, allowed at 32 % with health + cmd', () {
      final loads = BusLoadItem.defaultNominalTable();
      final log = ObswEventLog();

      final nackReceipt = ObswCommandHandler.execute(
        command: const ObswCommand(
          commandId: 'CMD-REC-28',
          type: ObswCommandType.recoverNominal,
        ),
        tSeconds: 100.0,
        timestampUtc: epoch.add(const Duration(seconds: 100)),
        currentMode: ObswMode.safe,
        socPct: 28.0,
        healthGood: true,
        motorRailV: 7.2,
        wheelsEnabled: false,
        loads: loads,
        eventLog: log,
      );
      expect(nackReceipt.accepted, isFalse);
      expect(nackReceipt.resultingMode, ObswMode.safe);

      final ackReceipt = ObswCommandHandler.execute(
        command: const ObswCommand(
          commandId: 'CMD-REC-32',
          type: ObswCommandType.recoverNominal,
        ),
        tSeconds: 200.0,
        timestampUtc: epoch.add(const Duration(seconds: 200)),
        currentMode: ObswMode.safe,
        socPct: 32.0,
        healthGood: true,
        motorRailV: 7.2,
        wheelsEnabled: false,
        loads: loads,
        eventLog: log,
      );
      expect(ackReceipt.accepted, isTrue);
      expect(ackReceipt.resultingMode, ObswMode.nominal);
    });

    test('MIS-05: SAFE inhibits transfer, interrupted resume, no double credit, digest fail on corruption', () {
      final queue = SpacecraftDataQueue(storageCapacityBytes: 1000000, chunkSizeBytes: 64);
      final bytes = Uint8List.fromList(utf8.encode('A' * 256));
      final rec = ImageRecord(
        imageId: 'IMG-MIS05',
        targetId: 'PK-IST',
        targetName: 'Islamabad',
        captureUtc: epoch,
        widthPx: 16,
        heightPx: 16,
        sizeBytes: bytes.length,
        sha256Hex: crypto.sha256.convert(bytes).toString(),
        gsdM: 276.0,
        offNadirDeg: 0.0,
        boresightErrorDeg: 0.0,
        syntheticLabel: SyntheticImageGenerator.defaultSyntheticLabel,
      );
      expect(queue.enqueueImage(record: rec, bytes: bytes, timestampUtc: epoch), isNotNull);

      // Interrupt after 1 s (transfers chunk 0 = 64 B at 512 bps eff = 64 B/s)
      final sentPass1 = queue.stepDownlink(
        linkUsable: true,
        effectiveBitrateBps: 512.0,
        dtSeconds: 1.0,
        timestampUtc: epoch.add(const Duration(seconds: 1)),
        passNumber: 1,
      );
      expect(sentPass1.bytesTransferredThisStep, 64);
      final obj = queue.objects.first;
      expect(obj.firstMissingByteOffset, 64);

      // Contact drops / SAFE mode -> 0 bytes sent
      final paused = queue.stepDownlink(
        linkUsable: false,
        effectiveBitrateBps: 512.0,
        dtSeconds: 10.0,
        timestampUtc: epoch.add(const Duration(seconds: 11)),
        passNumber: 1,
      );
      expect(paused.bytesTransferredThisStep, 0);

      // Duplicate chunk 0 arrival gives zero extra byte credit
      expect(obj.receiveChunk(chunkIndex: 0, chunkBytes: obj.sliceSourceChunk(0), passNumber: 2), isFalse);
      expect(obj.uniqueBytesReceived, 64);
      expect(obj.duplicatePacketsIgnored, 1);

      // Resume & receive chunks 1, 2, then CORRUPTED chunk 3
      expect(obj.receiveChunk(chunkIndex: 1, chunkBytes: obj.sliceSourceChunk(1), passNumber: 2), isTrue);
      expect(obj.receiveChunk(chunkIndex: 2, chunkBytes: obj.sliceSourceChunk(2), passNumber: 2), isTrue);
      final corrupted3 = Uint8List.fromList(obj.sliceSourceChunk(3));
      corrupted3[0] ^= 0xFF;
      expect(obj.receiveChunk(chunkIndex: 3, chunkBytes: corrupted3, passNumber: 2), isTrue);

      expect(obj.allChunksReceived, isTrue);
      expect(obj.verifyAndAckDelivery(ackUtc: epoch.add(const Duration(seconds: 20))), isFalse);
      expect(obj.digestVerified, isFalse);
      expect(obj.deliveryAcked, isFalse);
      expect(obj.reconstructedSha256Hex, isNot(obj.expectedSha256Hex));
    });

    test('EVIDENCE mode blocks links due to unverified C09/C10 145.9 & 437 MHz records', () async {
      final sc = await ComponentLibraryLoader.loadFromDirectory('assets/components');
      final res = MissionOpsEngine.runSync(
        MissionOpsConfig.evidenceBaseline(durationSeconds: 3 * 86400),
        spacecraftConfig: sc,
      );

      expect(res.bandEvidence.c09Supports437Mhz, isTrue);
      expect(res.bandEvidence.c09Supports145_9Mhz, isTrue);
      expect(res.bandEvidence.c10Supports437Mhz, isFalse);
      expect(res.bandEvidence.c10Supports145_9Mhz, isFalse);
      expect(res.bandEvidence.downlinkVerified, isFalse);
      expect(res.bandEvidence.uplinkVerified, isFalse);
      expect(res.passes, isNotEmpty);
      expect(res.cmdUplinkClosedPassCount, 0);
      expect(res.hkDownlinkClosedPassCount, 0);
      expect(res.imageDownlinkClosedPassCount, 0);
      expect(res.deliveredImages, isEmpty);
      expect(res.energyConservationResidualRatio, lessThan(0.01));
    });

    test('FEASIBLE_TEST mode (7-day smoke) captures and delivers verified 1,310,720 B image', () async {
      final sc = await ComponentLibraryLoader.loadFromDirectory('assets/components');
      final res = MissionOpsEngine.runSync(
        MissionOpsConfig.feasibleTest(durationSeconds: 7 * 86400),
        spacecraftConfig: sc,
      );

      expect(res.passes, isNotEmpty);
      expect(res.captureSuccesses, greaterThan(0));
      expect(res.deliveredImages, isNotEmpty);
      final first = res.deliveredImages.first;
      expect(first.imageRecord.sizeBytes, 1310720);
      expect(first.totalChunks, 20480);
      expect(first.digestMatches, isTrue);
      expect(res.energyConservationResidualRatio, lessThan(0.01));
      expect(res.byteBalanceOk, isTrue);
    });
  });
}
