import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_models.dart';

/// Interactive 2D map showing the Natural Earth Pakistan POV boundary, the 1.0 deg
/// target grid coloured by per-target maximum imaging revisit gap, explicitly
/// flagged unobserved targets, and IST-GS-01.
class PakistanGapMapWidget extends StatefulWidget {
  const PakistanGapMapWidget({
    super.key,
    required this.boundary,
    required this.baselineGaps,
    required this.bestGaps,
    required this.settings,
  });

  final PakistanBoundary boundary;
  final List<TargetGapPoint> baselineGaps;
  final List<TargetGapPoint> bestGaps;
  final OptimizerSettings settings;

  @override
  State<PakistanGapMapWidget> createState() => _PakistanGapMapWidgetState();
}

class _PakistanGapMapWidgetState extends State<PakistanGapMapWidget> {
  bool _showBest = true;
  TargetGapPoint? _selected;

  @override
  Widget build(BuildContext context) {
    final points = _showBest ? widget.bestGaps : widget.baselineGaps;
    final observedGaps = points
        .where((p) => p.observed)
        .map((p) => p.maxGapHr)
        .toList();
    final unobserved = points.where((p) => !p.observed).toList();
    final minHr = observedGaps.isEmpty
        ? 0.0
        : observedGaps.reduce(math.min);
    final maxHr = observedGaps.isEmpty
        ? 1.0
        : observedGaps.reduce(math.max);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.map_outlined, size: 16, color: Color(0xFF38BDF8)),
                  SizedBox(width: 6),
                  Text(
                    'Pakistan Optical Revisit Gap Map',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF8FAFC),
                    ),
                  ),
                ],
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('Best (REF-2037)'),
                  ),
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('Baseline (T01)'),
                  ),
                ],
                selected: <bool>{_showBest},
                onSelectionChanged: (s) => setState(() {
                  _showBest = s.first;
                  _selected = null;
                }),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStateProperty.all(
                    const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Dataset: ${widget.boundary.dataset} v${widget.boundary.version} (${points.length} targets, '
            '${unobserved.length} unobserved)',
            style: TextStyle(
              fontSize: 11,
              color: unobserved.isEmpty
                  ? const Color(0xFF94A3B8)
                  : const Color(0xFFF87171),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 310,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return GestureDetector(
                  onTapDown: (details) => _handleTap(
                    details.localPosition,
                    Size(constraints.maxWidth, constraints.maxHeight),
                    points,
                  ),
                  child: CustomPaint(
                    size: Size(constraints.maxWidth, constraints.maxHeight),
                    painter: _PakistanMapPainter(
                      boundary: widget.boundary,
                      points: points,
                      minHr: minHr,
                      maxHr: maxHr,
                      selectedId: _selected?.targetId,
                      stationLatDeg: widget.settings.stationLatDeg,
                      stationLonDeg: widget.settings.stationLonDeg,
                      stationLabel: MissionConstants.defaultStationId,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '${minHr.toStringAsFixed(1)} hr',
                style: const TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  color: Color(0xFF2DD4BF),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF14B8A6),
                        Color(0xFFF59E0B),
                        Color(0xFFEF4444),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${maxHr.toStringAsFixed(1)} hr',
                style: const TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  color: Color(0xFFEF4444),
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                '× Unobserved  ▲ IST-GS-01',
                style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
          if (_selected != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF020617),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: Text(
                'Selected ${_selected!.targetId} • Lat ${_selected!.latDeg.toStringAsFixed(2)}°N, '
                'Lon ${_selected!.lonDeg.toStringAsFixed(2)}°E • '
                'Max gap: ${_selected!.maxGapHr.toStringAsFixed(2)} hr (${_selected!.maxGapS.toStringAsFixed(0)} s) • '
                'Opportunities: ${_selected!.opportunities} • '
                '${_selected!.observed ? "OBSERVED" : "UNOBSERVED"}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: Color(0xFFE2E8F0),
                ),
              ),
            ),
          ],
          if (unobserved.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Unobserved targets flagged: ${unobserved.map((u) => u.targetId).join(', ')}',
              style: const TextStyle(fontSize: 11, color: Color(0xFFF87171)),
            ),
          ],
        ],
      ),
    );
  }

  void _handleTap(
    Offset pos,
    Size size,
    List<TargetGapPoint> points,
  ) {
    final proj = _MapProjection.fromData(
      size: size,
      boundary: widget.boundary,
      points: points,
    );
    TargetGapPoint? closest;
    var bestDist2 = 400.0; // 20 px radius
    for (final p in points) {
      final pt = proj.toCanvas(p.latDeg, p.lonDeg);
      final d2 = (pt - pos).distanceSquared;
      if (d2 < bestDist2) {
        bestDist2 = d2;
        closest = p;
      }
    }
    setState(() => _selected = closest);
  }
}

