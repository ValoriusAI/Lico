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
          ? DsDashboardPreviewRail.compactRailWidth
          : DsDashboardPreviewRail.regularRailWidth,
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
                    ? DsDashboardPreviewRail.compactTopGap
                    : DsDashboardPreviewRail.regularTopGap,
              ),
              for (var index = 0; index < 4; index++) ...[
                Container(
                  width: compact
                      ? DsDashboardPreviewRail.compactTileWidth
                      : DsDashboardPreviewRail.regularTileWidth,
                  height: compact
                      ? DsDashboardPreviewRail.compactTileHeight
                      : DsDashboardPreviewRail.regularTileHeight,
                  decoration: BoxDecoration(
                    color: index == 0
                        ? colors.primary.withAlpha(
                            colors.isDark
                                ? DsDashboardPreviewRail
                                      .darkSelectedTileAlphaByte
                                : DsDashboardPreviewRail
                                      .lightSelectedTileAlphaByte,
                          )
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(
                      DsDashboardPreviewRail.tileRadius,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: DsDashboardPreviewRail.markWidth,
                    height: DsDashboardPreviewRail.markHeight,
                    decoration: BoxDecoration(
                      color: index == 0
                          ? colors.selectionInk
                          : colors.textMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(height: DsDashboardPreviewRail.tileGap),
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
              ? DsDashboardPreviewConversation.compactHeaderHeight
              : DsDashboardPreviewConversation.regularHeaderHeight,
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
                      ? DsDashboardPreviewConversation
                            .compactHeaderHorizontalInset
                      : DsDashboardPreviewConversation
                            .regularHeaderHorizontalInset,
                ),
                child: Row(
                  children: [
                    Container(
                      width: compact
                          ? DsDashboardPreviewConversation
                                .compactHeaderAvatarWidth
                          : DsDashboardPreviewConversation
                                .regularHeaderAvatarWidth,
                      height: compact
                          ? DsDashboardPreviewConversation
                                .compactHeaderAvatarHeight
                          : DsDashboardPreviewConversation
                                .regularHeaderAvatarHeight,
                      decoration: BoxDecoration(
                        color: colors.primary.withAlpha(
                          colors.isDark
                              ? DsDashboardPreviewConversation
                                    .headerAvatarDarkAlphaByte
                              : DsDashboardPreviewConversation
                                    .headerAvatarLightAlphaByte,
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(
                      width: DsDashboardPreviewConversation.headerAvatarGap,
                    ),
                    Container(
                      width: compact
                          ? DsDashboardPreviewConversation.compactTitleWidth
                          : DsDashboardPreviewConversation.regularTitleWidth,
                      height: DsDashboardPreviewConversation.titleHeight,
                      color: colors.text.withAlpha(
                        DsDashboardPreviewConversation.titleAlphaByte,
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
                  ? DsDashboardPreviewConversation.compactLeftInset
                  : DsDashboardPreviewConversation.regularLeftInset,
              compact
                  ? DsDashboardPreviewConversation.compactTopInset
                  : DsDashboardPreviewConversation.regularTopInset,
              compact
                  ? DsDashboardPreviewConversation.compactRightInset
                  : DsDashboardPreviewConversation.regularRightInset,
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
                            ? DsDashboardPreviewConversation.compactAvatarWidth
                            : DsDashboardPreviewConversation.regularAvatarWidth,
                        height: compact
                            ? DsDashboardPreviewConversation.compactAvatarHeight
                            : DsDashboardPreviewConversation
                                  .regularAvatarHeight,
                        decoration: BoxDecoration(
                          color: group == 1
                              ? colors.primary.withAlpha(
                                  colors.isDark
                                      ? DsDashboardPreviewConversation
                                            .selectedAvatarDarkAlphaByte
                                      : DsDashboardPreviewConversation
                                            .selectedAvatarLightAlphaByte,
                                )
                              : colors.line.withAlpha(
                                  DsDashboardPreviewConversation
                                      .neutralAvatarAlphaByte,
                                ),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(
                        width: DsDashboardPreviewConversation.avatarGap,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: compact
                                  ? DsDashboardPreviewConversation
                                        .compactSenderWidth
                                  : DsDashboardPreviewConversation
                                        .regularSenderWidth,
                              height:
                                  DsDashboardPreviewConversation.senderHeight,
                              color: colors.text.withAlpha(
                                DsDashboardPreviewConversation.senderAlphaByte,
                              ),
                            ),
                            const SizedBox(
                              height:
                                  DsDashboardPreviewConversation.messageBodyGap,
                            ),
                            Container(
                              width: double.infinity,
                              height: DsDashboardPreviewConversation
                                  .messageBodyHeight,
                              color: colors.textMuted.withAlpha(
                                DsDashboardPreviewConversation
                                    .messageBodyAlphaByte,
                              ),
                            ),
                            const SizedBox(
                              height:
                                  DsDashboardPreviewConversation.messageTailGap,
                            ),
                            FractionallySizedBox(
                              widthFactor: 0.7,
                              child: Container(
                                height: DsDashboardPreviewConversation
                                    .messageTailHeight,
                                color: colors.textMuted.withAlpha(
                                  DsDashboardPreviewConversation
                                      .messageTailAlphaByte,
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
                        ? DsDashboardPreviewConversation.compactGroupGap
                        : DsDashboardPreviewConversation.regularGroupGap,
                  ),
                ],
                const Spacer(),
                Container(
                  height: compact
                      ? DsDashboardPreviewConversation.compactComposerHeight
                      : DsDashboardPreviewConversation.regularComposerHeight,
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
                      margin: DsDashboardPreviewConversation.sendMarkMargin,
                      width: compact
                          ? DsDashboardPreviewConversation.compactSendWidth
                          : DsDashboardPreviewConversation.regularSendWidth,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(
                          DsDashboardPreviewConversation.composerRadius,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: compact
                      ? DsDashboardPreviewConversation.compactBottomGap
                      : DsDashboardPreviewConversation.regularBottomGap,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
