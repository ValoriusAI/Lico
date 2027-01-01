import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/appearance/appearance_preset_config.dart';

ThemeMode themeModeForAppearance(
  String id,
  List<AppearancePresetConfig> configs,
) {
  final selected = findAppearancePresetConfig(id, configs);
  return switch (selected.mode) {
    AppearancePresetMode.system => ThemeMode.system,
    AppearancePresetMode.dark => ThemeMode.dark,
    AppearancePresetMode.light => ThemeMode.light,
  };
}

/// Whether the selected preset resolves to a dark appearance.
///
/// When [selectedId] follows the system, [platformBrightness] decides the
/// resolved mode so the day/night toggle reflects what the user currently sees.
bool isResolvedAppearanceDark(
  String selectedId,
  List<AppearancePresetConfig> configs,
  Brightness platformBrightness,
) {
  return resolveAppearancePresetConfig(
        selectedId,
        configs,
        platformBrightness,
      ).mode ==
      AppearancePresetMode.dark;
}

/// Maps an explicit day/night choice to the built-in fixed preset id.
String appearancePresetIdForBrightness(bool dark) {
  return dark
      ? AppearancePresetIds.starlitGold
      : AppearancePresetIds.taroWaffle;
}

/// Maps a brightness-mode choice to the preset id that should be persisted.
///
/// Light and dark keep the current preset when it already matches that mode;
/// otherwise they fall back to the built-in fixed preset for that mode.
String appearancePresetIdForBrightnessSelection(
  AppearanceBrightnessSelection selection,
  String currentId,
  List<AppearancePresetConfig> configs,
) {
  return switch (selection) {
    AppearanceBrightnessSelection.system => AppearancePresetIds.defaultSystem,
    AppearanceBrightnessSelection.light => () {
      final current = findAppearancePresetConfig(currentId, configs);
      if (current.mode == AppearancePresetMode.light) {
        return currentId;
      }
      return AppearancePresetIds.taroWaffle;
    }(),
    AppearanceBrightnessSelection.dark => () {
      final current = findAppearancePresetConfig(currentId, configs);
      if (current.mode == AppearancePresetMode.dark) {
        return currentId;
      }
      return AppearancePresetIds.starlitGold;
    }(),
  };
}

/// Presets offered in the appearance picker for the current brightness.
///
/// [dark] reflects the resolved day/night mode. System-following presets are
/// excluded; fixed presets are limited to the active mode so a light toggle
/// never lists dark themes and vice versa.
List<AppearancePresetConfig> selectableAppearancePresetsForBrightness(
  List<AppearancePresetConfig> configs,
  bool dark,
) {
  return configs
      .where(
        (config) =>
            !AppearancePresetIds.resolutionOnly.contains(config.id) &&
            config.mode != AppearancePresetMode.system &&
            (dark
                ? config.mode == AppearancePresetMode.dark
                : config.mode == AppearancePresetMode.light),
      )
      .toList(growable: false);
}

ResolvedAppearancePreset resolveAppearancePresetConfig(
  String selectedId,
  List<AppearancePresetConfig> configs,
  Brightness platformBrightness,
) {
  if (configs.isEmpty) {
    throw StateError('No appearance preset configs are available');
  }
  final selected = findAppearancePresetConfig(selectedId, configs);
  if (selected.mode == AppearancePresetMode.system) {
    final resolvedId = platformBrightness == Brightness.dark
        ? selected.darkPresetId
        : selected.lightPresetId;
    final fixed = configs
        .where(
          (p) => p.id == resolvedId && p.mode != AppearancePresetMode.system,
        )
        .firstOrNull;
    final fallback = platformBrightness == Brightness.dark
        ? AppearancePresetIds.starlitGold
        : AppearancePresetIds.taroWaffle;
    final resolved = resolveAppearancePresetConfig(
      fixed?.id ?? fallback,
      fixed == null ? builtInAppearancePresetConfigs : configs,
      platformBrightness,
    );
    return resolved.copyWith(selectedId: selected.id);
  }

  final baseId = selected.mode == AppearancePresetMode.dark
      ? AppearancePresetIds.starlitGold
      : AppearancePresetIds.taroWaffle;
  final base = selected.id == baseId
      ? null
      : findAppearancePresetConfig(baseId, builtInAppearancePresetConfigs);
  final baseTokens = base?.mode == selected.mode
      ? _deriveTokens(base!.mode, base.tokens)
      : <String, String>{};
  // These two follow the preset's own accent or brand. Inheriting them would
  // paint the bundled palette's violet over a custom theme.
  baseTokens
    ..remove('selection-ink')
    ..remove('user-bubble');
  final tokens = _deriveTokens(selected.mode, {
    ...baseTokens,
    ...selected.tokens,
  });

  return ResolvedAppearancePreset(
    preset: selected,
    base: base,
    selectedId: selectedId,
    resolvedId: selected.id,
    mode: selected.mode,
    tokens: Map.unmodifiable(tokens),
  );
}

