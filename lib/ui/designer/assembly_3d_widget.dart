import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/bus/models/quaternion.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_layout.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';
import 'package:vector_math/vector_math_64.dart' hide Colors;

/// 3D assembly view modes (Section 5).
enum AssemblyViewMode {
  assembled('Assembled'),
  internal('Internal'),
  exploded('Exploded');

  const AssemblyViewMode(this.label);
  final String label;
}

/// Interactive pure-Flutter 3D CubeSat assembly viewer (CustomPainter +
/// perspective projection + painter's algorithm depth sorting).
///
/// When [attitudeQuaternion] is provided (Task 03 Bus Simulator), body
/// coordinates are rotated into ECI via `R(q)` and nadir/Sun/camera-boresight
/// arrows are rendered alongside the rotating body axes.
class Assembly3DWidget extends ConsumerStatefulWidget {
  const Assembly3DWidget({
    super.key,
    this.attitudeQuaternion,
    this.nadirVectorEci,
    this.sunVectorEci,
    this.sunlit = true,
    this.compactAttitudeView = false,
  });

  final BusQuaternion? attitudeQuaternion;
  final Vector3? nadirVectorEci;
  final Vector3? sunVectorEci;
  final bool sunlit;
  final bool compactAttitudeView;

  @override
  ConsumerState<Assembly3DWidget> createState() => _Assembly3DWidgetState();
}

class _Assembly3DWidgetState extends ConsumerState<Assembly3DWidget> {
  AssemblyViewMode _viewMode = AssemblyViewMode.assembled;
  double _explodeDistanceMm = 28.0;
  double _yawRad = 0.68;
  double _pitchRad = 0.42;
  double _zoom = 1.0;

  String? _selectedInstanceId;
  final Set<String> _hiddenComponents = <String>{};
  final Set<String> _hiddenSubsystems = <String>{};
  final Map<String, Rect> _hitBounds = <String, Rect>{};
  List<String> _paintOrderFrontToBack = <String>[];

  bool _isVisible(PlacedInstance inst) {
    if (_hiddenComponents.contains(inst.component.componentId)) return false;
    if (_hiddenSubsystems.contains(inst.component.subsystem)) return false;
    if (_viewMode == AssemblyViewMode.internal &&
        (inst.isReferenceStructure || inst.isSolarPanel)) {
      return false;
    }
    return true;
  }

