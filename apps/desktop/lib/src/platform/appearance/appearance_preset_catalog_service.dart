import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'package:licoup/src/contracts/appearance/appearance_preset_config.dart';
import 'package:licoup/src/platform/storage/portable_data_root.dart';

final class AppearancePresetCatalogLoadResult {
  const AppearancePresetCatalogLoadResult({
    required this.configs,
    required this.directory,
    this.errors = const <String>[],
    this.problems = const <String>[],
    this.failedIds = const {},
  });

  final List<AppearancePresetConfig> configs;
  final Directory directory;
  final List<String> errors;

  /// What was wrong with each file that was left out, for whoever wrote it.
  final List<String> problems;
  final Set<String> failedIds;
}

/// Loads appearance preset definitions only. Presentation preferences are
/// owned by the typed presentation-preferences repository.
final class AppearancePresetCatalogService {
  const AppearancePresetCatalogService({AssetBundle? assetBundle})
    : _assetBundle = assetBundle;

  static const String presetsDirectoryName = 'appearance-presets';

  final AssetBundle? _assetBundle;

  Future<AppearancePresetCatalogLoadResult> loadCatalog(
    PortableDataRoot portableData,
  ) async {
    final directory = await presetsDirectory(portableData);
    await portableData.withAppManagedWriter(
      () => directory.create(recursive: true),
    );

    final errors = <String>[];
    final problems = <String>[];
    final loadedConfigs = <AppearancePresetConfig>[];
    final bundle = _assetBundle;
    if (bundle == null) {
      // Generated from the same JSON as the startup snapshot. No second
      // asset read on the production path.
      loadedConfigs.addAll(bundledAppearancePresets);
    } else {
      for (
        var index = 0;
        index < builtInAppearancePresetAssetPaths.length;
        index++
      ) {
        final assetPath = builtInAppearancePresetAssetPaths[index];
        try {
          loadedConfigs.add(
            AppearancePresetConfig.fromJson(
              jsonDecode(await bundle.loadString(assetPath)),
            ).withSource('bundled'),
          );
        } catch (_) {
          errors.add('built_in_preset_invalid:$index');
        }
      }
    }
    final externalFiles = await directory
        .list()
        .where(
          (entity) => entity is File && p.extension(entity.path) == '.json',
        )
        .cast<File>()
        .toList();
    externalFiles.sort((left, right) => left.path.compareTo(right.path));

    final bases = mergeAppearancePresetConfigs(loadedConfigs);
    final documents = <String, Map<String, dynamic>>{};
    final indices = <String, int>{};
    final duplicate = <String>{};
    final failed = <String>{};
    void problem(int index, Object error) {
      errors.add('external_preset_invalid:$index');
      problems.add(
        '$presetsDirectoryName/${p.basename(externalFiles[index].path)}: '
        '${error is FormatException ? error.message : 'could not be read'}',
      );
    }

    for (var i = 0; i < externalFiles.length; i++) {
      try {
        final data = jsonDecode(await externalFiles[i].readAsString());
        if (data is! Map<String, dynamic> || data['id'] is! String) {
          throw const FormatException('Missing preset id');
        }
        final id = data['id'] as String;
        if (documents.containsKey(id)) {
          duplicate.add(id);
          throw FormatException('Duplicate preset $id');
        }
        documents[id] = data;
        indices[id] = i;
      } on Exception catch (error) {
        problem(i, error);
      }
    }

    final complete = <String, AppearancePresetConfig>{};
    AppearancePresetConfig resolve(String id, Set<String> stack) {
      final ready = complete[id];
      if (ready != null) return ready;
      if (duplicate.contains(id)) throw FormatException('Duplicate preset $id');
      if (!stack.add(id)) {
        throw FormatException('Preset cycle ${stack.join(' → ')} → $id');
      }
      final doc = documents[id]!;
      final baseId = doc['extends'];
      // Self overrides always extend the bundled version, not themselves.
      final parent =
          baseId is String && baseId != id && documents.containsKey(baseId)
          ? resolve(baseId, stack)
          : bases.where((b) => b.id == baseId).firstOrNull;
      final config = AppearancePresetConfig.fromJson(
        extendAppearancePresetDocument(doc, parent == null ? bases : [parent]),
      );
      final fields = doc['tokens'];
      final sources = <String, String>{};
      for (final name in config.tokens.keys) {
        final own = fields is Map && fields.containsKey(name);
        final prefix = parent != null && parent.tokens.containsKey(name)
            ? '${parent.sourceOf(name)} → '
            : '';
        sources[name] = '$prefix${own ? 'external' : 'inherited'}:$id';
      }
      return complete[id] = config.withSource('external', sources: sources);
    }

    for (final id in documents.keys) {
      try {
        final config = resolve(id, {});
        if (config.mode == AppearancePresetMode.system) {
          for (final (target, mode) in [
            (config.lightPresetId, AppearancePresetMode.light),
            (config.darkPresetId, AppearancePresetMode.dark),
          ]) {
            final fixed = documents.containsKey(target)
                ? resolve(target!, {id})
                : bases.where((b) => b.id == target).firstOrNull;
            if (fixed?.mode != mode) {
              throw FormatException('Invalid ${mode.name} target for $id');
            }
          }
        }
        loadedConfigs.add(config);
      } on Exception catch (error) {
        failed.add(id);
        problem(indices[id]!, error);
      }
    }

    return AppearancePresetCatalogLoadResult(
      configs: mergeAppearancePresetConfigs(loadedConfigs),
      failedIds: Set.unmodifiable(failed),
      directory: directory,
      errors: List<String>.unmodifiable(errors),
      problems: List<String>.unmodifiable(problems),
    );
  }

  Future<Directory> presetsDirectory(PortableDataRoot portableData) async {
    final root = await portableData.clientDirectory();
    return Directory(p.join(root.path, presetsDirectoryName));
  }
}