/// Resolves one appearance token to a [Color].
///
/// Accepts `#rrggbb` and `rgba(r, g, b, a)`. Both forms are permitted by the
/// preset schema, so every token the runtime reads must parse through here
/// rather than through a hex-only helper.
Color colorFromAppearanceToken(
  Map<String, String> tokens,
  String token,
  String fallback,
) {
  return _colorFromToken(tokens[token] ?? fallback, fallback);
}

class ResolvedAppearancePreset {
  const ResolvedAppearancePreset({
    required this.selectedId,
    required this.preset,
    this.base,
    required this.resolvedId,
    required this.mode,
    required this.tokens,
  });

  final AppearancePresetConfig preset;
  final AppearancePresetConfig? base;

  String sourceOf(String key) {
    if (preset.tokens.containsKey(key)) return preset.sourceOf(key);
    if (key != 'selection-ink' &&
        key != 'user-bubble' &&
        base?.tokens.containsKey(key) == true) {
      return '${base!.sourceOf(key)} → inherited:$resolvedId';
    }
    return tokens.containsKey(key) ? 'derived:$resolvedId' : 'absent';
  }

  final String selectedId;
  final String resolvedId;
  final AppearancePresetMode mode;
  final Map<String, String> tokens;

  ResolvedAppearancePreset copyWith({String? selectedId}) {
    return ResolvedAppearancePreset(
      preset: preset,
      base: base,
      selectedId: selectedId ?? this.selectedId,
      resolvedId: resolvedId,
      mode: mode,
      tokens: tokens,
    );
  }
}

/// Fills in every runtime role a preset did not declare.
///
/// This is the compatibility layer that lets a preset authored against an
/// earlier schema keep working: the roles introduced later are derived from
/// the roles it does declare instead of being rejected. Every value emitted
/// here must be parseable by [colorFromAppearanceToken] — no `var(--x)`
/// indirection and no CSS shadow shorthand.
Map<String, String> _deriveTokens(
  AppearancePresetMode mode,
  Map<String, String> tokens,
) {
  final isDark = mode == AppearancePresetMode.dark;
  final brand =
      tokens['brand'] ??
      (isDark ? DsPaletteFallback.brandDark : DsPaletteFallback.brandLight);
  final accent =
      tokens['accent'] ??
      (isDark ? DsPaletteFallback.accentDark : DsPaletteFallback.accentLight);
  final textPrimary =
      tokens['text-primary'] ??
      (isDark
          ? DsPaletteFallback.textPrimaryDark
          : DsPaletteFallback.textPrimaryLight);
  final bgSubtle =
      tokens['bg-subtle'] ??
      (isDark
          ? DsPaletteFallback.bgSubtleDark
          : DsPaletteFallback.bgSubtleLight);
  final bgRaised =
      tokens['bg-raised'] ??
      (isDark
          ? DsPaletteFallback.bgRaisedDark
          : DsPaletteFallback.bgRaisedLight);
  final borderSubtle =
      tokens['border-subtle'] ??
      (isDark
          ? DsPaletteFallback.borderSubtleDark
          : DsPaletteFallback.borderSubtleLight);
  // A preset that predates `selection-ink` keeps its interaction color inside
  // its own palette: the accent in dark, the emphatic brand in light.
  final selectionInk =
      tokens['selection-ink'] ??
      (isDark
          ? tokens['accent'] ?? DsPaletteFallback.selectionInkDark
          : tokens['brand-strong'] ?? DsPaletteFallback.selectionInkLight);

  return {
    'color-scheme': mode.id,

    // Neutral depth. `bg-raised` is the highest neutral step and must never
    // be substituted by a brand tint.
    'bg-inset': isDark
        ? DsPaletteFallback.bgInsetDark
        : DsPaletteFallback.bgInsetLight,
    'bg-raised': bgRaised,
    'border-subtle': borderSubtle,
    'border-strong': isDark
        ? DsPaletteFallback.borderStrongDark
        : DsPaletteFallback.borderStrongLight,

    // Text ramp.
    'text-secondary': isDark
        ? DsPaletteFallback.textSecondaryDark
        : DsPaletteFallback.textSecondaryLight,
    'text-disabled': isDark
        ? DsPaletteFallback.textDisabledDark
        : DsPaletteFallback.textDisabledLight,
    'text-on-brand': isDark
        ? DsPaletteFallback.textOnBrandDark
        : DsPaletteFallback.textOnBrandLight,

    // Brand is fill-and-mark. `brand-border` is the mandatory hairline for a
    // brand fill, whose own contrast against the surface can be below 3:1.
    'brand-border': isDark
        ? DsPaletteFallback.brandBorderDark
        : DsPaletteFallback.brandBorderLight,

    // Accent is the companion hue and must stay legible as text.
    'accent': accent,
    'accent-strong': isDark
        ? DsPaletteFallback.accentStrongDark
        : DsPaletteFallback.accentStrongLight,
    'accent-surface': isDark
        ? DsPaletteFallback.accentSurfaceDark
        : DsPaletteFallback.accentSurfaceLight,
    'accent-border': isDark
        ? DsPaletteFallback.accentBorderDark
        : DsPaletteFallback.accentBorderLight,
    'text-on-accent': isDark
        ? DsPaletteFallback.textOnAccentDark
        : DsPaletteFallback.textOnAccentLight,

    // Interaction ink for links, focus and selected marks, and its ink-on.
    'selection-ink': selectionInk,
    'text-on-selection':
        tokens['text-on-selection'] ??
        (isDark
            ? DsPaletteFallback.textOnSelectionDark
            : DsPaletteFallback.textOnSelectionLight),

    // State washes, composited over whatever surface is underneath.
    'hover-overlay': _rgba(
      textPrimary,
      isDark
          ? DsPaletteFallback.hoverDarkAlpha
          : DsPaletteFallback.hoverLightAlpha,
    ),
    'pressed-overlay': _rgba(
      textPrimary,
      isDark
          ? DsPaletteFallback.pressedDarkAlpha
          : DsPaletteFallback.pressedLightAlpha,
    ),
    'selected-surface': isDark
        ? _rgba(selectionInk, DsPaletteFallback.selectedDarkAlpha)
        : DsPaletteFallback.selectedSurfaceLight,
    'user-bubble': _mix(brand, bgRaised, DsPaletteFallback.userBubbleMix),

    // Luminous brand and interaction moments.
    'brand-glow': _rgba(
      brand,
      isDark
          ? DsPaletteFallback.brandGlowDarkAlpha
          : DsPaletteFallback.brandGlowLightAlpha,
    ),
    'accent-glow': _rgba(
      accent,
      isDark
          ? DsPaletteFallback.accentGlowDarkAlpha
          : DsPaletteFallback.accentGlowLightAlpha,
    ),

    // Loading placeholders.
    'skeleton-base': bgSubtle,
    'skeleton-highlight': bgRaised,

    // Retained for preset authors that tint marks with the emphatic brand.
    'brand-muted':
        tokens['brand-strong'] ??
        (isDark
            ? DsPaletteFallback.brandMutedDark
            : DsPaletteFallback.brandMutedLight),
    'brand-subtle':
        tokens['brand-subtle'] ??
        (isDark
            ? DsPaletteFallback.brandSubtleDark
            : DsPaletteFallback.brandSubtleLight),
    'brand': brand,

    ...tokens,
  };
}

