import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:orbital_simulation_dashboard/payload/camera_profile.dart';

/// Metadata record for one completed synthetic image frame (`L04 s4-s12`).
final class ImageRecord {
  const ImageRecord({
    required this.imageId,
    required this.targetId,
    required this.targetName,
    required this.captureUtc,
    required this.widthPx,
    required this.heightPx,
    required this.sizeBytes,
    required this.sha256Hex,
    required this.gsdM,
    required this.offNadirDeg,
    required this.boresightErrorDeg,
    required this.syntheticLabel,
  });

  final String imageId;
  final String targetId;
  final String targetName;
  final DateTime captureUtc;
  final int widthPx;
  final int heightPx;
  final int sizeBytes;
  final String sha256Hex;
  final double gsdM;
  final double offNadirDeg;
  final double boresightErrorDeg;
  final String syntheticLabel;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'image_id': imageId,
        'target_id': targetId,
        'target_name': targetName,
        'capture_utc': captureUtc.toUtc().toIso8601String(),
        'width_px': widthPx,
        'height_px': heightPx,
        'size_bytes': sizeBytes,
        'sha256': sha256Hex,
        'gsd_m': gsdM,
        'off_nadir_deg': offNadirDeg,
        'boresight_error_deg': boresightErrorDeg,
        'synthetic': true,
        'synthetic_label': syntheticLabel,
      };
}

/// Deterministic uncompressed byte-array synthetic image builder + SHA-256 (`D04-A`).
///
/// Explicitly labelled synthetic (no cloud cover, terrain DEM, or radiometry model).
abstract final class SyntheticImageGenerator {
  static const String defaultSyntheticLabel =
      'SYNTHETIC (no cloud/terrain/radiometry model; uncompressed 8-bit raw)';

  static String computeSha256Hex(Uint8List bytes) =>
      crypto.sha256.convert(bytes).toString();

  /// Builds a deterministic `width x height x bytesPerPixel` raw byte frame
  /// (e.g., `1280 x 1024 x 1 B = 1,310,720 B` for XCAM C3D) embedding a
  /// synthetic Pakistan target swath pattern + UTC header stamp in row 0.
  static ({Uint8List bytes, String sha256Hex}) generateRawFrame({
    CameraProfile profile = CameraProfile.xcamC3d,
    required String imageId,
    required String targetId,
    required DateTime captureUtc,
    double targetLatDeg = 33.6844,
    double targetLonDeg = 73.0479,
  }) {
    final w = profile.pixelsX;
    final h = profile.pixelsY;
    final bpp = profile.bytesPerPixel;
    final total = w * h * bpp;
    final data = Uint8List(total);

    final seedHash = crypto.sha256
        .convert(
          utf8.encode(
            '$imageId|$targetId|${captureUtc.toUtc().toIso8601String()}|$targetLatDeg|$targetLonDeg',
          ),
        )
        .bytes;

    final phaseX = seedHash[0] / 255.0 * 6.283185;
    final phaseY = seedHash[1] / 255.0 * 6.283185;
    final cx = w ~/ 2;
    final cy = h ~/ 2;

    for (var y = 0; y < h; y++) {
      final rowOff = y * w * bpp;
      final dy = y - cy;
      final bandY = ((y * 3 + seedHash[2]) & 0xFF);
      for (var x = 0; x < w; x++) {
        final dx = x - cx;
        final isCrosshair =
            (dx.abs() <= 1 && dy.abs() <= 24) || (dy.abs() <= 1 && dx.abs() <= 24);
        final val = isCrosshair
            ? 250
            : ((((x + bandY) ^ ((x * 5 + y * 3 + (phaseX * 16).round() + (phaseY * 16).round()))) &
                    0x7F) +
                64);
        data[rowOff + x * bpp] = val;
        if (bpp > 1) {
          for (var b = 1; b < bpp; b++) {
            data[rowOff + x * bpp + b] = (val >> (b * 2)) & 0xFF;
          }
        }
      }
    }

    // Stamp ASCII provenance marker into the first bytes of row 0 deterministically
    final stamp = utf8.encode(
      'NCDTL-1|SYN|$imageId|$targetId|${captureUtc.toUtc().toIso8601String()}|',
    );
    final copyLen = stamp.length < w ? stamp.length : w;
    for (var i = 0; i < copyLen; i++) {
      data[i] = stamp[i];
    }

    return (bytes: data, sha256Hex: computeSha256Hex(data));
  }
}
