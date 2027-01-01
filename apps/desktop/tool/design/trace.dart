import 'dart:convert';
import 'dart:io';

import 'catalog.dart';
import 'generate.dart';

/// Build a development-only reverse index from the current checkout. Avoid
/// shipping source locations, user paths or a widget registry in release apps.
List<Json> reads(Catalog c) {
  const audit = '../../tools/design_audit';
  if (!File('$audit/.dart_tool/package_config.json').existsSync()) {
    final setup = Process.runSync(Platform.resolvedExecutable, [
      'pub',
      'get',
      '--enforce-lockfile',
    ], workingDirectory: audit);
    if (setup.exitCode != 0) throw StateError(setup.stderr.toString());
  }
  final result = Process.runSync(Platform.resolvedExecutable, [
    'run',
    'bin/audit.dart',
    '--bindings',
  ], workingDirectory: audit);
  if (result.exitCode != 0) throw StateError(result.stderr.toString());
  final symbols = <String, List<String>>{};
  for (final group in c.variants) {
    final read = liveGroup(c, group)
        ? 'designStyles.$group'
        : 'Ds${cap(group)}.style';
    symbols[read] = [for (final key in c.groups[group]!) '$group.$key'];
  }
  for (final e in c.params.entries) {
    final id = e.key;
    final parts = id.split('.');
    symbols[symbol(id)] = [id];
    symbols[symbol(id).substring(2)] = [id];
    if (e.value.token != null) {
      symbols['designStyles.${parts.first}${cap(parts.last)}'] = [id];
    }
  }
  final rows = (jsonDecode(result.stdout as String) as List).cast<Json>();
  final descendants = <String, Set<String>>{};
  for (final row in rows) {
    if (row['base'] case final String base) {
      (descendants[base] ??= {}).add(row['component'] as String);
    }
  }
  final index = <Json>[];
  for (final row in rows) {
    final ids = symbols[row['symbol']];
    if (ids == null) continue;
    final owner = row['component'] as String;
    final seen = {owner};
    final queue = [owner];
    while (queue.isNotEmpty) {
      final name = queue.removeLast();
      for (final id in ids) {
        index.add({
          ...row,
          'id': id,
          'component': name,
          if (name != owner) 'inheritedFrom': owner,
        });
      }
      for (final child in descendants[name] ?? const <String>{}) {
        if (seen.add(child)) queue.add(child);
      }
    }
  }
  return index;
}

Json describe(Catalog c, String id) => {
  'id': id,
  'source': 'design/${c.files[id]}',
  'symbol': symbol(id),
  if (c.inherited.contains(id)) 'inheritedFrom': c.params[id]!.ref,
  if (c.parents.containsKey(id.split('.').first) && !c.inherited.contains(id))
    'overrides': '${c.parents[id.split('.').first]}.${id.split('.').last}',
  ...c.params[id]!.describe(),
};

Json trace(Catalog c, List<String> args) {
  if (args.length == 2 && args.first == '--component') {
    final name = args.last;
    final uses = reads(c)
        .where(
          (r) => r['component'] == name || r['component'] == '_${name}State',
        )
        .toList();
    if (uses.isEmpty) throw FormatException('No indexed design reads on $name');
    return {
      'component': name,
      'parameters': [
        for (final id in uses.map((r) => r['id'] as String).toSet())
          {
            ...describe(c, id),
            'chain': c.chain(id),
            'reads': uses.where((r) => r['id'] == id).toList(),
          },
      ],
    };
  }
  if (args.length != 1) {
    throw const FormatException('Expected <id> or --component <class>');
  }
  final id = c.exposed[args.single] ?? args.single;
  if (!c.params.containsKey(id)) {
    final presets = <Json>[];
    for (final entry in c.presets.entries) {
      final raw = entry.value['tokens']?[id];
      if (raw == null) continue;
      final compatibility = c.manifest['startupCompatibility'][entry.key];
      final derived = compatibility?['derive']?.contains(id) == true;
      final startup = compatibility?['values']?[id];
      presets.add({
        'id': entry.key,
        'source': 'assets/appearance-presets/${entry.key}.json',
        'field': 'tokens.$id',
        'bundled': raw,
        'startup': derived ? 'derived' : startup ?? raw,
        if (derived || startup != null)
          'startupRule':
              'design/catalog.json#startupCompatibility.${entry.key}',
      });
    }
    if (presets.isEmpty && c.manifest['choices'][id] == null) {
      throw FormatException('Unknown parameter $id');
    }
    return {
      'token': id,
      'presets': presets,
      'choices': ?c.manifest['choices'][id],
    };
  }
  final chain = c.chain(id);
  // Editing a role affects its descendants, never sibling aliases.
  final affected = {id, ...c.dependents(id)};
  return {
    ...describe(c, id),
    'chain': [for (final k in chain) describe(c, k)],
    'affected': affected.toList(),
    'consumers': reads(c).where((r) => affected.contains(r['id'])).toList(),
  };
}
