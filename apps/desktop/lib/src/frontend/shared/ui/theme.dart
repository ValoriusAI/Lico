import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/appearance/appearance_preset_config.dart';
import 'package:licoup/src/frontend/appearance/appearance_preset_config.dart';
import 'package:licoup/src/frontend/appearance/appearance_visuals.dart';
import 'package:licoup/src/frontend/appearance/design_inspector.dart';
import 'package:licoup/src/frontend/appearance/design_styles.dart';
import 'package:licoup/src/frontend/shared/ui/apple_buttons.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/lico_typography.dart';
import 'package:licoup/src/frontend/shared/ui/lico_pane_card.dart';
import 'package:licoup/src/frontend/shared/ui/theme_colors.dart';

export 'package:licoup/src/frontend/shared/ui/theme_colors.dart';

ThemeData buildLicoTheme({
  String presetId = AppearancePresetIds.starlitGold,
  List<AppearancePresetConfig> presets = builtInAppearancePresetConfigs,
  Brightness platformBrightness = Brightness.dark,
  String fontPreference = LicoFontPreference.system,
  TargetPlatform? platform,
  String? planFallbackReason,
}) {
  assert(installDesignInspector());
  final resolved = resolveAppearancePresetConfig(
    presetId,
    presets,
    platformBrightness,
  );
  final colors = colorsFromResolvedPreset(resolved);
  final visuals = AppearanceVisuals.fromTokens(resolved.tokens);
  final styles = DesignStyles.resolve(
    resolved,
    planFallbackReason: planFallbackReason,
    hover: colors.hoverOverlay,
    pressed: colors.pressedOverlay,
  );
  final base = colors.isDark
      ? ThemeData.dark(useMaterial3: true)
      : ThemeData.light(useMaterial3: true);

  // The interface family is the resolved font preference: a named preference
  // heads the chain, then the preset's declared family, and the platform's own
  // face is the baseline when neither names one.
  final fonts = LicoTypography.resolveFont(
    fontPreference,
    presetFamily: visuals.presetFontFamily,
    platform: platform,
  );

  // The type scale is owned by LicoTypography so the roles, tracking, and
  // tabular-figure decisions live in one place instead of being restated here.
  final textTheme = LicoTypography.textTheme(
    text: colors.text,
    textSecondary: colors.textSecondary,
    textMuted: colors.textMuted,
    fontFamily: fonts.family,
    fontFamilyFallback: fonts.fallback,
  );

  final interactionSurface = colors.isDark
      ? colors.accentSurface
      : colors.selectedSurface;

  return base.copyWith(
    scaffoldBackgroundColor: colors.background,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    // Every ColorScheme role is set explicitly.
    //
    // Using `copyWith` on a Material baseline left twelve roles at Material's
    // own 2014 palette, and Flutter widgets that reach for them rendered in
    // colours from a different product: `secondaryContainer` resolved to teal
    // #03dac6 and `primaryContainer`/`surfaceTint` to purple #bb86fc, which is
    // why a refresh control appeared as a mint circle with a pink glyph.
    // An incomplete ColorScheme is a colour leak, so this map is exhaustive
    // and `theme_test.dart` asserts that no role falls outside the palette.
    colorScheme: ColorScheme(
      brightness: colors.isDark ? Brightness.dark : Brightness.light,
      primary: colors.primary,
      onPrimary: colors.textOnPrimary,
      primaryContainer: colors.brandSurface,
      onPrimaryContainer: colors.text,
      primaryFixed: colors.brandSurface,
      primaryFixedDim: colors.brandBorder,
      onPrimaryFixed: colors.text,
      onPrimaryFixedVariant: colors.textSecondary,
      // Secondary carries the interaction colour, not a second brand shade, so
      // Material components that reach for `secondary` land on it.
      secondary: colors.selectionInk,
      onSecondary: colors.textOnSelection,
      secondaryContainer: interactionSurface,
      onSecondaryContainer: colors.text,
      secondaryFixed: interactionSurface,
      secondaryFixedDim: colors.isDark
          ? colors.accentBorder
          : colors.brandBorder,
      onSecondaryFixed: colors.text,
      onSecondaryFixedVariant: colors.textSecondary,
      // There is no third brand hue. Tertiary mirrors the accent rather than
      // inventing one.
      tertiary: colors.accentStrong,
      onTertiary: colors.textOnAccent,
      tertiaryContainer: colors.accentSurface,
      onTertiaryContainer: colors.text,
      tertiaryFixed: colors.accentSurface,
      tertiaryFixedDim: colors.accentBorder,
      onTertiaryFixed: colors.text,
      onTertiaryFixedVariant: colors.textSecondary,
      error: colors.error,
      onError: colors.isDark ? colors.background : Colors.white,
      errorContainer: colors.surfaceLow,
      onErrorContainer: colors.text,
      surface: colors.surface,
      onSurface: colors.text,
      onSurfaceVariant: colors.textSecondary,
      surfaceDim: colors.background,
      surfaceBright: colors.surfaceRaised,
      surfaceContainerLowest: colors.surfaceSunken,
      surfaceContainerLow: colors.background,
      surfaceContainer: colors.surface,
      surfaceContainerHigh: colors.surfaceLow,
      surfaceContainerHighest: colors.surfaceRaised,
      inverseSurface: colors.text,
      onInverseSurface: colors.background,
      inversePrimary: colors.primaryStrong,
      outline: colors.line,
      outlineVariant: colors.lineStrong,
      // Material tints elevated surfaces with `surfaceTint`. The neutral ramp
      // already expresses elevation, so tinting must be a no-op rather than a
      // brand wash creeping onto every raised surface.
      surfaceTint: Colors.transparent,
      shadow: Colors.black,
      scrim: Colors.black,
    ),
    extensions: [colors, visuals, styles],
    iconTheme: IconThemeData(color: colors.textMuted, size: DsTheme.iconSize),
    dividerTheme: DividerThemeData(
      color: colors.line,
      thickness: DsTheme.buildLicoThemeDividerThemeThickness,
      space: DsTheme.dividerSpace,
    ),
    // The text selection colors are part of the interaction language: a
    // selection is an interactive state, so it uses the interaction ink rather
    // than the brand fill.
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.selectionInk,
      selectionColor: colors.selectionInk.withValues(
        alpha: DsTheme.buildLicoThemeTextSelectionThemeSelectionColorAlpha,
      ),
      selectionHandleColor: colors.selectionInk,
    ),
    tooltipTheme: TooltipThemeData(
      textStyle: textTheme.bodySmall?.copyWith(color: colors.text),
      decoration: continuousHairlineDecoration(
        color: colors.surfaceRaised,
        borderRadius: BorderRadius.circular(LicoRadius.chip),
        stroke: colors.line,
      ),
      waitDuration: LicoMotion.tooltipWait,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      backgroundColor: Colors.transparent,
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: colors.text,
        fontWeight:
            DsTheme.buildLicoThemeSnackBarThemeContentTextStyleFontWeight,
      ),
    ),
    cardTheme: CardThemeData(
      // Inner cards on the content glass plane: black ~40% — one step
      // lighter than the 72% plane, separated without a white wash.
      color: colors.isDark
          ? LicoPaneGlass.contentInnerCardFill
          : colors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: ContinuousRoundedBorder(
        borderRadius: BorderRadius.circular(LicoRadius.card),
        side: BorderSide(
          color: colors.isDark
              ? LicoPaneGlass.contentInnerCardRim
              : colors.line,
          width: DsTheme.buildLicoThemeShapeSideWidth,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: AppleControlButtons.glassFilled(
        colors,
        fontFamily: fonts.family,
        fontFamilyFallback: fonts.fallback,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: AppleControlButtons.glassOutlined(
        colors,
        fontFamily: fonts.family,
        fontFamilyFallback: fonts.fallback,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: AppleControlButtons.glassText(
        colors,
        fontFamily: fonts.family,
        fontFamilyFallback: fonts.fallback,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.textDisabled;
        }
        if (states.contains(WidgetState.selected)) {
          return colors.textOnSelection;
        }
        return colors.textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return colors.surfaceLow;
        }
        if (states.contains(WidgetState.selected)) {
          return colors.selectionInk;
        }
        return colors.surfaceLow;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return colors.selectionInk.withValues(
            alpha: DsTheme.buildLicoThemeSwitchThemeTrackOutlineColorAlpha,
          );
        }
        return colors.line;
      }),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.surfaceLow,
      selectedColor: colors.selectedSurface,
      side: BorderSide(
        color: colors.line,
        width: DsTheme.buildLicoThemeChipThemeSideWidth,
      ),
      labelStyle: textTheme.labelMedium?.copyWith(color: colors.textSecondary),
      shape: ContinuousRoundedBorder(
        borderRadius: BorderRadius.circular(LicoRadius.chip),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      // Dark = black-mask glass; light = the raised paper surface.
      fillColor: colors.isDark
          ? LicoPaneGlass.contentInnerCardFill
          : colors.surfaceRaised,
      contentPadding: DsTheme.buildLicoThemeInputDecorationThemeContentPadding,
      labelStyle: textTheme.bodyMedium?.copyWith(
        color: colors.textMuted,
        fontWeight:
            DsTheme.buildLicoThemeInputDecorationThemeLabelStyleFontWeight,
      ),
      hintStyle: textTheme.bodyMedium?.copyWith(color: colors.textDisabled),
      border: _inputBorder(
        colors.isDark
            ? DsTheme.buildLicoThemeInputDecorationThemeBorderDarkColor
            : colors.line,
      ),
      enabledBorder: _inputBorder(
        colors.isDark
            ? DsTheme.buildLicoThemeInputDecorationThemeEnabledBorderDarkColor
            : colors.line,
      ),
      // Focus is an interaction, so the ring takes the interaction ink and is
      // two pixels wide: a one-pixel color change is not a reliable signal.
      focusedBorder: _inputBorder(
        colors.selectionInk,
        width: DsTheme.inputFocusWidth,
      ),
      disabledBorder: _inputBorder(
        colors.line.withValues(
          alpha: DsTheme.buildLicoThemeInputDecorationThemeDisabledBorderAlpha,
        ),
      ),
      errorBorder: _inputBorder(colors.error),
      focusedErrorBorder: _inputBorder(
        colors.error,
        width: DsTheme.inputFocusWidth,
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: textTheme.bodyMedium?.copyWith(
        color: colors.text,
        fontWeight: DsTheme.buildLicoThemeDropdownMenuThemeFontWeight,
      ),
    ),
    listTileTheme: ListTileThemeData(
      dense: true,
      visualDensity: VisualDensity.compact,
      titleTextStyle: textTheme.bodyMedium?.copyWith(
        color: colors.text,
        fontWeight: DsTheme.buildLicoThemeListTileThemeTitleTextStyleFontWeight,
      ),
      subtitleTextStyle: textTheme.bodySmall,
      iconColor: colors.textMuted,
      selectedTileColor: colors.selectedSurface,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) {
          return colors.textMuted.withValues(
            alpha: DsTheme.buildLicoThemeScrollbarThemeThumbColorAlpha2,
          );
        }
        return colors.textMuted.withValues(
          alpha: DsTheme.buildLicoThemeScrollbarThemeThumbColorAlpha,
        );
      }),
      thickness: const WidgetStatePropertyAll(DsTheme.scrollbarWidth),
      radius: const Radius.circular(DsTheme.buildLicoThemeScrollbarThemeRadius),
    ),
  );
}

OutlineInputBorder _inputBorder(
  Color color, {
  double width = DsTheme.inputWidth,
}) {
  return ContinuousOutlineInputBorder(
    borderRadius: BorderRadius.circular(LicoRadius.chip),
    borderSide: BorderSide(color: color, width: width),
  );
}
