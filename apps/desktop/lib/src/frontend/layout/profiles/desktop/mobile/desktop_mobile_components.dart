import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/layout/layout_component_kit.dart';
import 'package:licoup/src/frontend/layout/profiles/desktop/mobile/desktop_mobile_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';

/// The complete styled component recipe for the Desktop mobile profile.
///
/// The class is stateless by design: domain state and profile-local state stay
/// in the parent ports and the profile-scoped state store respectively.
final class DesktopMobileComponentKit implements LayoutComponentKit {
  const DesktopMobileComponentKit();

  @override
  String get styleIdentity => desktopMobileStyleIdentity;

  @override
  Widget navigationItem(
    BuildContext context, {
    required Key key,
    required Widget icon,
    required String label,
    required bool selected,
    required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final baseLabelStyle = textTheme.labelLarge;
    final labelStyle = baseLabelStyle?.copyWith(
      color: selected ? colors.onPrimaryContainer : colors.onSurfaceVariant,
      fontSize:
          (baseLabelStyle.fontSize ?? 14) * desktopMobileTokens.typographyScale,
      fontWeight: selected
          ? DsDesktopMobileComponentKit
                .navigationItemLabelStyleSelectedFontWeight
          : DsDesktopMobileComponentKit
                .navigationItemLabelStyleUnselectedFontWeight,
    );
    final foreground = selected
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;

    return Semantics(
      key: key,
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected
            ? colors.primary.withValues(
                alpha: DsDesktopMobileComponentKit.navigationItemColorAlpha,
              )
            : Colors.transparent,
        shape: ContinuousRoundedBorder(
          borderRadius: BorderRadius.circular(
            desktopMobileTokens.cardRadius * 0.72,
          ),
          side: BorderSide(
            color: selected
                ? colors.primary.withValues(
                    alpha: DsDesktopMobileComponentKit
                        .navigationItemSideColorAlpha2,
                  )
                : colors.outlineVariant.withValues(
                    alpha: DsDesktopMobileComponentKit
                        .navigationItemSideColorAlpha,
                  ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          mouseCursor: SystemMouseCursors.click,
          focusColor: colors.primary.withValues(
            alpha: DsDesktopMobileComponentKit.navigationItemFocusColorAlpha,
          ),
          hoverColor: colors.primary.withValues(
            alpha: DsDesktopMobileComponentKit.navigationItemHoverColorAlpha,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: DsDesktopMobileComponentKit
                  .navigationItemConstraintsMinHeight,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: desktopMobileTokens.spacingUnit * 1.5,
                vertical: desktopMobileTokens.spacingUnit,
              ),
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    IconTheme(
                      data: IconThemeData(
                        color: foreground,
                        size:
                            DsDesktopMobileComponentKit.navigationItemIconSize,
                      ),
                      child: icon,
                    ),
                    SizedBox(width: desktopMobileTokens.spacingUnit),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: labelStyle,
                      ),
                    ),
                  ],
                ),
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
    final colors = Theme.of(context).colorScheme;
    return Material(
      key: key,
      color: emphasized
          ? colors.surfaceContainerLowest
          : colors.surfaceContainerLow,
      elevation: emphasized ? desktopMobileTokens.elevation : 0,
      shadowColor: colors.shadow.withValues(
        alpha: DsDesktopMobileComponentKit.panelShadowColorAlpha,
      ),
      shape: ContinuousRoundedBorder(
        borderRadius: BorderRadius.circular(desktopMobileTokens.cardRadius),
        side: BorderSide(
          color: emphasized
              ? colors.primary.withValues(
                  alpha: DsDesktopMobileComponentKit.panelSideColorAlpha2,
                )
              : colors.outlineVariant.withValues(
                  alpha: DsDesktopMobileComponentKit.panelSideColorAlpha,
                ),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(desktopMobileTokens.spacingUnit * 2),
        child: child,
      ),
    );
  }

  @override
  Widget card(
    BuildContext context, {
    required Key key,
    required Widget child,
    VoidCallback? onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    final content = Padding(
      padding: EdgeInsets.all(desktopMobileTokens.spacingUnit * 1.75),
      child: child,
    );

    return Semantics(
      key: key,
      button: onPressed != null,
      child: Material(
        color: colors.surfaceContainer,
        elevation: desktopMobileTokens.elevation,
        shadowColor: colors.shadow.withValues(
          alpha: DsDesktopMobileComponentKit.cardShadowColorAlpha,
        ),
        shape: ContinuousRoundedBorder(
          borderRadius: BorderRadius.circular(
            desktopMobileTokens.cardRadius * 0.84,
          ),
          side: BorderSide(
            color: colors.outlineVariant.withValues(
              alpha: DsDesktopMobileComponentKit.cardSideColorAlpha,
            ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: onPressed == null
            ? content
            : InkWell(
                onTap: onPressed,
                mouseCursor: SystemMouseCursors.click,
                focusColor: colors.primary.withValues(
                  alpha: DsDesktopMobileComponentKit.cardFocusColorAlpha,
                ),
                hoverColor: colors.primary.withValues(
                  alpha: DsDesktopMobileComponentKit.cardHoverColorAlpha,
                ),
                child: content,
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
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      key: key,
      container: true,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: continuousHairlineDecoration(
          color: colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(
            desktopMobileTokens.cardRadius * 0.64,
          ),
          stroke: colors.outlineVariant.withValues(
            alpha: DsDesktopMobileComponentKit.fieldFrameStrokeAlpha,
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight:
                DsDesktopMobileComponentKit.fieldFrameConstraintsMinHeight,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: desktopMobileTokens.spacingUnit * 1.5,
              vertical: desktopMobileTokens.spacingUnit,
            ),
            child: child,
          ),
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
    final colors = Theme.of(context).colorScheme;
    return Material(
      key: key,
      color: colors.surfaceContainerHigh,
      elevation: desktopMobileTokens.elevation * 3,
      shadowColor: colors.shadow.withValues(
        alpha: DsDesktopMobileComponentKit.dialogSurfaceShadowColorAlpha,
      ),
      shape: ContinuousRoundedBorder(
        borderRadius: BorderRadius.circular(desktopMobileTokens.cardRadius),
        side: BorderSide(
          color: colors.outlineVariant.withValues(
            alpha: DsDesktopMobileComponentKit.dialogSurfaceSideColorAlpha,
          ),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(desktopMobileTokens.spacingUnit * 2.5),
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
    final colors = Theme.of(context).colorScheme;
    final background = attention
        ? colors.tertiaryContainer
        : colors.secondaryContainer;
    final foreground = attention
        ? colors.onTertiaryContainer
        : colors.onSecondaryContainer;
    return Semantics(
      key: key,
      liveRegion: attention,
      container: true,
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: foreground,
          fontWeight: DsDesktopMobileComponentKit.statusSurfaceFontWeight,
        ),
        child: IconTheme.merge(
          data: IconThemeData(color: foreground),
          child: DecoratedBox(
            decoration: continuousHairlineDecoration(
              color: background,
              borderRadius: BorderRadius.circular(
                desktopMobileTokens.cardRadius * 0.64,
              ),
              stroke: foreground.withValues(
                alpha: DsDesktopMobileComponentKit.statusSurfaceStrokeAlpha,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: desktopMobileTokens.spacingUnit * 1.5,
                vertical: desktopMobileTokens.spacingUnit,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
