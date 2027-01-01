import 'dart:math' as math;

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/presentation/layout_environment.dart';
import 'package:licoup/src/frontend/layout/layout_visual_tokens.dart';

const String desktopMobileStyleIdentity = 'spacious-card-desktop';
const String desktopMobileRestorationPrefix = 'desktop.mobile';

final LayoutVisualTokens desktopMobileTokens = LayoutVisualTokens(
  spacingUnit: DsDesktopMobileTokens.spacingUnit,
  density: DsDesktopMobileTokens.density,
  cardRadius: DsDesktopMobileTokens.cardRadius,
  elevation: DsDesktopMobileTokens.elevation,
  navigationExtent: DsDesktopMobileTokens.navigationExtent,
  contentMaxWidth: DsDesktopMobileTokens.contentMaxWidth,
  typographyScale: DsDesktopMobileTokens.typographyScale,
  motionDuration: DsDesktopMobileTokens.motionDuration,
  circularAvatars: DsDesktopMobileTokens.circularAvatars,
);

/// Desktop-only measurements. Colors continue to come from the active
/// appearance theme so presentation identity and appearance stay orthogonal.
abstract final class DesktopMobileMetrics {
  static const double compactHorizontalPadding =
      DsDesktopMobileMetrics.compactHorizontalPadding;
  static const double mediumHorizontalPadding =
      DsDesktopMobileMetrics.mediumHorizontalPadding;
  static const double minimumContentHeight =
      DsDesktopMobileMetrics.minimumContentHeight;
  static const double mediumNavigationWidth =
      DsDesktopMobileMetrics.mediumNavigationWidth;
  static const double composerBreathingRoom =
      DsDesktopMobileMetrics.composerBreathingRoom;
  static const double compactStackGap = DsDesktopMobileMetrics.compactStackGap;
  static const double mediumStackGap = DsDesktopMobileMetrics.mediumStackGap;
  static const double maximumTextScale =
      DsDesktopMobileMetrics.maximumTextScale;

  static double interactiveExtent(LayoutEnvironment environment) {
    final base = environment.hasTouch ? 56.0 : 48.0;
    final keyboardAdjustment = environment.hasKeyboard ? 4.0 : 0.0;
    return math.max(
      desktopMobileTokens.navigationExtent,
      base + keyboardAdjustment,
    );
  }

  static double horizontalPadding(LayoutEnvironment environment) {
    final base = switch (environment.viewport) {
      LayoutViewportClass.compact => compactHorizontalPadding,
      LayoutViewportClass.medium => mediumHorizontalPadding,
      LayoutViewportClass.expanded => mediumHorizontalPadding,
    };
    final pointerAdjustment = environment.hasPointer ? 4.0 : 0.0;
    return base + pointerAdjustment;
  }

  static double composerClearance(LayoutEnvironment environment) =>
      math.max(environment.safeInsets.bottom, environment.keyboardInset) +
      composerBreathingRoom;

  static double boundedTextScale(LayoutEnvironment environment) =>
      environment.textScale.clamp(1.0, maximumTextScale).toDouble();

  static Duration motionDuration(LayoutEnvironment environment) =>
      environment.reducedMotion
      ? Duration.zero
      : desktopMobileTokens.motionDuration;
}
