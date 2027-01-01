import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/layout/layout_palette.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_pane_card.dart';

/// The miniature window every settings layout preview draws: one corner
/// radius scale, one ground (the static mini galaxy in dark, the solid
/// cream in light), the three traffic-light dots, and one skeleton/
/// accent vocabulary, so every preview reads in the same visual language.
final class LicoPreviewWindow extends StatelessWidget {
  const LicoPreviewWindow({
    super.key,
    required this.colors,
    required this.child,
  });

  final LayoutPalette colors;
  final Widget child;

  /// The window chrome radius at preview scale.
  static const double radius = DsLicoPreviewWindow.chromeRadius;

  /// A skeleton-line/bar in the shared preview token.
  static Widget bar(double width, Color color, {double height = 4}) =>
      Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      );

  /// A line of heading text, and one of body text. They stand for text rather
  /// than carry it, so both stay well under real text ink.
  static Color titleBar(LayoutPalette colors) => colors.text.withValues(
    alpha: colors.isDark
        ? DsLicoPreviewWindow.titleBarDarkAlpha
        : DsLicoPreviewWindow.titleBarLightAlpha,
  );
  static Color textBar(LayoutPalette colors) => colors.textMuted.withValues(
    alpha: colors.isDark
        ? DsLicoPreviewWindow.textBarDarkAlpha
        : DsLicoPreviewWindow.textBarLightAlpha,
  );

  /// The miniature pane/card fill — the shared clear-pane veil in dark,
  /// the cream surface in light.
  static Decoration pane(LayoutPalette colors, {double radius = 6}) =>
      continuousHairlineDecoration(
        color: colors.isDark ? LicoPaneGlass.paneGlassVeil : colors.surface,
        borderRadius: BorderRadius.circular(radius),
        stroke: colors.line.withAlpha(
          colors.isDark
              ? DsLicoPreviewWindow.paneStrokeDarkAlphaByte
              : DsLicoPreviewWindow.paneStrokeLightAlphaByte,
        ),
        strokeWidth: DsLicoPreviewWindow.paneStrokeWidth,
      );

  /// The miniature information card — black glass in dark, cream in light.
  static Decoration infoCard(
    LayoutPalette colors, {
    double radius = DsLicoPreviewWindow.infoCardRadius,
  }) => continuousHairlineDecoration(
    color: colors.isDark ? LicoPaneGlass.contentInnerCardFill : colors.surface,
    borderRadius: BorderRadius.circular(radius),
    stroke: colors.isDark
        ? LicoPaneGlass.contentInnerCardRim
        : colors.line.withAlpha(
            DsLicoPreviewWindow.lightInfoCardStrokeAlphaByte,
          ),
    strokeWidth: DsLicoPreviewWindow.infoCardStrokeWidth,
  );

  /// The accent marker for the selected row/item.
  static Decoration selectedMarker(Color accent) => BoxDecoration(
    color: accent,
    borderRadius: BorderRadius.circular(
      DsLicoPreviewWindow.selectedMarkerBorderRadius,
    ),
    boxShadow: [
      BoxShadow(
        color: accent.withValues(
          alpha: DsLicoPreviewWindow.selectedMarkerBoxShadowAlpha,
        ),
        blurRadius: DsLicoPreviewWindow.selectedMarkerBoxShadowBlurRadius,
      ),
    ],
  );

  /// The static miniature galaxy: a deep violet→near-black gradient with
  /// a few fixed star points — the same ground the live window paints.
  static Decoration ground(LayoutPalette colors) =>
      continuousHairlineDecoration(
        // The galaxy gradient carries the dark ground; the cream fill is
        // the light ground. ShapeDecoration rejects color+gradient together.
        color: colors.isDark ? null : colors.background,
        gradient: colors.isDark
            ? const RadialGradient(
                center: Alignment(0.1, -0.3),
                radius: DsLicoPreviewWindow.darkGroundGradientRadius,
                colors: [
                  DsLicoPreviewWindow.darkGroundCenterColor,
                  DsLicoPreviewWindow.darkGroundEdgeColor,
                ],
              )
            : null,
        borderRadius: BorderRadius.circular(radius),
        stroke: colors.line,
        strokeWidth: DsLicoPreviewWindow.groundStrokeWidth,
      );

  /// The three traffic-light dots, top-leading.
  static Widget trafficLights({double dot = 6}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final color in const [
        DsLicoPreviewWindow.closeColor,
        DsLicoPreviewWindow.minimizeColor,
        DsLicoPreviewWindow.maximizeColor,
      ])
        Padding(
          padding: EdgeInsets.only(right: dot * 0.7),
          child: Container(
            width: dot,
            height: dot,
            decoration: BoxDecoration(
              color: color.withValues(
                alpha: DsLicoPreviewWindow.trafficLightsAlpha,
              ),
              shape: BoxShape.circle,
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 16 / 10,
    child: DecoratedBox(
      decoration: ground(colors),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: child,
      ),
    ),
  );
}
