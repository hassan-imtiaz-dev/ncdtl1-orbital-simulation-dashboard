import 'dart:math' as math;

import 'package:orbital_simulation_dashboard/spacecraft/assembly_transforms.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

/// Axis-aligned bounding box in spacecraft body coordinates (mm).
final class AabbBox {
  const AabbBox({
    required this.minX,
    required this.maxX,
    required this.minY,
    required this.maxY,
    required this.minZ,
    required this.maxZ,
  });

  final double minX;
  final double maxX;
  final double minY;
  final double maxY;
  final double minZ;
  final double maxZ;

  double get sizeX => maxX - minX;
  double get sizeY => maxY - minY;
  double get sizeZ => maxZ - minZ;

  (double, double, double) get center => (
        0.5 * (minX + maxX),
        0.5 * (minY + maxY),
        0.5 * (minZ + maxZ),
      );

  /// Returns the penetration overlap depth `(dx, dy, dz)` in mm if this box
  /// overlaps [other] by more than [toleranceMm] along all 3 axes, or `null`
  /// if separated/touching within tolerance.
  ({double dx, double dy, double dz, double volumeMm3})? overlapWith(
    AabbBox other, {
    double toleranceMm = SpacecraftConstants.aabbOverlapToleranceMm,
  }) {
    final dx = math.min(maxX, other.maxX) - math.max(minX, other.minX);
    final dy = math.min(maxY, other.maxY) - math.max(minY, other.minY);
    final dz = math.min(maxZ, other.maxZ) - math.max(minZ, other.minZ);
    if (dx > toleranceMm && dy > toleranceMm && dz > toleranceMm) {
      return (dx: dx, dy: dy, dz: dz, volumeMm3: dx * dy * dz);
    }
    return null;
  }

  /// Checks whether this box lies within [envelope] up to [toleranceMm].
  bool isContainedIn(
    AabbBox envelope, {
    double toleranceMm = SpacecraftConstants.aabbOverlapToleranceMm,
  }) =>
      minX >= envelope.minX - toleranceMm &&
      maxX <= envelope.maxX + toleranceMm &&
      minY >= envelope.minY - toleranceMm &&
      maxY <= envelope.maxY + toleranceMm &&
      minZ >= envelope.minZ - toleranceMm &&
      maxZ <= envelope.maxZ + toleranceMm;

  @override
  String toString() =>
      'AABB(X:[${minX.toStringAsFixed(2)}, ${maxX.toStringAsFixed(2)}], '
      'Y:[${minY.toStringAsFixed(2)}, ${maxY.toStringAsFixed(2)}], '
      'Z:[${minZ.toStringAsFixed(2)}, ${maxZ.toStringAsFixed(2)}])';
}

/// Placed spacecraft component instance in the 1U body frame (`X,Y` across
/// 100 mm faces, `Z` along 113.5 mm, `-Z` = Nadir, `+Z` = Zenith, origin at
/// envelope center `(0, 0, 0)`).
final class PlacedInstance {
  const PlacedInstance({
    required this.instanceId,
    required this.component,
    required this.transform,
    required this.displaySizeMm,
    required this.isPlaceholderGeometry,
    required this.isReferenceStructure,
    required this.isSolarPanel,
    required this.worldAabb,
    required this.explodeDirection,
    required this.orthogonalAxis,
    required this.mountingNote,
  });

  final String instanceId;
  final SpacecraftComponent component;
  final Transform4x4 transform;
  final (double, double, double) displaySizeMm;
  final bool isPlaceholderGeometry;
  final bool isReferenceStructure;
  final bool isSolarPanel;
  final AabbBox? worldAabb;
  final (double, double, double) explodeDirection;
  final String? orthogonalAxis;
  final String mountingNote;

  AabbBox displayAabb({double explodeDistanceMm = 0.0}) {
    final ext = transform.rotatedExtent(
      displaySizeMm.$1,
      displaySizeMm.$2,
      displaySizeMm.$3,
    );
    final cx = transform.tx + explodeDirection.$1 * explodeDistanceMm;
    final cy = transform.ty + explodeDirection.$2 * explodeDistanceMm;
    final cz = transform.tz + explodeDirection.$3 * explodeDistanceMm;
    return AabbBox(
      minX: cx - ext.$1 * 0.5,
      maxX: cx + ext.$1 * 0.5,
      minY: cy - ext.$2 * 0.5,
      maxY: cy + ext.$2 * 0.5,
      minZ: cz - ext.$3 * 0.5,
      maxZ: cz + ext.$3 * 0.5,
    );
  }
}

