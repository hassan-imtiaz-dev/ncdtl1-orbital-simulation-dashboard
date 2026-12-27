import 'dart:convert';
import 'dart:io';

import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';

/// Exception thrown when a component JSON fails schema or invariant validation.
final class ComponentSchemaException implements Exception {
  const ComponentSchemaException(this.message);

  final String message;

  @override
  String toString() => 'ComponentSchemaException: $message';
}

/// Pure-Dart loader and schema validator for `assets/components/*.json`.
abstract final class ComponentLibraryLoader {
  static const List<String> requiredTopLevelKeys = <String>[
    'component_id',
    'name',
    'manufacturer',
    'subsystem',
    'quantity',
    'instance_ids',
    'parent_id',
    'mass_g',
    'dimensions_mm',
    'power',
    'ports',
    'limits',
    'geometry_level',
    'source',
    'notes',
  ];

  static const Set<String> allowedStatuses = <String>{
    'known',
    'reference',
    'derived',
    'provisional',
    'assumed',
    'unresolved',
    'included_in_parent',
    'not_applicable',
  };

  /// Validates a raw JSON map against the L02 s18 component schema rules and
  /// parses it into a [SpacecraftComponent].
  static SpacecraftComponent parseAndValidate(Map<String, dynamic> json) {
    for (final key in requiredTopLevelKeys) {
      if (!json.containsKey(key)) {
        throw ComponentSchemaException('Missing required field "$key".');
      }
    }

    final id = json['component_id'];
    if (id is! String || id.trim().isEmpty) {
      throw const ComponentSchemaException(
        'component_id must be a non-empty string.',
      );
    }

    final qty = json['quantity'];
    if (qty is! int || qty < 0) {
      throw ComponentSchemaException(
        '$id: quantity must be a non-negative integer.',
      );
    }

    final instanceIds = json['instance_ids'];
    if (instanceIds is! List<dynamic> || instanceIds.length != qty) {
      throw ComponentSchemaException(
        '$id: instance_ids length must equal quantity ($qty).',
      );
    }
    final localSeen = <String>{};
    for (final rawId in instanceIds) {
      if (rawId is! String || rawId.trim().isEmpty) {
        throw ComponentSchemaException(
          '$id: every instance_id must be a non-empty string.',
        );
      }
      if (!localSeen.add(rawId)) {
        throw ComponentSchemaException(
          '$id: duplicate instance_id "$rawId".',
        );
      }
    }

    final geomLevel = json['geometry_level'];
    if (geomLevel is! int || geomLevel < 1 || geomLevel > 3) {
      throw ComponentSchemaException(
        '$id: geometry_level must be 1, 2, or 3.',
      );
    }

    final massMap = _requireMap(json['mass_g'], '$id.mass_g');
    _validateStatus(massMap['status'], '$id.mass_g');
    _validateSource(massMap['source'], '$id.mass_g');
    final massVal = massMap['value'];
    final massStatus = massMap['status'] as String;
    if ((massStatus == 'unresolved' || massStatus == 'included_in_parent') &&
        massVal != null) {
      throw ComponentSchemaException(
        '$id.mass_g: status "$massStatus" must have value null (never 0).',
      );
    }
    if (massVal != null && (massVal is! num || massVal <= 0)) {
      throw ComponentSchemaException(
        '$id.mass_g: non-null mass must be > 0 (never encode unknown as 0).',
      );
    }

    final dimMap = _requireMap(json['dimensions_mm'], '$id.dimensions_mm');
    _validateStatus(dimMap['status'], '$id.dimensions_mm');
    _validateSource(dimMap['source'], '$id.dimensions_mm');
    for (final axis in const ['x', 'y', 'z']) {
      final v = dimMap[axis];
      if (v != null && (v is! num || v <= 0)) {
        throw ComponentSchemaException(
          '$id.dimensions_mm.$axis: non-null dimension must be > 0.',
        );
      }
    }

    final powerMap = _requireMap(json['power'], '$id.power');
    _validateStatus(powerMap['status'], '$id.power');
    _validateSource(powerMap['source'], '$id.power');

    final ports = json['ports'];
    if (ports is! List<dynamic>) {
      throw ComponentSchemaException('$id.ports must be a list.');
    }
    for (var i = 0; i < ports.length; i++) {
      final port = _requireMap(ports[i], '$id.ports[$i]');
      _validateStatus(port['status'], '$id.ports[$i]');
    }

    if (json['limits'] is! Map<String, dynamic>) {
      throw ComponentSchemaException('$id.limits must be an object.');
    }

    return SpacecraftComponent.fromJson(json);
  }

