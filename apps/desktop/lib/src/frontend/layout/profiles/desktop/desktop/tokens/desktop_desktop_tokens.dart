import 'dart:ui' show Color, Offset;

import 'package:flutter/painting.dart' show BoxShadow;

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/layout/layout_palette.dart';
import 'package:licoup/src/frontend/layout/layout_visual_tokens.dart';

/// Geometry for the Desktop presentation: a work area hosting one app at a
/// time beside the permanent chat sidebar, with a floating dock at the bottom
/// of the work area. Desktop owns every value below; no token is shared with
/// another profile, so Desktop chrome can diverge without side effects.
final LayoutVisualTokens desktopDesktopTokens = LayoutVisualTokens(
  spacingUnit: DsDesktopDesktopTokens.spacingUnit,
  density: DsDesktopDesktopTokens.density,
  cardRadius: DsDesktopDesktopTokens.cardRadius,
  elevation: DsDesktopDesktopTokens.elevation,
  navigationExtent: DsDesktopDesktopTokens.navigationExtent,
  contentMaxWidth: DsDesktopDesktopTokens.contentMaxWidth,
  typographyScale: DsDesktopDesktopTokens.typographyScale,
  motionDuration: DsDesktopDesktopTokens.motionDuration,
  circularAvatars: DsDesktopDesktopTokens.circularAvatars,
);

/// Desktop-owned glass recipe for the pieces only Desktop paints: the window
/// veil, the floating dock, and chrome-control washes. The window pane cards
/// share the [LicoPaneGlass] recipe instead.
abstract final class DesktopDesktopGlass {
  /// Opaque window ground behind every Desktop surface; no blur on this layer.
  static Color veil(LayoutPalette colors) => colors.surfaceSunken;

  /// Hover wash on glass controls — overlay color flips with the mode.
  static Color hoverFill({required bool isDark}) => (isDark
      ? DsDesktopDesktopGlass.hoverFillDarkColor
      : DsDesktopDesktopGlass.hoverFillLightColor);

  /// Quiet resting fill for chrome controls on glass.
  static Color controlFill({required bool isDark}) => (isDark
      ? DsDesktopDesktopGlass.controlFillDarkColor
      : DsDesktopDesktopGlass.controlFillLightColor);

  /// The floating dock: denser than a pane card so it reads above the work
  /// area content it floats over.
  static Color dockFill(LayoutPalette colors) => colors.isDark
      ? DsDesktopDesktopGlass.dockFillDarkColor
      : DsDesktopDesktopGlass.dockFillLightColor;

  /// The dock's specular rim.
  static const Color dockRimHi = DsDesktopDesktopGlass.dockRimHi;
  static const Color dockRimLo = DsDesktopDesktopGlass.dockRimLo;
  static const Color dockRimHiLight = DsDesktopDesktopGlass.dockRimHiLight;
  static const Color dockRimLoLight = DsDesktopDesktopGlass.dockRimLoLight;

  static List<BoxShadow> dockShadows({required bool isDark}) => [
    BoxShadow(
      color: (isDark
          ? DsDesktopDesktopGlass.dockShadowsDarkColor
          : DsDesktopDesktopGlass.dockShadowsLightColor),
      blurRadius: isDark
          ? DsDesktopDesktopGlass.dockShadowsDarkBlurRadius2
          : DsDesktopDesktopGlass.dockShadowsLightBlurRadius2,
      offset: isDark ? const Offset(0, 8) : const Offset(0, 10),
    ),
    BoxShadow(
      color: (isDark
          ? DsDesktopDesktopGlass.dockShadowsDarkColor2
          : DsDesktopDesktopGlass.dockShadowsLightColor2),
      blurRadius: isDark
          ? DsDesktopDesktopGlass.dockShadowsDarkBlurRadius
          : DsDesktopDesktopGlass.dockShadowsLightBlurRadius,
      offset: const Offset(0, 1),
    ),
  ];

  /// Dock slot tiles.
  static Color dockTileHoverFill({required bool isDark}) => (isDark
      ? DsDesktopDesktopGlass.dockTileHoverFillDarkColor
      : DsDesktopDesktopGlass.dockTileHoverFillLightColor);
  static Color dockTileActiveFill({required bool isDark}) => (isDark
      ? DsDesktopDesktopGlass.dockTileActiveFillDarkColor
      : DsDesktopDesktopGlass.dockTileActiveFillLightColor);
  static Color dockTileActiveRim({required bool isDark}) => (isDark
      ? DsDesktopDesktopGlass.dockTileActiveRimDarkColor
      : DsDesktopDesktopGlass.dockTileActiveRimLightColor);

