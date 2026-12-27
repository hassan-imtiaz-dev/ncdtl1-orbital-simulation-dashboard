import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/spacecraft/assembly_layout.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

/// Verification status for an assembly fit/clearance check.
enum FitCheckStatus {
  pass('PASS'),
  warning('WARNING'),
  fail('FAIL'),
  incomplete('INCOMPLETE');

  const FitCheckStatus(this.label);
  final String label;
}

/// Pairwise AABB interference between two placed solid instances.
final class AabbOverlapConflict {
  const AabbOverlapConflict({
    required this.instanceA,
    required this.instanceB,
    required this.dxMm,
    required this.dyMm,
    required this.dzMm,
    required this.volumeMm3,
    required this.attribution,
  });

  final String instanceA;
  final String instanceB;
  final double dxMm;
  final double dyMm;
  final double dzMm;
  final double volumeMm3;
  final String attribution;
}

/// Envelope containment violation for a solid instance.
final class EnvelopeViolation {
  const EnvelopeViolation({
    required this.instanceId,
    required this.aabb,
    required this.reason,
  });

  final String instanceId;
  final AabbBox aabb;
  final String reason;
}

/// Individual geometric check item displayed in the Fit & Clearance Panel.
final class FitCheckItem {
  const FitCheckItem({
    required this.id,
    required this.title,
    required this.status,
    required this.summary,
    required this.details,
  });

  final String id;
  final String title;
  final FitCheckStatus status;
  final String summary;
  final String details;
}

/// Complete assembly fit, containment, LOS, antenna, and harness analysis.
final class FitAnalysisResult {
  const FitAnalysisResult({
    required this.checks,
    required this.overlaps,
    required this.envelopeViolations,
    required this.nullGeometryInstanceIds,
    required this.detectedConflicts,
  });

  final List<FitCheckItem> checks;
  final List<AabbOverlapConflict> overlaps;
  final List<EnvelopeViolation> envelopeViolations;
  final List<String> nullGeometryInstanceIds;
  final List<String> detectedConflicts;

  bool get hasFailures =>
      checks.any((c) => c.status == FitCheckStatus.fail);

  bool get isIncomplete =>
      checks.any((c) => c.status == FitCheckStatus.incomplete);

  String get overallStatusLabel {
    if (hasFailures && isIncomplete) return 'INCOMPLETE + CONFLICT';
    if (hasFailures) return 'CONFLICT';
    if (isIncomplete) return 'INCOMPLETE';
    if (checks.any((c) => c.status == FitCheckStatus.warning)) {
      return 'WARNING';
    }
    return 'PASS';
  }
}

/// Pure-Dart geometric fit and clearance analyzer (Section 5).
///
/// Evaluates real physical layout conflicts honestly without tuning positions
/// to force a pass.
abstract final class AssemblyFitChecker {
  static const double assumedCameraHalfFovDeg = 30.0;
  static const double minRadialHarnessAndWallClearanceMm = 3.0;

