import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/orbit/eclipse/solar_ephemeris.dart';
import 'package:orbital_simulation_dashboard/ui/data/world_coastlines.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

/// Interactive 2D equirectangular world map showing:
/// - 24 h ground track (sunlit vs eclipse colored, antimeridian wrap-safe)
/// - Live day/night solar terminator
/// - Active ground station marker + IST-GS-01 reference marker
/// - Click-to-select custom target location
class WorldMap2DWidget extends ConsumerWidget {
  const WorldMap2DWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sim = ref.watch(simulationProvider).asData?.value;
    final instant = ref.watch(currentInstantProvider);
    final decimated = ref.watch(decimatedOrbitProvider);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF070B14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        children: [
          _buildHeader(context, sim?.config.station),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(11),
              ),
              child: sim == null || instant == null
                  ? const Center(child: CircularProgressIndicator())
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        return GestureDetector(
                          onTapUp: (details) {
                            final w = constraints.maxWidth;
                            final h = constraints.maxHeight;
                            if (w <= 0 || h <= 0) return;
                            final lon = (details.localPosition.dx / w) * 360.0 -
                                180.0;
                            final lat =
                                90.0 - (details.localPosition.dy / h) * 180.0;
                            final clampedLat = lat.clamp(-89.9, 89.9);
                            final clampedLon = lon.clamp(-180.0, 180.0);

                            final current = sim.config.station;
                            ref.read(simulationProvider.notifier).updateStation(
                                  current.copyWith(
                                    id: 'CUSTOM',
                                    name:
                                        'Custom (${clampedLat.toStringAsFixed(2)}°, ${clampedLon.toStringAsFixed(2)}°)',
                                    latitudeDeg: clampedLat,
                                    longitudeDeg: clampedLon,
                                    altitudeM: 0.0,
                                  ),
                                );
                          },
                          child: MouseRegion(
                            cursor: SystemMouseCursors.precise,
                            child: CustomPaint(
                              painter: _WorldMap2DPainter(
                                sim: sim,
                                currentSample: instant.sample,
                                isSunlit: instant.isSunlit,
                                groundTrack: decimated,
                              ),
                              size: Size.infinite,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, GroundStation? station) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
        border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
      ),
      child: Row(
        children: [
          const Icon(Icons.map_outlined, size: 16, color: Color(0xFF38BDF8)),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              '2D GROUND TRACK & TERMINATOR',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: Color(0xFFE2E8F0),
              ),
            ),
          ),
          if (station != null) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Click map • ${station.id}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WorldMap2DPainter extends CustomPainter {
  _WorldMap2DPainter({
    required this.sim,
    required this.currentSample,
    required this.isSunlit,
    required this.groundTrack,
  });

  final SimulationState sim;
  final PropagationSample currentSample;
  final bool isSunlit;
  final List<PropagationSample> groundTrack;

  @override
  void paint(Canvas canvas, Size size) {
    Offset toPx(double lat, double lon) => Offset(
          ((lon + 180.0) / 360.0) * size.width,
          ((90.0 - lat) / 180.0) * size.height,
        );

    // 1. Ocean background
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0A1424),
    );

    // 2. Day/Night Terminator shading
    final subsolar = SolarEphemeris.subsolarPoint(
      currentSample.epochUtc,
      eop: sim.config.eop,
    );
    _drawTerminator(canvas, size, subsolar, toPx);

