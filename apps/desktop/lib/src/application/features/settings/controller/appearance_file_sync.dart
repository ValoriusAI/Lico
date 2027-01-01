import 'dart:async';
import 'dart:convert';

import 'package:licoup/src/application/controller/locale_preference_owner.dart';
import 'package:licoup/src/application/features/layout/layout_manager.dart';
import 'package:licoup/src/application/features/settings/controller/appearance_preference_owner.dart';
import 'package:licoup/src/application/features/settings/controller/appearance_variables.dart';
import 'package:licoup/src/contracts/appearance/appearance_preset_config.dart';
import 'package:licoup/src/contracts/presentation/wallpaper_preference.dart';
import 'package:licoup/src/platform/appearance/appearance_files_service.dart';
import 'package:licoup/src/platform/appearance/appearance_preset_catalog_service.dart';
import 'package:licoup/src/platform/storage/portable_data_root.dart';

/// Follows the appearance files while the client runs, so that an Agent or an
/// editor changes the interface by saving one, and keeps a description beside
/// them of what can be changed and what could not be used.
///
/// An edit is adopted setting by setting: one that cannot be used leaves the
/// current value in place and is reported, and the file is never rewritten to
/// match.
final class AppearanceFileSync {
  AppearanceFileSync({
    required PortableDataRoot portableData,
    required LayoutManager layoutManager,
    required AppearancePreferenceOwner appearance,
    required LocalePreferenceOwner locale,
    required AppearancePresetCatalogService presets,
    required Future<void> Function(String path) importWallpaper,
    AppearanceFilesService files = const AppearanceFilesService(),
    this.settle = const Duration(milliseconds: 150),
  }) : _portableData = portableData,
       _layoutManager = layoutManager,
       _appearance = appearance,
       _locale = locale,
       _presets = presets,
       _importWallpaper = importWallpaper,
       _files = files;

  final PortableDataRoot _portableData;
  final LayoutManager _layoutManager;
  final AppearancePreferenceOwner _appearance;
  final LocalePreferenceOwner _locale;
  final AppearancePresetCatalogService _presets;
  final Future<void> Function(String path) _importWallpaper;
  final AppearanceFilesService _files;

  /// How long a burst of changes is left to finish: one save raises several.
  final Duration settle;

  final List<StreamSubscription<void>> _subscriptions = [];
  Timer? _reload;
  Timer? _publish;
  Future<void> _tail = Future.value();
  List<String> _themeProblems = const [];
  bool _disposed = false;

  Future<void> start() async {
    if (_subscriptions.isNotEmpty || _disposed) return;
    final changes = await _files.watch(_portableData);
    if (_disposed) return;
    _subscriptions
      ..add(changes.listen((_) => _schedule(reload: true)))
      ..add(_layoutManager.changes.listen((_) => _schedule()))
      ..add(_locale.changes.listen((_) => _schedule()))
      ..add(_appearance.changes.listen((_) => _schedule()));
    await reload();
  }

  void _schedule({bool reload = false}) {
    if (_disposed) return;
    if (reload) {
      _reload?.cancel();
      _reload = Timer(settle, () => unawaited(this.reload()));
    } else {
      _publish?.cancel();
      _publish = Timer(settle, () => unawaited(_describe()));
    }
  }

  /// Adopts the files as they stand now.
  Future<void> reload() => _tail = _tail.then((_) async {
    if (_disposed) return;
    await _reloadThemes();
    final problems = await _reloadSettings();
    if (_disposed) return;
    _appearance.replaceFileProblems([..._themeProblems, ...problems]);
    await _describe();
  });

  Future<void> _reloadThemes() async {
    final catalog = await _presets.loadCatalog(_portableData);
    if (_disposed) return;
    _themeProblems = catalog.problems;
    // The theme in use keeps its last good form while its file is broken.
    final chosen = _appearance.presets
        .where((p) => p.id == _appearance.presetId)
        .firstOrNull;
    final active = {
      _appearance.presetId,
      ?chosen?.lightPresetId,
      ?chosen?.darkPresetId,
    };
    final configs = mergeAppearancePresetConfigs([
      ...catalog.configs,
      if (catalog.problems.isNotEmpty)
        for (final preset in _appearance.presets)
          if (active.contains(preset.id) &&
              preset.source == 'external' &&
              (catalog.failedIds.contains(preset.id) ||
                  !catalog.configs.any(
                    (p) => p.id == preset.id && p.source == 'external',
                  )))
            preset,
    ]);
    if (_signature(configs) == _signature(_appearance.presets)) return;
    _appearance.applyCatalog(
      configs: configs,
      directoryPath: catalog.directory.path,
      errorCodes: catalog.errors,
    );
  }