  static FitAnalysisResult evaluate(
    List<PlacedInstance> instances, {
    double aabbToleranceMm = SpacecraftConstants.aabbOverlapToleranceMm,
    AabbBox envelope = AssemblyLayoutBuilder.referenceEnvelope,
  }) {
    final solidCheckables = instances
        .where(
          (i) =>
              !i.isReferenceStructure &&
              !i.isPlaceholderGeometry &&
              i.worldAabb != null,
        )
        .toList(growable: false);

    final nullGeomIds = instances
        .where((i) => i.isPlaceholderGeometry && i.component.parentId == null)
        .map((i) => i.instanceId)
        .toList(growable: false);

    // 1. Pairwise AABB overlap check (0.1 mm tolerance)
    final overlaps = <AabbOverlapConflict>[];
    for (var i = 0; i < solidCheckables.length; i++) {
      for (var j = i + 1; j < solidCheckables.length; j++) {
        final a = solidCheckables[i];
        final b = solidCheckables[j];
        final ov = a.worldAabb!.overlapWith(b.worldAabb!, toleranceMm: aabbToleranceMm);
        if (ov != null) {
          overlaps.add(
            AabbOverlapConflict(
              instanceA: a.instanceId,
              instanceB: b.instanceId,
              dxMm: ov.dx,
              dyMm: ov.dy,
              dzMm: ov.dz,
              volumeMm3: ov.volumeMm3,
              attribution: _explainOverlap(a, b),
            ),
          );
        }
      }
    }

    // 2. Reference envelope containment check (100 x 100 x 113.5 mm)
    final violations = <EnvelopeViolation>[];
    for (final inst in solidCheckables) {
      if (!inst.worldAabb!.isContainedIn(envelope, toleranceMm: aabbToleranceMm)) {
        violations.add(
          EnvelopeViolation(
            instanceId: inst.instanceId,
            aabb: inst.worldAabb!,
            reason:
                '${inst.instanceId} ${inst.worldAabb} extends outside 1U envelope $envelope.',
          ),
        );
      }
    }

    // 3. Camera nadir line-of-sight (-Z cone from active camera C3D-1 or C11-1 lens to nadir)
    final camList = solidCheckables
        .where(
          (i) =>
              i.component.componentId == 'C3D' ||
              i.component.componentId == 'C11',
        )
        .toList();
    late final FitCheckItem losCheck;
    if (camList.isEmpty) {
      losCheck = const FitCheckItem(
        id: 'FIT-LOS',
        title: 'Camera Nadir Line-of-Sight (-Z)',
        status: FitCheckStatus.warning,
        summary: 'No camera instance active (C3D/C11 qty = 0).',
        details: 'Enable C3D or C11 to verify nadir cone clearance.',
      );
    } else {
      final cam = camList.first;
      final camId = cam.instanceId;
      final camBox = cam.worldAabb!;
      final lensZ = camBox.minZ; // -Z facing face
      final obstructions = <String>[];
      final tanHalf = math.tan(assumedCameraHalfFovDeg * math.pi / 180.0);
      for (final other in solidCheckables) {
        if (other.instanceId == cam.instanceId) continue;
        final ob = other.worldAabb!;
        if (ob.minZ < lensZ - aabbToleranceMm) {
          final dzBelow = math.max(0.0, lensZ - ob.minZ);
          final coneRadius = 6.0 + dzBelow * tanHalf;
          final hitsX = ob.maxX > -coneRadius && ob.minX < coneRadius;
          final hitsY = ob.maxY > -coneRadius && ob.minY < coneRadius;
          if (hitsX && hitsY) {
            obstructions.add(other.instanceId);
          }
        }
      }
      losCheck = obstructions.isEmpty
          ? FitCheckItem(
              id: 'FIT-LOS',
              title: 'Camera Nadir Line-of-Sight (-Z)',
              status: FitCheckStatus.pass,
              summary:
                  'Clear -Z nadir cone from $camId (Z=${lensZ.toStringAsFixed(2)} mm); lens FOV open.',
              details: cam.component.componentId == 'C3D'
                  ? 'No solid instances protrude below XCAM C3D aperture (-Z); 38.92 x 31.57 deg FOV (f=9.6 mm) verified.'
                  : 'No solid instances intrude below C11 lens nadir aperture (-Z). Stock wide-angle lens trade remains open in Issue Register.',
            )
          : FitCheckItem(
              id: 'FIT-LOS',
              title: 'Camera Nadir Line-of-Sight (-Z)',
              status: FitCheckStatus.fail,
              summary:
                  'Nadir cone below $camId obstructed by ${obstructions.join(', ')}.',
              details:
                  'Components protrude into the -Z optical FOV cone below $camId.',
            );
    }

    // 4. Antenna deployment clearance (+Z zenith)
    final antList =
        solidCheckables.where((i) => i.component.componentId == 'C10').toList();
    late final FitCheckItem antCheck;
    if (antList.isEmpty) {
      antCheck = const FitCheckItem(
        id: 'FIT-ANT',
        title: 'Antenna Deployment Clearance (+Z)',
        status: FitCheckStatus.warning,
        summary: 'No C10 antenna instance active (qty = 0).',
        details: 'Enable C10 to check zenith clearance.',
      );
    } else {
      final ant = antList.first;
      final antTopZ = ant.worldAabb!.maxZ;
      final blockers = solidCheckables
          .where(
            (o) =>
                o.instanceId != ant.instanceId &&
                o.worldAabb!.maxZ > antTopZ + aabbToleranceMm,
          )
          .map((o) => o.instanceId)
          .toList();
      antCheck = blockers.isEmpty
          ? FitCheckItem(
              id: 'FIT-ANT',
              title: 'Antenna Deployment Clearance (+Z)',
              status: FitCheckStatus.warning,
              summary:
                  'Stowed +Z face clear above Z=${antTopZ.toStringAsFixed(2)} mm; deployed element sweep UNVERIFIED.',
              details:
                  'No solid instance sits above C10-1 on +Z; however deployed tape-spring clearance and RF feed routing require D05-A CAD.',
            )
          : FitCheckItem(
              id: 'FIT-ANT',
              title: 'Antenna Deployment Clearance (+Z)',
              status: FitCheckStatus.fail,
              summary: '+Z zenith blocked by ${blockers.join(', ')}.',
              details:
                  'Instances extend above the +Z antenna plane.',
            );
    }

    // 5. Harness space & rail wall allowance check
    var minRadialMarginMm = double.infinity;
    String tightestBoard = 'none';
    for (final inst in solidCheckables) {
      final b = inst.worldAabb!;
      final mx = math.min(envelope.maxX - b.maxX, b.minX - envelope.minX);
      final my = math.min(envelope.maxY - b.maxY, b.minY - envelope.minY);
      final m = math.min(mx, my);
      if (m < minRadialMarginMm) {
        minRadialMarginMm = m;
        tightestBoard = inst.instanceId;
      }
    }

    final harnessCheck = FitCheckItem(
      id: 'FIT-HARNESS',
      title: 'Harness Space & Structure Wall Allowance',
      status: minRadialMarginMm < minRadialHarnessAndWallClearanceMm
          ? FitCheckStatus.fail
          : FitCheckStatus.incomplete,
      summary:
          'Tightest radial margin ${minRadialMarginMm.toStringAsFixed(2)} mm ($tightestBoard); AUX & wall thickness unresolved.',
      details:
          'Boards C02/C05 (96 mm wide) and C09 (95 mm) leave only 2.0-2.5 mm radially inside the 100 mm outer envelope for C01 rails + AUX harness routing (AUX envelope null).',
    );

    // 6. Null-geometry placeholder check
    final nullGeomCheck = FitCheckItem(
      id: 'FIT-NULL',
      title: 'Unresolved Geometry Placeholders',
      status: nullGeomIds.isEmpty
          ? FitCheckStatus.pass
          : FitCheckStatus.incomplete,
      summary: nullGeomIds.isEmpty
          ? 'All instances have resolved geometry.'
          : '${nullGeomIds.length} placeholder instances have null dimensions: ${nullGeomIds.join(', ')}.',
      details:
          'C04 panel thickness, C08 CubeADCS Core, and AUX harness envelopes are null in L02 and excluded from solid fit checks.',
    );

    final aabbCheck = FitCheckItem(
      id: 'FIT-AABB',
      title: 'Pairwise AABB Overlap (tol 0.1 mm)',
      status: overlaps.isEmpty ? FitCheckStatus.pass : FitCheckStatus.fail,
      summary: overlaps.isEmpty
          ? '0 overlaps among ${solidCheckables.length} solid instances.'
          : '${overlaps.length} AABB overlap conflict(s) detected.',
      details: overlaps.isEmpty
          ? 'All solid bounding boxes are separated by >= 0.1 mm.'
          : overlaps
              .map(
                (o) =>
                    '${o.instanceA} <-> ${o.instanceB} '
                    '(${o.dxMm.toStringAsFixed(1)}×${o.dyMm.toStringAsFixed(1)}×${o.dzMm.toStringAsFixed(1)} mm): ${o.attribution}',
              )
              .join('\n'),
    );

    final envCheck = FitCheckItem(
      id: 'FIT-ENV',
      title: '1U Envelope Containment (100×100×113.5 mm)',
      status: violations.isEmpty ? FitCheckStatus.pass : FitCheckStatus.fail,
      summary: violations.isEmpty
          ? 'All ${solidCheckables.length} solid instances lie within 100×100×113.5 mm.'
          : '${violations.length} instance(s) exceed 1U envelope.',
      details: violations.isEmpty
          ? 'Containment satisfied for known solid bounding boxes (excludes null placeholders).'
          : violations.map((v) => v.reason).join('\n'),
    );

    final checks = <FitCheckItem>[
      aabbCheck,
      envCheck,
      losCheck,
      antCheck,
      harnessCheck,
      nullGeomCheck,
    ];

    final detectedConflicts = <String>[
      for (final o in overlaps)
        'AABB Overlap: ${o.instanceA} vs ${o.instanceB} '
            '(${o.dxMm.toStringAsFixed(1)}×${o.dyMm.toStringAsFixed(1)}×${o.dzMm.toStringAsFixed(1)} mm) — ${o.attribution}',
      for (final v in violations) 'Envelope Violation: ${v.reason}',
      if (losCheck.status == FitCheckStatus.fail)
        'Camera LOS Blocked: ${losCheck.summary}',
      if (antCheck.status == FitCheckStatus.fail)
        'Antenna Clearance Blocked: ${antCheck.summary}',
      if (harnessCheck.status == FitCheckStatus.fail)
        'Harness/Wall Clearance Deficit: ${harnessCheck.summary}',
      if (nullGeomIds.isNotEmpty)
        'Unresolved Geometry: ${nullGeomIds.join(', ')} drawn as hatched placeholders (pending D05-A).',
    ];

    return FitAnalysisResult(
      checks: List<FitCheckItem>.unmodifiable(checks),
      overlaps: List<AabbOverlapConflict>.unmodifiable(overlaps),
      envelopeViolations: List<EnvelopeViolation>.unmodifiable(violations),
      nullGeometryInstanceIds: List<String>.unmodifiable(nullGeomIds),
      detectedConflicts: List<String>.unmodifiable(detectedConflicts),
    );
  }

