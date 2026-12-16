import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/interfaces/architecture_model.dart';
import 'package:orbital_simulation_dashboard/interfaces/digital_contracts.dart';
import 'package:orbital_simulation_dashboard/interfaces/physical_icd.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/ui/designer/budget_panels.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';

/// Interactive functional architecture diagram (L02 s11).
/// Arrows represent functional flows only; physical wiring and digital
/// contracts are documented separately.
class ArchitectureDiagramWidget extends ConsumerStatefulWidget {
  const ArchitectureDiagramWidget({super.key});

  @override
  ConsumerState<ArchitectureDiagramWidget> createState() =>
      _ArchitectureDiagramWidgetState();
}

class _ArchitectureDiagramWidgetState
    extends ConsumerState<ArchitectureDiagramWidget> {
  ArchitectureBlockId _selected = ArchitectureBlockId.obc;

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(spacecraftConfigProvider).asData?.value;
    if (cfg == null) return const Center(child: CircularProgressIndicator());

    final selectedBlock = FunctionalArchitectureCatalog.blocks
        .firstWhere((b) => b.id == _selected);

    return budgetCardShell(
      title: 'FUNCTIONAL ARCHITECTURE DIAGRAM (L02 s11)',
      icon: Icons.account_tree_outlined,
      statusLabel: 'FUNCTIONAL ONLY',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Click any block to inspect mapped components, mass, status, and linked Physical/Digital interfaces. Arrows are functional only.',
            style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 820;
              final diagram = SizedBox(
                height: 360,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF070B14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final w = box.maxWidth;
                      final h = box.maxHeight;
                      final rects = _layoutRects(w, h);
                      return Stack(
                        children: [
                          CustomPaint(
                            painter: _ArchArrowPainter(rects: rects),
                            size: Size(w, h),
                          ),
                          for (final block in FunctionalArchitectureCatalog.blocks)
                            _buildBlockButton(
                              block: block,
                              rect: rects[block.id]!,
                              cfg: cfg,
                            ),
                        ],
                      );
                    },
                  ),
                ),
              );

              final inspector = _BlockInspectorCard(
                block: selectedBlock,
                cfg: cfg,
              );

              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: diagram),
                    const SizedBox(width: 12),
                    Expanded(flex: 4, child: inspector),
                  ],
                );
              }
              return Column(
                children: [
                  diagram,
                  const SizedBox(height: 10),
                  inspector,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Map<ArchitectureBlockId, Rect> _layoutRects(double w, double h) {
    Rect rel(double fx, double fy, double fw, double fh) => Rect.fromLTWH(
          fx * w,
          fy * h,
          fw * w,
          fh * h,
        );
    return <ArchitectureBlockId, Rect>{
      ArchitectureBlockId.structure: rel(0.03, 0.03, 0.45, 0.19),
      ArchitectureBlockId.thermal: rel(0.52, 0.03, 0.45, 0.19),
      ArchitectureBlockId.eps: rel(0.03, 0.31, 0.20, 0.25),
      ArchitectureBlockId.adcs: rel(0.28, 0.28, 0.21, 0.22),
      ArchitectureBlockId.obc: rel(0.28, 0.56, 0.21, 0.23),
      ArchitectureBlockId.camera: rel(0.54, 0.60, 0.20, 0.24),
      ArchitectureBlockId.radioAntenna: rel(0.54, 0.29, 0.20, 0.24),
      ArchitectureBlockId.istGround: rel(0.78, 0.29, 0.19, 0.42),
    };
  }

  Widget _buildBlockButton({
    required ArchitectureBlock block,
    required Rect rect,
    required SpacecraftConfig cfg,
  }) {
    final isSelected = block.id == _selected;
    final info = _blockMassSummary(block, cfg);
    final borderColor = switch (block.category) {
      BlockCategory.spacecraftActive =>
        info.hasUnresolved ? const Color(0xFFF59E0B) : const Color(0xFF38BDF8),
      BlockCategory.supporting => const Color(0xFF64748B),
      BlockCategory.externalGround => const Color(0xFF22C55E),
    };

    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: Material(
        color: isSelected
            ? borderColor.withValues(alpha: 0.22)
            : const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: Key('arch-block-${block.id.name}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _selected = block.id),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelected ? Colors.white : borderColor,
                width: isSelected ? 1.8 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  block.title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFF8FAFC),
                  ),
                ),
                Flexible(
                  child: Text(
                    block.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 9, color: Color(0xFF94A3B8)),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  info.shortText,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: borderColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ArchArrowPainter extends CustomPainter {
  const _ArchArrowPainter({required this.rects});

  final Map<ArchitectureBlockId, Rect> rects;

  @override
  void paint(Canvas canvas, Size size) {
    final supportPaint = Paint()
      ..color = const Color(0x4494A3B8)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    // Supporting bar drops (Structure & Thermal support all spacecraft blocks)
    final structBottom = rects[ArchitectureBlockId.structure]!.bottomCenter;
    final thermBottom = rects[ArchitectureBlockId.thermal]!.bottomCenter;
    final epsTop = rects[ArchitectureBlockId.eps]!.topCenter;
    final adcsTop = rects[ArchitectureBlockId.adcs]!.topCenter;
    final radioTop = rects[ArchitectureBlockId.radioAntenna]!.topCenter;

    final busY = structBottom.dy + 12.0;
    canvas.drawLine(structBottom, Offset(structBottom.dx, busY), supportPaint);
    canvas.drawLine(thermBottom, Offset(thermBottom.dx, busY), supportPaint);
    canvas.drawLine(Offset(epsTop.dx, busY), Offset(radioTop.dx, busY), supportPaint);
    canvas.drawLine(Offset(epsTop.dx, busY), epsTop, supportPaint);
    canvas.drawLine(Offset(adcsTop.dx, busY), adcsTop, supportPaint);
    canvas.drawLine(Offset(radioTop.dx, busY), radioTop, supportPaint);

    // Functional arrows
    final arrowPaint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    void drawLink(FunctionalLink link) {
      final rA = rects[link.from]!;
      final rB = rects[link.to]!;
      final pA = _edgePoint(rA, rB.center);
      final pB = _edgePoint(rB, rA.center);
      canvas.drawLine(pA, pB, arrowPaint);
      _drawArrowHead(canvas, pA, pB, arrowPaint);
      if (link.bidirectional) {
        _drawArrowHead(canvas, pB, pA, arrowPaint);
      }
      final mid = Offset(0.5 * (pA.dx + pB.dx), 0.5 * (pA.dy + pB.dy));
      final tp = TextPainter(
        text: TextSpan(
          text: link.label,
          style: const TextStyle(
            fontSize: 8.5,
            color: Color(0xFFBAE6FD),
            backgroundColor: Color(0xCC070B14),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, mid - Offset(tp.width * 0.5, tp.height * 0.5));
    }

    for (final link in FunctionalArchitectureCatalog.links) {
      drawLink(link);
    }
  }

  static Offset _edgePoint(Rect r, Offset towards) {
    final c = r.center;
    final dx = towards.dx - c.dx;
    final dy = towards.dy - c.dy;
    if (dx == 0 && dy == 0) return c;
    final sx = dx.abs() > 1e-6 ? (r.width * 0.5) / dx.abs() : double.infinity;
    final sy = dy.abs() > 1e-6 ? (r.height * 0.5) / dy.abs() : double.infinity;
    final s = sx < sy ? sx : sy;
    return Offset(c.dx + dx * s, c.dy + dy * s);
  }

  static void _drawArrowHead(Canvas canvas, Offset from, Offset to, Paint p) {
    final v = to - from;
    final len = v.distance;
    if (len < 1.0) return;
    final ux = v.dx / len;
    final uy = v.dy / len;
    const size = 6.0;
    final p1 = Offset(
      to.dx - ux * size - uy * (size * 0.55),
      to.dy - uy * size + ux * (size * 0.55),
    );
    final p2 = Offset(
      to.dx - ux * size + uy * (size * 0.55),
      to.dy - uy * size - ux * (size * 0.55),
    );
    canvas.drawLine(to, p1, p);
    canvas.drawLine(to, p2, p);
  }

  @override
  bool shouldRepaint(covariant _ArchArrowPainter oldDelegate) => false;
}

class _BlockInspectorCard extends StatelessWidget {
  const _BlockInspectorCard({
    required this.block,
    required this.cfg,
  });

  final ArchitectureBlock block;
  final SpacecraftConfig cfg;

  @override
  Widget build(BuildContext context) {
    final massInfo = _blockMassSummary(block, cfg);
    final comps = block.componentIds
        .map(cfg.byId)
        .whereType<SpacecraftComponent>()
        .toList();
    final picds = PhysicalIcdCatalog.items
        .where((p) => block.physicalIcdIds.contains(p.id))
        .toList();
    final difs = DigitalContractCatalog.contracts
        .where((d) => block.digitalInterfaceIds.contains(d.id))
        .toList();

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0A101D),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${block.title} (${block.category.label})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF38BDF8),
                  ),
                ),
              ),
              budgetStatusBadge(
                massInfo.hasUnresolved ? 'INCOMPLETE / OPEN' : 'NOMINAL',
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            block.functionalRole,
            style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
          ),
          const Divider(height: 14, color: Color(0xFF1E293B)),
          kvMetric('Block Known Mass', massInfo.shortText),
          const SizedBox(height: 4),
          const Text(
            'MAPPED COMPONENTS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF94A3B8),
            ),
          ),
          if (comps.isEmpty)
            const Text(
              '• None in current BOM (external / passive supporting)',
              style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
            )
          else
            for (final c in comps)
              Text(
                '• ${c.componentId} ×${c.quantity}: ${c.name} '
                '(${c.massG.includedInParent ? 'in ${c.parentId}' : (c.massG.value == null ? 'NULL' : '${c.massG.value} g')} • ${c.massG.status.wireName})',
                style: const TextStyle(fontSize: 10, color: Color(0xFFE2E8F0)),
              ),
          const SizedBox(height: 6),
          const Text(
            'PHYSICAL & DIGITAL INTERFACES',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF94A3B8),
            ),
          ),
          if (picds.isEmpty && difs.isEmpty)
            const Text(
              '• No interfaces mapped.',
              style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
            ),
          for (final p in picds)
            Text(
              '• ${p.id} [${p.status.label}]: ${p.title}',
              style: const TextStyle(fontSize: 10, color: Color(0xFFF59E0B)),
            ),
          for (final d in difs)
            Text(
              '• ${d.id} [PROVISIONAL]: ${d.name} (${d.producer} -> ${d.consumer})',
              style: const TextStyle(fontSize: 10, color: Color(0xFFBAE6FD)),
            ),
        ],
      ),
    );
  }
}

({double knownG, bool hasUnresolved, String shortText}) _blockMassSummary(
  ArchitectureBlock block,
  SpacecraftConfig cfg,
) {
  var totalG = 0.0;
  var unresolved = false;
  for (final id in block.componentIds) {
    final c = cfg.byId(id);
    if (c == null) continue;
    if (c.massG.includedInParent) continue;
    if (c.massG.value == null) {
      unresolved = true;
    } else {
      totalG += c.massG.value! * c.quantity;
    }
  }
  if (block.componentIds.isEmpty) {
    return (knownG: 0.0, hasUnresolved: false, shortText: 'External / Passive');
  }
  return (
    knownG: totalG,
    hasUnresolved: unresolved,
    shortText: '${totalG.toStringAsFixed(1)} g${unresolved ? ' (+NULL)' : ''}',
  );
}
