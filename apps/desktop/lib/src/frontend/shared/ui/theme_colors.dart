import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/appearance/appearance_preset_config.dart';

import 'package:licoup/src/frontend/appearance/appearance_preset_config.dart';

/// Semantic colors resolved from an appearance preset.
///
/// Kept independently from themed widget implementations so controls can
/// consume color tokens without importing the theme builder that consumes
/// those controls.
///
/// Role model (see `docs/functionality/DESIGN-SYSTEM.md`):
///
/// * Neutral depth is `background` → `surface` → `surfaceLow` → `surfaceRaised`,
///   with `surfaceSunken` below the window for inset wells. These are the only
///   elevation roles; brand tints must never stand in for a neutral step.
/// * Brand is a fill-and-mark role — taro violet in light presets, gold in
///   dark presets. `primary` is never a text color.
/// * Interaction is one ink in both modes: `selectionInk` marks links, focus,
///   cursor, checks and selected icons over the `selectedSurface` fill.
/// * `accent` is the companion hue. In light presets it is waffle brown and
///   stays reserved for waiting-for-you, Assistant and member-count marks; it
///   must not signal that something is clickable.
/// * `*Strong` is always the more emphatic variant *for the active mode*, so
///   the same component code reads correctly in light and dark.
/// * State is expressed through `hoverOverlay`, `pressedOverlay`, and
///   `selectedSurface` rather than locally invented white/black alpha values.
///
/// Ambient window-ground effect declared by the preset's `ambient-effect`
/// token. `none` is the default; `starfield` paints a sparse twinkling star
/// layer and `waffle` a faint pressed-grid texture on the shared window
/// ground.
enum LicoAmbientEffect { none, starfield, waffle }

class LicoThemeColors extends ThemeExtension<LicoThemeColors> {
  const LicoThemeColors({
    required this.background,
    required this.surface,
    required this.surfaceLow,
    required this.surfaceRaised,
    required this.surfaceSunken,
    required this.line,
    required this.lineStrong,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.textDisabled,
    required this.primary,
    required this.primaryStrong,
    required this.brandSurface,
    required this.brandBorder,
    required this.textOnPrimary,
    required this.accent,
    required this.accentStrong,
    required this.accentSurface,
    required this.accentBorder,
    required this.textOnAccent,
    required this.success,
    required this.warning,
    required this.error,
    required this.hoverOverlay,
    required this.pressedOverlay,
    required this.selectedSurface,
    required this.selectionInk,
    required this.textOnSelection,
    required this.userBubble,
    required this.brandGlow,
    required this.accentGlow,
    this.ambientEffect = LicoAmbientEffect.none,
  });

  /// Window and scaffold base. The lowest neutral layer.
  final Color background;

  /// Primary content card layer, one visible step above [background].
  final Color surface;

  /// Row, hover, and quiet-fill layer above [surface].
  final Color surfaceLow;

  /// Popover, menu, and floating-panel layer. The highest neutral step.
  final Color surfaceRaised;

  /// Inset wells: code blocks, terminals, and recessed fields.
  final Color surfaceSunken;

  /// Default hairline separator.
  final Color line;

  /// Emphasized rim: resize handles, focused containers, table dividers.
  final Color lineStrong;

  /// Primary reading color.
  final Color text;

  /// Supporting copy that must still read as content, not metadata.
  final Color textSecondary;

  /// Metadata, timestamps, captions.
  final Color textMuted;

  /// Non-interactive text. Deliberately below the 4.5:1 body threshold.
  final Color textDisabled;

  /// Brand hue: taro violet in light presets, gold in dark presets. Fill and
  /// mark only — never apply to text or 1px strokes.
  final Color primary;

  /// Mode-appropriate emphatic brand for hover fills and 2px indicators.
  /// Guaranteed at least 3:1 against [surface] for non-text graphics.
  final Color primaryStrong;

  /// Brand-tinted surface for badges, icon tiles and disabled primaries.
  final Color brandSurface;

  /// Mandatory hairline for brand fills, whose own contrast against
  /// [surface] can fall below 3:1 in light mode.
  final Color brandBorder;

  /// Ink placed on [primary]. At least 4.5:1 against it.
  final Color textOnPrimary;

