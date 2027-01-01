import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:licoup/src/contracts/agent_command_runner.dart';
import 'package:licoup/src/contracts/system_uninstall.dart';
import 'package:licoup/src/platform/native_client/uninstall_scanner.dart';
import 'package:licoup/src/platform/native_client/terminal_command_port.dart';
import 'package:licoup/src/platform/storage/portable_data_root.dart';

final class SystemUninstall {
  SystemUninstall(this.runner, this.root);
  final AgentCommandRunner runner;
  final PortableDataRoot root;

  Future<UninstallPreview> preview(ConfirmUninstall confirm) async {
    final selection = root.resolvedSelection;
    if (selection == null) throw StateError('storage_not_ready');
    final home =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    final scanner = UninstallScanner(
      data: Directory(selection.path),
      home: selection.managed || home == null || !p.isAbsolute(home)
          ? null
          : Directory(home),
    );
    final native = await _inventory();
    final machine = !selection.managed && (native?.machine ?? true);
    final items = native?.items ?? await scanner.scan();
    // The desktop owns the system-wide command link. CLI inventories may
    // only include user-local commands. Never claim a foreign link.
    String? link;
    if (native != null &&
        machine &&
        Platform.isMacOS &&
        !items.any((item) => item.path == terminalCommandLinkPath)) {
      link = (await const DarwinTerminalCommandPort().inspect()).linkTarget;
      if (link != null) {
        items.add((
          group: UninstallGroup.application,
          path: terminalCommandLinkPath,
          bytes: utf8.encode(link).length,
        ));
      }
    }
    final legacy = <String>{};
    if (machine && Platform.isMacOS && await File('/usr/bin/trash').exists()) {
      final reported = items
          .where((item) => item.group == UninstallGroup.legacy)
          .map((item) => item.path)
          .toSet();
      if (reported.isNotEmpty) {
        final candidates = native == null
            ? items
            : await scanner.scan(legacyOnly: true);
        legacy.addAll(
          candidates
              .where(
                (item) => item.bytes != null && reported.contains(item.path),
              )
              .map((item) => item.path),
        );
      }
    }
    return UninstallPreview(
      items: items,
      machine: machine,
      localScan: native == null,
      uninstall:
          native != null && machine && items.any((item) => !item.group.retained)
          ? (options) => confirm(() => _apply(options, link))
          : null,
      legacyPaths: Set.unmodifiable(legacy),
      cleanLegacy: legacy.isEmpty ? null : () => _trashLegacy(scanner, legacy),
    );
  }

  Future<({List<UninstallItem> items, bool machine})?> _inventory() async {
    try {
      final result = await runner.runCli([
        'system',
        'uninstall',
        '--preview',
        '--json',
      ]);
      if (result['ok'] != true ||
          result['mode'] != 'preview' ||
          !const {'machine', 'data_home'}.contains(result['scope'])) {
        return null;
      }
      final items = <UninstallItem>[];
      for (final entry in result['entries'] as List<dynamic>) {
        if (entry is! Map<String, dynamic>) return null;
        final group = UninstallGroup.values.singleWhere(
          (g) => g.wire == entry['category'],
        );
        final path = entry['path'] as String;
        final bytes = entry['bytes'] as int;
        if (!p.isAbsolute(path) ||
            bytes < 0 ||
            entry['selected'] != !group.retained) {
          return null;
        }
        items.add((path: path, group: group, bytes: bytes));
      }
      return (items: items, machine: result['scope'] == 'machine');
    } on Object {
      // Older CLI releases reject the command. A local inventory never
      // authorizes a machine uninstall.
      return null;
    }
  }

  // The native --apply flag always includes Lico.app. A legacy-only request
  // must never reach it. Only trash a freshly checked subset of known old
  // bundles and caches, never a mixed data folder or a path supplied by UI.
  Future<void> _trashLegacy(UninstallScanner scanner, Set<String> paths) async {
    final fresh = await scanner.scan(legacyOnly: true);
    if (!fresh
        .where((item) => item.bytes != null)
        .map((item) => item.path)
        .toSet()
        .containsAll(paths)) {
      throw StateError('residue_changed');
    }
    final result = await Process.run('/usr/bin/trash', [...paths]);
    if (result.exitCode != 0) throw StateError('residue_cleanup_failed');
  }

  Future<void> _apply(UninstallOptions options, String? link) async {
    if (link != null) {
      const terminal = DarwinTerminalCommandPort();
      if ((await terminal.inspect()).linkTarget != link) {
        throw StateError('terminal_command_changed');
      }
      final privileged = !await terminal.canWriteDirectory();
      if ((await terminal.inspect()).linkTarget != link) {
        throw StateError('terminal_command_changed');
      }
      await terminal.uninstall(privileged: privileged);
    }
    final result = await runner.runCli([
      'system',
      'uninstall',
      '--apply',
      '--confirm-uninstall',
      if (options.personal) '--include-personal-data',
      if (options.credentials) '--include-credentials',
      '--json',
    ]);
    if (result['mode'] != 'apply' ||
        result['scope'] != 'machine' ||
        result['ok'] != true) {
      throw StateError('uninstall_failed');
    }
  }
}
