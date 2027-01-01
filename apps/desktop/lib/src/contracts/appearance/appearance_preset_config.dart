import 'package:licoup/src/contracts/presentation/loading_effect_preference.dart';

import 'package:licoup/src/contracts/appearance/design_parameter.dart';

part 'appearance_presets.g.dart';

typedef AppearancePresetId = String;

const appearancePresetSchemaVersion =
    'v0.0.1:client-desktop:appearance-preset-2';

/// Schema versions this build still accepts from externally installed
/// presets. Older presets keep loading; roles introduced after they were
/// authored are filled in by the runtime derive layer rather than rejected.
const supportedAppearancePresetSchemaVersions = <String>{
  'v0.0.1:client-desktop:appearance-preset-1',
  appearancePresetSchemaVersion,
};

enum AppearancePresetMode {
  system('system'),
  light('light'),
  dark('dark');

  const AppearancePresetMode(this.id);

  final String id;

  static AppearancePresetMode? parse(String value) {
    for (final mode in values) {
      if (mode.id == value) {
        return mode;
      }
    }
    return null;
  }
}

enum AppearanceBrightnessSelection { light, dark, system }

AppearanceBrightnessSelection appearanceBrightnessSelectionFor(
  String selectedId,
  List<AppearancePresetConfig> configs,
) {
  final selected = findAppearancePresetConfig(selectedId, configs);
  if (selected.mode == AppearancePresetMode.system) {
    return AppearanceBrightnessSelection.system;
  }
  return selected.mode == AppearancePresetMode.dark
      ? AppearanceBrightnessSelection.dark
      : AppearanceBrightnessSelection.light;
}

abstract final class AppearancePresetIds {
  static const defaultSystem = 'default-system';
  static const taroWaffle = 'lico-taro-waffle';
  static const starlitGold = 'lico-starlit-gold';

  static const builtIn = [defaultSystem, taroWaffle, starlitGold];

  /// Built-ins that exist only as resolution bases for system-following
  /// presets. They stay fully resolvable but are never offered as picker
  /// choices.
  ///
  /// Empty by design: both fixed presets are first-class choices. Taro
  /// Waffle carries the light-mode taro-violet identity and Starlit Gold
  /// the dark-mode sparkling-gold identity.
  static const resolutionOnly = <String>{};
}

class AppearancePresetConfig {
  const AppearancePresetConfig({
    required this.schemaVersion,
    required this.id,
    required this.label,
    required this.mode,
    this.lightPresetId,
    this.darkPresetId,
    this.tokens = const {},
    this.source = 'preset',
    this.tokenSources = const {},
  });

  factory AppearancePresetConfig.fromJson(Object? value) {
    final result = validateAppearancePresetConfig(value);
    if (!result.ok) {
      throw FormatException(result.errors.join('; '));
    }
    return result.config!;
  }

  final String schemaVersion;
  final AppearancePresetId id;
  final Map<String, String> label;
  final AppearancePresetMode mode;
  final AppearancePresetId? lightPresetId;
  final AppearancePresetId? darkPresetId;
  final Map<String, String> tokens;

  /// Logical layer identifiers only. Filesystem paths never reach a renderer.
  final String source;
  final Map<String, String> tokenSources;
  String sourceOf(String name) => tokenSources[name] ?? '$source:$id';

  AppearancePresetConfig withSource(
    String layer, {
    Map<String, String> sources = const {},
  }) => AppearancePresetConfig(
    schemaVersion: schemaVersion,
    id: id,
    label: label,
    mode: mode,
    lightPresetId: lightPresetId,
    darkPresetId: darkPresetId,
    tokens: tokens,
    source: layer,
    tokenSources: Map.unmodifiable(sources),
  );

  String labelFor([String locale = 'en']) {
    return label[locale] ?? label['en'] ?? id;
  }
}

class AppearancePresetValidationResult {
  const AppearancePresetValidationResult._({
    required this.ok,
    required this.errors,
    this.config,
  });

  const AppearancePresetValidationResult.ok(AppearancePresetConfig config)
    : this._(ok: true, errors: const [], config: config);

  const AppearancePresetValidationResult.error(List<String> errors)
    : this._(ok: false, errors: errors);

