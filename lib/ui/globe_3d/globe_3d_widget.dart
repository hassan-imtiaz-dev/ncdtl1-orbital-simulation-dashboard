import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/frames/coordinate_frames.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/core/time/time_utils.dart';
import 'package:orbital_simulation_dashboard/orbit/eclipse/solar_ephemeris.dart';
import 'package:orbital_simulation_dashboard/ui/data/world_coastlines.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

/// Interactive 3D Earth globe with orbit path, satellite marker, day/night
/// shading, station marker, and ECI (TEME) / ECEF (ITRS) frame toggle.
class Globe3DWidget extends ConsumerStatefulWidget {
  const Globe3DWidget({super.key});

  @override
  ConsumerState<Globe3DWidget> createState() => _Globe3DWidgetState();
}

class _Globe3DWidgetState extends ConsumerState<Globe3DWidget> {
  double _yawRad = 0.65;
  double _pitchRad = 0.38;
  double _zoom = 1.0;

  void _resetCamera() {
    setState(() {
      _yawRad = 0.65;
      _pitchRad = 0.38;
      _zoom = 1.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sim = ref.watch(simulationProvider).asData?.value;
    final viewFrame = ref.watch(globeFrameProvider);
    final instant = ref.watch(currentInstantProvider);
    final decimated = ref.watch(decimatedOrbitProvider);
    final singleOrbit = ref.watch(singleOrbitDecimatedProvider);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF070B14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        children: [
          _buildHeader(context, viewFrame),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(11),
              ),
              child: sim == null || instant == null
                  ? const Center(child: CircularProgressIndicator())
                  : Listener(
                      onPointerSignal: (signal) {
                        if (signal is PointerScrollEvent) {
                          setState(() {
                            _zoom = (_zoom - signal.scrollDelta.dy * 0.001)
                                .clamp(0.55, 2.8);
                          });
                        }
                      },
                      child: GestureDetector(
                        onPanUpdate: (details) {
                          setState(() {
                            _yawRad += details.delta.dx * 0.008;
                            _pitchRad = (_pitchRad + details.delta.dy * 0.008)
                                .clamp(-math.pi / 2 + 0.05, math.pi / 2 - 0.05);
                          });
                        },
                        child: Stack(
                          children: [
                            CustomPaint(
                              painter: _Globe3DPainter(
                                sim: sim,
                                currentSample: instant.sample,
                                isSunlit: instant.isSunlit,
                                viewFrame: viewFrame,
                                orbitSamples: viewFrame == ReferenceFrame.teme
                                    ? singleOrbit
                                    : decimated,
                                yawRad: _yawRad,
                                pitchRad: _pitchRad,
                                zoom: _zoom,
                              ),
                              size: Size.infinite,
                            ),
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: _buildZoomControls(),
                            ),
                            Positioned(
                              left: 12,
                              bottom: 10,
                              child: _buildLegend(viewFrame),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ReferenceFrame viewFrame) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
        border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
      ),
      child: Row(
        children: [
          const Icon(Icons.public, size: 16, color: Color(0xFF38BDF8)),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              '3D ORBITAL GLOBE',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: Color(0xFFE2E8F0),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SegmentedButton<ReferenceFrame>(
            segments: const [
              ButtonSegment<ReferenceFrame>(
                value: ReferenceFrame.teme,
                label: Text('ECI'),
              ),
              ButtonSegment<ReferenceFrame>(
                value: ReferenceFrame.itrs,
                label: Text('ECEF'),
              ),
            ],
            selected: <ReferenceFrame>{viewFrame},
            onSelectionChanged: (sel) =>
                ref.read(globeFrameProvider.notifier).setFrame(sel.first),
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: WidgetStateProperty.all(
                const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildZoomControls() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xCC0F172A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Zoom in',
            icon: const Icon(Icons.add, size: 16),
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
            onPressed: () =>
                setState(() => _zoom = (_zoom + 0.2).clamp(0.55, 2.8)),
          ),
          IconButton(
            tooltip: 'Zoom out',
            icon: const Icon(Icons.remove, size: 16),
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
            onPressed: () =>
                setState(() => _zoom = (_zoom - 0.2).clamp(0.55, 2.8)),
          ),
          IconButton(
            tooltip: 'Reset camera',
            icon: const Icon(Icons.center_focus_strong, size: 15),
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
            onPressed: _resetCamera,
          ),
        ],
      ),
    );
  }

  Widget _buildLegend(ReferenceFrame frame) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xB30F172A),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Text(
        frame == ReferenceFrame.teme
            ? 'Inertial TEME: Earth spins (GMST) • Drag to rotate'
            : 'Earth-Fixed ITRS: Ground helix • Drag to rotate',
        style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
      ),
    );
  }
}

class _Globe3DPainter extends CustomPainter {
  _Globe3DPainter({
    required this.sim,
    required this.currentSample,
    required this.isSunlit,
    required this.viewFrame,
    required this.orbitSamples,
    required this.yawRad,
    required this.pitchRad,
    required this.zoom,
  });