/// Builds deterministic Level-2 engineering geometry placements for all
/// component instances in [SpacecraftConfig].
abstract final class AssemblyLayoutBuilder {
  static const AabbBox referenceEnvelope = AabbBox(
    minX: -SpacecraftConstants.envelopeXMm * 0.5,
    maxX: SpacecraftConstants.envelopeXMm * 0.5,
    minY: -SpacecraftConstants.envelopeYMm * 0.5,
    maxY: SpacecraftConstants.envelopeYMm * 0.5,
    minZ: -SpacecraftConstants.envelopeZMm * 0.5,
    maxZ: SpacecraftConstants.envelopeZMm * 0.5,
  );

  // Representative display-only dimensions (mm) for null-geometry hatched
  // placeholders; excluded from budgets and fit AABB overlap sums.
  static const (double, double, double) _c04PlaceholderDisplayMm = (
    98.0,
    111.5,
    2.0,
  );
  static const (double, double, double) _c08PlaceholderDisplayMm = (
    40.0,
    40.0,
    14.0,
  );
  static const (double, double, double) _auxPlaceholderDisplayMm = (
    18.0,
    18.0,
    20.0,
  );
  static const (double, double, double) _c03VisualHintMm = (
    70.0,
    38.0,
    18.0,
  );

  static List<PlacedInstance> build(SpacecraftConfig config) {
    final placed = <PlacedInstance>[];

    for (final c in config.components) {
      for (var i = 0; i < c.instanceIds.length; i++) {
        final instId = c.instanceIds[i];
        placed.add(_placeInstance(c, i, instId));
      }
    }
    return List<PlacedInstance>.unmodifiable(placed);
  }

  static PlacedInstance _placeInstance(
    SpacecraftComponent c,
    int index,
    String instId,
  ) {
    switch (c.componentId) {
      case 'C01':
        return _solid(
          instId: instId,
          c: c,
          tx: 0.0,
          ty: 0.0,
          tz: 0.0,
          explode: (0.0, 0.0, 0.0),
          isReferenceStructure: true,
          note: '1U reference envelope centered at origin (100x100x113.5 mm).',
        );

      case 'C10':
        // Zenith (+Z) face: 98 x 98 x 7 mm -> tz = 56.75 - 3.5 = +53.25 mm
        return _solid(
          instId: instId,
          c: c,
          tx: 0.0,
          ty: 0.0,
          tz: 53.25,
          explode: (0.0, 0.0, 1.15),
          note: 'Mounted on +Z (Zenith) face, stowed 98x98x7 mm.',
        );

      case 'C09':
        // TRXVU (90 x 95 x 15 mm) packed directly beneath C10 (Z: 34.75..49.75 -> tz = +42.25)
        return _solid(
          instId: instId,
          c: c,
          tx: 0.0,
          ty: 0.0,
          tz: 42.25,
          explode: (0.0, 0.0, 0.65),
          note: 'Upper PC104 stack below C10 (+Z zenith side).',
        );

      case 'C05':
        // iOBC (96 x 90 x 12.4 mm) beneath C09 (Z: 22.35..34.75 -> tz = +28.55)
        return _solid(
          instId: instId,
          c: c,
          tx: 0.0,
          ty: 0.0,
          tz: 28.55,
          explode: (0.55, 0.0, 0.25),
          note: 'Mid-upper PC104 stack below C09.',
        );

      case 'C02':
        // ICEPS2 Type A (96 x 92 x 26.45 mm) beneath C05 (Z: -4.10..22.35 -> tz = +9.125)
        return _solid(
          instId: instId,
          c: c,
          tx: 0.0,
          ty: 0.0,
          tz: 9.125,
          explode: (-0.55, 0.0, 0.05),
          note: 'Mid PC104 stack below C05 (houses integrated C03 battery).',
        );

      case 'C03':
        // Child inside C02
        final tf = Transform4x4.translation(0.0, 0.0, 9.125);
        return PlacedInstance(
          instanceId: instId,
          component: c,
          transform: tf,
          displaySizeMm: _c03VisualHintMm,
          isPlaceholderGeometry: true,
          isReferenceStructure: false,
          isSolarPanel: false,
          worldAabb: null, // Integrated inside C02; no separate fit AABB
          explodeDirection: (-0.75, -0.35, 0.05),
          orthogonalAxis: null,
          mountingNote: 'Child of C02 (integrated 2S battery; excluded from standalone fit).',
        );

      case 'C11':
        // KissCAM V2.0 (38 x 20 x 17 mm) flush at -Z Nadir face: tz = -56.75 + 8.5 = -48.25 mm
        return _solid(
          instId: instId,
          c: c,
          tx: 0.0,
          ty: 0.0,
          tz: -48.25,
          explode: (0.0, 0.0, -1.15),
          note: 'Mounted on -Z (Nadir) face with lens boresight along -Z (L02 fixture).',
        );

      case 'C3D':
        // XCAM C3D (95 x 91 x 27 mm) flush at -Z Nadir face: tz = -56.75 + 13.5 = -43.25 mm
        // Consumes Z=[-56.75, -29.75] mm, shrinking remaining ADCS bay to 25.65 mm (collisions NOT hidden).
        return _solid(
          instId: instId,
          c: c,
          tx: 0.0,
          ty: 0.0,
          tz: -43.25,
          explode: (0.0, 0.0, -1.15),
          note: 'Adopted XCAM C3D mounted on -Z (Nadir) face (95x91x27 mm, boresight -Z).',
        );

      case 'C06':
        return _placeReactionWheel(c, index, instId);

      case 'C07':
        return _placeMagnetorquer(c, index, instId);

      case 'C04':
        return _placeSolarPanelPlaceholder(c, index, instId);

      case 'C08':
        final tf = Transform4x4.translation(0.0, 0.0, -22.0);
        return PlacedInstance(
          instanceId: instId,
          component: c,
          transform: tf,
          displaySizeMm: _c08PlaceholderDisplayMm,
          isPlaceholderGeometry: true,
          isReferenceStructure: false,
          isSolarPanel: false,
          worldAabb: null,
          explodeDirection: (0.0, 0.7, -0.4),
          orthogonalAxis: null,
          mountingNote: 'NULL geometry placeholder (CubeADCS Core envelope TBD).',
        );

      case 'AUX':
      default:
        final tf = Transform4x4.translation(-36.0, 36.0, 15.0);
        return PlacedInstance(
          instanceId: instId,
          component: c,
          transform: tf,
          displaySizeMm: _auxPlaceholderDisplayMm,
          isPlaceholderGeometry: true,
          isReferenceStructure: false,
          isSolarPanel: false,
          worldAabb: null,
          explodeDirection: (-0.8, 0.8, 0.2),
          orthogonalAxis: null,
          mountingNote: 'NULL geometry placeholder (harness/brackets envelope TBD).',
        );
    }
  }

