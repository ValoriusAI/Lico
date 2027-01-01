import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/layout/profiles/desktop/mobile/desktop_mobile_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/contracts/presentation/layout_style.dart';

const String desktopMobilePreviewSemanticLabel = 'layout.profile.desktop.label';

/// Metadata-only preview: the shapes describe the Desktop composition but
/// never consume live feature state, user content, or backend data.
Widget buildDesktopMobilePreview(BuildContext context, LayoutStyleId? style) {
  final colors = Theme.of(context).colorScheme;
  return Semantics(
    key: const ValueKey<String>('desktop-mobile-preview'),
    container: true,
    image: true,
    label: desktopMobilePreviewSemanticLabel,
    child: ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: 10 / 13,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            desktopMobileTokens.cardRadius * 0.72,
          ),
          child: DecoratedBox(
            decoration: continuousHairlineDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(
                desktopMobileTokens.cardRadius * 0.72,
              ),
              stroke: colors.outlineVariant.withValues(
                alpha:
                    DsDesktopMobilePreview.buildDesktopMobilePreviewStrokeAlpha,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.all(desktopMobileTokens.spacingUnit * 1.25),
              child: Column(
                children: [
                  _PreviewNavigation(colors: colors),
                  SizedBox(height: desktopMobileTokens.spacingUnit * 1.25),
                  Expanded(child: _PreviewCardStack(colors: colors)),
                  SizedBox(height: desktopMobileTokens.spacingUnit),
                  _PreviewComposer(colors: colors),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

final class _PreviewNavigation extends StatelessWidget {
  const _PreviewNavigation({required this.colors});

  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey<String>('desktop-mobile-preview-navigation'),
    decoration: BoxDecoration(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(desktopMobileTokens.cardRadius),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: desktopMobileTokens.spacingUnit * 1.25,
        vertical: desktopMobileTokens.spacingUnit,
      ),
      child: Row(
        children: [
          _PreviewDot(color: colors.primary),
          SizedBox(width: desktopMobileTokens.spacingUnit),
          Expanded(
            child: _PreviewLine(
              color: colors.onPrimaryContainer.withValues(
                alpha: DsPreviewNavigation.colorAlpha,
              ),
              height: DsPreviewNavigation.previewLineHeight,
            ),
          ),
          SizedBox(width: desktopMobileTokens.spacingUnit * 1.5),
          Icon(
            Icons.expand_more_rounded,
            size: DsPreviewNavigation.size,
            color: colors.onPrimaryContainer,
          ),
        ],
      ),
    ),
  );
}

final class _PreviewCardStack extends StatelessWidget {
  const _PreviewCardStack({required this.colors});

  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => Stack(
    key: const ValueKey<String>('desktop-mobile-preview-card-stack'),
    fit: StackFit.expand,
    children: [
      Positioned(
        left: desktopMobileTokens.spacingUnit * 2,
        right: 0,
        top: desktopMobileTokens.spacingUnit * 1.5,
        bottom: 0,
        child: _PreviewCard(
          color: colors.secondaryContainer.withValues(
            alpha: DsPreviewCardStack.colorAlpha,
          ),
          outline: colors.secondary.withValues(
            alpha: DsPreviewCardStack.outlineAlpha3,
          ),
        ),
      ),
      Positioned(
        left: desktopMobileTokens.spacingUnit,
        right: desktopMobileTokens.spacingUnit,
        top: desktopMobileTokens.spacingUnit * 0.75,
        bottom: desktopMobileTokens.spacingUnit * 0.75,
        child: _PreviewCard(
          color: colors.surfaceContainer,
          outline: colors.outlineVariant.withValues(
            alpha: DsPreviewCardStack.outlineAlpha2,
          ),
        ),
      ),
      Positioned.fill(
        right: desktopMobileTokens.spacingUnit * 2,
        bottom: desktopMobileTokens.spacingUnit * 1.5,
        child: _PreviewCard(
          color: colors.surfaceContainerLowest,
          outline: colors.primary.withValues(
            alpha: DsPreviewCardStack.outlineAlpha,
          ),
          foreground: colors.onSurfaceVariant,
        ),
      ),
    ],
  );
}

final class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.color,
    required this.outline,
    this.foreground,
  });

  final Color color;
  final Color outline;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final lineColor =
        foreground?.withValues(alpha: DsPreviewCard.lineColorAlpha) ?? outline;
    return DecoratedBox(
      decoration: continuousHairlineDecoration(
        color: color,
        borderRadius: BorderRadius.circular(desktopMobileTokens.cardRadius),
        stroke: outline,
      ),
      child: Padding(
        padding: EdgeInsets.all(desktopMobileTokens.spacingUnit * 1.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PreviewLine(
              color: lineColor,
              height: DsPreviewCard.previewLineHeight3,
              widthFactor: 0.48,
            ),
            SizedBox(height: desktopMobileTokens.spacingUnit * 1.25),
            _PreviewLine(
              color: lineColor,
              height: DsPreviewCard.previewLineHeight2,
            ),
            SizedBox(height: desktopMobileTokens.spacingUnit * 0.75),
            _PreviewLine(
              color: lineColor,
              height: DsPreviewCard.previewLineHeight,
              widthFactor: 0.72,
            ),
          ],
        ),
      ),
    );
  }
}

final class _PreviewComposer extends StatelessWidget {
  const _PreviewComposer({required this.colors});

  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey<String>('desktop-mobile-preview-composer'),
    decoration: continuousHairlineDecoration(
      color: colors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(desktopMobileTokens.cardRadius),
      stroke: colors.outlineVariant.withValues(
        alpha: DsPreviewComposer.strokeAlpha,
      ),
    ),
    child: Padding(
      padding: EdgeInsets.all(desktopMobileTokens.spacingUnit),
      child: Row(
        children: [
          Expanded(
            child: _PreviewLine(
              color: colors.onSurfaceVariant.withValues(
                alpha: DsPreviewComposer.colorAlpha,
              ),
              height: DsPreviewComposer.previewLineHeight,
            ),
          ),
          SizedBox(width: desktopMobileTokens.spacingUnit),
          _PreviewDot(color: colors.primary),
        ],
      ),
    ),
  );
}

final class _PreviewLine extends StatelessWidget {
  const _PreviewLine({
    required this.color,
    required this.height,
    this.widthFactor = DsPreviewLine.widthFactor,
  });

  final Color color;
  final double height;
  final double widthFactor;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: widthFactor,
    alignment: Alignment.centerLeft,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height),
      ),
      child: SizedBox(height: height),
    ),
  );
}

final class _PreviewDot extends StatelessWidget {
  const _PreviewDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: const SizedBox.square(dimension: DsPreviewDot.dimension),
  );
}
