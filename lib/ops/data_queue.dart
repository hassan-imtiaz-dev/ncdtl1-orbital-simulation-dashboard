import 'dart:math' as math;
import 'dart:typed_data';

import 'package:orbital_simulation_dashboard/comms/packet_protocol.dart';
import 'package:orbital_simulation_dashboard/payload/synthetic_image.dart';

/// State of one queued payload object (synthetic image or short text message) in the
/// spacecraft-to-ground ARQ transfer buffer (`L04 s40-s43`, `MIS-01..02`, `MIS-05`).
final class QueuedTransferObject {
  QueuedTransferObject({
    required this.objectId,
    required this.isImage,
    required this.originalBytes,
    required this.expectedSha256Hex,
    required this.chunkSizeBytes,
    required this.enqueuedUtc,
    this.imageRecord,
  })  : totalChunks = originalBytes.isEmpty
            ? 0
            : (originalBytes.length + chunkSizeBytes - 1) ~/ chunkSizeBytes,
        _receivedMask = List<bool>.filled(
          originalBytes.isEmpty
              ? 0
              : (originalBytes.length + chunkSizeBytes - 1) ~/ chunkSizeBytes,
          false,
        ),
        _reassemblyBuf = Uint8List(originalBytes.length);

  final String objectId;
  final bool isImage;
  final Uint8List originalBytes;
  final String expectedSha256Hex;
  final int chunkSizeBytes;
  final DateTime enqueuedUtc;
  final ImageRecord? imageRecord;
  final int totalChunks;

  final List<bool> _receivedMask;
  final Uint8List _reassemblyBuf;

  int _uniqueChunksReceived = 0;
  int _uniqueBytesReceived = 0;
  int _duplicatePacketsIgnored = 0;
  int _corruptedPacketsRejected = 0;
  DateTime? firstTransferUtc;
  DateTime? deliveredUtc;
  final Set<int> passNumbersUsed = <int>{};
  bool deliveryAcked = false;
  bool digestVerified = false;
  String? reconstructedSha256Hex;

  int get totalBytes => originalBytes.length;
  int get uniqueChunksReceived => _uniqueChunksReceived;
  int get uniqueBytesReceived => _uniqueBytesReceived;
  int get duplicatePacketsIgnored => _duplicatePacketsIgnored;
  int get corruptedPacketsRejected => _corruptedPacketsRejected;
  bool get allChunksReceived =>
      totalChunks == 0 || _uniqueChunksReceived == totalChunks;

  double get progressPercent =>
      totalBytes == 0 ? 100.0 : (_uniqueBytesReceived / totalBytes) * 100.0;

  int chunkLength(int chunkIndex) {
    final start = chunkIndex * chunkSizeBytes;
    if (start >= totalBytes) return 0;
    return math.min(chunkSizeBytes, totalBytes - start);
  }

  /// First contiguous missing chunk index, or `null` if all chunks received.
  int? get firstMissingChunkIndex {
    for (var i = 0; i < totalChunks; i++) {
      if (!_receivedMask[i]) return i;
    }
    return null;
  }

  /// Byte offset of first missing byte (`firstMissingChunkIndex * chunkSizeBytes`).
  int? get firstMissingByteOffset {
    final idx = firstMissingChunkIndex;
    return idx == null ? null : idx * chunkSizeBytes;
  }

  /// Up to [maxCount] missing chunk indices for ARQ retransmission request over uplink.
  List<int> missingChunkIndices({int maxCount = 64}) {
    final missing = <int>[];
    for (var i = 0; i < totalChunks && missing.length < maxCount; i++) {
      if (!_receivedMask[i]) missing.add(i);
    }
    return missing;
  }

  /// Slices canonical bytes for [chunkIndex] from onboard storage.
  Uint8List sliceSourceChunk(int chunkIndex) {
    final start = chunkIndex * chunkSizeBytes;
    final len = chunkLength(chunkIndex);
    return Uint8List.sublistView(originalBytes, start, start + len);
  }