Color _colorFromToken(String value, String fallback) {
  final parsed = _tryParseColor(value);
  if (parsed != null) {
    return parsed;
  }
  return _tryParseColor(fallback) ??
      DsAppearancePresetConfig.invalidTokenFallbackColor;
}

Color? _tryParseColor(String value) {
  final trimmed = value.trim();
  if (trimmed.startsWith('#')) {
    final normalized = trimmed.substring(1);
    if (normalized.length != 6) {
      return null;
    }
    final parsed = int.tryParse(normalized, radix: 16);
    if (parsed == null) {
      return null;
    }
    return Color(0xFF000000 | parsed);
  }
  final rgba = _rgbaPattern.firstMatch(trimmed);
  if (rgba == null) {
    return null;
  }
  final red = int.parse(rgba.group(1)!);
  final green = int.parse(rgba.group(2)!);
  final blue = int.parse(rgba.group(3)!);
  final alpha = double.parse(rgba.group(4)!);
  if (red > 255 || green > 255 || blue > 255 || alpha < 0 || alpha > 1) {
    return null;
  }
  return Color.fromRGBO(red, green, blue, alpha);
}

/// The opaque result of laying [top] over [bottom] at [alpha].
String _mix(String top, String bottom, double alpha) {
  final mixed = Color.alphaBlend(
    _colorFromToken(top, DsPaletteFallback.mixTop).withValues(alpha: alpha),
    _colorFromToken(bottom, DsPaletteFallback.mixBottom),
  );
  final rgb = mixed.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0')}';
}

String _rgba(String hex, double alpha) {
  final normalized = hex.replaceFirst('#', '');
  final red = int.parse(normalized.substring(0, 2), radix: 16);
  final green = int.parse(normalized.substring(2, 4), radix: 16);
  final blue = int.parse(normalized.substring(4, 6), radix: 16);
  return 'rgba($red, $green, $blue, ${alpha.toStringAsFixed(2)})';
}

final _rgbaPattern = RegExp(
  r'^rgba\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(0|1|0?\.\d+)\s*\)$',
);
