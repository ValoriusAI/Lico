import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/acativa_renderer_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_avatar.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_approval_card.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/lico_status_dot.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';

@immutable
final class _SeatActivityItem {
  const _SeatActivityItem({
    required this.id,
    required this.agentId,
    required this.label,
    required this.modelLabel,
    required this.summary,
    required this.startedAtUnixMs,
    required this.waiting,
    this.target,
  });

  final String id;
  final String agentId;
  final String label;
  final String modelLabel;
  final String summary;
  final int startedAtUnixMs;
  final bool waiting;
  final TargetCandidate? target;
}

/// Echoes live in-flight behavior of active room seats (such as the room
/// Assistant or direct member turns that do not already render a standalone
/// `dynamic-room.workcard`) right above the Prism composer dock.
///
/// Isolated behind its own [ConsumerWidget] and [RepaintBoundary] so progress
/// updates and the 1-second elapsed clock never rebuild the chat transcript.
final class PrismRoomLiveActivity extends ConsumerWidget {
  const PrismRoomLiveActivity({
    super.key,
    required this.conversation,
    required this.canonical,
    required this.turns,
    required this.participantTargets,
    required this.assistantActive,
    this.assistantModel = '',
    this.assistantReasoningEffort = '',
  });

  final ClientConversation conversation;
  final CanonicalConversationProjection canonical;
  final PersistentTurnProjection turns;
  final List<TargetCandidate> participantTargets;
  final bool assistantActive;
  final String assistantModel;
  final String assistantReasoningEffort;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = LicoStrings.of(context);
    final runsById = ref.watch(
      prismRoomRunsProvider(conversation.id).select((s) => s.runsById),
    );
    final items = _resolveActiveSeats(strings, runsById);
    if (items.isEmpty) return const SizedBox.shrink();

