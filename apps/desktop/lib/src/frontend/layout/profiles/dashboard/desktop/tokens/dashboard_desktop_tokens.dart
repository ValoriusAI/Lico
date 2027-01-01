import 'package:flutter/painting.dart' show EdgeInsets;

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/layout/layout_visual_tokens.dart';

export 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart'
    show MessagingDesktopMetrics;

/// Geometry for the Dashboard desktop presentation: a transparent shell on
/// the clear window veil, one rounded main content card holding the
/// navigation sidebar (traffic lights at its top-left), and (in Agents) a
/// floating conversation-list card on a shared chat canvas.
final LayoutVisualTokens dashboardDesktopTokens = LayoutVisualTokens(
  spacingUnit: DsDashboardDesktopTokens.spacingUnit,
  density: DsDashboardDesktopTokens.density,
  cardRadius: DsDashboardDesktopTokens.cardRadius,
  elevation: DsDashboardDesktopTokens.elevation,
  navigationExtent: DsDashboardDesktopTokens.navigationExtent,
  contentMaxWidth: DsDashboardDesktopTokens.contentMaxWidth,
  typographyScale: DsDashboardDesktopTokens.typographyScale,
  motionDuration: DsDashboardDesktopTokens.motionDuration,
  circularAvatars: DsDashboardDesktopTokens.circularAvatars,
);

/// Geometry of Dashboard's plain style: a slim navigation rail, a list
/// column and the flat detail surface side by side over the window's
/// translucent ground, separated by hairlines. The rail's top strip and the
/// list column's first row share
/// [MessagingDesktopMetrics.sidebarTopRowExtent] so both sit centred on the
/// native traffic-light cluster.
abstract final class DashboardPlainMetrics {
  static const double railExtent = DsDashboardPlainMetrics.railExtent;

  static const double railAvatarRing = DsDashboardPlainMetrics.railAvatarRing;
  static const double railAvatarGap = DsDashboardPlainMetrics.railAvatarGap;
  static const double railButtonExtent =
      DsDashboardPlainMetrics.railButtonExtent;
  static const double railButtonRadius =
      DsDashboardPlainMetrics.railButtonRadius;
  static const double railIconExtent = DsDashboardPlainMetrics.railIconExtent;
  static const double railButtonGap = DsDashboardPlainMetrics.railButtonGap;
  static const double railBottomInset = DsDashboardPlainMetrics.railBottomInset;
  static const double railBadgeExtent = DsDashboardPlainMetrics.railBadgeExtent;
  static const double railBadgeInset = DsDashboardPlainMetrics.railBadgeInset;

  /// Default width of the list column before the user drags it.
  static const double listColumnExtent =
      DsDashboardPlainMetrics.listColumnExtent;

  /// Horizontal/vertical insets of a single main view (22 vertical, 26
  /// horizontal like the reference design).
  static const EdgeInsets mainViewPadding =
      DsDashboardPlainMetrics.mainViewPadding;

  static const double profileAvatarExtent =
      DsDashboardPlainMetrics.profileAvatarExtent;
  static const double profileMaxWidth = DsDashboardPlainMetrics.profileMaxWidth;
}

/// The plain style's sidebar glass: on a translucent host the rail and the