  /// The companion hue — waffle brown in light presets, violet in dark
  /// presets. Light presets reserve it for waiting-for-you, Assistant and
  /// member-count marks. At least 4.5:1 against [surface] so it is safe as
  /// text.
  final Color accent;

  /// Mode-appropriate emphatic accent for hover and pressed interactive text.
  final Color accentStrong;

  /// Accent-tinted informational surface.
  final Color accentSurface;

  /// Accent rim.
  final Color accentBorder;

  /// Ink placed on [accent].
  final Color textOnAccent;

  final Color success;
  final Color warning;
  final Color error;

  /// Pointer-hover wash. Composited over the underlying surface.
  final Color hoverOverlay;

  /// Pressed / active wash. Composited over the underlying surface.
  final Color pressedOverlay;

  /// Persistent selected-row fill. Distinct from a transient hover.
  final Color selectedSurface;

  /// The interaction ink: links, focus rings, cursor, checks, and the icon of
  /// a selected item. Deep violet in light presets, lavender in dark.
  final Color selectionInk;

  /// Ink on a [selectionInk] fill.
  final Color textOnSelection;

  /// The user's own message bubble in light presets, read in [text] ink. Dark
  /// presets derive their deep-violet body from [accent] instead.
  final Color userBubble;

  /// Translucent brand for luminous brand moments: the halo behind an active
  /// destination indicator, a send-ready control, a live activity pulse.
  ///
  /// Glow is not decoration. A vivid accent on a clean dark ground reads as
  /// energetic partly because it appears to emit light, and removing the glow
  /// layer is one of the reasons the previous palette read as flat and dusty.
  final Color brandGlow;

  /// Translucent accent for luminous interaction moments: focus halos and
  /// selection emphasis.
  final Color accentGlow;

  /// Ambient decoration the window ground carries. Not a color role: presets
  /// declare it through `ambient-effect` and the shared shell paints it.
  final LicoAmbientEffect ambientEffect;

  bool get isDark {
    return ThemeData.estimateBrightnessForColor(background) == Brightness.dark;
  }

