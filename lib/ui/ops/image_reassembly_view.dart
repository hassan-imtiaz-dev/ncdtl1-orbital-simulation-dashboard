import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_models.dart';

/// Displays captured synthetic frame metadata, 64 B chunk reassembly grid,
/// original vs reconstructed raw-byte raster preview, and SHA-256 verification.
class ImageReassemblyView extends StatelessWidget {
  const ImageReassemblyView({
    super.key,
    required this.result,
  });

  final MissionOpsResult result;

  @override
  Widget build(BuildContext context) {
    final genCount = result.imagesGenerated.length;
    final delivCount = result.deliveredImages.length;
    final firstGen = genCount > 0 ? result.imagesGenerated.first : null;
    final firstDeliv = delivCount > 0 ? result.deliveredImages.first : null;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Synthetic Optical Frame & ARQ Byte Reassembly',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFF8FAFC),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: firstDeliv?.digestMatches == true
                      ? const Color(0xFF065F46)
                      : const Color(0xFF7F1D1D),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  firstDeliv == null
                      ? 'NO DELIVERED IMAGE (BLOCKED / EMPTY)'
                      : firstDeliv.digestMatches
                          ? 'SHA-256 VERIFIED ($delivCount DELIVERED)'
                          : 'SHA-256 MISMATCH',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: firstDeliv?.digestMatches == true
                        ? const Color(0xFF34D399)
                        : const Color(0xFFFCA5A5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Label: ${firstGen?.syntheticLabel ?? "SYNTHETIC (no cloud/terrain/radiometry model; uncompressed 8-bit raw)"}',
            style: const TextStyle(fontSize: 10, color: Color(0xFFF59E0B)),
          ),
          const SizedBox(height: 8),
          if (firstGen == null)
            const Text(
              'No synthetic image has been captured under the current settings.',
              style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final sideBySide = constraints.maxWidth >= 680;
                final previewCards = [
                  _frameBox(
                    title: 'Original Onboard Frame (${firstGen.imageId})',
                    subtitle:
                        'Captured ${firstGen.captureUtc.toIso8601String()} • '
                        '${firstGen.widthPx}x${firstGen.heightPx} (${firstGen.sizeBytes} B, ${(firstGen.sizeBytes / 64).ceil()} chunks)',
                    sha: firstGen.sha256Hex,
                    bytes: result.firstOriginalBytes,
                    widthPx: firstGen.widthPx,
                    heightPx: firstGen.heightPx,
                    accent: const Color(0xFF38BDF8),
                  ),
                  _frameBox(
                    title: firstDeliv != null
                        ? 'Reconstructed Ground Frame (${firstDeliv.imageRecord.imageId})'
                        : 'Reconstructed Ground Frame (BLOCKED / IN QUEUE)',
                    subtitle: firstDeliv != null
                        ? 'Delivered ${firstDeliv.deliveryUtc.toIso8601String()} • Passes ${firstDeliv.passesUsed}'
                        : 'Delivered 0 / ${firstGen.sizeBytes} B (${result.bandEvidence.notes.join("; ")})',
                    sha: firstDeliv?.reconstructedSha256Hex ?? 'PENDING / BLOCKED',
                    bytes: firstDeliv?.reconstructedBytes,
                    widthPx: firstGen.widthPx,
                    heightPx: firstGen.heightPx,
                    accent: firstDeliv?.digestMatches == true
                        ? const Color(0xFF22C55E)
                        : const Color(0xFFF43F5E),
                  ),
                ];

                if (sideBySide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: previewCards[0]),
                      const SizedBox(width: 10),
                      Expanded(child: previewCards[1]),
                    ],
                  );
                }
                return Column(
                  children: [
                    previewCards[0],
                    const SizedBox(height: 8),
                    previewCards[1],
                  ],
                );
              },
            ),
          if (delivCount > 0) ...[
            const SizedBox(height: 10),
            Text(
              'Delivered Images Queue Summary ($delivCount verified / $genCount captured):',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFFE2E8F0),
              ),
            ),
            const SizedBox(height: 4),
            ...result.deliveredImages.take(5).map(
                  (d) => Text(
                    '• ${d.imageRecord.imageId}: ${d.uniqueBytesDelivered} B (${d.totalChunks} chunks) '
                    '| passes ${d.passesUsed} | delivered ${d.deliveryUtc.toIso8601String()} | '
                    'SHA256 match=${d.digestMatches}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }

  Widget _frameBox({
    required String title,
    required String subtitle,
    required String sha,
    required Uint8List? bytes,
    required int widthPx,
    required int heightPx,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF050A14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 10, color: Color(0xFFCBD5E1)),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 90,
            width: double.infinity,
            child: bytes == null
                ? const Center(
                    child: Text(
                      'No bytes delivered to ground yet',
                      style: TextStyle(fontSize: 10, color: Color(0xFFF43F5E)),
                    ),
                  )
                : CustomPaint(
                    painter: _RawRasterPreviewPainter(
                      bytes: bytes,
                      widthPx: widthPx,
                      heightPx: heightPx,
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          Text(
            'SHA-256: $sha',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 9,
              color: Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }
}

class _RawRasterPreviewPainter extends CustomPainter {
  const _RawRasterPreviewPainter({
    required this.bytes,
    required this.widthPx,
    required this.heightPx,
  });

  final Uint8List bytes;
  final int widthPx;
  final int heightPx;

  @override
  void paint(Canvas canvas, Size size) {
    const cols = 64;
    const rows = 48;
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final paint = Paint();

    for (var r = 0; r < rows; r++) {
      final sy = (r * heightPx) ~/ rows;
      for (var c = 0; c < cols; c++) {
        final sx = (c * widthPx) ~/ cols;
        final idx = sy * widthPx + sx;
        final v = idx < bytes.length ? bytes[idx] : 0;
        paint.color = Color.fromARGB(255, v, (v * 0.9 + 20).clamp(0, 255).toInt(), (v * 0.7 + 40).clamp(0, 255).toInt());
        canvas.drawRect(
          Rect.fromLTWH(c * cellW, r * cellH, math.max(1.0, cellW + 0.5), math.max(1.0, cellH + 0.5)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RawRasterPreviewPainter old) => old.bytes != bytes;
}