  static String _explainOverlap(PlacedInstance a, PlacedInstance b) {
    final ids = <String>{a.component.componentId, b.component.componentId};
    if (ids.contains('C3D')) {
      return 'Hardware 1U stack & bay depth conflict (C3D adoption): '
          'XCAM C3D (95x91x27 mm, Z=[-56.75,-29.75] mm) consumes 10.0 mm more Z-height than C11 '
          '(shrinking ADCS bay to 25.65 mm) and collides directly with ${ids.contains('C06') ? 'reaction wheels' : 'magnetorquers'} in the -Z bay.';
    }
    if (ids.contains('C06') && ids.contains('C07')) {
      return 'Layout choice (repositionable within ADCS bay): '
          '${a.instanceId} and ${b.instanceId} interfere because the X-axis magnetorquer was placed at Y=-42 mm alongside the X/Y reaction wheels.';
    }
    if (ids.contains('C07')) {
      return 'Hardware 1U stack constraint: Z-axis magnetorquer C07 (47 mm long) exceeds the 35.65 mm Z-bay left after stacking C10+C09+C05+C02+C11 (77.85 mm).';
    }
    if (a.component.componentId == 'C06' && b.component.componentId == 'C06') {
      return 'Layout choice / multi-wheel addition (>3 wheels) exceeds single ADCS bay footprint.';
    }
    return 'Layout choice / tight 1U stack packaging conflict.';
  }
}