  /// Delivers one chunk `[chunkIndex]` with [chunkBytes] to ground reassembly buffer.
  ///
  /// Ignores duplicates without double-crediting bytes. Returns `true` if newly
  /// accepted, `false` if duplicate or invalid.
  bool receiveChunk({
    required int chunkIndex,
    required Uint8List chunkBytes,
    DateTime? timestampUtc,
    int? passNumber,
  }) {
    if (chunkIndex < 0 || chunkIndex >= totalChunks) return false;
    final expectedLen = chunkLength(chunkIndex);
    if (chunkBytes.length != expectedLen) return false;

    if (timestampUtc != null) {
      firstTransferUtc ??= timestampUtc;
    }
    if (passNumber != null) {
      passNumbersUsed.add(passNumber);
    }

    if (_receivedMask[chunkIndex]) {
      _duplicatePacketsIgnored++;
      return false; // never double-credit duplicate chunk
    }

    final start = chunkIndex * chunkSizeBytes;
    _reassemblyBuf.setRange(start, start + expectedLen, chunkBytes);
    _receivedMask[chunkIndex] = true;
    _uniqueChunksReceived++;
    _uniqueBytesReceived += expectedLen;
    return true;
  }

  /// Attempts in-order completion: checks exact byte count AND SHA-256 integrity
  /// before issuing delivery ACK (`MIS-05`, `D04-D`).
  bool verifyAndAckDelivery({DateTime? ackUtc}) {
    if (!allChunksReceived) return false;
    if (_uniqueBytesReceived != totalBytes ||
        _reassemblyBuf.length != totalBytes) {
      digestVerified = false;
      deliveryAcked = false;
      return false;
    }
    final actualDigest = SyntheticImageGenerator.computeSha256Hex(_reassemblyBuf);
    reconstructedSha256Hex = actualDigest;
    if (actualDigest != expectedSha256Hex) {
      _corruptedPacketsRejected++;
      digestVerified = false;
      deliveryAcked = false;
      return false;
    }
    digestVerified = true;
    deliveryAcked = true;
    deliveredUtc ??= ackUtc;
    return true;
  }

  /// Unmodifiable copy of reconstructed ground bytes (valid after `digestVerified`).
  Uint8List get reconstructedBytes => Uint8List.fromList(_reassemblyBuf);
}

/// Manages queued images/messages, onboard reserved storage, stream-rate byte
/// credits across interrupted contacts, missing-offset tracking, and delivery ACKs.
final class SpacecraftDataQueue {
  SpacecraftDataQueue({
    this.storageCapacityBytes = 16000000, // 16 MB SDRAM (XCAM C3D default)
    this.chunkSizeBytes = PacketProtocol.dataBytes, // 64 B
  });

  final int storageCapacityBytes;
  final int chunkSizeBytes;

  final List<QueuedTransferObject> _queue = <QueuedTransferObject>[];
  double _fractionalByteCredit = 0.0;
  int _totalDownlinkedBytes = 0;

  List<QueuedTransferObject> get objects =>
      List<QueuedTransferObject>.unmodifiable(_queue);

  List<QueuedTransferObject> get undeliveredObjects =>
      _queue.where((o) => !o.deliveryAcked).toList(growable: false);

  List<QueuedTransferObject> get deliveredImages =>
      _queue.where((o) => o.isImage && o.deliveryAcked).toList(growable: false);

  int get queuedAndUnackedBytes => _queue
      .where((o) => !o.deliveryAcked)
      .fold<int>(0, (s, o) => s + o.totalBytes);

  int get reservedOnboardBytes => queuedAndUnackedBytes;
  int get freeStorageBytes =>
      math.max(0, storageCapacityBytes - reservedOnboardBytes);

  int get totalBytesGenerated =>
      _queue.fold<int>(0, (s, o) => s + o.totalBytes);

  int get totalUniqueBytesReceivedOnGround =>
      _queue.fold<int>(0, (s, o) => s + o.uniqueBytesReceived);

  int get totalDownlinkedBytes => _totalDownlinkedBytes;

  int get totalDuplicatePacketsIgnored =>
      _queue.fold<int>(0, (s, o) => s + o.duplicatePacketsIgnored);

  bool canReserveBytes(int neededBytes) => freeStorageBytes >= neededBytes;

  QueuedTransferObject? enqueueImage({
    required ImageRecord record,
    required Uint8List bytes,
    required DateTime timestampUtc,
  }) {
    if (!canReserveBytes(bytes.length)) return null;
    final obj = QueuedTransferObject(
      objectId: record.imageId,
      isImage: true,
      originalBytes: bytes,
      expectedSha256Hex: record.sha256Hex,
      chunkSizeBytes: chunkSizeBytes,
      enqueuedUtc: timestampUtc,
      imageRecord: record,
    );
    _queue.add(obj);
    return obj;
  }

