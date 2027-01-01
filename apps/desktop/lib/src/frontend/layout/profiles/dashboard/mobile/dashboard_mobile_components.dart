import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/presentation/semantic_destination.dart';
import 'package:licoup/src/frontend/layout/layout_component_kit.dart';
import 'package:licoup/src/frontend/layout/layout_palette.dart';
import 'package:licoup/src/frontend/layout/profiles/dashboard/mobile/dashboard_mobile_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';

const LayoutComponentKit dashboardMobileComponents =
    DashboardMobileComponentKit();

final class DashboardMobileComponentKit implements LayoutComponentKit {
  const DashboardMobileComponentKit();

  @override
  String get styleIdentity => dashboardMobileStyleIdentity;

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
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Semantics(
      key: key,
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        waitDuration: DsDashboardMobileComponentKit.navigationItemWaitDuration,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(
              DashboardMobileMetrics.controlRadius,
            ),
            focusColor: colors.primary.withAlpha(
              DsDashboardMobileComponentKit.navigationItemFocusColorAlphaByte,
            ),
            hoverColor: colors.hoverOverlay,
            child: AnimatedContainer(
              duration: disableAnimations
                  ? Duration.zero
                  : DsDashboardMobileComponentKit
                        .navigationItemWithoutDisableAnimationsDuration,
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(
                minWidth: DashboardMobileMetrics.touchTargetExtent,
                minHeight: DashboardMobileMetrics.touchTargetExtent,
              ),
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary.withAlpha(
                        colors.isDark
                            ? DsDashboardMobileComponentKit
                                  .navigationItemColorDarkAlphaByte
                            : DsDashboardMobileComponentKit
                                  .navigationItemColorLightAlphaByte,
                      )
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(
                  DashboardMobileMetrics.controlRadius,
                ),
              ),
              padding: DsDashboardMobileComponentKit.navigationItemPadding,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 96;
                  final text = Text(
                    label,
                    maxLines: compact ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: compact ? TextAlign.center : TextAlign.start,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected ? colors.selectionInk : colors.textMuted,
                      fontWeight: selected
                          ? DsDashboardMobileComponentKit
                                .navigationItemTextSelectedFontWeight
                          : DsDashboardMobileComponentKit
                                .navigationItemTextUnselectedFontWeight,
                      fontSize: compact
                          ? DsDashboardMobileComponentKit
                                .navigationItemTextCompactFontSize
                          : DsDashboardMobileComponentKit
                                .navigationItemTextRegularFontSize,
                      height: DsDashboardMobileComponentKit
                          .navigationItemTextLineHeight,
                      letterSpacing: DsDashboardMobileComponentKit
                          .navigationItemTextLetterSpacing,
                    ),
                  );
                  if (compact) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconTheme(
                          data: IconThemeData(
                            size: DsDashboardMobileComponentKit
                                .navigationItemCompactIconSize,
                            color: selected
                                ? colors.selectionInk
                                : colors.textMuted,
                          ),
                          child: icon,
                        ),
                        const SizedBox(
                          height: DsDashboardMobileComponentKit
                              .navigationItemHeight,
                        ),
                        Flexible(child: text),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      IconTheme(
                        data: IconThemeData(
                          size: DsDashboardMobileComponentKit
                              .navigationItemIconSize,
                          color: selected
                              ? colors.selectionInk
                              : colors.textMuted,
                        ),
                        child: icon,
                      ),
                      const SizedBox(
                        width:
                            DsDashboardMobileComponentKit.navigationItemWidth,
                      ),
                      Expanded(child: text),
                    ],
                  );
                },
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
      decoration: BoxDecoration(
        color: emphasized ? colors.surfaceRaised : colors.surface,
        border: Border(
          left: BorderSide(
            color: emphasized ? colors.primary : colors.line,
            width: emphasized
                ? DsDashboardMobileComponentKit.panelBorderLeftEmphasizedWidth
                : DashboardMobileMetrics.hairline,
          ),
          top: BorderSide(
            color: colors.line,
            width: DsDashboardMobileComponentKit.panelBorderTopWidth,
          ),
          right: BorderSide(
            color: colors.line,
            width: DsDashboardMobileComponentKit.panelBorderRightWidth,
          ),
          bottom: BorderSide(
            color: colors.line,
            width: DsDashboardMobileComponentKit.panelBorderBottomWidth,
          ),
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
    final shape = ContinuousRoundedBorder(
      borderRadius: BorderRadius.circular(DashboardMobileMetrics.controlRadius),
      side: BorderSide(
        color: colors.line,
        width: DsDashboardMobileComponentKit.cardShapeSideWidth,
      ),
    );
    return Material(
      key: key,
      color: colors.surfaceLow,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onPressed == null
          ? child
          : Semantics(
              button: true,
              child: InkWell(
                onTap: onPressed,
                focusColor: colors.primary.withAlpha(
                  DsDashboardMobileComponentKit.cardFocusColorAlphaByte,
                ),
                hoverColor: colors.hoverOverlay,
                child: child,
              ),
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
    return Semantics(
      key: key,
      container: true,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: continuousHairlineDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(
            DashboardMobileMetrics.controlRadius,
          ),
          stroke: colors.line,
        ),
        child: Padding(
          padding: DsDashboardMobileComponentKit.fieldFramePadding,
          child: child,
        ),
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
    return Material(
      key: key,
      color: colors.surface,
      elevation: DsDashboardMobileComponentKit.dialogSurfaceElevation,
      shadowColor: Colors.black.withAlpha(
        DsDashboardMobileComponentKit.dialogSurfaceShadowColorAlphaByte,
      ),
      shape: ContinuousRoundedBorder(
        borderRadius: BorderRadius.circular(
          DashboardMobileMetrics.compactRadius,
        ),
        side: BorderSide(
          color: colors.line,
          width: DsDashboardMobileComponentKit.dialogSurfaceShapeSideWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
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
    return DecoratedBox(
      key: key,
      decoration: BoxDecoration(
        color: attention
            ? colors.warning.withAlpha(
                colors.isDark
                    ? DsDashboardMobileComponentKit
                          .statusSurfaceColorDarkAlphaByte
                    : DsDashboardMobileComponentKit
                          .statusSurfaceColorLightAlphaByte,
              )
            : colors.surfaceLow,
        border: Border(
          left: BorderSide(
            color: attention ? colors.warning : colors.selectionInk,
            width: DsDashboardMobileComponentKit.statusSurfaceBorderLeftWidth,
          ),
          bottom: BorderSide(
            color: colors.line,
            width: DsDashboardMobileComponentKit.statusSurfaceBorderBottomWidth,
          ),
        ),
      ),
      child: child,
    );
  }
}

IconData dashboardMobileDestinationIcon(ClientSection destination) {
  return switch (destination) {
    ClientSection.agents => Icons.chat_bubble_outline_rounded,
    ClientSection.devices => Icons.link_outlined,
    ClientSection.settings => Icons.tune_outlined,
    ClientSection.monitoring => Icons.monitor_heart_outlined,
    ClientSection.skillHub => Icons.extension_outlined,
    ClientSection.pluginManagement => Icons.extension_outlined,
    ClientSection.agentHub => Icons.auto_awesome_outlined,
    ClientSection.models => Icons.key_outlined,
  };
}