  /// Dock running dots and group dividers.
  static Color dockDotColor({required bool isDark}) => (isDark
      ? DsDesktopDesktopGlass.dockDotColorDarkColor
      : DsDesktopDesktopGlass.dockDotColorLightColor);
  static Color dockDividerColor({required bool isDark}) => (isDark
      ? DsDesktopDesktopGlass.dockDividerColorDarkColor
      : DsDesktopDesktopGlass.dockDividerColorLightColor);

  /// The hover label's fill and rim.
  static Color dockLabelFill({required bool isDark}) => isDark
      ? DsDesktopDesktopGlass.dockLabelFillDarkColor
      : DsDesktopDesktopGlass.dockLabelFillLightColor;
  static Color dockLabelRim({required bool isDark}) => (isDark
      ? DsDesktopDesktopGlass.dockLabelRimDarkColor
      : DsDesktopDesktopGlass.dockLabelRimLightColor);
}

/// Desktop-owned geometry: the work-area card on the left, the chat sidebar
/// card on the right, the shared title row, and the floating dock.
abstract final class DesktopDesktopMetrics {
  /// Gutter between the window edge and the two cards.
  static const double windowInset = DsDesktopDesktopMetrics.windowInset;

  /// Gutter between the work area and the chat sidebar.
  static const double paneGap = DsDesktopDesktopMetrics.paneGap;

  /// Corner radius of the two pane cards — concentric with the 24 pt native
  /// window corner: windowInset (10) + paneRadius (14).
  static const double paneRadius = DsDesktopDesktopMetrics.paneRadius;

  /// One title row across the window: the work-area title row and the
  /// sidebar header share this height.
  static const double titleRowExtent = DsDesktopDesktopMetrics.titleRowExtent;

  /// The app tile in the title row.
  static const double titleIconExtent = DsDesktopDesktopMetrics.titleIconExtent;

  /// Floating dock.
  static const double dockHeight = DsDesktopDesktopMetrics.dockHeight;
  static const double dockRadius = DsDesktopDesktopMetrics.dockRadius;
  static const double dockIconExtent = DsDesktopDesktopMetrics.dockIconExtent;
  static const double dockIconRadius = DsDesktopDesktopMetrics.dockIconRadius;
  static const double dockIconGlyphSize =
      DsDesktopDesktopMetrics.dockIconGlyphSize;
  static const double dockIconGap = DsDesktopDesktopMetrics.dockIconGap;
  static const double dockPaddingH = DsDesktopDesktopMetrics.dockPaddingH;
  static const double dockBottomInset = DsDesktopDesktopMetrics.dockBottomInset;
  static const double dockGroupDividerExtent =
      DsDesktopDesktopMetrics.dockGroupDividerExtent;
  static const double dockActiveDotDiameter =
      DsDesktopDesktopMetrics.dockActiveDotDiameter;
  static const double dockDropZoneExtent =
      DsDesktopDesktopMetrics.dockDropZoneExtent;
  static const double dockBadgeExtent = DsDesktopDesktopMetrics.dockBadgeExtent;

  /// Hover magnification by transform; the layout never changes.
  static const double dockHoverScale = DsDesktopDesktopMetrics.dockHoverScale;
  static const double dockNeighborScale =
      DsDesktopDesktopMetrics.dockNeighborScale;

  /// Bottom space the work-area content reserves so the dock never covers
  /// it.
  static const double dockReservedExtent = dockHeight + dockBottomInset * 2;

  /// Chat sidebar width bounds, and its collapsed rail.
  static const double sidebarDefaultExtent =
      DsDesktopDesktopMetrics.sidebarDefaultExtent;
  static const double sidebarMinExtent =
      DsDesktopDesktopMetrics.sidebarMinExtent;
  static const double sidebarMaxExtent =
      DsDesktopDesktopMetrics.sidebarMaxExtent;
  static const double sidebarRailExtent =
      DsDesktopDesktopMetrics.sidebarRailExtent;

  /// Width the work area keeps before the sidebar yields below its default.
  static const double workAreaMinExtent =
      DsDesktopDesktopMetrics.workAreaMinExtent;
}