  QueuedTransferObject enqueueMessage({
    required String messageId,
    required Uint8List bytes,
    required DateTime timestampUtc,
  }) {
    final obj = QueuedTransferObject(
      objectId: messageId,
      isImage: false,
      originalBytes: bytes,
      expectedSha256Hex: SyntheticImageGenerator.computeSha256Hex(bytes),
      chunkSizeBytes: chunkSizeBytes,
      enqueuedUtc: timestampUtc,
    );
    _queue.add(obj);
    return obj;
  }

  /// Advances ground downlink over [dtSeconds] at payload [effectiveBitrateBps].
  ///
  /// When [linkUsable] is false or queue is empty, transfer pauses cleanly
  /// without resetting existing chunk progress. Returns new unique bytes moved.
  ({
    int bytesTransferredThisStep,
    int chunksTransferredThisStep,
    List<QueuedTransferObject> newlyDelivered,
  }) stepDownlink({
    required bool linkUsable,
    required double effectiveBitrateBps,
    required double dtSeconds,
    required DateTime timestampUtc,
    int? passNumber,
  }) {
    if (!linkUsable || effectiveBitrateBps <= 0.0 || dtSeconds <= 0.0) {
      return (
        bytesTransferredThisStep: 0,
        chunksTransferredThisStep: 0,
        newlyDelivered: const <QueuedTransferObject>[],
      );
    }

    final pending = undeliveredObjects;
    if (pending.isEmpty) {
      _fractionalByteCredit = 0.0;
      return (
        bytesTransferredThisStep: 0,
        chunksTransferredThisStep: 0,
        newlyDelivered: const <QueuedTransferObject>[],
      );
    }

    _fractionalByteCredit += (effectiveBitrateBps * dtSeconds) / 8.0;
    var chunksMoved = 0;
    var bytesMoved = 0;
    final deliveredNow = <QueuedTransferObject>[];

    while (_fractionalByteCredit >= chunkSizeBytes - 1e-9) {
      final activeList = undeliveredObjects;
      if (activeList.isEmpty) {
        _fractionalByteCredit = 0.0;
        break;
      }
      final targetObj = activeList.first;
      final missingIdx = targetObj.firstMissingChunkIndex;
      if (missingIdx == null) {
        if (targetObj.verifyAndAckDelivery(ackUtc: timestampUtc)) {
          deliveredNow.add(targetObj);
        }
        continue;
      }

      final cLen = targetObj.chunkLength(missingIdx);
      if (_fractionalByteCredit + 1e-9 < cLen) break;

      final payload = targetObj.sliceSourceChunk(missingIdx);
      final ok = targetObj.receiveChunk(
        chunkIndex: missingIdx,
        chunkBytes: payload,
        timestampUtc: timestampUtc,
        passNumber: passNumber,
      );
      if (ok) {
        _fractionalByteCredit = math.max(0.0, _fractionalByteCredit - cLen);
        bytesMoved += cLen;
        chunksMoved++;
        _totalDownlinkedBytes += cLen;
        if (targetObj.allChunksReceived &&
            targetObj.verifyAndAckDelivery(ackUtc: timestampUtc)) {
          deliveredNow.add(targetObj);
        }
      } else {
        break;
      }
    }

    return (
      bytesTransferredThisStep: bytesMoved,
      chunksTransferredThisStep: chunksMoved,
      newlyDelivered: deliveredNow,
    );
  }
}

/// Evaluates an idealized stream pass transfer (used by `MIS-01` byte balance check).
final class StreamPassScheduleResult {
  const StreamPassScheduleResult({
    required this.bytesPerPass,
    required this.lastPassActiveDurationSeconds,
    required this.totalTransferredBytes,
  });

  final List<double> bytesPerPass;
  final double lastPassActiveDurationSeconds;
  final double totalTransferredBytes;

  static StreamPassScheduleResult simulate({
    required double totalBytes,
    required double effectiveBitrateBps,
    required List<double> passDurationsSeconds,
  }) {
    final byteRateBps = effectiveBitrateBps / 8.0;
    var remaining = totalBytes;
    final perPass = <double>[];
    var lastActiveS = 0.0;

    for (final durS in passDurationsSeconds) {
      if (remaining <= 0.0) {
        perPass.add(0.0);
        continue;
      }
      final capB = byteRateBps * durS;
      final sent = math.min(remaining, capB);
      perPass.add(sent);
      lastActiveS = byteRateBps > 0.0 ? sent / byteRateBps : 0.0;
      remaining -= sent;
    }

    return StreamPassScheduleResult(
      bytesPerPass: perPass,
      lastPassActiveDurationSeconds: lastActiveS,
      totalTransferredBytes: totalBytes - remaining,
    );
  }
}