  static PlacedInstance _placeReactionWheel(
    SpacecraftComponent c,
    int index,
    String instId,
  ) {
    // Remaining Z bay between C02 (-4.10) and C11 (-39.75) is 35.65 mm tall.
    // Orthogonal mounting: index 0 -> X, 1 -> Y, 2 -> Z, extra -> stacked/offset.
    final axisIdx = index % 3;
    final tierOffsetZ = (index ~/ 3) * -28.0;
    return switch (axisIdx) {
      0 => _solid(
          instId: instId,
          c: c,
          tx: -35.0,
          ty: -34.0,
          tz: -20.0 + tierOffsetZ,
          ryDeg: 90.0,
          explode: (-0.95, -0.75, -0.35),
          orthogonalAxis: 'X',
          note: 'Reaction wheel orthogonal along body X axis (Ry=90 deg).',
        ),
      1 => _solid(
          instId: instId,
          c: c,
          tx: 34.0,
          ty: -35.0,
          tz: -20.0 + tierOffsetZ,
          rxDeg: 90.0,
          explode: (0.95, -0.75, -0.35),
          orthogonalAxis: 'Y',
          note: 'Reaction wheel orthogonal along body Y axis (Rx=90 deg).',
        ),
      _ => _solid(
          instId: instId,
          c: c,
          tx: 0.0,
          ty: 34.0,
          tz: -19.0 + tierOffsetZ,
          explode: (0.0, 0.95, -0.35),
          orthogonalAxis: 'Z',
          note: 'Reaction wheel orthogonal along body Z axis.',
        ),
    };
  }