  final SimulationState sim;
  final PropagationSample currentSample;
  final bool isSunlit;
  final ReferenceFrame viewFrame;
  final List<PropagationSample> orbitSamples;
  final double yawRad;
  final double pitchRad;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final earthRadiusPx = math.min(size.width, size.height) * 0.30 * zoom;
    const earthRadiusM = MissionConstants.wgs84SemiMajorAxisM;
    final metersToPx = earthRadiusPx / earthRadiusM;

    // Camera view matrix: Z-up world (Z = North Pole, X/Y = equatorial plane)
    // mapped to screen (right = +X_cam, up = -Y_cam, toward viewer = +Z_cam).
    final gmst = TimeUtils.gmstRad(
      currentSample.epochUtc,
      ut1UtcSeconds: sim.config.eop.ut1UtcSeconds,
    );
    final earthSpinRad = viewFrame == ReferenceFrame.teme ? gmst : 0.0;

    vm.Vector3 toCameraSpace(double x, double y, double z) {
      // Rotate around world Z by -yawRad
      final cy = math.cos(-yawRad);
      final sy = math.sin(-yawRad);
      final x1 = cy * x - sy * y;
      final y1 = sy * x + cy * y;
      final z1 = z;

      // Tilt by pitchRad around screen-horizontal axis (x1) so +Z goes up
      final cp = math.cos(pitchRad);
      final sp = math.sin(pitchRad);
      final screenX = x1;
      final screenUp = cp * z1 - sp * y1;
      final camZ = sp * z1 + cp * y1;
      return vm.Vector3(screenX, -screenUp, camZ);
    }

    Offset projectMeters(double x, double y, double z) {
      final c = toCameraSpace(x, y, z);
      return Offset(center.dx + c.x * metersToPx, center.dy + c.y * metersToPx);
    }

    vm.Vector3 ecefUnitToView(double ux, double uy, double uz) {
      if (earthSpinRad == 0.0) return vm.Vector3(ux, uy, uz);
      final c = math.cos(earthSpinRad);
      final s = math.sin(earthSpinRad);
      return vm.Vector3(c * ux - s * uy, s * ux + c * uy, uz);
    }

    // 1. Background starfield / subtle atmosphere glow
    final bgPaint = Paint()
      ..shader = ui.Gradient.radial(
        center,
        earthRadiusPx * 2.1,
        const <Color>[Color(0xFF0E1B33), Color(0xFF070B14)],
      );
    canvas.drawRect(Offset.zero & size, bgPaint);

    final atmoPaint = Paint()
      ..color = const Color(0x3338BDF8)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawCircle(center, earthRadiusPx * 1.03, atmoPaint);

    // 2. Back-side orbit path (behind Earth sphere)
    _drawOrbitPath(
      canvas: canvas,
      center: center,
      earthRadiusPx: earthRadiusPx,
      metersToPx: metersToPx,
      toCameraSpace: toCameraSpace,
      drawFront: false,
    );

    // 3. Earth sphere base + Sunlit lighting gradient
    final sunTeme = SolarEphemeris.sunUnitTeme(currentSample.epochUtc);
    final sunViewVec = viewFrame == ReferenceFrame.teme
        ? vm.Vector3(sunTeme.x, sunTeme.y, sunTeme.z)
        : () {
            final c = math.cos(gmst);
            final s = math.sin(gmst);
            return vm.Vector3(
              c * sunTeme.x + s * sunTeme.y,
              -s * sunTeme.x + c * sunTeme.y,
              sunTeme.z,
            );
          }();
    final sunCam = toCameraSpace(sunViewVec.x, sunViewVec.y, sunViewVec.z);
    final sunHighlightOffset = Offset(
      center.dx + sunCam.x * earthRadiusPx * 0.45,
      center.dy + sunCam.y * earthRadiusPx * 0.45,
    );

    final spherePaint = Paint()
      ..shader = ui.Gradient.radial(
        sunHighlightOffset,
        earthRadiusPx * 1.45,
        const <Color>[
          Color(0xFF1D4E89),
          Color(0xFF0D2847),
          Color(0xFF06101F),
        ],
        const <double>[0.0, 0.55, 1.0],
      );
    canvas.drawCircle(center, earthRadiusPx, spherePaint);

