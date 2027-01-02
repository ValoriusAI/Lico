import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:licoup/src/contracts/appearance/design_parameter.dart';

import 'catalog.dart';

/// One baseline per material, not one mutable parent per layout. The only
/// configurable edges are sparse literal replacements at a single use site.
final class GlassCatalog {
  GlassCatalog(Catalog catalog, Json data, Json sites) {
    keys(data, {'materials', 'roles', 'routes', 'layouts'}, 'glass');
    final materials = object(data['materials'], 'materials');
    final roles = object(data['roles'], 'roles');
    final routes = object(data['routes'], 'routes');
    final edits = object(data['layouts'], 'layouts');
    final sources = <String>{};
    for (final MapEntry(key: role, value: spec) in roles.entries) {
      final use = object(spec, role);
      keys(use, {'material', 'layouts', 'slots'}, role);
      final material = use['material'] as String;
      final template = object(materials[material], material);
      final extra = object(use['slots'] ?? <String, dynamic>{}, role);
      final scope = use['layouts'];
      final owners = scope == 'all'
          ? layouts
          : (scope as List).cast<String>().toSet();
      if (owners.isEmpty ||
          !layouts.containsAll(owners) ||
          extra.keys.any(template.containsKey)) {
        throw FormatException('Invalid glass ownership at $role');
      }
      for (final entry in {...template, ...extra}.entries) {
        final id = '$role.${entry.key}';
        final source = entry.value;
        if (source is String) {
          final param = catalog.params[source];
          if (param == null) {
            throw FormatException('Unknown glass source $id -> $source');
          }
          sources.addAll(catalog.chain(source));
          defaults[id] = param;
        } else {
          final spec = object(source, id);
          keys(spec, {'type', 'value'}, id);
          final unit = DesignUnit.values
              .where((u) => u.name == spec['type'])
              .firstOrNull;
          if (unit == null || !unit.accepts(spec['value'])) {
            throw FormatException('Invalid glass default $id');
          }
          defaults[id] = DesignParameter(unit, spec['value'] as Object);
        }
        ownersBySlot[id] = owners;
      }
    }
    for (final MapEntry(key: token, value: destinations) in routes.entries) {
      if (!catalog.exposed.containsKey(token) ||
          destinations is! List ||
          destinations.isEmpty) {
        throw FormatException('Unknown or empty glass route $token');
      }
      for (final slot in destinations.cast<String>()) {
        if (defaults[slot]?.token != token || tokens.containsKey(slot)) {
          throw FormatException('Illegal glass route $token -> $slot');
        }
        tokens[slot] = token;
      }
    }
    if (routes.length != 8 ||
        catalog.exposed.length != 8 ||
        defaults.entries.any((e) => e.value.token != tokens[e.key])) {
      throw const FormatException('Incomplete glass compatibility routes');
    }
    _checkBaseline(catalog, sources, materials, roles, sites);
    keys(edits, layouts, 'layouts');
    for (final layout in layouts) {
      final diff = object(edits[layout], 'layouts.$layout');
      final values = <String, DesignParameter>{};
      for (final MapEntry(key: slot, value: value) in diff.entries) {
        final id = '$layout.$slot';
        final base = defaults[slot];
        if (base == null || !ownersBySlot[slot]!.contains(layout)) {
          throw FormatException('Unregistered glass owner $id');
        }
        if (value is Map || !base.unit.accepts(value)) {
          throw FormatException(
            'Expected a literal ${base.unit.name} at $id, got $value',
          );
        }
        if (value == base.value) {
          throw FormatException('Redundant glass default at $id; omit it');
        }
        values[slot] = DesignParameter(
          base.unit,
          value as Object,
          token: tokens[slot],
        );
      }
      overrides[layout] = values;
    }
  }

  static const layouts = {
    'card',
    'plain',
    'dashboardMobile',
    'desktop',
    'desktopMobile',
  };
  final defaults = <String, DesignParameter>{};
  final ownersBySlot = <String, Set<String>>{};
  final tokens = <String, String>{};
  final overrides = <String, Map<String, DesignParameter>>{};

  // Seal both directions: new aliases can couple two otherwise independent
  // roles even when neither endpoint points directly at the other.
  void _checkBaseline(
    Catalog c,
    Set<String> sources,
    Json materials,
    Json roles,
    Json sites,
  ) {
    final protected = <String>{
      for (final id in c.params.keys)
        if (id.split('.').first.toLowerCase().contains('glass') ||
            c.params[id]!.token != null ||
            sources.contains(id))
          ...c.chain(id),
    };
    final connected =
        c.params.keys
            .where((id) => c.chain(id).any(protected.contains))
            .toList()
          ..sort();
    final graph = {
      for (final id in connected)
        id: [c.files[id], c.definitions[id], c.parents[id.split('.').first]],
    };
    final fingerprint = sha256
        .convert(
          utf8.encode(jsonEncode(_ordered([materials, roles, graph, sites]))),
        )
        .toString();
    if (fingerprint != _frozen) {
      throw FormatException(
        'Unregistered glass or changed shared binding in glass slots, sites or their catalog sources. Use layouts for local edits. Graph: $fingerprint',
      );
    }
  }

  static Object? _ordered(Object? value) => switch (value) {
    Json map => {
      for (final key in map.keys.toList()..sort()) key: _ordered(map[key]),
    },
    List<Object?> list => list.map(_ordered).toList(),
    _ => value,
  };

  static const _frozen =
      '9dcaa1d1a62e95ef05f026b19bcc2d8a18a18e7cf3b199cb01cb49d4c50ef7dd';
}
