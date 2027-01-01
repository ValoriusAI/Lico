import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/layout/layout_component_kit.dart';
import 'package:licoup/src/frontend/layout/layout_palette.dart';
import 'package:licoup/src/frontend/layout/layout_visual_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';

const LayoutComponentKit dashboardDesktopComponentKit =
    DashboardDesktopComponentKit();

/// Dashboard-owned control recipes: quiet tonal fills, moderate radii, and
/// the brand accent reserved for state — the channel-chat counterpart of the
/// Native kit.
final class DashboardDesktopComponentKit implements LayoutComponentKit {
  const DashboardDesktopComponentKit();

  @override
  String get styleIdentity => 'dashboard-channel-chat';

  @override
  Widget navigationItem(
    BuildContext context, {
    required Key key,
    required Widget icon,
    required String label,
    required bool selected,
    required VoidCallback onPressed,
  }) {
    final colors = context.layoutPalette;
    final tokens = context.layoutVisualTokens;
    final reducedMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final duration = reducedMotion ? Duration.zero : tokens.motionDuration;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        waitDuration: DsDashboardDesktopComponentKit.navigationItemWaitDuration,
        child: Material(
          key: key,
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            mouseCursor: SystemMouseCursors.click,
            borderRadius: BorderRadius.circular(
              DsDashboardDesktopComponentKit.navigationItemBorderRadius2,
            ),
            focusColor: colors.primary.withValues(
              alpha:
                  DsDashboardDesktopComponentKit.navigationItemFocusColorAlpha,
            ),
            hoverColor: colors.text.withValues(
              alpha:
                  DsDashboardDesktopComponentKit.navigationItemHoverColorAlpha,
            ),
            highlightColor: colors.primary.withValues(
              alpha: DsDashboardDesktopComponentKit
                  .navigationItemHighlightColorAlpha,
            ),
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(
                minHeight: DsDashboardDesktopComponentKit
                    .navigationItemConstraintsMinHeight,
              ),
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary.withValues(
                        alpha: colors.isDark
                            ? DsDashboardDesktopComponentKit
                                  .navigationItemColorDarkAlpha
                            : DsDashboardDesktopComponentKit
                                  .navigationItemColorLightAlpha,
                      )
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(
                  DsDashboardDesktopComponentKit.navigationItemBorderRadius,
                ),
              ),
              padding: EdgeInsetsDirectional.only(
                start: tokens.spacingUnit * 1.5,
                end: tokens.spacingUnit,
              ),
              child: Row(
                children: [
                  IconTheme(
                    data: IconThemeData(
                      size:
                          DsDashboardDesktopComponentKit.navigationItemIconSize,
                      color: selected ? colors.selectionInk : colors.textMuted,
                    ),
                    child: icon,
                  ),
                  SizedBox(width: tokens.spacingUnit * 1.25),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: selected ? colors.text : colors.textMuted,
                        fontSize: 12 * tokens.typographyScale,
                        fontWeight: selected
                            ? DsDashboardDesktopComponentKit
                                  .navigationItemSelectedFontWeight
                            : DsDashboardDesktopComponentKit
                                  .navigationItemUnselectedFontWeight,
                        letterSpacing: DsDashboardDesktopComponentKit
                            .navigationItemLetterSpacing,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget panel(
    BuildContext context, {
    required Key key,
    required Widget child,
    bool emphasized = false,
  }) {
    final colors = context.layoutPalette;
    return DecoratedBox(
      key: key,
      decoration: continuousHairlineDecoration(
        color: emphasized ? colors.surfaceRaised : colors.surface,
        borderRadius: BorderRadius.zero,
        stroke: colors.line.withAlpha(
          DsDashboardDesktopComponentKit.panelStrokeAlphaByte,
        ),
      ),
      child: child,
    );
  }

  @override
  Widget card(
    BuildContext context, {
    required Key key,
    required Widget child,
    VoidCallback? onPressed,
  }) {
    final colors = context.layoutPalette;
    final tokens = context.layoutVisualTokens;
    final body = Padding(
      padding: EdgeInsets.all(tokens.spacingUnit * 1.5),
      child: child,
    );
    return Material(
      key: key,
      color: colors.surfaceLow,
      elevation: tokens.elevation,
      shape: ContinuousRoundedBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: BorderSide(
          color: colors.line.withAlpha(
            DsDashboardDesktopComponentKit.cardShapeSideColorAlphaByte,
          ),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: onPressed == null
          ? body
          : InkWell(
              onTap: onPressed,
              mouseCursor: SystemMouseCursors.click,
              child: body,
            ),
    );
  }

  @override
  Widget fieldFrame(
    BuildContext context, {
    required Key key,
    required Widget child,
    String? semanticLabel,
  }) {
    final colors = context.layoutPalette;
    final tokens = context.layoutVisualTokens;
    return Semantics(
      label: semanticLabel,
      textField: semanticLabel != null,
      child: Container(
        key: key,
        constraints: BoxConstraints(
          minHeight: math.max(
            32,
            32 * MediaQuery.textScalerOf(context).scale(1),
          ),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spacingUnit * 1.25,
          vertical: tokens.spacingUnit * 0.5,
        ),
        decoration: continuousHairlineDecoration(
          color: colors.background,
          stroke: colors.line.withAlpha(
            DsDashboardDesktopComponentKit.fieldFrameStrokeAlphaByte,
          ),
          borderRadius: BorderRadius.circular(tokens.cardRadius),
        ),
        child: child,
      ),
    );
  }

  @override
  Widget dialogSurface(
    BuildContext context, {
    required Key key,
    required Widget child,
  }) {
    final colors = context.layoutPalette;
    final tokens = context.layoutVisualTokens;
    return ConstrainedBox(
      key: key,
      constraints: const BoxConstraints(
        maxWidth:
            DsDashboardDesktopComponentKit.dialogSurfaceConstraintsMaxWidth,
      ),
      child: Material(
        color: colors.surface,
        elevation: tokens.elevation,
        shape: ContinuousRoundedBorder(
          borderRadius: BorderRadius.circular(tokens.cardRadius + 2),
          side: BorderSide(
            color: colors.line.withAlpha(
              DsDashboardDesktopComponentKit
                  .dialogSurfaceShapeSideColorAlphaByte,
            ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }

  @override
  Widget statusSurface(
    BuildContext context, {
    required Key key,
    required Widget child,
    required bool attention,
  }) {
    final colors = context.layoutPalette;
    final tokens = context.layoutVisualTokens;
    final accent = attention ? colors.warning : colors.selectionInk;
    return Container(
      key: key,
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spacingUnit * 1.5,
        vertical: tokens.spacingUnit,
      ),
      decoration: BoxDecoration(
        color: attention ? colors.brandSurface : colors.surfaceLow,
        border: Border(
          left: BorderSide(
            color: accent,
            width: DsDashboardDesktopComponentKit.statusSurfaceBorderLeftWidth,
          ),
          top: BorderSide(
            color: colors.line.withAlpha(
              DsDashboardDesktopComponentKit
                  .statusSurfaceBorderTopColorAlphaByte,
            ),
          ),
          right: BorderSide(
            color: colors.line.withAlpha(
              DsDashboardDesktopComponentKit
                  .statusSurfaceBorderRightColorAlphaByte,
            ),
          ),
          bottom: BorderSide(
            color: colors.line.withAlpha(
              DsDashboardDesktopComponentKit
                  .statusSurfaceBorderBottomColorAlphaByte,
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}