    // Clip graticule & coastlines to Earth disc
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: earthRadiusPx)),
    );

    // 4. Lat/lon graticule
    final gridPaint = Paint()
      ..color = const Color(0x2864748B)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    for (var lat = -60; lat <= 60; lat += 30) {
      _drawGlobePolyline(
        canvas: canvas,
        points: < (double, double) >[
          for (var lon = -180; lon <= 180; lon += 10)
            (lat.toDouble(), lon.toDouble()),
        ],
        earthRadiusM: earthRadiusM,
        ecefUnitToView: ecefUnitToView,
        toCameraSpace: toCameraSpace,
        center: center,
        metersToPx: metersToPx,
        paint: gridPaint,
      );
    }
    for (var lon = -180; lon < 180; lon += 30) {
      _drawGlobePolyline(
        canvas: canvas,
        points: < (double, double) >[
          for (var lat = -85; lat <= 85; lat += 5)
            (lat.toDouble(), lon.toDouble()),
        ],
        earthRadiusM: earthRadiusM,
        ecefUnitToView: ecefUnitToView,
        toCameraSpace: toCameraSpace,
        center: center,
        metersToPx: metersToPx,
        paint: lon == 0
            ? (Paint()
              ..color = const Color(0x5538BDF8)
              ..strokeWidth = 1.0
              ..style = PaintingStyle.stroke)
            : gridPaint,
      );
    }

    // 5. Continents
    final coastPaint = Paint()
      ..color = const Color(0xFF34D399).withValues(alpha: 0.72)
      ..strokeWidth = 1.25
      ..style = PaintingStyle.stroke;
    for (final poly in WorldCoastlines.polylines) {
      _drawGlobePolyline(
        canvas: canvas,
        points: poly,
        earthRadiusM: earthRadiusM,
        ecefUnitToView: ecefUnitToView,
        toCameraSpace: toCameraSpace,
        center: center,
        metersToPx: metersToPx,
        paint: coastPaint,
      );
    }

    // 6. Ground station marker
    final stEcef = CoordinateFrames.llaToEcefWgs84(sim.config.station.geodetic);
    final stUnit = vm.Vector3(stEcef.x, stEcef.y, stEcef.z)..normalize();
    final stView = ecefUnitToView(stUnit.x, stUnit.y, stUnit.z);
    final stCam = toCameraSpace(
      stView.x * earthRadiusM,
      stView.y * earthRadiusM,
      stView.z * earthRadiusM,
    );
    if (stCam.z > 0) {
      final stPx = Offset(
        center.dx + stCam.x * metersToPx,
        center.dy + stCam.y * metersToPx,
      );
      canvas.drawCircle(
        stPx,
        5.0,
        Paint()..color = const Color(0xFFF43F5E),
      );
      canvas.drawCircle(
        stPx,
        8.5,
        Paint()
          ..color = const Color(0x66F43F5E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    canvas.restore();

    // Earth rim highlight
    canvas.drawCircle(
      center,
      earthRadiusPx,
      Paint()
        ..color = const Color(0x6638BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // 7. Front-side orbit path
    _drawOrbitPath(
      canvas: canvas,
      center: center,
      earthRadiusPx: earthRadiusPx,
      metersToPx: metersToPx,
      toCameraSpace: toCameraSpace,
      drawFront: true,
    );

    // 8. Reference frame axis triad
    _drawFrameTriad(
      canvas: canvas,
      center: center,
      earthRadiusPx: earthRadiusPx,
      toCameraSpace: toCameraSpace,
      viewFrame: viewFrame,
    );

    // 9. Active satellite marker + nadir tether
    final satPos = viewFrame == ReferenceFrame.teme
        ? currentSample.temePositionM
        : currentSample.itrsPositionM;
    final satCam = toCameraSpace(satPos.x, satPos.y, satPos.z);
    final satPx = projectMeters(satPos.x, satPos.y, satPos.z);
    final behindEarth =
        satCam.z < 0 && (satPx - center).distance < earthRadiusPx;

    if (!behindEarth) {
      final subScale = earthRadiusM / satPos.norm;
      final subPx = projectMeters(
        satPos.x * subScale,
        satPos.y * subScale,
        satPos.z * subScale,
      );
      canvas.drawLine(
        subPx,
        satPx,
        Paint()
          ..color = const Color(0x77FBBF24)
          ..strokeWidth = 1.0,
      );
      final satColor =
          isSunlit ? const Color(0xFFFBBF24) : const Color(0xFF818CF8);
      canvas.drawCircle(
        satPx,
        9.0,
        Paint()..color = satColor.withValues(alpha: 0.28),
      );
      canvas.drawCircle(satPx, 4.8, Paint()..color = satColor);
      canvas.drawCircle(
        satPx,
        4.8,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
  }

  void _drawGlobePolyline({
    required Canvas canvas,
    required List<(double, double)> points,
    required double earthRadiusM,
    required vm.Vector3 Function(double, double, double) ecefUnitToView,
    required vm.Vector3 Function(double, double, double) toCameraSpace,
    required Offset center,
    required double metersToPx,
    required Paint paint,
  }) {
    Path? activePath;
    for (final p in points) {
      final lat = p.$1 * MissionConstants.degToRad;
      final lon = p.$2 * MissionConstants.degToRad;
      final ux = math.cos(lat) * math.cos(lon);
      final uy = math.cos(lat) * math.sin(lon);
      final uz = math.sin(lat);
      final v = ecefUnitToView(ux, uy, uz);
      final cam = toCameraSpace(
        v.x * earthRadiusM,
        v.y * earthRadiusM,
        v.z * earthRadiusM,
      );
      if (cam.z > 0) {
        final px = Offset(
          center.dx + cam.x * metersToPx,
          center.dy + cam.y * metersToPx,
        );
        if (activePath == null) {
          activePath = Path()..moveTo(px.dx, px.dy);
        } else {
          activePath.lineTo(px.dx, px.dy);
        }
      } else {
        if (activePath != null) {
          canvas.drawPath(activePath, paint);
          activePath = null;
        }
      }
    }
    if (activePath != null) {
      canvas.drawPath(activePath, paint);
    }
  }

  void _drawOrbitPath({
    required Canvas canvas,
    required Offset center,
    required double earthRadiusPx,
    required double metersToPx,
    required vm.Vector3 Function(double, double, double) toCameraSpace,
    required bool drawFront,
  }) {
    if (orbitSamples.length < 2) return;
    final sunlitPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: drawFront ? 0.85 : 0.25)
      ..strokeWidth = drawFront ? 1.7 : 1.0
      ..style = PaintingStyle.stroke;

    Path? segment;
    for (final s in orbitSamples) {
      final p = viewFrame == ReferenceFrame.teme
          ? s.temePositionM
          : s.itrsPositionM;
      final cam = toCameraSpace(p.x, p.y, p.z);
      final px = Offset(
        center.dx + cam.x * metersToPx,
        center.dy + cam.y * metersToPx,
      );
      final isOccluded =
          cam.z < 0 && (px - center).distance < earthRadiusPx;
      final belongsToPass = drawFront ? !isOccluded : isOccluded;
      if (belongsToPass) {
        if (segment == null) {
          segment = Path()..moveTo(px.dx, px.dy);
        } else {
          segment.lineTo(px.dx, px.dy);
        }
      } else {
        if (segment != null) {
          canvas.drawPath(segment, sunlitPaint);
          segment = null;
        }
      }
    }
    if (segment != null) {
      canvas.drawPath(segment, sunlitPaint);
    }
  }

  void _drawFrameTriad({
    required Canvas canvas,
    required Offset center,
    required double earthRadiusPx,
    required vm.Vector3 Function(double, double, double) toCameraSpace,
    required ReferenceFrame viewFrame,
  }) {
    final len = earthRadiusPx * 1.32;
    final axes = <(vm.Vector3, Color, String)>[
      (vm.Vector3(1, 0, 0), const Color(0xFFEF4444), 'X'),
      (vm.Vector3(0, 1, 0), const Color(0xFF22C55E), 'Y'),
      (vm.Vector3(0, 0, 1), const Color(0xFF3B82F6), 'Z'),
    ];
    for (final ax in axes) {
      final c = toCameraSpace(ax.$1.x, ax.$1.y, ax.$1.z);
      final tip = Offset(center.dx + c.x * len, center.dy + c.y * len);
      if (c.z > -0.2) {
        canvas.drawLine(
          center,
          tip,
          Paint()
            ..color = ax.$2.withValues(alpha: 0.45)
            ..strokeWidth = 1.0,
        );
        final tp = TextPainter(
          text: TextSpan(
            text: '${ax.$3}_${viewFrame.code}',
            style: TextStyle(
              color: ax.$2.withValues(alpha: 0.9),
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, tip + const Offset(2, -6));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Globe3DPainter oldDelegate) =>
      oldDelegate.currentSample.stepIndex != currentSample.stepIndex ||
      oldDelegate.viewFrame != viewFrame ||
      oldDelegate.yawRad != yawRad ||
      oldDelegate.pitchRad != pitchRad ||
      oldDelegate.zoom != zoom ||
      oldDelegate.sim != sim;
}