  /// Validates cross-component invariants (unique component IDs, globally
  /// unique instance IDs, valid parent references).
  static List<SpacecraftComponent> validateLibrary(
    List<Map<String, dynamic>> rawRecords,
  ) {
    final components = rawRecords.map(parseAndValidate).toList(growable: false);
    final componentIds = <String>{};
    final allInstanceIds = <String>{};

    for (final c in components) {
      if (!componentIds.add(c.componentId)) {
        throw ComponentSchemaException(
          'Duplicate component_id "${c.componentId}".',
        );
      }
      for (final instId in c.instanceIds) {
        if (!allInstanceIds.add(instId)) {
          throw ComponentSchemaException(
            'Duplicate instance_id "$instId" across library.',
          );
        }
      }
    }

    for (final c in components) {
      if (c.parentId != null && !componentIds.contains(c.parentId)) {
        throw ComponentSchemaException(
          '${c.componentId}: parent_id "${c.parentId}" does not exist in library.',
        );
      }
    }
    return components;
  }

  /// Loads the current adopted flight configuration (`XCAM C3D` selected, `C11` qty 0)
  /// using `manifest.json` inside [directoryPath].
  static Future<SpacecraftConfig> loadFromDirectory(String directoryPath) async {
    final manifestFile = File('$directoryPath/manifest.json');
    final manifestJson =
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
    final files = (manifestJson['components'] as List<dynamic>).cast<String>();

    final rawRecords = <Map<String, dynamic>>[];
    for (final filename in files) {
      final f = File('$directoryPath/$filename');
      final decoded = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      rawRecords.add(decoded);
    }
    final components = validateLibrary(rawRecords);
    return SpacecraftConfig.fromLibrary(
      components,
      cameraPreset: SpacecraftCameraPreset.flightC3d,
    );
  }

  /// Loads the named Task 02 "L02 fixture" (`C11` active at qty 1, excluding `C3D`;
  /// preserves 1193.5 g known mass, -23.5 g balance, 625,837.65 mm^3 volume).
  static Future<SpacecraftConfig> loadL02FixtureFromDirectory(
    String directoryPath,
  ) async {
    final cfg = await loadFromDirectory(directoryPath);
    return cfg.asStrictL02Fixture();
  }

  /// Loads and validates from pre-read JSON strings (used by Flutter UI via
  /// `rootBundle.loadString`).
  static SpacecraftConfig loadFromJsonStrings(
    List<String> jsonStrings, {
    SpacecraftCameraPreset cameraPreset = SpacecraftCameraPreset.flightC3d,
  }) {
    final rawRecords = jsonStrings
        .map((s) => jsonDecode(s) as Map<String, dynamic>)
        .toList(growable: false);
    final components = validateLibrary(rawRecords);
    return SpacecraftConfig.fromLibrary(
      components,
      cameraPreset: cameraPreset,
    );
  }

  static Map<String, dynamic> _requireMap(Object? val, String path) {
    if (val is! Map<String, dynamic>) {
      throw ComponentSchemaException('$path must be an object.');
    }
    return val;
  }

  static void _validateStatus(Object? status, String path) {
    if (status is! String || !allowedStatuses.contains(status)) {
      throw ComponentSchemaException(
        '$path.status "$status" is not in $allowedStatuses.',
      );
    }
  }

  static void _validateSource(Object? source, String path) {
    if (source is! String || source.trim().isEmpty) {
      throw ComponentSchemaException(
        '$path.source must be a non-empty provenance string.',
      );
    }
  }
}