    return RepaintBoundary(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: LicoApprovalCard.maxWidth + LicoContentSpacing.item * 2,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LicoContentSpacing.item,
            0,
            LicoContentSpacing.item,
            8,
          ),
          child: Column(
            key: const Key('prism-room-live-activity'),
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                _PrismLiveSeatCard(
                  key: ValueKey<String>('prism-live-seat-${items[i].id}'),
                  item: items[i],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<_SeatActivityItem> _resolveActiveSeats(
    LicoStrings strings,
    Map<String, PrismLiveRun> runsById,
  ) {
    final targetsByAgent = <String, TargetCandidate>{
      for (final target in participantTargets) target.target: target,
    };
    final membershipsById = <String, ClientConversationMembership>{
      for (final m in conversation.activeAgentMemberships) m.id: m,
    };
    // Agents that already have an open `workcard` in the timeline render their
    // own full `DynamicRoomWorkcard`; skip them here to avoid visual duplication.
    final workcardAgents = <String>{
      for (final run in runsById.values)
        if (run.isActive && run.posture == 'workcard' && run.agentId.isNotEmpty)
          run.agentId,
    };
    final coveredSeats = <String>{};
    final coveredAgents = <String>{...workcardAgents};
    final items = <_SeatActivityItem>[];

    String formatModel(
      TargetCandidate? target,
      String rawModel,
      String effort,
    ) {
      if (rawModel.trim().isEmpty) return '';
      final pretty = prettyPrintPersistedModelAndEffort(
        target: target,
        rawModel: rawModel,
        rawEffort: effort,
        formatEffort: strings.reasoningEffortOptionLabel,
      );
      return [
        if (pretty.modelLabel.isNotEmpty) pretty.modelLabel,
        if (pretty.effortLabel.isNotEmpty) pretty.effortLabel,
      ].join(' ');
    }

    String resolveLabel(
      ClientConversationMembership? membership,
      TargetCandidate? target,
      String fallbackAgent,
    ) {
      final display = membership?.principal.displayName.trim() ?? '';
      if (target != null) {
        return agentProductDisplayName(target.target) ??
            (display.isNotEmpty
                ? display
                : agentConversationTargetDisplayName(target));
      }
      return agentProductDisplayName(fallbackAgent) ??
          (display.isNotEmpty ? display : fallbackAgent);
    }

    // 1. Authoritative host live seat runs (`posture == 'seat'`).
    for (final run in runsById.values) {
      if (!run.isActive || run.posture != 'seat') continue;
      if (coveredAgents.contains(run.agentId)) continue;
      final membership = membershipsById[run.seatId];
      final agentId = run.agentId.isNotEmpty
          ? run.agentId
          : (membership?.principal.agentId.trim() ?? '');
      if (agentId.isEmpty || coveredAgents.contains(agentId)) continue;
      final target = targetsByAgent[agentId];
      final isAssistant =
          membership != null &&
          membership.id == conversation.assistantMembershipId;
      final rawModel = run.model.isNotEmpty
          ? run.model
          : (isAssistant ? assistantModel : '');
      final rawEffort = run.reasoningEffort.isNotEmpty
          ? run.reasoningEffort
          : (isAssistant ? assistantReasoningEffort : '');
      final summary = run.lastProgressSummary.trim().isNotEmpty
          ? run.lastProgressSummary.trim()
          : run.latestCommentary.trim().isNotEmpty
          ? run.latestCommentary.trim()
          : strings.dynamicRoomWorking;
      items.add(
        _SeatActivityItem(
          id: membership?.id ?? agentId,
          agentId: agentId,
          label: resolveLabel(membership, target, agentId),
          modelLabel: formatModel(target, rawModel, rawEffort),
          summary: summary,
          startedAtUnixMs: run.createdAtUnixMs,
          waiting: run.isWaitingApproval,
          target: target,
        ),
      );
      if (membership != null) coveredSeats.add(membership.id);
      coveredAgents.add(agentId);
    }

    // 2. Local in-flight PersistentTurns before/alongside host runs snapshot.
    if (turns.conversationId == conversation.id) {
      for (final turn in turns.memberships) {
        if (turn.phase != PersistentTurnPhase.running &&
            turn.phase != PersistentTurnPhase.waiting) {
          continue;
        }
        if (coveredSeats.contains(turn.membershipId)) continue;
        final membership = membershipsById[turn.membershipId];
        final agentId = membership?.principal.agentId.trim().isNotEmpty == true
            ? membership!.principal.agentId.trim()
            : turn.participantAgentId.trim();
        if (agentId.isEmpty || coveredAgents.contains(agentId)) continue;
        if (canonical.dynamicRoomHistory.isActive(agentId)) continue;
        final target = targetsByAgent[agentId];
        final isAssistant =
            turn.membershipId == conversation.assistantMembershipId;
        items.add(
          _SeatActivityItem(
            id: turn.membershipId.isNotEmpty ? turn.membershipId : agentId,
            agentId: agentId,
            label: resolveLabel(
              membership,
              target,
              turn.agentLabel.isNotEmpty ? turn.agentLabel : agentId,
            ),
            modelLabel: isAssistant
                ? formatModel(target, assistantModel, assistantReasoningEffort)
                : '',
            summary: _summarizeTurnMessages(turn, strings),
            startedAtUnixMs: 0,
            waiting: turn.phase == PersistentTurnPhase.waiting,
            target: target,
          ),
        );
        if (turn.membershipId.isNotEmpty) coveredSeats.add(turn.membershipId);
        coveredAgents.add(agentId);
      }
    }

    // 3. Unfinalized room events or immediate 0ms post/decision dispatch state.
    for (final ev in canonical.canonicalEvents.reversed) {
      if (ev.finalized || ev.kind != ConversationEventKind.message) continue;
      final membership = membershipsById[ev.authorMembershipId];
      if (membership == null) continue;
      final agentId = membership.principal.agentId.trim();
      if (agentId.isEmpty ||
          coveredSeats.contains(membership.id) ||
          coveredAgents.contains(agentId)) {
        continue;
      }
      final target = targetsByAgent[agentId];
      items.add(
        _SeatActivityItem(
          id: membership.id,
          agentId: agentId,
          label: resolveLabel(membership, target, agentId),
          modelLabel: formatModel(
            target,
            ev.runtimeModel,
            ev.runtimeReasoningEffort,
          ),
          summary: strings.isChinese
              ? '正在思考与处理...'
              : strings.dynamicRoomWorking,
          startedAtUnixMs: ev.createdAtUnixMs,
          waiting: false,
          target: target,
        ),
      );
      coveredSeats.add(membership.id);
      coveredAgents.add(agentId);
    }

    final assistant = conversation.assistantMembership;
    if (items.isEmpty &&
        assistant != null &&
        assistantActive &&
        (canonical.sending || canonical.dispatchPending)) {
      final agentId = assistant.principal.agentId.trim();
      if (agentId.isNotEmpty && !coveredAgents.contains(agentId)) {
        final target = targetsByAgent[agentId];
        items.add(
          _SeatActivityItem(
            id: assistant.id,
            agentId: agentId,
            label: resolveLabel(assistant, target, agentId),
            modelLabel: formatModel(
              target,
              assistantModel,
              assistantReasoningEffort,
            ),
            summary: strings.isChinese
                ? '已收到消息，正在启动...'
                : strings.dynamicRoomWorking,
            startedAtUnixMs: 0,
            waiting: false,
            target: target,
          ),
        );
      }
    }

    return items;
  }

  String _summarizeTurnMessages(
    MembershipTurnProjection turn,
    LicoStrings strings,
  ) {
    if (turn.phase == PersistentTurnPhase.waiting) {
      return strings.memberStatusNeedsApproval;
    }
    for (final msg in turn.messages.reversed) {
      if (msg.cardType == 'tool-call' && msg.cardTitle.trim().isNotEmpty) {
        return strings.isChinese
            ? '调用 ${msg.cardTitle.trim()}'
            : msg.cardTitle.trim();
      }
      if (!msg.waitingForReply &&
          msg.role == 'assistant' &&
          msg.text.trim().isNotEmpty) {
        return strings.isChinese ? '正在生成回复...' : strings.dynamicRoomWorking;
      }
    }
    return strings.isChinese ? '正在思考与处理...' : strings.dynamicRoomWorking;
  }
}

final class _PrismLiveSeatCard extends StatelessWidget {
  const _PrismLiveSeatCard({super.key, required this.item});

  final _SeatActivityItem item;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final statusColor = item.waiting ? colors.warning : colors.success;
    final statusText = item.waiting
        ? strings.memberStatusNeedsApproval
        : strings.memberStatusWorking;
    final borderRadius = BorderRadius.circular(LicoRadius.floating);

    return DecoratedBox(
      decoration: continuousHairlineDecoration(
        color: colors.surfaceRaised.withValues(
          alpha: colors.isDark ? 0.90 : 0.96,
        ),
        borderRadius: borderRadius,
        stroke: statusColor.withValues(alpha: colors.isDark ? 0.36 : 0.28),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (item.target != null)
                  MessagingAgentAvatar(
                    target: item.target!,
                    size: 20,
                    iconSize: 13,
                  )
                else
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: colors.selectionInk,
                  ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (item.modelLabel.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : colors.surfaceRaised,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item.modelLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                LicoStatusDot(color: statusColor, size: 6, pulsing: true),
                const SizedBox(width: 5),
                Text(
                  statusText,
                  maxLines: 1,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (item.startedAtUnixMs > 0) ...[
                  const SizedBox(width: 6),
                  _LiveSeatElapsedClock(startedAtUnixMs: item.startedAtUnixMs),
                ],
              ],
            ),
            if (item.summary.isNotEmpty) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 28),
                child: AnimatedSwitcher(
                  duration: context.motion(LicoMotion.micro),
                  switchInCurve: Curves.easeOutCubic,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previousChildren, ?currentChild],
                  ),
                  child: Text(
                    item.summary,
                    key: ValueKey<String>(item.summary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final class _LiveSeatElapsedClock extends StatefulWidget {
  const _LiveSeatElapsedClock({required this.startedAtUnixMs});

  final int startedAtUnixMs;

  @override
  State<_LiveSeatElapsedClock> createState() => _LiveSeatElapsedClockState();
}

final class _LiveSeatElapsedClockState extends State<_LiveSeatElapsedClock> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _arm();
  }

  @override
  void didUpdateWidget(covariant _LiveSeatElapsedClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.startedAtUnixMs != widget.startedAtUnixMs) {
      _arm();
    }
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    if (widget.startedAtUnixMs <= 0 || !context.allowsAmbientMotion) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final elapsedSec = ((nowMs - widget.startedAtUnixMs) ~/ 1000).clamp(
      0,
      86400,
    );
    final label = elapsedSec < 60
        ? '${elapsedSec}s'
        : '${elapsedSec ~/ 60}m ${(elapsedSec % 60).toString().padLeft(2, '0')}s';
    return RepaintBoundary(
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          color: context.licoColors.textMuted,
          fontSize: 11,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
