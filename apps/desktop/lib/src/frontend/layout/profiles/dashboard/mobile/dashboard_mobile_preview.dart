import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/layout/layout_palette.dart';
import 'package:licoup/src/frontend/layout/profiles/dashboard/mobile/dashboard_mobile_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/contracts/presentation/layout_style.dart';

Widget buildDashboardMobilePreview(BuildContext context, LayoutStyleId? style) {
  return const DashboardMobilePreview();
}

/// A deterministic, non-interactive thumbnail of the Dashboard mobile
/// surface: a destination rail, a header band, and grouped participant
/// message rows above a composer strip.
final class DashboardMobilePreview extends StatelessWidget {
  const DashboardMobilePreview({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.layoutPalette;
    return Semantics(
      key: const Key('dashboard-mobile-preview'),
      container: true,
      image: true,
      label: dashboardMobileStyleIdentity,
      child: RepaintBoundary(
        child: AspectRatio(
          aspectRatio: 1.68,
          child: DecoratedBox(
            decoration: continuousHairlineDecoration(
              color: colors.background,
              borderRadius: BorderRadius.circular(
                DashboardMobileMetrics.compactRadius,
              ),
              stroke: colors.line,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                DashboardMobileMetrics.compactRadius - 1,
              ),
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 260;
                    return Row(
                      children: [
                        _DashboardPreviewRail(compact: compact),
                        Expanded(
                          child: _DashboardPreviewConversation(
                            compact: compact,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _DashboardPreviewRail extends StatelessWidget {
  const _DashboardPreviewRail({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.layoutPalette;
    return SizedBox(
      width: compact
          ? DsDashboardPreviewRail.compactWidth2
          : DsDashboardPreviewRail.regularWidth2,
      child: DecoratedBox(
        decoration: BoxDecoration(color: colors.surface),
        child: CustomPaint(
          foregroundPainter: ContinuousEdgeHairlinePainter(
            color: colors.line,
            edge: AxisDirection.right,
          ),
          child: Column(
            children: [
              SizedBox(
                height: compact
                    ? DsDashboardPreviewRail.compactHeight2
                    : DsDashboardPreviewRail.regularHeight2,
              ),
              for (var index = 0; index < 4; index++) ...[
                Container(
                  width: compact
                      ? DsDashboardPreviewRail.compactWidth
                      : DsDashboardPreviewRail.regularWidth,
                  height: compact
                      ? DsDashboardPreviewRail.compactHeight
                      : DsDashboardPreviewRail.regularHeight,
                  decoration: BoxDecoration(
                    color: index == 0
                        ? colors.primary.withAlpha(
                            colors.isDark
                                ? DsDashboardPreviewRail.colorDarkAlphaByte
                                : DsDashboardPreviewRail.colorLightAlphaByte,
                          )
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(
                      DsDashboardPreviewRail.borderRadius,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: DsDashboardPreviewRail.width,
                    height: DsDashboardPreviewRail.height2,
                    decoration: BoxDecoration(
                      color: index == 0
                          ? colors.selectionInk
                          : colors.textMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(height: DsDashboardPreviewRail.height),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

final class _DashboardPreviewConversation extends StatelessWidget {
  const _DashboardPreviewConversation({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.layoutPalette;
    return Column(
      children: [
        SizedBox(
          height: compact
              ? DsDashboardPreviewConversation.compactHeight6
              : DsDashboardPreviewConversation.regularHeight6,
          child: DecoratedBox(
            decoration: BoxDecoration(color: colors.surface),
            child: CustomPaint(
              foregroundPainter: ContinuousEdgeHairlinePainter(
                color: colors.line,
                edge: AxisDirection.down,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact
                      ? DsDashboardPreviewConversation.compactHorizontal
                      : DsDashboardPreviewConversation.regularHorizontal,
                ),
                child: Row(
                  children: [
                    Container(
                      width: compact
                          ? DsDashboardPreviewConversation.compactWidth5
                          : DsDashboardPreviewConversation.regularWidth5,
                      height: compact
                          ? DsDashboardPreviewConversation.compactHeight5
                          : DsDashboardPreviewConversation.regularHeight5,
                      decoration: BoxDecoration(
                        color: colors.primary.withAlpha(
                          colors.isDark
                              ? DsDashboardPreviewConversation
                                    .colorDarkAlphaByte2
                              : DsDashboardPreviewConversation
                                    .colorLightAlphaByte2,
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(
                      width: DsDashboardPreviewConversation.width2,
                    ),
                    Container(
                      width: compact
                          ? DsDashboardPreviewConversation.compactWidth4
                          : DsDashboardPreviewConversation.regularWidth4,
                      height: DsDashboardPreviewConversation.height6,
                      color: colors.text.withAlpha(
                        DsDashboardPreviewConversation.colorAlphaByte5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              compact
                  ? DsDashboardPreviewConversation.compactPadding3
                  : DsDashboardPreviewConversation.regularPadding3,
              compact
                  ? DsDashboardPreviewConversation.compactPadding2
                  : DsDashboardPreviewConversation.regularPadding2,
              compact
                  ? DsDashboardPreviewConversation.compactPadding
                  : DsDashboardPreviewConversation.regularPadding,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var group = 0; group < 2; group++) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: compact
                            ? DsDashboardPreviewConversation.compactWidth3
                            : DsDashboardPreviewConversation.regularWidth3,
                        height: compact
                            ? DsDashboardPreviewConversation.compactHeight4
                            : DsDashboardPreviewConversation.regularHeight4,
                        decoration: BoxDecoration(
                          color: group == 1
                              ? colors.primary.withAlpha(
                                  colors.isDark
                                      ? DsDashboardPreviewConversation
                                            .colorDarkAlphaByte
                                      : DsDashboardPreviewConversation
                                            .colorLightAlphaByte,
                                )
                              : colors.line.withAlpha(
                                  DsDashboardPreviewConversation
                                      .colorAlphaByte4,
                                ),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(
                        width: DsDashboardPreviewConversation.width,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: compact
                                  ? DsDashboardPreviewConversation.compactWidth2
                                  : DsDashboardPreviewConversation
                                        .regularWidth2,
                              height: DsDashboardPreviewConversation.height5,
                              color: colors.text.withAlpha(
                                DsDashboardPreviewConversation.colorAlphaByte3,
                              ),
                            ),
                            const SizedBox(
                              height: DsDashboardPreviewConversation.height4,
                            ),
                            Container(
                              width: double.infinity,
                              height: DsDashboardPreviewConversation.height3,
                              color: colors.textMuted.withAlpha(
                                DsDashboardPreviewConversation.colorAlphaByte2,
                              ),
                            ),
                            const SizedBox(
                              height: DsDashboardPreviewConversation.height2,
                            ),
                            FractionallySizedBox(
                              widthFactor: 0.7,
                              child: Container(
                                height: DsDashboardPreviewConversation.height,
                                color: colors.textMuted.withAlpha(
                                  DsDashboardPreviewConversation.colorAlphaByte,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: compact
                        ? DsDashboardPreviewConversation.compactHeight3
                        : DsDashboardPreviewConversation.regularHeight3,
                  ),
                ],
                const Spacer(),
                Container(
                  height: compact
                      ? DsDashboardPreviewConversation.compactHeight2
                      : DsDashboardPreviewConversation.regularHeight2,
                  decoration: continuousHairlineDecoration(
                    color: colors.surface,
                    stroke: colors.line,
                    borderRadius: BorderRadius.circular(
                      DashboardMobileMetrics.controlRadius,
                    ),
                  ),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      margin: DsDashboardPreviewConversation.margin,
                      width: compact
                          ? DsDashboardPreviewConversation.compactWidth
                          : DsDashboardPreviewConversation.regularWidth,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(
                          DsDashboardPreviewConversation.borderRadius,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: compact
                      ? DsDashboardPreviewConversation.compactHeight
                      : DsDashboardPreviewConversation.regularHeight,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