  @override
  LicoThemeColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceLow,
    Color? surfaceRaised,
    Color? surfaceSunken,
    Color? line,
    Color? lineStrong,
    Color? text,
    Color? textSecondary,
    Color? textMuted,
    Color? textDisabled,
    Color? primary,
    Color? primaryStrong,
    Color? brandSurface,
    Color? brandBorder,
    Color? textOnPrimary,
    Color? accent,
    Color? accentStrong,
    Color? accentSurface,
    Color? accentBorder,
    Color? textOnAccent,
    Color? success,
    Color? warning,
    Color? error,
    Color? hoverOverlay,
    Color? pressedOverlay,
    Color? selectedSurface,
    Color? selectionInk,
    Color? textOnSelection,
    Color? userBubble,
    Color? brandGlow,
    Color? accentGlow,
    LicoAmbientEffect? ambientEffect,
  }) {
    return LicoThemeColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceLow: surfaceLow ?? this.surfaceLow,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      surfaceSunken: surfaceSunken ?? this.surfaceSunken,
      line: line ?? this.line,
      lineStrong: lineStrong ?? this.lineStrong,
      text: text ?? this.text,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      textDisabled: textDisabled ?? this.textDisabled,
      primary: primary ?? this.primary,
      primaryStrong: primaryStrong ?? this.primaryStrong,
      brandSurface: brandSurface ?? this.brandSurface,
      brandBorder: brandBorder ?? this.brandBorder,
      textOnPrimary: textOnPrimary ?? this.textOnPrimary,
      accent: accent ?? this.accent,
      accentStrong: accentStrong ?? this.accentStrong,
      accentSurface: accentSurface ?? this.accentSurface,
      accentBorder: accentBorder ?? this.accentBorder,
      textOnAccent: textOnAccent ?? this.textOnAccent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      hoverOverlay: hoverOverlay ?? this.hoverOverlay,
      pressedOverlay: pressedOverlay ?? this.pressedOverlay,
      selectedSurface: selectedSurface ?? this.selectedSurface,
      selectionInk: selectionInk ?? this.selectionInk,
      textOnSelection: textOnSelection ?? this.textOnSelection,
      userBubble: userBubble ?? this.userBubble,
      brandGlow: brandGlow ?? this.brandGlow,
      accentGlow: accentGlow ?? this.accentGlow,
      ambientEffect: ambientEffect ?? this.ambientEffect,
    );
  }

  @override
  LicoThemeColors lerp(ThemeExtension<LicoThemeColors>? other, double t) {
    if (other is! LicoThemeColors) {
      return this;
    }
    return LicoThemeColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceLow: Color.lerp(surfaceLow, other.surfaceLow, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      surfaceSunken: Color.lerp(surfaceSunken, other.surfaceSunken, t)!,
      line: Color.lerp(line, other.line, t)!,
      lineStrong: Color.lerp(lineStrong, other.lineStrong, t)!,
      text: Color.lerp(text, other.text, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textDisabled: Color.lerp(textDisabled, other.textDisabled, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryStrong: Color.lerp(primaryStrong, other.primaryStrong, t)!,
      brandSurface: Color.lerp(brandSurface, other.brandSurface, t)!,
      brandBorder: Color.lerp(brandBorder, other.brandBorder, t)!,
      textOnPrimary: Color.lerp(textOnPrimary, other.textOnPrimary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentStrong: Color.lerp(accentStrong, other.accentStrong, t)!,
      accentSurface: Color.lerp(accentSurface, other.accentSurface, t)!,
      accentBorder: Color.lerp(accentBorder, other.accentBorder, t)!,
      textOnAccent: Color.lerp(textOnAccent, other.textOnAccent, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      hoverOverlay: Color.lerp(hoverOverlay, other.hoverOverlay, t)!,
      pressedOverlay: Color.lerp(pressedOverlay, other.pressedOverlay, t)!,
      selectedSurface: Color.lerp(selectedSurface, other.selectedSurface, t)!,
      selectionInk: Color.lerp(selectionInk, other.selectionInk, t)!,
      textOnSelection: Color.lerp(textOnSelection, other.textOnSelection, t)!,
      userBubble: Color.lerp(userBubble, other.userBubble, t)!,
      brandGlow: Color.lerp(brandGlow, other.brandGlow, t)!,
      accentGlow: Color.lerp(accentGlow, other.accentGlow, t)!,
      ambientEffect: t < 0.5 ? ambientEffect : other.ambientEffect,
    );
  }
}

extension LicoThemeContext on BuildContext {
  LicoThemeColors get licoColors {
    return Theme.of(this).extension<LicoThemeColors>() ??
        licoColorsFor(AppearancePresetIds.starlitGold);
  }
}

LicoThemeColors licoColorsFor(
  String presetId, {
  List<AppearancePresetConfig> presets = builtInAppearancePresetConfigs,
  Brightness platformBrightness = Brightness.light,
}) {
  final resolved = resolveAppearancePresetConfig(
    presetId,
    presets,
    platformBrightness,
  );
  return colorsFromResolvedPreset(resolved);
}

LicoThemeColors colorsFromResolvedPreset(ResolvedAppearancePreset resolved) {
  final tokens = resolved.tokens;
  return LicoThemeColors(
    background: colorFromAppearanceToken(
      tokens,
      'bg-base',
      DsPaletteFallback.bgBase,
    ),
    surface: colorFromAppearanceToken(
      tokens,
      'bg-surface',
      DsPaletteFallback.bgSurface,
    ),
    surfaceLow: colorFromAppearanceToken(
      tokens,
      'bg-subtle',
      DsPaletteFallback.bgSubtle,
    ),
    surfaceRaised: colorFromAppearanceToken(
      tokens,
      'bg-raised',
      DsPaletteFallback.bgRaised,
    ),
    surfaceSunken: colorFromAppearanceToken(
      tokens,
      'bg-inset',
      DsPaletteFallback.bgInset,
    ),
    line: colorFromAppearanceToken(
      tokens,
      'border-subtle',
      DsPaletteFallback.borderSubtle,
    ),
    lineStrong: colorFromAppearanceToken(
      tokens,
      'border-strong',
      DsPaletteFallback.borderStrong,
    ),
    text: colorFromAppearanceToken(
      tokens,
      'text-primary',
      DsPaletteFallback.textPrimary,
    ),
    textSecondary: colorFromAppearanceToken(
      tokens,
      'text-secondary',
      DsPaletteFallback.textSecondary,
    ),
    textMuted: colorFromAppearanceToken(
      tokens,
      'text-muted',
      DsPaletteFallback.textMuted,
    ),
    textDisabled: colorFromAppearanceToken(
      tokens,
      'text-disabled',
      DsPaletteFallback.textDisabled,
    ),
    primary: colorFromAppearanceToken(tokens, 'brand', DsPaletteFallback.brand),
    primaryStrong: colorFromAppearanceToken(
      tokens,
      'brand-strong',
      DsPaletteFallback.brandStrong,
    ),
    brandSurface: colorFromAppearanceToken(
      tokens,
      'brand-subtle',
      DsPaletteFallback.brandSubtle,
    ),
    brandBorder: colorFromAppearanceToken(
      tokens,
      'brand-border',
      DsPaletteFallback.brandBorder,
    ),
    textOnPrimary: colorFromAppearanceToken(
      tokens,
      'text-on-brand',
      DsPaletteFallback.textOnBrand,
    ),
    accent: colorFromAppearanceToken(
      tokens,
      'accent',
      DsPaletteFallback.accent,
    ),
    accentStrong: colorFromAppearanceToken(
      tokens,
      'accent-strong',
      DsPaletteFallback.accentStrong,
    ),
    accentSurface: colorFromAppearanceToken(
      tokens,
      'accent-surface',
      DsPaletteFallback.accentSurface,
    ),
    accentBorder: colorFromAppearanceToken(
      tokens,
      'accent-border',
      DsPaletteFallback.accentBorder,
    ),
    selectionInk: colorFromAppearanceToken(
      tokens,
      'selection-ink',
      DsPaletteFallback.selectionInk,
    ),
    textOnSelection: colorFromAppearanceToken(
      tokens,
      'text-on-selection',
      DsPaletteFallback.textOnSelection,
    ),
    userBubble: colorFromAppearanceToken(
      tokens,
      'user-bubble',
      DsPaletteFallback.userBubble,
    ),
    textOnAccent: colorFromAppearanceToken(
      tokens,
      'text-on-accent',
      DsPaletteFallback.textOnAccent,
    ),
    success: colorFromAppearanceToken(
      tokens,
      'success',
      DsPaletteFallback.success,
    ),
    warning: colorFromAppearanceToken(
      tokens,
      'warning',
      DsPaletteFallback.warning,
    ),
    error: colorFromAppearanceToken(tokens, 'danger', DsPaletteFallback.danger),
    hoverOverlay:
        colorFromAppearanceToken(
          tokens,
          'hover-overlay',
          DsPaletteFallback.hoverOverlay,
        ).withValues(
          alpha: resolved.mode == AppearancePresetMode.dark
              ? DsThemeColors.colorsFromResolvedPresetHoverOverlayDarkAlpha
              : DsThemeColors.colorsFromResolvedPresetHoverOverlayLightAlpha,
        ),
    pressedOverlay:
        colorFromAppearanceToken(
          tokens,
          'pressed-overlay',
          DsPaletteFallback.pressedOverlay,
        ).withValues(
          alpha: resolved.mode == AppearancePresetMode.dark
              ? DsThemeColors.colorsFromResolvedPresetPressedOverlayDarkAlpha
              : DsThemeColors.colorsFromResolvedPresetPressedOverlayLightAlpha,
        ),
    selectedSurface: colorFromAppearanceToken(
      tokens,
      'selected-surface',
      DsPaletteFallback.selectedSurface,
    ),
    brandGlow: colorFromAppearanceToken(
      tokens,
      'brand-glow',
      DsPaletteFallback.brandGlow,
    ),
    accentGlow: colorFromAppearanceToken(
      tokens,
      'accent-glow',
      DsPaletteFallback.accentGlow,
    ),
    ambientEffect: switch (tokens['ambient-effect']) {
      'starfield' => LicoAmbientEffect.starfield,
      'waffle' => LicoAmbientEffect.waffle,
      _ => LicoAmbientEffect.none,
    },
  );
}