  static PlacedInstance _placeMagnetorquer(
    SpacecraftComponent c,
    int index,
    String instId,
  ) {
    // C07 local dimensions: 10.5 x 47 x 10.5 mm (long rod axis is local Y).
    // Orthogonal mounting:
    // - index 0 -> X rod (Rz=90 deg -> 47 x 10.5 x 10.5 mm)
    // - index 1 -> Y rod (no rot -> 10.5 x 47 x 10.5 mm)
    // - index 2 -> Z rod (Rx=90 deg -> 10.5 x 10.5 x 47 mm)
    // Note: Z-axis rod is 47 mm tall while available ADCS bay height is 35.65 mm!
    final axisIdx = index % 3;
    return switch (axisIdx) {
      0 => _solid(
          instId: instId,
          c: c,
          tx: 0.0,
          ty: -42.0,
          tz: -34.0,
          rzDeg: 90.0,
          explode: (0.0, -1.0, -0.55),
          orthogonalAxis: 'X',
          note: 'Magnetorquer rod aligned along body X axis (Rz=90 deg).',
        ),
      1 => _solid(
          instId: instId,
          c: c,
          tx: 42.0,
          ty: 12.0,
          tz: -34.0,
          explode: (1.0, 0.25, -0.55),
          orthogonalAxis: 'Y',
          note: 'Magnetorquer rod aligned along body Y axis.',
        ),
      _ => _solid(
          instId: instId,
          c: c,
          tx: -42.5,
          ty: 12.0,
          tz: -27.5,
          rxDeg: 90.0,
          explode: (-1.0, 0.25, -0.45),
          orthogonalAxis: 'Z',
          note: 'Magnetorquer rod aligned along body Z axis (Rx=90 deg, 47 mm height in 35.65 mm bay).',
        ),
    };
  }

  static PlacedInstance _placeSolarPanelPlaceholder(
    SpacecraftComponent c,
    int index,
    String instId,
  ) {
    // 4 side faces: +X, -X, +Y, -Y (panel thickness is null -> placeholder)
    final face = index % 4;
    final (tx, ty, tz, rx, ry, exp, axisName) = switch (face) {
      0 => (51.0, 0.0, 0.0, 0.0, 90.0, (1.2, 0.0, 0.0), '+X'),
      1 => (-51.0, 0.0, 0.0, 0.0, 90.0, (-1.2, 0.0, 0.0), '-X'),
      2 => (0.0, 51.0, 0.0, 90.0, 0.0, (0.0, 1.2, 0.0), '+Y'),
      _ => (0.0, -51.0, 0.0, 90.0, 0.0, (0.0, -1.2, 0.0), '-Y'),
    };
    final tf = Transform4x4.fromTranslationRotationDeg(
      tx: tx,
      ty: ty,
      tz: tz,
      rxDeg: rx,
      ryDeg: ry,
    );
    return PlacedInstance(
      instanceId: instId,
      component: c,
      transform: tf,
      displaySizeMm: _c04PlaceholderDisplayMm,
      isPlaceholderGeometry: true,
      isReferenceStructure: false,
      isSolarPanel: true,
      worldAabb: null, // Thickness is null in L02 s14
      explodeDirection: exp,
      orthogonalAxis: axisName,
      mountingNote:
          'Hatched placeholder on $axisName face (panel thickness null in L02 s14).',
    );
  }

  static PlacedInstance _solid({
    required String instId,
    required SpacecraftComponent c,
    required double tx,
    required double ty,
    required double tz,
    double rxDeg = 0.0,
    double ryDeg = 0.0,
    double rzDeg = 0.0,
    required (double, double, double) explode,
    String? orthogonalAxis,
    bool isReferenceStructure = false,
    required String note,
  }) {
    final dx = c.dimensionsMm.x!;
    final dy = c.dimensionsMm.y!;
    final dz = c.dimensionsMm.z!;
    final tf = Transform4x4.fromTranslationRotationDeg(
      tx: tx,
      ty: ty,
      tz: tz,
      rxDeg: rxDeg,
      ryDeg: ryDeg,
      rzDeg: rzDeg,
    );
    final ext = tf.rotatedExtent(dx, dy, dz);
    final aabb = AabbBox(
      minX: tx - ext.$1 * 0.5,
      maxX: tx + ext.$1 * 0.5,
      minY: ty - ext.$2 * 0.5,
      maxY: ty + ext.$2 * 0.5,
      minZ: tz - ext.$3 * 0.5,
      maxZ: tz + ext.$3 * 0.5,
    );

    return PlacedInstance(
      instanceId: instId,
      component: c,
      transform: tf,
      displaySizeMm: (dx, dy, dz),
      isPlaceholderGeometry: false,
      isReferenceStructure: isReferenceStructure,
      isSolarPanel: false,
      worldAabb: aabb,
      explodeDirection: explode,
      orthogonalAxis: orthogonalAxis,
      mountingNote: note,
    );
  }
}