  final bool ok;
  final List<String> errors;
  final AppearancePresetConfig? config;
}

AppearancePresetValidationResult validateAppearancePresetConfig(Object? value) {
  final errors = <String>[];
  if (value is! Map) {
    return const AppearancePresetValidationResult.error([
      'config must be a JSON object',
    ]);
  }

  final rawSchemaVersion = value['schemaVersion'];
  // `1` and `2` are accepted as integer shorthands for the matching string
  // schema version so hand-authored presets stay terse.
  final schemaVersion = switch (rawSchemaVersion) {
    1 => 'v0.0.1:client-desktop:appearance-preset-1',
    2 => appearancePresetSchemaVersion,
    _ => rawSchemaVersion,
  };
  if (!supportedAppearancePresetSchemaVersions.contains(schemaVersion)) {
    errors.add(
      'schemaVersion must be one of '
      '${supportedAppearancePresetSchemaVersions.join(', ')}',
    );
  }

  final id = value['id'];
  if (id is! String || !_idPattern.hasMatch(id)) {
    errors.add('id must be kebab-case and 2-64 characters');
  }

  final rawLabel = value['label'];
  final label = <String, String>{};
  if (rawLabel is Map) {
    for (final entry in rawLabel.entries) {
      if (entry.key is String && entry.value is String) {
        label[entry.key as String] = entry.value as String;
      }
    }
  }
  if ((label['en'] ?? '').isEmpty || (label['zh-CN'] ?? '').isEmpty) {
    errors.add('label.en and label.zh-CN are required');
  }

  final mode = AppearancePresetMode.parse((value['mode'] ?? '').toString());
  if (mode == null) {
    errors.add('mode must be system, light, or dark');
  }

  String? lightPresetId;
  String? darkPresetId;
  if (mode == AppearancePresetMode.system) {
    final rawLightPresetId = value['lightPresetId'];
    final rawDarkPresetId = value['darkPresetId'];
    if (rawLightPresetId is String && rawLightPresetId.isNotEmpty) {
      lightPresetId = rawLightPresetId;
    }
    if (rawDarkPresetId is String && rawDarkPresetId.isNotEmpty) {
      darkPresetId = rawDarkPresetId;
    }
    if (lightPresetId == null || darkPresetId == null) {
      errors.add('system presets require lightPresetId and darkPresetId');
    }
  }

  final tokens = <String, String>{};
  final rawTokens = value['tokens'];
  if (mode != null && mode != AppearancePresetMode.system) {
    if (rawTokens is! Map) {
      errors.add('fixed presets require tokens');
    } else {
      for (final entry in rawTokens.entries) {
        final key = entry.key;
        final tokenValue = entry.value;
        if (key is! String || !_tokenNamePattern.hasMatch(key)) {
          errors.add('tokens.$key has an invalid token name');
          continue;
        }
        if (tokenValue is! String ||
            !_validAppearanceTokenValue(key, tokenValue)) {
          final choices = appearanceTokenChoices[key];
          errors.add(
            key.startsWith('glass-')
                ? 'tokens.$key is not an allowed material parameter or is out of range'
                : choices == null
                ? 'tokens.$key must be #RRGGBB or rgba(r, g, b, a)'
                : 'tokens.$key must be one of ${choices.join(', ')}',
          );
          continue;
        }
        tokens[key] = tokenValue;
      }
      // A value refused above has already been reported.
      bool missesHex(String token) =>
          !_hexColorPattern.hasMatch(tokens[token] ?? '') &&
          tokens.containsKey(token) == rawTokens.containsKey(token);
      for (final token in requiredRuntimeTokens) {
        if (missesHex(token)) {
          errors.add('tokens.$token must be a 6-digit hex color');
        }
      }
      // Roles introduced by appearance-preset-2. A v1 preset omits them and
      // the runtime derive layer fills them in; a preset that declares v2
      // must supply them so it cannot silently inherit another palette's
      // brand or interaction color.
      if (schemaVersion == appearancePresetSchemaVersion) {
        for (final token in requiredSchemaTwoTokens) {
          if (missesHex(token)) {
            errors.add('tokens.$token must be a 6-digit hex color');
          }
        }
      }
    }
  } else if (rawTokens is Map) {
    for (final entry in rawTokens.entries) {
      if (entry.key is String && entry.value is String) {
        tokens[entry.key as String] = entry.value as String;
      }
    }
  }

  if (errors.isNotEmpty) {
    return AppearancePresetValidationResult.error(errors);
  }

  return AppearancePresetValidationResult.ok(
    AppearancePresetConfig(
      schemaVersion: schemaVersion as String,
      id: id as String,
      label: Map.unmodifiable(label),
      mode: mode!,
      lightPresetId: lightPresetId,
      darkPresetId: darkPresetId,
      tokens: Map.unmodifiable(tokens),
    ),
  );
}

