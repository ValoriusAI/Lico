import 'dart:convert';
import 'dart:io';

import 'package:licoup/src/contracts/appearance/design_parameter.dart';

typedef Json = Map<String, dynamic>;
Json object(Object? value, String path) {
  if (value is! Json) throw FormatException('Expected an object at $path');
  return value;
}

Json readObject(String path) =>
    decodeObject(File(path).readAsStringSync(), path);

// jsonDecode accepts duplicate keys. Check the already validated JSON token
// stream as well, including escaped names, before binding any declarations.
Json decodeObject(String source, String path) {
  final result = object(jsonDecode(source), path);
  final stack = <Set<String>>[];
  for (final match in RegExp(
    r'"(?:\\.|[^"\\])*"\s*:?|[{}]',
  ).allMatches(source)) {
    final text = match[0]!;
    if (text == '{') {
      stack.add({});
    } else if (text == '}') {
      stack.removeLast();
    } else if (text.endsWith(':')) {
      final key = jsonDecode(text.substring(0, text.length - 1)) as String;
      if (!stack.last.add(key)) {
        throw FormatException('Duplicate key $key in $path');
      }
    }
  }
  return result;
}

void keys(Json data, Set<String> allowed, String path) {
  final extra = data.keys.toSet().difference(allowed);
  if (extra.isNotEmpty) throw FormatException('Unknown fields $extra at $path');
}

/// Compile a directed reference graph. Values never contain Dart expressions.
class Catalog {
  Catalog(this.manifest, Map<String, Json> documents) {
    keys(manifest, {
      'version',
      'presets',
      'startupCompatibility',
      'choices',
      'sources',
    }, 'catalog');
    if (manifest['version'] != 1) {
      throw const FormatException('Expected design schema 1');
    }
    for (final MapEntry(key: filename, value: document) in documents.entries) {
      for (final group in document.entries) {
        _checkName(group.key);
        if (groups.containsKey(group.key)) {
          throw FormatException('Duplicate group ${group.key}');
        }
        final properties = object(group.value, group.key);
        if (properties.containsKey(r'$extends')) {
          final parent = properties[r'$extends'];
          if (filename != 'components.json' || parent is! String) {
            throw FormatException('Invalid component parent at ${group.key}');
          }
          parents[group.key] = parent;
        }
        groups[group.key] = properties.keys
            .where((k) => k != r'$extends')
            .toList();
        for (final item in properties.entries) {
          if (item.key == r'$extends') continue;
          _checkName(item.key);
          final id = '${group.key}.${item.key}';
          final row = object(item.value, id);
          keys(row, {'type', 'value', 'ref', 'token'}, id);
          if (row.containsKey('value') == row.containsKey('ref')) {
            throw FormatException(
              'Expected exactly one of value or ref at $id',
            );
          }
          definitions[id] = row;
          files[id] = filename;
        }
      }
    }
    final complete = <String>{};
    for (final group in parents.keys) {
      _expand(group, {}, complete);
    }
    for (final id in definitions.keys) {
      _resolve(id, {});
    }
  }

  factory Catalog.load() {
    final manifest = readObject('design/catalog.json');
    final docs = <String, Json>{};
    for (final path in (manifest['sources'] as List).cast<String>()) {
      if (!RegExp(r'^[a-z][a-z0-9_-]*\.json$').hasMatch(path) ||
          docs.containsKey(path)) {
        throw FormatException('Invalid or repeated source $path');
      }
      docs[path] = readObject('design/$path');
    }
    final catalog = Catalog(manifest, docs);
    for (final id in (manifest['presets'] as List).cast<String>()) {
      if (!RegExp(r'^[a-z][a-z0-9-]{1,63}$').hasMatch(id) ||
          catalog.presets.containsKey(id)) {
        throw FormatException('Invalid or repeated preset $id');
      }
      catalog.presets[id] = readObject('assets/appearance-presets/$id.json');
    }
    return catalog;
  }
  static void _checkName(String name) {
    if (!RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(name)) {
      throw FormatException('Invalid design name $name');
    }
  }

  // Inheritance creates reference edges only for the fields a variant
  // omits. An explicit override stops propagation from the parent field.
  final parents = <String, String>{};
  final inherited = <String>{};
  final variants = <String>{};

