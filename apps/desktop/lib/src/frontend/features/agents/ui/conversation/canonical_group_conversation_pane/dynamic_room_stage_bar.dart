import 'package:material_ui/material_ui.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_avatar.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_icon_button.dart';
import 'package:licoup/src/frontend/shared/ui/lico_status_dot.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';

import 'projection.dart';

final class DynamicRoomStageBar extends StatelessWidget {
  const DynamicRoomStageBar({
    super.key,
    required this.stage,
    this.onToggleOverview,
    this.onTapRecentCast,
  });

  final DynamicRoomStageProjection stage;
  final VoidCallback? onToggleOverview;
  final VoidCallback? onTapRecentCast;

  @override
  Widget build(BuildContext context) {
    final activeTargets = stage.activeTargets;
    final recentCastCount = stage.recentCastCount;
    if (!stage.hasExternalSpecialists) {
      return const SizedBox.shrink();
    }
    final strings = LicoStrings.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 155 || activeTargets.length > 1;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          primary: false,
          child: Row(
            key: const Key('dynamic-room-stage-bar'),
            mainAxisSize: MainAxisSize.min,
            children: [
              if (stage.parallelCount > 0)
                TextButton(
                  key: const Key('prism-parallel-count'),
                  onPressed: onToggleOverview,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(
                      0,
                      DsDynamicRoomStageBar.parallelButtonMinHeight,
                    ),
                    padding: DsDynamicRoomStageBar.parallelButtonPadding,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: context.licoColors.selectionInk,
                  ),
                  child: Text(
                    strings.prismParallelCount(stage.parallelCount),
                    style: const TextStyle(
                      fontSize: DsDynamicRoomStageBar.parallelCountFontSize,
                      fontWeight: DsDynamicRoomStageBar.parallelCountFontWeight,
                    ),
                  ),
                ),
              for (var index = 0; index < activeTargets.length; index++)
                Padding(
                  padding: EdgeInsets.only(
                    right:
                        index < activeTargets.length - 1 || recentCastCount > 0
                        ? DsDynamicRoomStageBar.followingSeatRightInset
                        : 0,
                  ),
                  child: _DynamicRoomActiveSeatPill(
                    key: Key(
                      'dynamic-room-active-seat-${activeTargets[index].target}',
                    ),
                    target: activeTargets[index],
                    compact: compact || recentCastCount > 0,
                    onTap: onToggleOverview,
                    parallel:
                        stage.parallelByAgent[activeTargets[index].target] ??
                        stage.parallelByAgent[activeTargets[index].id],
                    waiting:
                        stage.turnPhases[activeTargets[index].target] ==
                        PersistentTurnPhase.waiting,
                  ),
                ),
              if (recentCastCount > 0)
                LicoIconButton(
                  key: const Key('dynamic-room-recent-cast'),
                  tooltip: strings.dynamicRoomRecentCast(recentCastCount),
                  onPressed: onTapRecentCast,
                  size: LicoIconButtonSize.compact,
                  icon: const Icon(Icons.history_rounded),
                ),
            ],
          ),
        );
      },
    );
  }
}

final class _DynamicRoomActiveSeatPill extends StatelessWidget {
  const _DynamicRoomActiveSeatPill({
    super.key,
    required this.target,
    required this.waiting,
    required this.compact,
    required this.parallel,
    required this.onTap,
  });

  final TargetCandidate target;
  final bool waiting;
  final bool compact;
  final ({int count, int waiting})? parallel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final queued = parallel?.waiting ?? (waiting ? 1 : 0);
    final running = (parallel?.count ?? 1) > queued;
    final dotColor = !running ? colors.warning : colors.selectionInk;
    final name = agentConversationTargetDisplayName(target);
    final strings = LicoStrings.of(context);
    final status = parallel == null
        ? (waiting ? strings.waiting : strings.dynamicRoomWorking)
        : [
            if (running)
              '${strings.dynamicRoomWorking} ${parallel!.count - queued}',
            if (queued > 0) '${strings.waiting} $queued',
          ].join(' · ');
    return Tooltip(
      message: '$name · $status',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(
          DsDynamicRoomActiveSeatPill.inkRadius,
        ),
        child: Container(
          decoration: continuousHairlineDecoration(
            color: dotColor.withValues(
              alpha: DsDynamicRoomActiveSeatPill.backgroundAlpha,
            ),
            stroke: dotColor.withValues(
              alpha: DsDynamicRoomActiveSeatPill.strokeAlpha,
            ),
            borderRadius: BorderRadius.circular(
              DsDynamicRoomActiveSeatPill.surfaceRadius,
            ),
          ),
          padding: DsDynamicRoomActiveSeatPill.padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MessagingAgentAvatar(
                target: target,
                size: DsDynamicRoomActiveSeatPill.messagingAgentAvatarSize,
                iconSize: DsDynamicRoomActiveSeatPill.avatarIconSize,
              ),
              const SizedBox(width: DsDynamicRoomActiveSeatPill.identityGap),
              if (!compact || parallel != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: DsDynamicRoomActiveSeatPill.labelMaxWidth,
                  ),
                  child: Text(
                    parallel == null
                        ? '$name · $status'
                        : '$name ×${parallel!.count}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: DsDynamicRoomActiveSeatPill.labelFontSize,
                      fontWeight: DsDynamicRoomActiveSeatPill.labelFontWeight,
                    ),
                  ),
                ),
              if (!compact || parallel != null)
                const SizedBox(width: DsDynamicRoomActiveSeatPill.runningGap),
              if (running)
                LicoStatusDot(color: colors.selectionInk, pulsing: true),
              if (queued > 0) ...[
                if (running)
                  const SizedBox(width: DsDynamicRoomActiveSeatPill.warningGap),
                LicoStatusDot(color: colors.warning, pulsing: true),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