  void _handleTap(Offset localPos) {
    for (final instId in _paintOrderFrontToBack) {
      final rect = _hitBounds[instId];
      if (rect != null && rect.contains(localPos)) {
        setState(() {
          _selectedInstanceId =
              _selectedInstanceId == instId ? null : instId;
        });
        return;
      }
    }
    setState(() => _selectedInstanceId = null);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(spacecraftConfigProvider).asData?.value;
    final instances = ref.watch(placedInstancesProvider);
    final fit = ref.watch(fitAnalysisProvider);

    if (cfg == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final activeExplode =
        _viewMode == AssemblyViewMode.exploded ? _explodeDistanceMm : 0.0;
    final visibleInstances =
        instances.where(_isVisible).toList(growable: false);

    PlacedInstance? selected;
    if (_selectedInstanceId != null) {
      for (final i in instances) {
        if (i.instanceId == _selectedInstanceId) {
          selected = i;
          break;
        }
      }
    }

    final subsystems = cfg.components
        .map((c) => c.subsystem)
        .toSet()
        .toList(growable: false);

    final conflictIds = <String>{};
    if (fit != null) {
      for (final ov in fit.overlaps) {
        conflictIds.add(ov.instanceA);
        conflictIds.add(ov.instanceB);
      }
      for (final v in fit.envelopeViolations) {
        conflictIds.add(v.instanceId);
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF070B14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        children: [
          _buildHeader(context),
          if (_viewMode == AssemblyViewMode.exploded) _buildExplodeSlider(),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: 7,
                  child: Listener(
                    onPointerSignal: (sig) {
                      if (sig is PointerScrollEvent) {
                        setState(() {
                          _zoom = (_zoom - sig.scrollDelta.dy * 0.001)
                              .clamp(0.45, 2.8);
                        });
                      }
                    },
                    child: GestureDetector(
                      onPanUpdate: (d) {
                        setState(() {
                          _yawRad += d.delta.dx * 0.01;
                          _pitchRad = (_pitchRad + d.delta.dy * 0.01)
                              .clamp(-math.pi / 2 + 0.05, math.pi / 2 - 0.05);
                        });
                      },
                      onTapUp: (d) => _handleTap(d.localPosition),
                      child: Stack(
                        children: [
                          CustomPaint(
                            painter: _Assembly3DPainter(
                              allInstances: instances,
                              visibleInstances: visibleInstances,
                              viewMode: _viewMode,
                              explodeDistanceMm: activeExplode,
                              yawRad: _yawRad,
                              pitchRad: _pitchRad,
                              zoom: _zoom,
                              selectedInstanceId: _selectedInstanceId,
                              conflictInstanceIds: conflictIds,
                              attitudeQuaternion: widget.attitudeQuaternion,
                              nadirVectorEci: widget.nadirVectorEci,
                              sunVectorEci: widget.sunVectorEci,
                              sunlit: widget.sunlit,
                              onHitBoxesUpdated: (bounds, frontToBack) {
                                _hitBounds
                                  ..clear()
                                  ..addAll(bounds);
                                _paintOrderFrontToBack = frontToBack;
                              },
                            ),
                            size: Size.infinite,
                          ),
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: _zoomControls(),
                          ),
                          Positioned(
                            left: 10,
                            right: 114,
                            bottom: 10,
                            child: Align(
                              alignment: Alignment.bottomLeft,
                              child: _legendChip(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!widget.compactAttitudeView)
                  Container(
                    width: 270,
                    decoration: const BoxDecoration(
                      color: Color(0xFF0B1120),
                      border: Border(left: BorderSide(color: Color(0xFF1E293B))),
                    ),
                    child: SingleChildScrollView(
                    key: const Key('assembly-sidebar-list'),
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (selected != null) ...[
                          _selectedInfoCard(selected),
                          const SizedBox(height: 10),
                        ] else
                          const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: Text(
                              'Click any 3D component box to inspect its instance ID, mass, dimensions, status, and 4×4 transform.',
                              style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                            ),
                          ),
                        const Text(
                          'VISIBILITY: SUBSYSTEMS',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: subsystems.map((sub) {
                            final visible = !_hiddenSubsystems.contains(sub);
                            return FilterChip(
                              key: Key('vis-sub-$sub'),
                              label: Text(sub, style: const TextStyle(fontSize: 10)),
                              selected: visible,
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              onSelected: (on) {
                                setState(() {
                                  if (on) {
                                    _hiddenSubsystems.remove(sub);
                                  } else {
                                    _hiddenSubsystems.add(sub);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'VISIBILITY: COMPONENTS',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: cfg.components.map((c) {
                            final visible =
                                !_hiddenComponents.contains(c.componentId);
                            return FilterChip(
                              key: Key('vis-comp-${c.componentId}'),
                              label: Text(
                                c.componentId,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                ),
                              ),
                              selected: visible,
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              onSelected: (on) {
                                setState(() {
                                  if (on) {
                                    _hiddenComponents.remove(c.componentId);
                                  } else {
                                    _hiddenComponents.add(c.componentId);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
        border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.view_in_ar, size: 16, color: Color(0xFF38BDF8)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      widget.compactAttitudeView
                          ? '3D ATTITUDE R(q) (L2 ASSEMBLY)'
                          : '3D SPACECRAFT ASSEMBLY (LEVEL 2 ENGINEERING GEOMETRY)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SegmentedButton<AssemblyViewMode>(
            segments: const [
              ButtonSegment<AssemblyViewMode>(
                value: AssemblyViewMode.assembled,
                label: Text('Assembled', key: Key('view-assembled')),
              ),
              ButtonSegment<AssemblyViewMode>(
                value: AssemblyViewMode.internal,
                label: Text('Internal', key: Key('view-internal')),
              ),
              ButtonSegment<AssemblyViewMode>(
                value: AssemblyViewMode.exploded,
                label: Text('Exploded', key: Key('view-exploded')),
              ),
            ],
            selected: <AssemblyViewMode>{_viewMode},
            onSelectionChanged: (s) => setState(() => _viewMode = s.first),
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
      ),
    );
  }

  Widget _buildExplodeSlider() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      color: const Color(0xFF0B1120),
      child: Row(
        children: [
          const Text(
            'Explode Distance:',
            style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
          ),
          Expanded(
            child: Slider(
              key: const Key('explode-slider'),
              value: _explodeDistanceMm,
              min: 0.0,
              max: 60.0,
              onChanged: (v) => setState(() => _explodeDistanceMm = v),
            ),
          ),
          Text(
            '${_explodeDistanceMm.toStringAsFixed(0)} mm',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _zoomControls() {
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
                setState(() => _zoom = (_zoom + 0.2).clamp(0.45, 2.8)),
          ),
          IconButton(
            tooltip: 'Zoom out',
            icon: const Icon(Icons.remove, size: 16),
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
            onPressed: () =>
                setState(() => _zoom = (_zoom - 0.2).clamp(0.45, 2.8)),
          ),
          IconButton(
            tooltip: 'Reset 3D camera',
            icon: const Icon(Icons.center_focus_strong, size: 15),
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
            onPressed: () => setState(() {
              _yawRad = 0.68;
              _pitchRad = 0.42;
              _zoom = 1.0;
            }),
          ),
        ],
      ),
    );
  }

  Widget _legendChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xB30F172A),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Text(
        widget.compactAttitudeView
            ? 'R(q) ECI • Nadir / Sun / Cam Boresight'
            : 'Origin: 1U center • +Z Zenith (C10) • -Z Nadir (C11) • Hatched = null geom',
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
      ),
    );
  }

  Widget _selectedInfoCard(PlacedInstance inst) {
    final c = inst.component;
    final massStr = c.massG.includedInParent
        ? '0 g extra (child of ${c.parentId})'
        : (c.massG.value == null
            ? 'NULL (${c.massG.status.wireName})'
            : '${c.massG.value!.toStringAsFixed(1)} g (${c.massG.status.wireName})');
    final dimStr = c.dimensionsMm.isComplete
        ? '${c.dimensionsMm.x} × ${c.dimensionsMm.y} × ${c.dimensionsMm.z} mm'
        : 'NULL (${c.dimensionsMm.status.wireName})';
    final m = inst.transform.m;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF38BDF8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${inst.instanceId}  (${c.componentId})',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF38BDF8),
            ),
          ),
          Text(
            c.name,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text('Subsystem: ${c.subsystem}', style: _infoStyle),
          Text('Mass: $massStr', style: _infoStyle),
          Text('Dims: $dimStr', style: _infoStyle),
          if (inst.orthogonalAxis != null)
            Text('Mounted Axis: ${inst.orthogonalAxis}', style: _infoStyle),
          Text('Note: ${inst.mountingNote}', style: _infoStyle),
          const SizedBox(height: 4),
          const Text(
            '4×4 Body Transform (mm):',
            style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
          ),
          Text(
            '[${m[0].toStringAsFixed(1)}, ${m[1].toStringAsFixed(1)}, ${m[2].toStringAsFixed(1)}, ${m[3].toStringAsFixed(1)}]\n'
            '[${m[4].toStringAsFixed(1)}, ${m[5].toStringAsFixed(1)}, ${m[6].toStringAsFixed(1)}, ${m[7].toStringAsFixed(1)}]\n'
            '[${m[8].toStringAsFixed(1)}, ${m[9].toStringAsFixed(1)}, ${m[10].toStringAsFixed(1)}, ${m[11].toStringAsFixed(1)}]',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 9, color: Color(0xFFCBD5E1)),
          ),
        ],
      ),
    );
  }
}

const TextStyle _infoStyle = TextStyle(fontSize: 10, color: Color(0xFFCBD5E1));

class _Assembly3DPainter extends CustomPainter {
  _Assembly3DPainter({
    required this.allInstances,
    required this.visibleInstances,
    required this.viewMode,
    required this.explodeDistanceMm,
    required this.yawRad,
    required this.pitchRad,
    required this.zoom,
    required this.selectedInstanceId,
    required this.conflictInstanceIds,
    required this.onHitBoxesUpdated,
    this.attitudeQuaternion,
    this.nadirVectorEci,
    this.sunVectorEci,
    this.sunlit = true,
  });

  final List<PlacedInstance> allInstances;
  final List<PlacedInstance> visibleInstances;
  final AssemblyViewMode viewMode;
  final double explodeDistanceMm;
  final double yawRad;
  final double pitchRad;
  final double zoom;
  final String? selectedInstanceId;
  final Set<String> conflictInstanceIds;
  final BusQuaternion? attitudeQuaternion;
  final Vector3? nadirVectorEci;
  final Vector3? sunVectorEci;
  final bool sunlit;
  final void Function(Map<String, Rect> bounds, List<String> frontToBack)
      onHitBoxesUpdated;

  static const double _focalLengthMm = 420.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final baseScale = (math.min(size.width, size.height) / 190.0) * zoom;

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF060A12),
    );

    (double camX, double camY, double camZ) toCamEci(
      double x,
      double y,
      double z,
    ) {
      final cy = math.cos(-yawRad);
      final sy = math.sin(-yawRad);
      final x1 = cy * x - sy * y;
      final y1 = sy * x + cy * y;
      final z1 = z;

      final cp = math.cos(pitchRad);
      final sp = math.sin(pitchRad);
      final up = cp * z1 - sp * y1;
      final depth = sp * z1 + cp * y1;
      return (x1, -up, depth);
    }

    (double camX, double camY, double camZ) toCam(double x, double y, double z) {
      if (attitudeQuaternion != null) {
        final v = attitudeQuaternion!.rotateBodyToEci(Vector3(x, y, z));
        return toCamEci(v.x, v.y, v.z);
      }
      return toCamEci(x, y, z);
    }

    Offset projectEci(double x, double y, double z) {
      final c = toCamEci(x, y, z);
      final persp =
          _focalLengthMm / (_focalLengthMm - c.$3.clamp(-250.0, 250.0));
      return Offset(
        center.dx + c.$1 * baseScale * persp,
        center.dy + c.$2 * baseScale * persp,
      );
    }

    Offset project(double x, double y, double z) {
      final c = toCam(x, y, z);
      final persp = _focalLengthMm / (_focalLengthMm - c.$3.clamp(-250.0, 250.0));
      return Offset(
        center.dx + c.$1 * baseScale * persp,
        center.dy + c.$2 * baseScale * persp,
      );
    }

    // 1. Always draw faint 1U reference envelope wireframe (even in Internal view)
    _drawBoxWireframe(
      canvas: canvas,
      aabb: AssemblyLayoutBuilder.referenceEnvelope,
      project: project,
      color: viewMode == AssemblyViewMode.internal
          ? const Color(0x4438BDF8)
          : const Color(0x7738BDF8),
      strokeWidth: 1.0,
    );

    // 2. Draw camera nadir FOV cone (-Z)
    _drawNadirCone(canvas, project);

    // 3. Depth-sort visible instances (painter's algorithm back-to-front)
    final sorted = visibleInstances.map((inst) {
      final box = inst.displayAabb(explodeDistanceMm: explodeDistanceMm);
      final c = box.center;
      final camCenter = toCam(c.$1, c.$2, c.$3);
      return (inst: inst, box: box, depth: camCenter.$3);
    }).toList()
      ..sort((a, b) => a.depth.compareTo(b.depth));

    final hitBounds = <String, Rect>{};
    final paintOrderBackToFront = <String>[];

    for (final entry in sorted) {
      final inst = entry.inst;
      final box = entry.box;
      final isSelected = inst.instanceId == selectedInstanceId;
      final isConflict = conflictInstanceIds.contains(inst.instanceId);

      if (inst.isReferenceStructure) {
        final rect = _drawBoxWireframe(
          canvas: canvas,
          aabb: box,
          project: project,
          color: isSelected
              ? const Color(0xFF38BDF8)
              : const Color(0xAA64748B),
          strokeWidth: isSelected ? 2.2 : 1.3,
        );
        hitBounds[inst.instanceId] = rect;
        paintOrderBackToFront.add(inst.instanceId);
        continue;
      }

      final baseColor = _subsystemColor(inst.component.subsystem);
      final rect = _drawSolidOrHatchedBox(
        canvas: canvas,
        aabb: box,
        toCam: toCam,
        project: project,
        fillColor: baseColor,
        hatched: inst.isPlaceholderGeometry,
        selected: isSelected,
        conflict: isConflict,
        label: inst.isPlaceholderGeometry
            ? '${inst.instanceId} [NULL]'
            : inst.instanceId,
      );
      hitBounds[inst.instanceId] = rect;
      paintOrderBackToFront.add(inst.instanceId);
    }

    onHitBoxesUpdated(hitBounds, paintOrderBackToFront.reversed.toList());

    // 4. Draw documented body axes from origin (0, 0, 0)
    _drawBodyAxes(canvas, project);

    // 5. In ECI attitude mode (Task 03), overlay inertial Nadir, Sun, & Cam Boresight arrows
    if (attitudeQuaternion != null) {
      final boresightEci =
          attitudeQuaternion!.rotateBodyToEci(Vector3(0.0, 0.0, -1.0));
      _drawInertialArrow(
        canvas: canvas,
        originPx: projectEci(0, 0, 0),
        tipPx: projectEci(
          boresightEci.x * 102.0,
          boresightEci.y * 102.0,
          boresightEci.z * 102.0,
        ),
        color: const Color(0xFF22D3EE),
        label: 'CAM BORESIGHT',
      );
      if (nadirVectorEci != null && nadirVectorEci!.length > 0.0) {
        final n = nadirVectorEci!.normalized();
        _drawInertialArrow(
          canvas: canvas,
          originPx: projectEci(0, 0, 0),
          tipPx: projectEci(n.x * 112.0, n.y * 112.0, n.z * 112.0),
          color: const Color(0xFF10B981),
          label: 'NADIR',
        );
      }
      if (sunVectorEci != null && sunVectorEci!.length > 0.0) {
        final s = sunVectorEci!.normalized();
        _drawInertialArrow(
          canvas: canvas,
          originPx: projectEci(0, 0, 0),
          tipPx: projectEci(s.x * 112.0, s.y * 112.0, s.z * 112.0),
          color: sunlit ? const Color(0xFFFACC15) : const Color(0xFF64748B),
          label: sunlit ? 'SUN' : 'SUN (ECLIPSE)',
        );
      }
    }
  }

  void _drawInertialArrow({
    required Canvas canvas,
    required Offset originPx,
    required Offset tipPx,
    required Color color,
    required String label,
  }) {
    canvas.drawLine(
      originPx,
      tipPx,
      Paint()
        ..color = color
        ..strokeWidth = 2.4,
    );
    final dir = tipPx - originPx;
    final len = dir.distance;
    if (len > 4.0) {
      final u = dir / len;
      final perp = Offset(-u.dy, u.dx);
      final p1 = tipPx - u * 8.0 + perp * 4.5;
      final p2 = tipPx - u * 8.0 - perp * 4.5;
      final path = Path()
        ..moveTo(tipPx.dx, tipPx.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, tipPx + const Offset(4, -6));
  }

  Rect _drawBoxWireframe({
    required Canvas canvas,
    required AabbBox aabb,
    required Offset Function(double, double, double) project,
    required Color color,
    required double strokeWidth,
  }) {
    final pts = _corners(aabb).map((p) => project(p.$1, p.$2, p.$3)).toList();
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    const edges = <(int, int)>[
      (0, 1), (1, 2), (2, 3), (3, 0),
      (4, 5), (5, 6), (6, 7), (7, 4),
      (0, 4), (1, 5), (2, 6), (3, 7),
    ];
    for (final e in edges) {
      canvas.drawLine(pts[e.$1], pts[e.$2], paint);
    }
    return _boundingRect(pts);
  }

  Rect _drawSolidOrHatchedBox({
    required Canvas canvas,
    required AabbBox aabb,
    required (double, double, double) Function(double, double, double) toCam,
    required Offset Function(double, double, double) project,
    required Color fillColor,
    required bool hatched,
    required bool selected,
    required bool conflict,
    required String label,
  }) {
    final corners3d = _corners(aabb);
    final cornersCam = corners3d.map((p) => toCam(p.$1, p.$2, p.$3)).toList();
    final pts = corners3d.map((p) => project(p.$1, p.$2, p.$3)).toList();

    // 6 faces with outward face indices & average depth
    const faces = <(List<int>, double)>[
      (<int>[0, 1, 2, 3], 0.72), // -Z
      (<int>[4, 5, 6, 7], 1.00), // +Z
      (<int>[0, 1, 5, 4], 0.85), // -Y
      (<int>[2, 3, 7, 6], 0.88), // +Y
      (<int>[1, 2, 6, 5], 0.92), // +X
      (<int>[0, 3, 7, 4], 0.78), // -X
    ];

    final sortedFaces = faces.map((f) {
      final avgZ = f.$1.fold<double>(0.0, (s, i) => s + cornersCam[i].$3) / 4.0;
      return (idx: f.$1, shade: f.$2, z: avgZ);
    }).toList()
      ..sort((a, b) => a.z.compareTo(b.z));

    final strokeColor = selected
        ? Colors.white
        : (conflict
            ? const Color(0xFFEF4444)
            : fillColor.withValues(alpha: 0.95));

    // Render front-facing 3 faces cleanly
    for (final f in sortedFaces.skip(3)) {
      final path = Path()
        ..moveTo(pts[f.idx[0]].dx, pts[f.idx[0]].dy)
        ..lineTo(pts[f.idx[1]].dx, pts[f.idx[1]].dy)
        ..lineTo(pts[f.idx[2]].dx, pts[f.idx[2]].dy)
        ..lineTo(pts[f.idx[3]].dx, pts[f.idx[3]].dy)
        ..close();

      final alpha = hatched ? 0.25 : 0.72;
      canvas.drawPath(
        path,
        Paint()
          ..color = Color.lerp(Colors.black, fillColor, f.shade)!
              .withValues(alpha: alpha)
          ..style = PaintingStyle.fill,
      );

      if (hatched) {
        canvas.save();
        canvas.clipPath(path);
        final bounds = path.getBounds();
        final hatchPaint = Paint()
          ..color = fillColor.withValues(alpha: 0.7)
          ..strokeWidth = 0.9;
        for (var x = bounds.left - bounds.height;
            x < bounds.right + bounds.height;
            x += 6.0) {
          canvas.drawLine(
            Offset(x, bounds.bottom),
            Offset(x + bounds.height, bounds.top),
            hatchPaint,
          );
        }
        canvas.restore();
      }

      canvas.drawPath(
        path,
        Paint()
          ..color = strokeColor
          ..strokeWidth = selected ? 2.0 : (conflict ? 1.6 : 0.9)
          ..style = PaintingStyle.stroke,
      );
    }

    final c3 = aabb.center;
    final cPx = project(c3.$1, c3.$2, c3.$3);
    if (selected || hatched || conflict) {
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: selected
                ? Colors.white
                : (conflict ? const Color(0xFFFCA5A5) : const Color(0xFFFDE68A)),
            fontSize: 9,
            fontWeight: FontWeight.w700,
            shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, cPx - Offset(tp.width * 0.5, tp.height * 0.5));
    }

    return _boundingRect(pts);
  }

  void _drawNadirCone(
    Canvas canvas,
    Offset Function(double, double, double) project,
  ) {
    final apex = project(0, 0, -56.75);
    const coneZ = -90.0;
    const coneR = 24.0;
    final ring = <Offset>[
      for (var deg = 0; deg < 360; deg += 45)
        project(
          coneR * math.cos(deg * math.pi / 180.0),
          coneR * math.sin(deg * math.pi / 180.0),
          coneZ,
        ),
    ];
    final p = Paint()
      ..color = const Color(0x5522D3EE)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < ring.length; i++) {
      canvas.drawLine(apex, ring[i], p);
      canvas.drawLine(ring[i], ring[(i + 1) % ring.length], p);
    }
  }

  void _drawBodyAxes(
    Canvas canvas,
    Offset Function(double, double, double) project,
  ) {
    final o = project(0, 0, 0);
    final axes = <((double, double, double), Color, String)>[
      ((75.0, 0.0, 0.0), const Color(0xFFEF4444), '+X'),
      ((0.0, 75.0, 0.0), const Color(0xFF22C55E), '+Y'),
      ((0.0, 0.0, 82.0), const Color(0xFF3B82F6), '+Z ZENITH (ANT)'),
      ((0.0, 0.0, -82.0), const Color(0xFF22D3EE), '-Z NADIR (CAM)'),
    ];
    for (final ax in axes) {
      final tip = project(ax.$1.$1, ax.$1.$2, ax.$1.$3);
      canvas.drawLine(
        o,
        tip,
        Paint()
          ..color = ax.$2
          ..strokeWidth = 1.6,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: ax.$3,
          style: TextStyle(
            color: ax.$2,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, tip + const Offset(3, -6));
    }
  }

  static List<(double, double, double)> _corners(AabbBox b) =>
      <(double, double, double)>[
        (b.minX, b.minY, b.minZ),
        (b.maxX, b.minY, b.minZ),
        (b.maxX, b.maxY, b.minZ),
        (b.minX, b.maxY, b.minZ),
        (b.minX, b.minY, b.maxZ),
        (b.maxX, b.minY, b.maxZ),
        (b.maxX, b.maxY, b.maxZ),
        (b.minX, b.maxY, b.maxZ),
      ];

  static Rect _boundingRect(List<Offset> pts) {
    var minX = pts.first.dx, maxX = pts.first.dx;
    var minY = pts.first.dy, maxY = pts.first.dy;
    for (final p in pts.skip(1)) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  static Color _subsystemColor(String subsystem) => switch (subsystem) {
        'EPS' => const Color(0xFFF59E0B),
        'OBC' => const Color(0xFF38BDF8),
        'ADCS' => const Color(0xFFA855F7),
        'Communication' => const Color(0xFF22C55E),
        'Antenna deployment' => const Color(0xFF14B8A6),
        'Optical payload' => const Color(0xFFEC4899),
        _ => const Color(0xFF94A3B8),
      };

  @override
  bool shouldRepaint(covariant _Assembly3DPainter oldDelegate) => true;
}
