import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/appearance/appearance_visuals.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

// Shared Demo `.profile-card` primitives: gradient cover band, avatar ring,
// status pill, facts grid, capability chips and action pills. Agent Hub's
// detail card and the member profile popover both compose these.

/// The demo's `.pc-status` pill: a dot inside a subtle bordered capsule.
final class LicoProfileStatusPill extends StatelessWidget {
  const LicoProfileStatusPill({
    super.key,
    required this.label,
    required this.dotColor,
  });

  final String label;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Container(
      padding: DsLicoProfileStatusPill.padding,
      decoration: continuousHairlineDecoration(
        color: colors.surfaceLow,
        borderRadius: BorderRadius.circular(
          DsLicoProfileStatusPill.borderRadius,
        ),
        stroke: colors.line,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: DsLicoProfileStatusPill.dotWidth,
            height: DsLicoProfileStatusPill.dotHeight,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
          ),
          const SizedBox(width: DsLicoProfileStatusPill.labelGap),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: DsLicoProfileStatusPill.fontSize,
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The demo's `.pc-facts`: a two-column grid of small stat tiles.
final class LicoProfileFactGrid extends StatelessWidget {
  const LicoProfileFactGrid({
    super.key,
    required this.facts,
    this.firstValueKey,
  });

  final List<(String, String)> facts;

  /// Optional key applied to the first fact's value text so existing tests
  /// keep their `agent-hub-version-*` anchor.
  final Key? firstValueKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    // Larger text needs taller cells: the 2.7 base ratio assumes the default
    // scale, so divide by the user's text scale (clamped so cells stay sane).
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.7 / textScale,
      children: [
        for (final (index, fact) in facts.indexed)
          Container(
            padding: DsLicoProfileFactGrid.padding,
            decoration: continuousHairlineDecoration(
              color: colors.surfaceLow,
              borderRadius: BorderRadius.circular(
                DsLicoProfileFactGrid.borderRadius,
              ),
              stroke: colors.line,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  fact.$1,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DsLicoProfileFactGrid.labelFontSize,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(height: DsLicoProfileFactGrid.valueGap),
                Text(
                  fact.$2,
                  key: index == 0 ? firstValueKey : null,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DsLicoProfileFactGrid.valueFontSize,
                    fontWeight: DsLicoProfileFactGrid.valueFontWeight,
                    color: colors.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The demo's `.pc-caps span`: a brand-tinted capability chip.
final class LicoProfileCapChip extends StatelessWidget {
  const LicoProfileCapChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Container(
      padding: DsLicoProfileCapChip.padding,
      decoration: continuousHairlineDecoration(
        color: colors.brandSurface,
        borderRadius: BorderRadius.circular(DsLicoProfileCapChip.borderRadius),
        stroke: colors.brandBorder,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: DsLicoProfileCapChip.fontSize,
          color: colors.selectionInk,
        ),
      ),
    );
  }
}

enum LicoProfileActionKind { filled, quiet, danger }

/// One `.pc-actions .btn`: equal-width button — filled, quiet or
/// danger-outlined — matching the demo's action row. Light presets paint the
/// shared primary and secondary button colors; dark keeps glass capsules.
final class LicoProfileAction extends StatelessWidget {
  const LicoProfileAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.kind = LicoProfileActionKind.quiet,
    this.enabled = true,
    this.actionKey,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final LicoProfileActionKind kind;
  final bool enabled;

  /// Lands on the inner tap target so tests can find `InkWell` by key.
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final textTheme = Theme.of(context).textTheme;
    final isDark = colors.isDark;
    final filled = kind == LicoProfileActionKind.filled;
    if (filled && enabled && context.appearanceVisuals.raisedControls) {
      return FilledButton(
        key: actionKey,
        style: FilledButton.styleFrom(
          minimumSize: const Size(
            DsLicoProfileAction.raisedButtonMinWidth,
            DsLicoProfileAction.raisedButtonMinHeight,
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
        onPressed: onPressed,
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
    }
    final Color foreground;
    final Color background;
    final Color borderColor;
    if (!enabled) {
      foreground = colors.textDisabled;
      background = filled
          ? colors.surfaceLow.withValues(
              alpha: DsLicoProfileAction.disabledFillAlpha,
            )
          : Colors.transparent;
      borderColor = colors.line.withValues(
        alpha: DsLicoProfileAction.disabledBorderAlpha,
      );
    } else if (kind == LicoProfileActionKind.danger) {
      foreground = colors.error;
      background = Colors.transparent;
      borderColor = colors.error.withAlpha(
        DsLicoProfileAction.dangerFillAlphaByte,
      );
    } else if (filled) {
      foreground = isDark ? colors.text : colors.textOnPrimary;
      background = isDark
          ? Colors.white.withValues(alpha: DsLicoProfileAction.darkFillAlpha)
          : colors.primary;
      borderColor = isDark
          ? Colors.white.withValues(alpha: DsLicoProfileAction.darkBorderAlpha)
          : Colors.transparent;
    } else {
      foreground = colors.textSecondary;
      background = isDark ? colors.surfaceLow : colors.surface;
      borderColor = colors.line;
    }
    final borderRadius = BorderRadius.circular(
      isDark ? DsLicoProfileAction.darkButtonRadius : LicoRadius.floating,
    );
    final compact = isDark && kind == LicoProfileActionKind.quiet;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: actionKey,
        onTap: enabled ? onPressed : null,
        borderRadius: borderRadius,
        child: Ink(
          decoration: continuousHairlineDecoration(
            color: background,
            borderRadius: borderRadius,
            stroke: borderColor,
            strokeWidth: MessagingDesktopMetrics.hairline,
          ),
          child: ConstrainedBox(
            constraints: compact
                ? const BoxConstraints()
                : const BoxConstraints(
                    minHeight: DsLicoProfileAction.regularMinHeight,
                    minWidth: DsLicoProfileAction.regularMinWidth,
                  ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact
                    ? DsLicoProfileAction.compactHorizontal
                    : DsLicoProfileAction.regularHorizontal,
                vertical: compact
                    ? DsLicoProfileAction.compactVertical
                    : DsLicoProfileAction.regularVertical,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: DsLicoProfileAction.leadingIconSize,
                      color: foreground,
                    ),
                    const SizedBox(width: LicoContentSpacing.inline),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: compact
                          ? TextStyle(
                              fontSize: DsLicoProfileAction.compactFontSize,
                              fontWeight: DsLicoProfileAction.compactFontWeight,
                              color: foreground,
                            )
                          : textTheme.labelSmall?.copyWith(
                              fontSize: isDark
                                  ? DsLicoProfileAction.regularDarkFontSize
                                  : DsLicoProfileAction.regularLightFontSize,
                              height: DsLicoProfileAction.regularLineHeight,
                              fontWeight: DsLicoProfileAction.regularFontWeight,
                              color: foreground,
                            ),
                    ),
                  ),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: DsLicoProfileAction.trailingIconGap),
                    Icon(
                      trailingIcon,
                      size: DsLicoProfileAction.trailingIconSize,
                      color: colors.textMuted,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