    // 3. Lat/lon grid
    final gridPaint = Paint()
      ..color = const Color(0x2664748B)
      ..strokeWidth = 0.7;
    for (var lat = -60; lat <= 60; lat += 30) {
      final y = toPx(lat.toDouble(), 0.0).dy;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        lat == 0
            ? (Paint()
              ..color = const Color(0x4438BDF8)
              ..strokeWidth = 0.9)
            : gridPaint,
      );
    }
    for (var lon = -150; lon <= 150; lon += 30) {
      final x = toPx(0.0, lon.toDouble()).dx;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        lon == 0
            ? (Paint()
              ..color = const Color(0x4438BDF8)
              ..strokeWidth = 0.9)
            : gridPaint,
      );
    }

    // 4. Coastlines
    final coastPaint = Paint()
      ..color = const Color(0xFF34D399).withValues(alpha: 0.65)
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;
    for (final poly in WorldCoastlines.polylines) {
      final path = Path();
      for (var i = 0; i < poly.length; i++) {
        final pt = toPx(poly[i].$1, poly[i].$2);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          if ((poly[i].$2 - poly[i - 1].$2).abs() > 180.0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
      }
      canvas.drawPath(path, coastPaint);
    }

    // 5. 24h Ground track colored by sunlit vs eclipse
    _drawGroundTrack(canvas, toPx);

    // 6. Subsolar point marker
    final sunPx = toPx(subsolar.latitudeDeg, subsolar.longitudeDeg);
    canvas.drawCircle(
      sunPx,
      9.0,
      Paint()..color = const Color(0x33FACC15),
    );
    canvas.drawCircle(sunPx, 4.0, Paint()..color = const Color(0xFFFACC15));

    // 7. IST-GS-01 reference marker (if custom station selected) + active station
    if (sim.config.station.id != MissionConstants.defaultStationId) {
      final istPx = toPx(
        MissionConstants.defaultStationLatDeg,
        MissionConstants.defaultStationLonDeg,
      );
      canvas.drawCircle(
        istPx,
        3.5,
        Paint()..color = const Color(0xAA94A3B8),
      );
    }

    final st = sim.config.station;
    final stPx = toPx(st.latitudeDeg, st.longitudeDeg);
    canvas.drawCircle(
      stPx,
      9.0,
      Paint()
        ..color = const Color(0x55F43F5E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(stPx, 4.2, Paint()..color = const Color(0xFFF43F5E));
    _drawLabel(canvas, st.id, stPx + const Offset(6, -10), const Color(0xFFFDA4AF));

    // 8. Current NCDTL-1 satellite marker
    final satPx = toPx(currentSample.latitudeDeg, currentSample.longitudeDeg);
    final satColor =
        isSunlit ? const Color(0xFFFBBF24) : const Color(0xFF818CF8);
    canvas.drawCircle(
      satPx,
      10.0,
      Paint()..color = satColor.withValues(alpha: 0.28),
    );
    canvas.drawCircle(satPx, 5.0, Paint()..color = satColor);
    canvas.drawCircle(
      satPx,
      5.0,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    _drawLabel(
      canvas,
      MissionConstants.satelliteName,
      satPx + const Offset(7, -6),
      Colors.white,
    );
  }

  void _drawTerminator(
    Canvas canvas,
    Size size,
    GeodeticPoint subsolar,
    Offset Function(double lat, double lon) toPx,
  ) {
    final sunLat = subsolar.latitudeDeg * MissionConstants.degToRad;
    final sunLon = subsolar.longitudeDeg * MissionConstants.degToRad;
    final sx = math.cos(sunLat) * math.cos(sunLon);
    final sy = math.cos(sunLat) * math.sin(sunLon);
    final sz = math.sin(sunLat);

    final nightPaint = Paint()..color = const Color(0x7A020617);
    const latStep = 4.0;
    const lonStep = 4.0;
    final cellW = (lonStep / 360.0) * size.width + 0.6;
    final cellH = (latStep / 180.0) * size.height + 0.6;

    for (var lat = -90.0; lat < 90.0; lat += latStep) {
      final midLat = (lat + latStep * 0.5) * MissionConstants.degToRad;
      final cosLat = math.cos(midLat);
      final sinLat = math.sin(midLat);
      for (var lon = -180.0; lon < 180.0; lon += lonStep) {
        final midLon = (lon + lonStep * 0.5) * MissionConstants.degToRad;
        final dot = cosLat * math.cos(midLon) * sx +
            cosLat * math.sin(midLon) * sy +
            sinLat * sz;
        if (dot < 0.0) {
          final topLeft = toPx(lat + latStep, lon);
          canvas.drawRect(
            Rect.fromLTWH(topLeft.dx, topLeft.dy, cellW, cellH),
            nightPaint,
          );
        }
      }
    }

    // Terminator boundary curve where sin(lat)*sin(sunLat) + cos(lat)*cos(sunLat)*cos(dlon) = 0
    if (subsolar.latitudeDeg.abs() > 0.25) {
      final termPath = Path();
      final tanSun = math.tan(sunLat);
      for (var lon = -180; lon <= 180; lon += 3) {
        final dLon = lon * MissionConstants.degToRad - sunLon;
        final termLatRad = math.atan(-math.cos(dLon) / tanSun);
        final pt = toPx(termLatRad * MissionConstants.radToDeg, lon.toDouble());
        if (lon == -180) {
          termPath.moveTo(pt.dx, pt.dy);
        } else {
          termPath.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        termPath,
        Paint()
          ..color = const Color(0x88FACC15)
          ..strokeWidth = 1.2
          ..style = PaintingStyle.stroke,
      );
    }
  }

  void _drawGroundTrack(
    Canvas canvas,
    Offset Function(double lat, double lon) toPx,
  ) {
    if (groundTrack.length < 2) return;
    final sunlitPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.78)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    final eclipsePaint = Paint()
      ..color = const Color(0xFF6366F1).withValues(alpha: 0.72)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    for (var i = 1; i < groundTrack.length; i++) {
      final prev = groundTrack[i - 1];
      final curr = groundTrack[i];
      if ((curr.longitudeDeg - prev.longitudeDeg).abs() > 180.0) {
        continue; // Antimeridian wrap guard
      }
      final p1 = toPx(prev.latitudeDeg, prev.longitudeDeg);
      final p2 = toPx(curr.latitudeDeg, curr.longitudeDeg);
      final sunlit = sim.isSunlitAtIndex(curr.stepIndex);
      canvas.drawLine(p1, p2, sunlit ? sunlitPaint : eclipsePaint);
    }
  }

  void _drawLabel(Canvas canvas, String text, Offset offset, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _WorldMap2DPainter oldDelegate) =>
      oldDelegate.currentSample.stepIndex != currentSample.stepIndex ||
      oldDelegate.sim != sim;
}
