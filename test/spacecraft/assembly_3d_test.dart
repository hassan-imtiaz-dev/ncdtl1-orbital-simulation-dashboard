import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_checks.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_layout.dart';
import 'package:orbital_simulation_dashboard/spacecraft/assembly_transforms.dart';
import 'package:orbital_simulation_dashboard/spacecraft/component_library_loader.dart';

void main() {
  group('3D Assembly Transforms, Layout & Fit Checks (Milestone 4)', () {
    test('Transform4x4 rotates points and extents accurately for orthogonal mounts', () {
      final rotZ90 = Transform4x4.fromTranslationRotationDeg(
        tx: 10.0,
        ty: 20.0,
        tz: -5.0,
        rzDeg: 90.0,
      );
      final pt = rotZ90.transformPoint(1.0, 0.0, 0.0);
      expect(pt.$1, closeTo(10.0, 1e-9));
      expect(pt.$2, closeTo(21.0, 1e-9));
      expect(pt.$3, closeTo(-5.0, 1e-9));

      // C07 (10.5 x 47 x 10.5) rotated Rz=90 -> 47 x 10.5 x 10.5
      final extX = rotZ90.rotatedExtent(10.5, 47.0, 10.5);
      expect(extX.$1, closeTo(47.0, 1e-6));
      expect(extX.$2, closeTo(10.5, 1e-6));
      expect(extX.$3, closeTo(10.5, 1e-6));

      // C07 rotated Rx=90 -> 10.5 x 10.5 x 47
      final rotX90 = Transform4x4.fromTranslationRotationDeg(
        tx: 0,
        ty: 0,
        tz: 0,
        rxDeg: 90.0,
      );
      final extZ = rotX90.rotatedExtent(10.5, 47.0, 10.5);
      expect(extZ.$1, closeTo(10.5, 1e-6));
      expect(extZ.$2, closeTo(10.5, 1e-6));
      expect(extZ.$3, closeTo(47.0, 1e-6));
    });

    test('AABB overlap handles overlapping, touching within 0.1 mm, and separated boxes', () {
      const boxA = AabbBox(
        minX: 0,
        maxX: 10,
        minY: 0,
        maxY: 10,
        minZ: 0,
        maxZ: 10,
      );
      const boxOverlap = AabbBox(
        minX: 8,
        maxX: 15,
        minY: 2,
        maxY: 8,
        minZ: 0,
        maxZ: 10,
      );
      const boxTouchWithinTol = AabbBox(
        minX: 9.95,
        maxX: 20,
        minY: 0,
        maxY: 10,
        minZ: 0,
        maxZ: 10,
      );
      const boxSeparated = AabbBox(
        minX: 12,
        maxX: 20,
        minY: 0,
        maxY: 10,
        minZ: 0,
        maxZ: 10,
      );

      final ov = boxA.overlapWith(boxOverlap, toleranceMm: 0.1);
      expect(ov, isNotNull);
      expect(ov!.dx, closeTo(2.0, 1e-9));
      expect(ov.dy, closeTo(6.0, 1e-9));
      expect(ov.dz, closeTo(10.0, 1e-9));

      expect(boxA.overlapWith(boxTouchWithinTol, toleranceMm: 0.1), isNull);
      expect(boxA.overlapWith(boxSeparated, toleranceMm: 0.1), isNull);
    });

    test('Envelope containment detects inside vs outside 100 x 100 x 113.5 mm', () {
      const inside = AabbBox(
        minX: -48.0,
        maxX: 48.0,
        minY: -46.0,
        maxY: 46.0,
        minZ: -56.75,
        maxZ: 56.75,
      );
      const outside = AabbBox(
        minX: -52.0,
        maxX: 48.0,
        minY: -40.0,
        maxY: 40.0,
        minZ: -10.0,
        maxZ: 10.0,
      );

      expect(inside.isContainedIn(AssemblyLayoutBuilder.referenceEnvelope), isTrue);
      expect(outside.isContainedIn(AssemblyLayoutBuilder.referenceEnvelope), isFalse);
    });

    test('L02 fixture 3D assembly places unique orthogonal instances and reports real conflicts', () async {
      final cfg = await ComponentLibraryLoader.loadL02FixtureFromDirectory(
        'assets/components',
      );
      final placed = AssemblyLayoutBuilder.build(cfg);

      // Unique instance IDs across all placed 3D objects
      final ids = placed.map((p) => p.instanceId).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.length, 19); // 1+1+1+4+1+3+3+1+1+1+1+1

      // Wheels and magnetorquers orthogonal along X, Y, Z
      final wheelAxes = placed
          .where((p) => p.component.componentId == 'C06')
          .map((p) => p.orthogonalAxis)
          .toList();
      expect(wheelAxes, ['X', 'Y', 'Z']);

      final torquerAxes = placed
          .where((p) => p.component.componentId == 'C07')
          .map((p) => p.orthogonalAxis)
          .toList();
      expect(torquerAxes, ['X', 'Y', 'Z']);

      // Null-geometry placeholders flagged
      final placeholders = placed
          .where((p) => p.isPlaceholderGeometry && p.component.parentId == null)
          .map((p) => p.instanceId)
          .toList();
      expect(
        placeholders,
        containsAll(<String>['C04-1', 'C04-2', 'C04-3', 'C04-4', 'C08-1', 'AUX-1']),
      );

      final fit = AssemblyFitChecker.evaluate(placed);
      expect(fit.checks.length, 6);
      expect(fit.isIncomplete, isTrue);
      expect(fit.hasFailures, isTrue);

      debugPrint('\n=== MILESTONE 4 FIT & CLEARANCE CHECKS ===');
      debugPrint('Overall Status: ${fit.overallStatusLabel}');
      for (final chk in fit.checks) {
        debugPrint('[${chk.status.label}] ${chk.id} ${chk.title}: ${chk.summary}');
      }
      debugPrint('--- Detected Conflicts (${fit.detectedConflicts.length}) ---');
      for (final c in fit.detectedConflicts) {
        debugPrint('  * $c');
      }
    });
  });
}