List<AppearancePresetConfig> mergeAppearancePresetConfigs([
  Iterable<AppearancePresetConfig> customConfigs = const [],
]) {
  final byId = <String, AppearancePresetConfig>{};
  for (final config in builtInAppearancePresetConfigs) {
    byId[config.id] = config;
  }
  for (final config in customConfigs) {
    byId[config.id] = config;
  }
  return List.unmodifiable(byId.values);
}

AppearancePresetConfig findAppearancePresetConfig(
  String id,
  List<AppearancePresetConfig> configs,
) {
  return configs.firstWhere(
    (config) => config.id == id,
    orElse: () => configs.firstWhere(
      (config) => config.id == AppearancePresetIds.defaultSystem,
      orElse: () => configs.first,
    ),
  );
}

bool hasAppearancePresetConfig(
  String id,
  List<AppearancePresetConfig> configs,
) {
  return configs.any((config) => config.id == id);
}

final _idPattern = RegExp(r'^[a-z0-9][a-z0-9-]{1,63}$');
final _hexColorPattern = RegExp(r'^#[0-9a-fA-F]{6}$');
final _tokenNamePattern = RegExp(r'^[a-z][a-z0-9-]*$');
final _allowedTokenValuePattern = RegExp(
  r'^(#[0-9a-fA-F]{6}|rgba\(\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*(?:0|1|0?\.\d+)\s*\)|var\(--[a-z0-9-]+\)|(?:-?\d+px\s+){2,4}rgba\(\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*(?:0|1|0?\.\d+)\s*\)(?:\s*,\s*(?:-?\d+px\s+){2,4}rgba\(\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*(?:0|1|0?\.\d+)\s*\))*)$',
);

bool _validAppearanceTokenValue(String key, String value) {
  final parameter = designOverrideUnits[key];
  if (parameter != null) return parameter.parseOverride(value) != null;
  if (key.startsWith('glass-')) return false;
  if (value.startsWith('rgba(')) return validPaintToken(value);
  return appearanceTokenChoices[key]?.contains(value) ??
      _allowedTokenValuePattern.hasMatch(value);
}

/// Completes a theme that `extends` another: whatever [document] leaves out
/// comes from the one in [bases] it names, so a theme of a few tokens is valid.
Object? extendAppearancePresetDocument(
  Object? document,
  Iterable<AppearancePresetConfig> bases,
) {
  if (document is! Map || document['extends'] == null) return document;
  final base = bases
      .where((config) => config.id == document['extends'])
      .firstOrNull;
  if (base == null) {
    throw FormatException(
      'extends must name one of '
      '${bases.map((config) => config.id).join(', ')}',
    );
  }
  final id = document['id'];
  final label = document['label'] ?? (id == base.id ? base.label : id);
  final tokens = document['tokens'];
  return {
    'schemaVersion': base.schemaVersion,
    'mode': base.mode.id,
    'lightPresetId': ?base.lightPresetId,
    'darkPresetId': ?base.darkPresetId,
    ...document,
    // One name serves every language it is not written in.
    'label': switch (label) {
      String() => {'en': label, 'zh-CN': label},
      Map() when label.isNotEmpty => {
        'en': label.values.first,
        'zh-CN': label.values.first,
        ...label,
      },
      _ => label,
    },
    'tokens': tokens == null || tokens is Map
        ? {...base.tokens, ...?tokens as Map?}
        : tokens,
  };
}
