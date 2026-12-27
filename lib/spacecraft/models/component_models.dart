import 'package:orbital_simulation_dashboard/spacecraft/spacecraft_constants.dart';

/// Provenance / maturity status for spacecraft parameters.
/// Unknown numbers stay `null` with an explicit status; never replace with 0.
enum DataStatus {
  known('known'),
  reference('reference'),
  derived('derived'),
  provisional('provisional'),
  assumed('assumed'),
  unresolved('unresolved'),
  includedInParent('included_in_parent'),
  notApplicable('not_applicable');

  const DataStatus(this.wireName);

  final String wireName;

  bool get isUncertain =>
      this == derived ||
      this == provisional ||
      this == assumed ||
      this == unresolved;

  static DataStatus parse(String raw) {
    for (final s in DataStatus.values) {
      if (s.wireName == raw) return s;
    }
    throw FormatException('Unknown DataStatus "$raw"');
  }
}

/// Scalar physical value with explicit unit, provenance status, and source.
final class MeasuredValue {
  const MeasuredValue({
    required this.value,
    required this.unit,
    required this.status,
    required this.source,
    this.tolerancePlusMinus,
    this.includedInParent = false,
  });

  factory MeasuredValue.fromJson(
    Map<String, dynamic> json, {
    String defaultUnit = '',
  }) {
    final rawVal = json['value'];
    return MeasuredValue(
      value: rawVal == null ? null : (rawVal as num).toDouble(),
      unit: (json['unit'] as String?) ?? defaultUnit,
      status: DataStatus.parse(json['status'] as String),
      source: json['source'] as String,
      tolerancePlusMinus: json['tolerance_plus_minus_g'] == null
          ? null
          : (json['tolerance_plus_minus_g'] as num).toDouble(),
      includedInParent: (json['included_in_parent'] as bool?) ?? false,
    );
  }

  final double? value;
  final String unit;
  final DataStatus status;
  final String source;
  final double? tolerancePlusMinus;
  final bool includedInParent;

  bool get isMissing => value == null && !includedInParent;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'value': value,
        'unit': unit,
        'status': status.wireName,
        'source': source,
        if (tolerancePlusMinus != null)
          'tolerance_plus_minus_g': tolerancePlusMinus,
        if (includedInParent) 'included_in_parent': true,
      };
}

/// 3D bounding envelope in millimeters (`null` axes indicate unresolved geometry).
final class DimensionsMm {
  const DimensionsMm({
    required this.x,
    required this.y,
    required this.z,
    required this.status,
    required this.source,
  });

  factory DimensionsMm.fromJson(Map<String, dynamic> json) => DimensionsMm(
        x: json['x'] == null ? null : (json['x'] as num).toDouble(),
        y: json['y'] == null ? null : (json['y'] as num).toDouble(),
        z: json['z'] == null ? null : (json['z'] as num).toDouble(),
        status: DataStatus.parse(json['status'] as String),
        source: json['source'] as String,
      );

  final double? x;
  final double? y;
  final double? z;
  final DataStatus status;
  final String source;

  bool get isComplete => x != null && y != null && z != null;

  double? get volumeMm3 => isComplete ? x! * y! * z! : null;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'x': x,
        'y': y,
        'z': z,
        'unit': 'mm',
        'status': status.wireName,
        'source': source,
      };
}

/// Electrical, RF, data, or mechanical interface port on a component.
final class ComponentPort {
  const ComponentPort({
    required this.name,
    required this.type,
    required this.direction,
    required this.voltageRange,
    required this.status,
  });

  factory ComponentPort.fromJson(Map<String, dynamic> json) => ComponentPort(
        name: json['name'] as String,
        type: json['type'] as String,
        direction: json['direction'] as String,
        voltageRange: json['voltage_range'] as String?,
        status: DataStatus.parse(json['status'] as String),
      );

  final String name;
  final String type;
  final String direction;
  final String? voltageRange;
  final DataStatus status;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'type': type,
        'direction': direction,
        'voltage_range': voltageRange,
        'status': status.wireName,
      };
}

/// Average power and voltage rail metadata.
final class PowerSpec {
  const PowerSpec({
    required this.avgW,
    required this.voltageV,
    required this.status,
    required this.source,
  });