class _MapProjection {
  const _MapProjection({
    required this.minLat,
    required this.maxLat,
    required this.minLon,
    required this.maxLon,
    required this.scale,
    required this.originX,
    required this.originY,
  });

  final double minLat;
  final double maxLat;
  final double minLon;
  final double maxLon;
  final double scale;
  final double originX;
  final double originY;

  static _MapProjection fromData({
    required Size size,
    required PakistanBoundary boundary,
    required List<TargetGapPoint> points,
  }) {
    var minLat = 23.0;
    var maxLat = 37.5;
    var minLon = 60.5;
    var maxLon = 78.5;

    for (final ring in boundary.rings) {
      for (final (lat, lon) in ring) {
        if (lat < minLat) minLat = lat;
        if (lat > maxLat) maxLat = lat;
        if (lon < minLon) minLon = lon;
        if (lon > maxLon) maxLon = lon;
      }
    }
    for (final p in points) {
      if (p.latDeg < minLat) minLat = p.latDeg;
      if (p.latDeg > maxLat) maxLat = p.latDeg;
      if (p.lonDeg < minLon) minLon = p.lonDeg;
      if (p.lonDeg > maxLon) maxLon = p.lonDeg;
    }

    minLat -= 0.8;
    maxLat += 0.8;
    minLon -= 1.0;
    maxLon += 1.0;

    final midLatRad = ((minLat + maxLat) * 0.5) * math.pi / 180.0;
    final lonScale = math.cos(midLatRad);
    final dataW = (maxLon - minLon) * lonScale;
    final dataH = maxLat - minLat;

    const pad = 26.0;
    final availW = math.max(10.0, size.width - pad * 2);
    final availH = math.max(10.0, size.height - pad * 2);
    final scale = math.min(availW / dataW, availH / dataH);

    final drawnW = dataW * scale;
    final drawnH = dataH * scale;
    final originX = (size.width - drawnW) * 0.5;
    final originY = (size.height - drawnH) * 0.5;

    return _MapProjection(
      minLat: minLat,
      maxLat: maxLat,
      minLon: minLon,
      maxLon: maxLon,
      scale: scale,
      originX: originX,
      originY: originY,
    );
  }

  Offset toCanvas(double latDeg, double lonDeg) {
    final midLatRad = ((minLat + maxLat) * 0.5) * math.pi / 180.0;
    final lonScale = math.cos(midLatRad);
    final x = originX + (lonDeg - minLon) * lonScale * scale;
    final y = originY + (maxLat - latDeg) * scale;
    return Offset(x, y);
  }
}

class _PakistanMapPainter extends CustomPainter {
  const _PakistanMapPainter({
    required this.boundary,
    required this.points,
    required this.minHr,
    required this.maxHr,
    required this.selectedId,
    required this.stationLatDeg,
    required this.stationLonDeg,
    required this.stationLabel,
  });