  /// Returns what could not be used.
  Future<List<String>> _reloadSettings() async {
    const file = AppearanceFilesService.settingsFileName;
    try {
      final document = await _files.readSettings(_portableData);
      if (document == null) return const [];
      return await _applyAppearanceDocument(document, sourceLabel: file);
    } on FormatException catch (error) {
      return ['$file: is not usable JSON (${error.message}); nothing changed'];
    } on Object {
      return ['$file: could not be used as a whole; nothing changed'];
    }
  }

  Future<List<String>> _applyAppearanceDocument(
    Map<String, Object?> document, {
    required String sourceLabel,
  }) async {
    final Map<String, String> refused;
    final String? import;
    try {
      refused = _variables.check(document);
      import = wallpaperFileOf(document['wallpaperId']);
      final stored = await _layoutManager.reload();
      if (_disposed) return const [];
      void adopt(String name, void Function() apply) {
        if (!refused.containsKey(name)) apply();
      }

      adopt(
        'appearancePresetId',
        () => _appearance.replacePreset(stored.appearancePresetId),
      );
      adopt('localePreference', () => _locale.replace(stored.localePreference));
      adopt(
        'reduceMotion',
        () => _appearance.replaceReduceMotion(stored.reduceMotion),
      );
      adopt(
        'loadingEffectId',
        () => _appearance.replaceLoadingEffect(stored.loadingEffectId),
      );
      if (import == null) {
        adopt(
          'wallpaperId',
          () => _appearance.replaceWallpaper(stored.wallpaperId),
        );
      }
    } on Object {
      return ['$sourceLabel: could not be used as a whole; nothing changed'];
    }
    return [
      for (final MapEntry(:key, :value) in refused.entries)
        '$sourceLabel: $key $value',
      if (import != null) ...await _import(import),
    ];
  }

  Future<List<String>> _import(String path) async {
    try {
      await _importWallpaper(path);
      return const [];
    } on WallpaperImportException catch (error) {
      return [
        '${AppearanceFilesService.settingsFileName}: wallpaperId could not be '
            'imported (${error.failure.name})',
      ];
    } on Object {
      return [
        '${AppearanceFilesService.settingsFileName}: wallpaperId could not be '
            'imported',
      ];
    }
  }

  AppearanceVariables get _variables => AppearanceVariables(
    presets: _appearance.presets,
    wallpapers: _appearance.wallpapers,
    layouts: _layoutManager.catalog,
  );

  Future<void> _describe() async {
    if (_disposed) return;
    final layout = _layoutManager.state;
    final current = <String, Object?>{
      'appearancePresetId': _appearance.presetId,
      'wallpaperId': _appearance.wallpaperId,
      'loadingEffectId': _appearance.loadingEffectId,
      'reduceMotion': _appearance.reduceMotion.name,
      'localePreference': _locale.preference,
      'layoutProfileId': layout.effectiveId.value,
      'layoutStyleIds': {
        layout.effectiveId.value: ?layout.effectiveStyleId?.value,
      },
    };
    final variablesDocument = _variables.describe(
      settingsFile: AppearanceFilesService.settingsFileName,
      themesFolder: AppearanceFilesService.themesDirectoryName,
      problems: _appearance.fileProblems,
      current: current,
    );
    await _files.publish(
      _portableData,
      AppearanceVariables.fileName,
      variablesDocument,
    );
  }

  static String _signature(List<AppearancePresetConfig> presets) => jsonEncode([
    for (final preset in presets)
      [
        preset.id,
        preset.label,
        preset.mode.id,
        preset.lightPresetId,
        preset.darkPresetId,
        preset.tokens,
        preset.source,
        preset.tokenSources,
      ],
  ]);

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _reload?.cancel();
    _publish?.cancel();
    await [
      for (final subscription in _subscriptions) subscription.cancel(),
    ].wait;
    await _tail;
  }
}