  factory PowerSpec.fromJson(Map<String, dynamic> json) {
    final vRaw = json['voltage_v'];
    return PowerSpec(
      avgW: json['avg_w'] == null ? null : (json['avg_w'] as num).toDouble(),
      voltageV: vRaw?.toString(),
      status: DataStatus.parse(json['status'] as String),
      source: json['source'] as String,
    );
  }

  final double? avgW;
  final String? voltageV;
  final DataStatus status;
  final String source;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'avg_w': avgW,
        'voltage_v': voltageV,
        'status': status.wireName,
        'source': source,
      };
}

/// Standard component record (L02 s18).
final class SpacecraftComponent {
  const SpacecraftComponent({
    required this.componentId,
    required this.name,
    required this.manufacturer,
    required this.subsystem,
    required this.quantity,
    required this.instanceIds,
    required this.parentId,
    required this.massG,
    required this.dimensionsMm,
    required this.power,
    required this.ports,
    required this.limits,
    required this.geometryLevel,
    required this.source,
    required this.notes,
  });

  factory SpacecraftComponent.fromJson(Map<String, dynamic> json) =>
      SpacecraftComponent(
        componentId: json['component_id'] as String,
        name: json['name'] as String,
        manufacturer: json['manufacturer'] as String,
        subsystem: json['subsystem'] as String,
        quantity: json['quantity'] as int,
        instanceIds: List<String>.unmodifiable(
          (json['instance_ids'] as List<dynamic>).cast<String>(),
        ),
        parentId: json['parent_id'] as String?,
        massG: MeasuredValue.fromJson(
          json['mass_g'] as Map<String, dynamic>,
          defaultUnit: 'g',
        ),
        dimensionsMm: DimensionsMm.fromJson(
          json['dimensions_mm'] as Map<String, dynamic>,
        ),
        power: PowerSpec.fromJson(json['power'] as Map<String, dynamic>),
        ports: List<ComponentPort>.unmodifiable(
          (json['ports'] as List<dynamic>)
              .map((e) => ComponentPort.fromJson(e as Map<String, dynamic>)),
        ),
        limits: Map<String, dynamic>.unmodifiable(
          json['limits'] as Map<String, dynamic>,
        ),
        geometryLevel: json['geometry_level'] as int,
        source: json['source'] as String,
        notes: json['notes'] as String,
      );

  final String componentId;
  final String name;
  final String manufacturer;
  final String subsystem;
  final int quantity;
  final List<String> instanceIds;
  final String? parentId;
  final MeasuredValue massG;
  final DimensionsMm dimensionsMm;
  final PowerSpec power;
  final List<ComponentPort> ports;
  final Map<String, dynamic> limits;
  final int geometryLevel;
  final String source;
  final String notes;

  SpacecraftComponent withQuantity(int newQuantity) {
    if (newQuantity < 0) {
      throw ArgumentError.value(newQuantity, 'newQuantity', 'Must be >= 0');
    }
    final ids = List<String>.generate(
      newQuantity,
      (i) => '$componentId-${i + 1}',
      growable: false,
    );
    return SpacecraftComponent(
      componentId: componentId,
      name: name,
      manufacturer: manufacturer,
      subsystem: subsystem,
      quantity: newQuantity,
      instanceIds: List<String>.unmodifiable(ids),
      parentId: parentId,
      massG: massG,
      dimensionsMm: dimensionsMm,
      power: power,
      ports: ports,
      limits: limits,
      geometryLevel: geometryLevel,
      source: source,
      notes: notes,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'component_id': componentId,
        'name': name,
        'manufacturer': manufacturer,
        'subsystem': subsystem,
        'quantity': quantity,
        'instance_ids': instanceIds,
        'parent_id': parentId,
        'mass_g': massG.toJson(),
        'dimensions_mm': dimensionsMm.toJson(),
        'power': power.toJson(),
        'ports': ports.map((p) => p.toJson()).toList(),
        'limits': limits,
        'geometry_level': geometryLevel,
        'source': source,
        'notes': notes,
      };
}

/// Battery capacity choice for C03 (22.5 Wh baseline vs 28.8 Wh unresolved).
enum BatteryVariant {
  baseline22_5Wh(
    SpacecraftConstants.batteryBaselineCapacityWh,
    '22.5 Wh (baseline)',
    DataStatus.known,
  ),
  alternative28_8Wh(
    SpacecraftConstants.batteryAlternativeCapacityWh,
    '28.8 Wh (alternative — UNRESOLVED)',
    DataStatus.unresolved,
  );