  final PakistanBoundary boundary;
  final List<TargetGapPoint> points;
  final double minHr;
  final double maxHr;
  final String? selectedId;
  final double stationLatDeg;
  final double stationLonDeg;
  final String stationLabel;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF020617),
    );

    final proj = _MapProjection.fromData(
      size: size,
      boundary: boundary,
      points: points,
    );

    // Subtle lat/lon graticule every 4 deg
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 0.8;
    for (var lat = 24.0; lat <= 36.0; lat += 4.0) {
      final a = proj.toCanvas(lat, proj.minLon);
      final b = proj.toCanvas(lat, proj.maxLon);
      canvas.drawLine(a, b, gridPaint);
      _drawLabel(
        canvas,
        '${lat.toInt()}°N',
        Offset(4, a.dy - 6),
        const Color(0xFF64748B),
      );
    }
    for (var lon = 62.0; lon <= 78.0; lon += 4.0) {
      final a = proj.toCanvas(proj.minLat, lon);
      final b = proj.toCanvas(proj.maxLat, lon);
      canvas.drawLine(a, b, gridPaint);
      _drawLabel(
        canvas,
        '${lon.toInt()}°E',
        Offset(a.dx - 10, size.height - 14),
        const Color(0xFF64748B),
      );
    }

    // Natural Earth Pakistan boundary polygon
    final fillPaint = Paint()
      ..color = const Color(0xFF0B1F33)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    for (final ring in boundary.rings) {
      if (ring.isEmpty) continue;
      final path = Path();
      for (var i = 0; i < ring.length; i++) {
        final (lat, lon) = ring[i];
        final p = proj.toCanvas(lat, lon);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, strokePaint);
    }

    // Target grid markers coloured by per-target max gap
    final span = math.max(1e-6, maxHr - minHr);
    for (final pt in points) {
      final c = proj.toCanvas(pt.latDeg, pt.lonDeg);
      final isSelected = pt.targetId == selectedId;
      if (!pt.observed) {
        final xPaint = Paint()
          ..color = const Color(0xFFEF4444)
          ..strokeWidth = 2.0;
        canvas.drawCircle(
          c,
          6.0,
          Paint()
            ..color = const Color(0xFFEF4444)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
        canvas.drawLine(c + const Offset(-4, -4), c + const Offset(4, 4), xPaint);
        canvas.drawLine(c + const Offset(-4, 4), c + const Offset(4, -4), xPaint);
      } else {
        final t = ((pt.maxGapHr - minHr) / span).clamp(0.0, 1.0);
        final color = _gapColor(t);
        canvas.drawCircle(c, isSelected ? 6.5 : 4.6, Paint()..color = color);
        canvas.drawCircle(
          c,
          isSelected ? 7.5 : 4.6,
          Paint()
            ..color = isSelected ? Colors.white : const Color(0xFF0F172A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = isSelected ? 1.8 : 0.8,
        );
      }
    }

    // IST-GS-01 station triangle
    final gs = proj.toCanvas(stationLatDeg, stationLonDeg);
    final tri = Path()
      ..moveTo(gs.dx, gs.dy - 7)
      ..lineTo(gs.dx - 6, gs.dy + 5)
      ..lineTo(gs.dx + 6, gs.dy + 5)
      ..close();
    canvas.drawPath(tri, Paint()..color = const Color(0xFF22D3EE));
    canvas.drawPath(
      tri,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    _drawLabel(
      canvas,
      stationLabel,
      gs + const Offset(8, -6),
      const Color(0xFFE2E8F0),
    );
  }

  Color _gapColor(double t) {
    if (t < 0.5) {
      return Color.lerp(
        const Color(0xFF14B8A6),
        const Color(0xFFF59E0B),
        t * 2.0,
      )!;
    }
    return Color.lerp(
      const Color(0xFFF59E0B),
      const Color(0xFFEF4444),
      (t - 0.5) * 2.0,
    )!;
  }

  void _drawLabel(Canvas canvas, String text, Offset pos, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 9, fontFamily: 'monospace', color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _PakistanMapPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.selectedId != selectedId ||
        oldDelegate.boundary != boundary;
  }
}
