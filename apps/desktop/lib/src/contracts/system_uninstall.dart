enum UninstallGroup {
  application('application'),
  legacy('legacy_residue'),
  runtime('caches_and_runtime'),
  conversations('personal_conversations'),
  credentials('credentials_and_custody');

  const UninstallGroup(this.wire);
  final String wire;
  bool get retained => this == conversations || this == credentials;
}

typedef UninstallItem = ({UninstallGroup group, String path, int? bytes});
typedef UninstallOptions = ({bool personal, bool credentials});

final class UninstallPreview {
  UninstallPreview({
    required Iterable<UninstallItem> items,
    required this.localScan,
    required this.machine,
    this.uninstall,
    this.cleanLegacy,
    this.legacyPaths = const {},
  }) : items = List.unmodifiable(items);

  final List<UninstallItem> items;
  final bool localScan;
  final bool machine;
  final void Function(UninstallOptions)? uninstall;
  final Set<String> legacyPaths;
  final Future<void> Function()? cleanLegacy;
}

typedef ConfirmUninstall = void Function(Future<void> Function() apply);

typedef PreviewUninstall = Future<UninstallPreview> Function();