  const BatteryVariant(this.capacityWh, this.label, this.status);

  final double capacityWh;
  final String label;
  final DataStatus status;
}

/// Named spacecraft camera/configuration presets.
enum SpacecraftCameraPreset {
  flightC3d('Flight (XCAM C3D)'),
  l02Fixture('L02 Fixture (C11)');

  const SpacecraftCameraPreset(this.label);
  final String label;
}

/// Shared spacecraft configuration state consumed by budgets and the 3D assembly.
final class SpacecraftConfig {
  const SpacecraftConfig({
    required this.components,
    required this.defaultQuantities,
    this.batteryVariant = BatteryVariant.baseline22_5Wh,
    this.cameraPreset = SpacecraftCameraPreset.flightC3d,
  });

  factory SpacecraftConfig.fromLibrary(
    List<SpacecraftComponent> library, {
    SpacecraftCameraPreset cameraPreset = SpacecraftCameraPreset.flightC3d,
  }) {
    final defaults = <String, int>{
      for (final c in library) c.componentId: c.quantity,
    };
    return SpacecraftConfig(
      components: List<SpacecraftComponent>.unmodifiable(library),
      defaultQuantities: Map<String, int>.unmodifiable(defaults),
      cameraPreset: cameraPreset,
    );
  }

  final List<SpacecraftComponent> components;
  final Map<String, int> defaultQuantities;
  final BatteryVariant batteryVariant;
  final SpacecraftCameraPreset cameraPreset;

  SpacecraftComponent? byId(String componentId) {
    for (final c in components) {
      if (c.componentId == componentId) return c;
    }
    return null;
  }

  SpacecraftComponent? get activeCamera {
    final c3d = byId('C3D');
    if (c3d != null && c3d.quantity > 0) return c3d;
    final c11 = byId('C11');
    if (c11 != null && c11.quantity > 0) return c11;
    return c3d ?? c11;
  }

  SpacecraftConfig withCameraPreset(SpacecraftCameraPreset preset) {
    final updated = components.map((c) {
      if (preset == SpacecraftCameraPreset.flightC3d) {
        if (c.componentId == 'C3D') return c.withQuantity(1);
        if (c.componentId == 'C11') return c.withQuantity(0);
      } else {
        if (c.componentId == 'C11') return c.withQuantity(1);
        if (c.componentId == 'C3D') return c.withQuantity(0);
      }
      return c;
    }).toList(growable: false);

    return SpacecraftConfig(
      components: List<SpacecraftComponent>.unmodifiable(updated),
      defaultQuantities: defaultQuantities,
      batteryVariant: batteryVariant,
      cameraPreset: preset,
    );
  }

  /// Returns a strict 12-component L02 fixture view (excluding C3D, activating C11=1).
  SpacecraftConfig asStrictL02Fixture() {
    final filtered = components
        .where((c) => c.componentId != 'C3D')
        .map((c) => c.componentId == 'C11' ? c.withQuantity(1) : c)
        .toList(growable: false);
    return SpacecraftConfig.fromLibrary(
      filtered,
      cameraPreset: SpacecraftCameraPreset.l02Fixture,
    );
  }

  SpacecraftConfig withComponentQuantity(String componentId, int quantity) {
    final updated = components
        .map((c) => c.componentId == componentId ? c.withQuantity(quantity) : c)
        .toList(growable: false);
    return SpacecraftConfig(
      components: List<SpacecraftComponent>.unmodifiable(updated),
      defaultQuantities: defaultQuantities,
      batteryVariant: batteryVariant,
      cameraPreset: cameraPreset,
    );
  }

  SpacecraftConfig withBatteryVariant(BatteryVariant variant) =>
      SpacecraftConfig(
        components: components,
        defaultQuantities: defaultQuantities,
        batteryVariant: variant,
        cameraPreset: cameraPreset,
      );

  SpacecraftConfig resetToDefaults() {
    final restored = components.map((c) {
      final defQty = defaultQuantities[c.componentId] ?? c.quantity;
      return c.withQuantity(defQty);
    }).toList(growable: false);
    return SpacecraftConfig(
      components: List<SpacecraftComponent>.unmodifiable(restored),
      defaultQuantities: defaultQuantities,
      batteryVariant: BatteryVariant.baseline22_5Wh,
      cameraPreset: SpacecraftCameraPreset.flightC3d,
    );
  }
}
