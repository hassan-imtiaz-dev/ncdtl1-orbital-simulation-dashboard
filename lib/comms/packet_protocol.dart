import 'dart:typed_data';

/// TT&C packet & ARQ protocol parameters (`L04 s33-s43`, `RF-09`, `MIS-01..02`).
abstract final class PacketProtocol {
  static const int headerBytes = 8; // (V)
  static const int dataBytes = 64; // (V)
  static const int crcBytes = 2; // (V)
  static const int totalPacketBytes = headerBytes + dataBytes + crcBytes; // 74 B
  static const double overallThroughputEfficiency = 0.75; // (A; already includes packet overhead)

  /// Packet serialization duration `74 * 8 / bitrateBps` (`RF-09`: 0.06167 s at 9600 bps).
  static double packetDurationSeconds(int bitrateBps) {
    if (bitrateBps <= 0) throw ArgumentError('Bitrate must be > 0.');
    return (totalPacketBytes * 8) / bitrateBps;
  }

  /// Frame efficiency `64 / 74 * 100 = 86.49 %` (`RF-09`).
  static double packetEfficiencyPercent() =>
      (dataBytes / totalPacketBytes) * 100.0;

  /// Effective useful payload throughput `bitrate * 0.75 / 8` [B/s] (never double-multiplies by 64/74).
  static double effectivePayloadBytesPerSecond({
    int bitrateBps = 9600,
    double efficiency = overallThroughputEfficiency,
  }) =>
      (bitrateBps * efficiency) / 8.0;

  /// Standard CRC-16/CCITT (0x1021) over header + payload bytes.
  static int crc16Ccitt(List<int> bytes) {
    var crc = 0xFFFF;
    for (final b in bytes) {
      crc ^= (b & 0xFF) << 8;
      for (var i = 0; i < 8; i++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }
    return crc;
  }

  static Uint8List encodePacket({
    required int packetType,
    required int seqNum,
    required int offsetOrChunkIndex,
    required List<int> payload,
  }) {
    final len = payload.length.clamp(0, dataBytes);
    final frame = Uint8List(totalPacketBytes);
    frame[0] = packetType & 0xFF;
    frame[1] = (seqNum >> 8) & 0xFF;
    frame[2] = seqNum & 0xFF;
    frame[3] = (offsetOrChunkIndex >> 24) & 0xFF;
    frame[4] = (offsetOrChunkIndex >> 16) & 0xFF;
    frame[5] = (offsetOrChunkIndex >> 8) & 0xFF;
    frame[6] = offsetOrChunkIndex & 0xFF;
    frame[7] = len & 0xFF;
    for (var i = 0; i < len; i++) {
      frame[headerBytes + i] = payload[i] & 0xFF;
    }
    final crc = crc16Ccitt(frame.sublist(0, headerBytes + dataBytes));
    frame[totalPacketBytes - 2] = (crc >> 8) & 0xFF;
    frame[totalPacketBytes - 1] = crc & 0xFF;
    return frame;
  }

  static bool verifyPacketCrc(Uint8List frame) {
    if (frame.length != totalPacketBytes) return false;
    final expected = crc16Ccitt(frame.sublist(0, headerBytes + dataBytes));
    final actual =
        ((frame[totalPacketBytes - 2] & 0xFF) << 8) |
        (frame[totalPacketBytes - 1] & 0xFF);
    return expected == actual;
  }
}

/// Telecommand execution pipeline separating Link ACK/NACK from Execution Status (`D04-B`).
final class TelecommandTransaction {
  const TelecommandTransaction({
    required this.commandId,
    required this.opcode,
    required this.uplinkTimestampUtc,
    required this.groundChecksPassed,
    required this.crcIntegrityPassed,
    required this.modeAndSafetyPassed,
    required this.linkAck,
    required this.executionStatus,
    required this.reason,
  });

  final String commandId;
  final String opcode;
  final DateTime uplinkTimestampUtc;
  final bool groundChecksPassed;
  final bool crcIntegrityPassed;
  final bool modeAndSafetyPassed;
  final bool linkAck; // Packet accepted by RF + CRC gate
  final String executionStatus; // EXECUTED / REJECTED_SAFETY / NACK_CRC / BLOCKED_LINK
  final String reason;

  static TelecommandTransaction evaluate({
    required String commandId,
    required String opcode,
    required DateTime timestampUtc,
    required bool uplinkAllowed,
    required String? uplinkBlockReason,
    required Uint8List packetBytes,
    required bool modeAndSafetyPassed,
    required String safetyReason,
  }) {
    if (!uplinkAllowed) {
      return TelecommandTransaction(
        commandId: commandId,
        opcode: opcode,
        uplinkTimestampUtc: timestampUtc,
        groundChecksPassed: false,
        crcIntegrityPassed: false,
        modeAndSafetyPassed: modeAndSafetyPassed,
        linkAck: false,
        executionStatus: 'BLOCKED_LINK',
        reason: uplinkBlockReason ?? 'Uplink gate closed',
      );
    }

    final crcOk = PacketProtocol.verifyPacketCrc(packetBytes);
    if (!crcOk) {
      return TelecommandTransaction(
        commandId: commandId,
        opcode: opcode,
        uplinkTimestampUtc: timestampUtc,
        groundChecksPassed: true,
        crcIntegrityPassed: false,
        modeAndSafetyPassed: modeAndSafetyPassed,
        linkAck: false,
        executionStatus: 'NACK_CRC',
        reason: 'Packet failed CRC-16 integrity check',
      );
    }

    if (!modeAndSafetyPassed) {
      return TelecommandTransaction(
        commandId: commandId,
        opcode: opcode,
        uplinkTimestampUtc: timestampUtc,
        groundChecksPassed: true,
        crcIntegrityPassed: true,
        modeAndSafetyPassed: false,
        linkAck: true, // Packet received intact on board, but rejected by OBSW safety guard
        executionStatus: 'REJECTED_SAFETY',
        reason: safetyReason,
      );
    }

    return TelecommandTransaction(
      commandId: commandId,
      opcode: opcode,
      uplinkTimestampUtc: timestampUtc,
      groundChecksPassed: true,
      crcIntegrityPassed: true,
      modeAndSafetyPassed: true,
      linkAck: true,
      executionStatus: 'EXECUTED',
      reason: safetyReason,
    );
  }
}
