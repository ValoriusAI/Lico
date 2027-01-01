import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:licoup/src/contracts/system_uninstall.dart';

/// Read-only inventory for older helpers. Never visit a link's target, even
/// when the link is an intermediate component of a candidate path.
final class UninstallScanner {
  UninstallScanner({
    required this.data,
    required this.home,
    this.applications = '/Applications',
    this.bin = '/usr/local/bin',
  });

  final Directory data;
  final Directory? home;
  final String applications;
  final String bin;

  Future<List<UninstallItem>> scan({bool legacyOnly = false}) async {
    final items = <UninstallItem>[];
    Future<void> add(
      String path,
      UninstallGroup group, {
      bool cli = false,
    }) async {
      if (legacyOnly && group != UninstallGroup.legacy) return;
      try {
        final type = await FileSystemEntity.type(path, followLinks: false);
        if (type == FileSystemEntityType.notFound) return;
        if (await Directory(p.dirname(path)).resolveSymbolicLinks() !=
            p.dirname(path)) {
          return;
        }
        if (cli) {
          if (type != FileSystemEntityType.link) return;
          final target = await Link(path).target();
          if (!target.endsWith(
                '/Lico.app/Contents/Helpers/LicoCustody.app/Contents/MacOS/lico',
              ) &&
              !target.endsWith(
                '/LicoUp.app/Contents/Helpers/LicoUpCustody.app/Contents/MacOS/licoup',
              )) {
            return;
          }
        } else if (type == FileSystemEntityType.link) {
          return;
        }
        int? bytes;
        try {
          bytes = await _size(path, type);
        } on FileSystemException {
          // An unreadable subtree has unknown size, not zero bytes.
        }
        items.add((path: path, group: group, bytes: bytes));
      } on FileSystemException {
        // One inaccessible candidate must not hide the rest of the list.
      }
    }

    Future<void> state(String root, {bool legacy = false}) async {
      final runtime = legacy ? UninstallGroup.legacy : UninstallGroup.runtime;
      for (final name in [
        'cache',
        'caches',
        'logs',
        'client-state/logs',
        'client-state/catalog-cache',
        if (!legacy) ...['runtime', 'client-state/conversation-runtime'],
      ]) {
        await add(p.join(root, name), runtime);
      }
      for (final name in [
        'stores/telostate',
        'conversations',
        'rooms',
        'history',
        'client-state/snapshots',
        'client-state/conversations',
      ]) {
        await add(p.join(root, name), UninstallGroup.conversations);
      }
      for (final name in [
        'credentials',
        'credentials.json',
        'custody',
        'vault',
        'secrets',
        'llm-gateway/llm-api-key-inventory.json',
      ]) {
        await add(p.join(root, name), UninstallGroup.credentials);
      }
    }

    final root = await data.resolveSymbolicLinks();
    if (!legacyOnly) await state(root);
    if (home == null) return items;
    final user = await home!.resolveSymbolicLinks();
    for (final path in [
      p.join(user, '.lico-up'),
      p.join(user, 'Library', 'Application Support', 'LicoUp'),
    ]) {
      if (!p.equals(path, root) && !p.isWithin(path, root)) {
        await state(path, legacy: true);
      }
    }
    if (Platform.isMacOS) {
      for (final apps in [applications, p.join(user, 'Applications')]) {
        await add(p.join(apps, 'Lico.app'), UninstallGroup.application);
        await add(p.join(apps, 'LicoUp.app'), UninstallGroup.legacy);
      }
      for (final area in ['Caches', 'Logs', 'Saved Application State']) {
        for (final name in [
          'LicoUp',
          'land.lico.licoup',
          'dev.licoland.licoup',
          'Lico',
          'land.lico.desktop',
        ]) {
          final leaf = area == 'Saved Application State'
              ? '$name.savedState'
              : name;
          await add(
            p.join(user, 'Library', area, leaf),
            name == 'Lico' || name == 'land.lico.desktop'
                ? UninstallGroup.runtime
                : UninstallGroup.legacy,
          );
        }
      }
    }
    if (!legacyOnly) {
      for (final folder in [bin, p.join(user, '.local', 'bin')]) {
        for (final name in ['lico', 'licoup']) {
          await add(
            p.join(folder, name),
            UninstallGroup.application,
            cli: true,
          );
        }
      }
    }
    // Never offer the running installation or an active data root as residue.
    final executable = Platform.resolvedExecutable;
    items.removeWhere(
      (item) =>
          item.group == UninstallGroup.legacy &&
          [root, executable].any(
            (active) =>
                p.equals(item.path, active) || p.isWithin(item.path, active),
          ),
    );
    return items;
  }

  Future<int> _size(String path, FileSystemEntityType type) async {
    if (type == FileSystemEntityType.link) {
      return (await Link(path).target()).length;
    }
    if (type != FileSystemEntityType.directory) {
      return (await FileStat.stat(path)).size;
    }
    var total = 0;
    await for (final entry in Directory(
      path,
    ).list(recursive: true, followLinks: false)) {
      if (entry is File) total += await entry.length();
    }
    return total;
  }
}
