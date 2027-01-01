import 'package:flutter/widgets.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/presentation/layout_environment.dart';
import 'package:licoup/src/frontend/layout/layout_visual_tokens.dart';

const dashboardMobileStyleIdentity = 'dashboard-channel-chat';
const dashboardMobileRestorationPrefix = 'dashboard.mobile';

final LayoutVisualTokens dashboardMobileVisualTokens = LayoutVisualTokens(
  spacingUnit: DsDashboardMobileTokens.spacingUnit,
  density: DsDashboardMobileTokens.density,
  cardRadius: DsDashboardMobileTokens.cardRadius,
  elevation: DsDashboardMobileTokens.elevation,
  navigationExtent: DsDashboardMobileTokens.navigationExtent,
  contentMaxWidth: DsDashboardMobileTokens.contentMaxWidth,
  typographyScale: DsDashboardMobileTokens.typographyScale,
  motionDuration: DsDashboardMobileTokens.motionDuration,
  circularAvatars: DsDashboardMobileTokens.circularAvatars,
);

/// Non-color measurements for the Dashboard mobile presentation.
abstract final class DashboardMobileMetrics {
  static const double compactHeaderMinExtent =
      DsDashboardMobileMetrics.compactHeaderMinExtent;
  static const double compactHeaderMaxExtent =
      DsDashboardMobileMetrics.compactHeaderMaxExtent;
  static const double compactHeaderTextScaleCeiling =
      DsDashboardMobileMetrics.compactHeaderTextScaleCeiling;
  static const double compactHeaderEyebrowFontSize =
      DsDashboardMobileMetrics.compactHeaderEyebrowFontSize;
  static const double compactHeaderTitleFontSize =
      DsDashboardMobileMetrics.compactHeaderTitleFontSize;
  static const double compactHeaderTitleHeight =
      DsDashboardMobileMetrics.compactHeaderTitleHeight;
  static const double compactHeaderLineGap =
      DsDashboardMobileMetrics.compactHeaderLineGap;
  static const double mediumRailExtent =
      DsDashboardMobileMetrics.mediumRailExtent;
  static const double compactDrawerMaxWidth =
      DsDashboardMobileMetrics.compactDrawerMaxWidth;
  static const double compactDrawerWidthFactor =
      DsDashboardMobileMetrics.compactDrawerWidthFactor;
  static const double touchTargetExtent =
      DsDashboardMobileMetrics.touchTargetExtent;
  static const double pointerTargetExtent =
      DsDashboardMobileMetrics.pointerTargetExtent;
  static const double hairline = DsDashboardMobileMetrics.hairline;
  static const double compactRadius = DsDashboardMobileMetrics.compactRadius;
  static const double controlRadius = DsDashboardMobileMetrics.controlRadius;
  static const double contentEdge = DsDashboardMobileMetrics.contentEdge;
  static const double denseGap = DsDashboardMobileMetrics.denseGap;

  static double compactHeaderExtentFor(double textScale) {
    if (!textScale.isFinite || textScale <= 0) {
      throw const FormatException('dashboard_mobile_text_scale_invalid');
    }
    final effectiveScale = textScale > compactHeaderTextScaleCeiling
        ? compactHeaderTextScaleCeiling
        : textScale;
    final eyebrowExtent = (compactHeaderEyebrowFontSize * effectiveScale)
        .ceilToDouble();
    final titleExtent =
        (compactHeaderTitleFontSize * compactHeaderTitleHeight * effectiveScale)
            .ceilToDouble();
    final requiredExtent = eyebrowExtent + compactHeaderLineGap + titleExtent;
    return requiredExtent
        .clamp(compactHeaderMinExtent, compactHeaderMaxExtent)
        .toDouble();
  }

  static double targetExtent(LayoutEnvironment environment) {
    return environment.hasTouch ? touchTargetExtent : pointerTargetExtent;
  }

  static EdgeInsets safeContentInsets(LayoutEnvironment environment) {
    final safe = environment.safeInsets;
    return EdgeInsets.fromLTRB(
      safe.left,
      safe.top,
      safe.right,
      keyboardClearance(environment),
    );
  }

  static double keyboardClearance(LayoutEnvironment environment) {
    return environment.keyboardInset > environment.safeInsets.bottom
        ? environment.keyboardInset
        : environment.safeInsets.bottom;
  }

  static Duration motion(LayoutEnvironment environment) {
    return environment.reducedMotion
        ? Duration.zero
        : dashboardMobileVisualTokens.motionDuration;
  }
}
