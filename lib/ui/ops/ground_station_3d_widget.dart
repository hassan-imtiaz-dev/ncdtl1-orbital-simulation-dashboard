import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:orbital_simulation_dashboard/ground_station/facility_config.dart';

/// Interactive pure-Flutter 3D IST-GS-01 ground station facility view (`D04-C`).
///
/// Renders selectable equipment (`GS-ANT`, `GS-ROT`, `GS-LNA`, `GS-FED`,
/// `GS-SDR`, `GS-PC`), Tartu reference 2 VHF + 4 UHF crossed Yagi array
/// pointing along achieved `(mountAzDeg, mountElDeg)` plus optional commanded
/// target vector, and drag-to-orbit / zoom camera controls.
class GroundStation3DWidget extends StatefulWidget {
  const GroundStation3DWidget({
    super.key,
    required this.selectedEquipment,
    required this.onSelectEquipment,
    required this.mountAzDeg,
    required this.mountElDeg,
    required this.targetAzDeg,
    required this.targetElDeg,
    required this.boresightErrorDeg,
    required this.inPass,
    required this.utcLabel,
  });

  final GroundStationEquipmentId selectedEquipment;
  final ValueChanged<GroundStationEquipmentId> onSelectEquipment;
  final double mountAzDeg;
  final double mountElDeg;
  final double targetAzDeg;
  final double targetElDeg;
  final double boresightErrorDeg;
  final bool inPass;
  final String utcLabel;

  @override
  State<GroundStation3DWidget> createState() => _GroundStation3DWidgetState();
}

class _GroundStation3DWidgetState extends State<GroundStation3DWidget> {
  double _camYaw = 0.65;
  double _camPitch = 0.42;
  double _zoom = 1.0;