  void _expand(String group, Set<String> visiting, Set<String> complete) {
    final parent = parents[group];
    if (parent == null || complete.contains(group)) return;
    if (!visiting.add(group)) {
      throw FormatException('Component cycle $visiting -> $group');
    }
    _expand(parent, visiting, complete);
    final slots = groups[parent];
    if (slots == null ||
        slots.isEmpty ||
        files['$parent.${slots.first}'] != 'components.json') {
      throw FormatException('Unknown parent $parent for $group');
    }
    if (slots.contains('style') || slots.contains('binding')) {
      throw FormatException('Reserved style or binding member in $parent');
    }
    final extra = groups[group]!.toSet().difference(slots.toSet());
    if (extra.isNotEmpty) {
      throw FormatException('Unknown overrides $extra on $group');
    }
    for (final key in slots) {
      final id = '$group.$key', target = '$parent.$key';
      final unit = definitions[target]!['type'];
      final override = definitions[id];
      if (override == null) {
        inherited.add(id);
        definitions[id] = {'type': unit, 'ref': target};
        files[id] = 'components.json';
      } else if (override['type'] != unit) {
        throw FormatException('Incompatible override $id -> $target');
      }
    }
    groups[group] = List.unmodifiable(slots);
    variants.addAll([parent, group]);
    visiting.remove(group);
    complete.add(group);
  }

  final Json manifest;
  final presets = <String, Json>{};
  final groups = <String, List<String>>{};
  final definitions = <String, Json>{};
  final files = <String, String>{};
  final params = <String, DesignParameter>{};
  final exposed = <String, String>{};

  DesignParameter _resolve(String id, Set<String> visiting) {
    final cached = params[id];
    if (cached != null) return cached;
    final spec = definitions[id];
    if (spec == null) {
      throw FormatException('Missing reference $id from $visiting');
    }
    if (!visiting.add(id)) {
      throw FormatException('Reference cycle $visiting -> $id');
    }
    final unit = DesignUnit.values
        .where((u) => u.name == spec['type'])
        .firstOrNull;
    if (unit == null) throw FormatException('Unknown type for $id');
    if (spec.containsKey('ref') && spec['ref'] is! String) {
      throw FormatException('Invalid reference at $id');
    }
    final ref = spec['ref'] as String?;
    if (ref != null &&
        files[ref] != null &&
        files[id] != files[ref] &&
        !switch (files[id]) {
          'components.json' => const {
            'primitives.json',
            'materials.json',
            'layout.json',
          }.contains(files[ref]),
          'materials.json' => files[ref] == 'primitives.json',
          'layout.json' => files[ref] == 'materials.json',
          _ => false,
        }) {
      throw FormatException('Undeclared dependency $id -> $ref');
    }
    final parent = ref == null ? null : _resolve(ref, visiting);
    if (parent != null && parent.unit != unit) {
      throw FormatException('Incompatible units $id -> $ref');
    }
    final value = parent?.value ?? spec['value'];
    if (!unit.accepts(value)) {
      throw FormatException('Invalid ${unit.name} at $id');
    }
    final token = spec['token'] as String?;
    if (token != null) {
      if ((parent != null &&
              (files[ref] != 'primitives.json' || parent.token != null)) ||
          !RegExp(r'^glass-[a-z][a-z0-9-]*$').hasMatch(token) ||
          !{
            DesignUnit.blur,
            DesignUnit.color,
            DesignUnit.alpha,
          }.contains(unit) ||
          files[id] != 'materials.json' ||
          exposed.containsKey(token)) {
        throw FormatException(
          'Illegal or duplicate appearance override at $id',
        );
      }
      exposed[token] = id;
    }
    visiting.remove(id);
    return params[id] = DesignParameter(
      unit,
      value as Object,
      ref: ref,
      token: token ?? parent?.token,
    );
  }

  List<String> chain(String id) {
    final p = params[id];
    if (p == null) throw FormatException('Unknown parameter $id');
    return [id, if (p.ref != null) ...chain(p.ref!)];
  }

  Iterable<String> dependents(String id) =>
      params.keys.where((key) => key != id && chain(key).contains(id));
}