  @override
  Widget build(BuildContext context) {
    final eq = widget.selectedEquipment;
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
                  'IST-GS-01 3D Ground Station Facility (Ref: Tartu 2 VHF + 4 UHF Yagis — NOT IST flight spec)',
                  overflow: TextOverflow.ellipsis,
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
                  color: widget.inPass
                      ? const Color(0xFF065F46)
                      : const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  widget.inPass ? 'IN PASS' : 'IDLE / STANDBY',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: widget.inPass
                        ? const Color(0xFF34D399)
                        : const Color(0xFF94A3B8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: GroundStationEquipmentId.values.map((item) {
              final sel = item == eq;
              return ChoiceChip(
                key: Key('gs-eq-${item.code}'),
                label: Text(item.code, style: const TextStyle(fontSize: 10)),
                selected: sel,
                onSelected: (_) => widget.onSelectEquipment(item),
                visualDensity: VisualDensity.compact,
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: GestureDetector(
              onPanUpdate: (d) {
                setState(() {
                  _camYaw += d.delta.dx * 0.01;
                  _camPitch = (_camPitch + d.delta.dy * 0.01).clamp(-0.1, 1.35);
                });
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  color: const Color(0xFF050A14),
                  child: Stack(
                    children: [
                      CustomPaint(
                        painter: _GroundStationPainter(
                          camYaw: _camYaw,
                          camPitch: _camPitch,
                          zoom: _zoom,
                          mountAzDeg: widget.mountAzDeg,
                          mountElDeg: widget.mountElDeg,
                          targetAzDeg: widget.targetAzDeg,
                          targetElDeg: widget.targetElDeg,
                          inPass: widget.inPass,
                          selectedEquipment: eq,
                        ),
                        size: Size.infinite,
                      ),
                      Positioned(
                        left: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xCC0F172A),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'UTC: ${widget.utcLabel}\n'
                            'Mount: Az ${widget.mountAzDeg.toStringAsFixed(1)}° | El ${widget.mountElDeg.toStringAsFixed(1)}°\n'
                            'Target: Az ${widget.targetAzDeg.toStringAsFixed(1)}° | El ${widget.targetElDeg.toStringAsFixed(1)}° | Err ${widget.boresightErrorDeg.toStringAsFixed(2)}°',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Column(
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() => _zoom = (_zoom * 1.2).clamp(0.5, 2.5)),
                              icon: const Icon(Icons.zoom_in, size: 16, color: Color(0xFF94A3B8)),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() => _zoom = (_zoom / 1.2).clamp(0.5, 2.5)),
                              icon: const Icon(Icons.zoom_out, size: 16, color: Color(0xFF94A3B8)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${eq.code}: ${eq.title}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF38BDF8),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  eq.details,
                  style: const TextStyle(fontSize: 10, color: Color(0xFFCBD5E1)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GroundStationPainter extends CustomPainter {
  _GroundStationPainter({
    required this.camYaw,
    required this.camPitch,
    required this.zoom,
    required this.mountAzDeg,
    required this.mountElDeg,
    required this.targetAzDeg,
    required this.targetElDeg,
    required this.inPass,
    required this.selectedEquipment,
  });

  final double camYaw;
  final double camPitch;
  final double zoom;
  final double mountAzDeg;
  final double mountElDeg;
  final double targetAzDeg;
  final double targetElDeg;
  final bool inPass;
  final GroundStationEquipmentId selectedEquipment;

  Offset _project(double x, double y, double z, Size size) {
    // Rotate around Z (yaw), then tilt X (pitch). World: +X East, +Y North, +Z Up
    final cy = math.cos(camYaw);
    final sy = math.sin(camYaw);
    final cp = math.cos(camPitch);
    final sp = math.sin(camPitch);

    final rx = cy * x - sy * y;
    final ry = sy * x + cy * y;
    final rz = z;

    final sx = rx;
    final sy2 = cp * rz + sp * ry;
    final depth = 5.0 - (-sp * rz + cp * ry);
    final scale = (math.min(size.width, size.height) * 0.24 * zoom) /
        math.max(1.2, depth * 0.25);

    return Offset(size.width * 0.5 + sx * scale, size.height * 0.62 - sy2 * scale);
  }

  (double, double, double) _azElToEnu(double azDeg, double elDeg) {
    const d2r = math.pi / 180.0;
    final a = azDeg * d2r;
    final e = elDeg * d2r;
    return (
      math.cos(e) * math.sin(a), // East
      math.cos(e) * math.cos(a), // North
      math.sin(e), // Up
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 1.0;

    // Ground pad grid
    for (var i = -2; i <= 2; i++) {
      canvas.drawLine(
        _project(i.toDouble(), -2.0, 0.0, size),
        _project(i.toDouble(), 2.0, 0.0, size),
        gridPaint,
      );
      canvas.drawLine(
        _project(-2.0, i.toDouble(), 0.0, size),
        _project(2.0, i.toDouble(), 0.0, size),
        gridPaint,
      );
    }

    // Compass directions
    _drawLabel(canvas, _project(0, 2.25, 0, size), 'N', const Color(0xFFF59E0B));
    _drawLabel(canvas, _project(2.25, 0, 0, size), 'E', const Color(0xFF94A3B8));

    // Control shack / Computer & SDR rack next to tower
    final eqHighlight = const Color(0xFFFACC15);
    final shackPaint = Paint()
      ..color = (selectedEquipment == GroundStationEquipmentId.computer ||
              selectedEquipment == GroundStationEquipmentId.radioSdr)
          ? eqHighlight
          : const Color(0xFF475569)
      ..strokeWidth = 2.0;
    final sBase = _project(-1.3, -1.0, 0.0, size);
    final sTop = _project(-1.3, -1.0, 0.6, size);
    canvas.drawRect(
      Rect.fromCenter(center: (sBase + sTop) * 0.5, width: 32 * zoom, height: 22 * zoom),
      shackPaint,
    );
    _drawLabel(canvas, sTop + const Offset(-14, -14), 'SDR+PC', const Color(0xFF94A3B8));

    // Coax & Filter Feed cable along ground -> tower
    final feedPaint = Paint()
      ..color = selectedEquipment == GroundStationEquipmentId.filterFeed
          ? eqHighlight
          : const Color(0xFF38BDF8)
      ..strokeWidth = 2.0;
    canvas.drawLine(sBase, _project(0, 0, 0.1, size), feedPaint);

    // Pedestal tower + rotator
    final p0 = _project(0, 0, 0, size);
    final p1 = _project(0, 0, 1.15, size);
    canvas.drawLine(
      p0,
      p1,
      Paint()
        ..color = selectedEquipment == GroundStationEquipmentId.rotator
            ? eqHighlight
            : const Color(0xFF94A3B8)
        ..strokeWidth = 5.0,
    );
    canvas.drawCircle(
      p1,
      6.0 * zoom,
      Paint()
        ..color = selectedEquipment == GroundStationEquipmentId.lna
            ? eqHighlight
            : const Color(0xFF38BDF8),
    );

    // Crossbar & Yagi array along achieved mount (Az, El)
    final dir = _azElToEnu(mountAzDeg, mountElDeg);
    final boomColor = selectedEquipment == GroundStationEquipmentId.antenna
        ? eqHighlight
        : const Color(0xFF22C55E);
    final antPaint = Paint()
      ..color = boomColor
      ..strokeWidth = 3.0;

    // Cross-axis perpendicular in horizontal plane for 4 UHF + 2 VHF booms
    const d2r = math.pi / 180.0;
    final azR = mountAzDeg * d2r;
    final rightE = math.cos(azR);
    final rightN = -math.sin(azR);

    for (final offset in const [-0.45, -0.15, 0.15, 0.45]) {
      final root = (rightE * offset, rightN * offset, 1.15);
      final tip = (
        root.$1 + dir.$1 * 1.35,
        root.$2 + dir.$2 * 1.35,
        root.$3 + dir.$3 * 1.35,
      );
      final pRoot = _project(root.$1, root.$2, root.$3, size);
      final pTip = _project(tip.$1, tip.$2, tip.$3, size);
      canvas.drawLine(pRoot, pTip, antPaint);
      // Crossed directors
      for (final f in const [0.35, 0.6, 0.85]) {
        final mx = root.$1 + dir.$1 * 1.35 * f;
        final my = root.$2 + dir.$2 * 1.35 * f;
        final mz = root.$3 + dir.$3 * 1.35 * f;
        canvas.drawLine(
          _project(mx - rightE * 0.12, my - rightN * 0.12, mz, size),
          _project(mx + rightE * 0.12, my + rightN * 0.12, mz, size),
          antPaint..strokeWidth = 1.6,
        );
      }
      antPaint.strokeWidth = 3.0;
    }

    // Horizontal crossbar
    canvas.drawLine(
      _project(-rightE * 0.55, -rightN * 0.55, 1.15, size),
      _project(rightE * 0.55, rightN * 0.55, 1.15, size),
      Paint()
        ..color = const Color(0xFFCBD5E1)
        ..strokeWidth = 3.5,
    );

    // Commanded satellite target LOS vector during pass
    if (inPass) {
      final tDir = _azElToEnu(targetAzDeg, targetElDeg);
      canvas.drawLine(
        p1,
        _project(tDir.$1 * 2.1, tDir.$2 * 2.1, 1.15 + tDir.$3 * 2.1, size),
        Paint()
          ..color = const Color(0xFFF43F5E)
          ..strokeWidth = 1.8,
      );
    }
  }

  void _drawLabel(Canvas canvas, Offset pos, String text, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos - Offset(tp.width * 0.5, tp.height * 0.5));
  }

  @override
  bool shouldRepaint(covariant _GroundStationPainter old) =>
      old.camYaw != camYaw ||
      old.camPitch != camPitch ||
      old.zoom != zoom ||
      old.mountAzDeg != mountAzDeg ||
      old.mountElDeg != mountElDeg ||
      old.targetAzDeg != targetAzDeg ||
      old.targetElDeg != targetElDeg ||
      old.inPass != inPass ||
      old.selectedEquipment != selectedEquipment;
}
