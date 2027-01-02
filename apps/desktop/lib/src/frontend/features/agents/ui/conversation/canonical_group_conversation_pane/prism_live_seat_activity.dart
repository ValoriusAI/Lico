import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/contracts/persistent_turn_diagnostic.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/acativa_renderer_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_avatar.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_prompt_bubble.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/lico_status_dot.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';

import 'dynamic_room_workcard.dart';

/// Deduplicates and normalizes chronological step summaries for live seat cards
/// and the shared third-column Assistant banner.
List<String> prismAppendUniqueSteps(
  Iterable<String> candidates, {
  int maxItems = 8,
}) {
  final out = <String>[];
  for (final raw in candidates) {
    final step = redactConversationPaths(raw.trim()).replaceAll('\n', ' ');
    if (step.isEmpty) continue;
    if (out.isNotEmpty && out.last == step) continue;
    if (out.length >= maxItems) out.removeAt(0);
    out.add(step);
  }
  return List<String>.unmodifiable(out);
}

/// Extracts humanized rolling step summaries from an in-flight local
/// [MembershipTurnProjection].
List<String> prismTurnLiveSteps(
  MembershipTurnProjection turn,
  LicoStrings strings, {
  int maxItems = 8,
}) {
  if (turn.phase == PersistentTurnPhase.waiting) {
    return [strings.memberStatusNeedsApproval];
  }
  final rawSteps = <String>[];
  for (final msg in turn.messages) {
    if (msg.cardType == 'reasoning') {
      final text = msg.text.trim();
      rawSteps.add(
        text.isNotEmpty && text != 'reasoning' && text != 'activity'
            ? _prismTruncateLiveStep(text)
            : strings.dynamicRoomLiveThinking,
      );
    } else if (msg.cardType == 'tool-call') {
      final title = msg.cardTitle.trim().isNotEmpty
          ? msg.cardTitle.trim()
          : msg.text.trim();
      rawSteps.add(
        title.isNotEmpty
            ? prismHumanizeProgressText(title, strings, rawKind: 'tool')
            : strings.toolCall,
      );
    } else if (!msg.waitingForReply &&
        msg.role == 'assistant' &&
        msg.text.trim().isNotEmpty) {
      rawSteps.add(_prismTruncateLiveStep(msg.text.trim()));
    }
  }
  final unique = prismAppendUniqueSteps(rawSteps, maxItems: maxItems);
  if (unique.isNotEmpty) return unique;
  return [strings.dynamicRoomLiveThinking];
}

/// Extracts humanized rolling step summaries from an unfinalized canonical
/// conversation message event.
List<String> prismUnfinalizedEventLiveSteps(
  ClientConversationEvent ev,
  LicoStrings strings, {
  int maxItems = 8,
}) {
  final rawSteps = <String>[];
  for (final part in ev.parts) {
    switch (part.kind) {
      case ConversationEventPartKind.metadata:
        try {
          final decoded = jsonDecode(part.content);
          if (decoded is Map) {
            final stage = (decoded['lifecycle'] ?? '').toString().trim();
            if (stage == 'responding') {
              rawSteps.add(strings.dynamicRoomLiveResponding);
            } else if (stage == 'processing') {
              rawSteps.add(strings.dynamicRoomLiveThinking);
            } else if (stage == 'accepted' || stage == 'submitted') {
              rawSteps.add(
                strings.isChinese ? '已接收消息，正在启动…' : strings.dynamicRoomWorking,
              );
            }
          }
        } on Object {
          // Ignore non-JSON metadata.
        }
      case ConversationEventPartKind.reasoning:
        final text = part.content.trim();
        rawSteps.add(
          text.isNotEmpty && text != 'reasoning' && text != 'activity'
              ? _prismTruncateLiveStep(text)
              : strings.dynamicRoomLiveThinking,
        );
      case ConversationEventPartKind.toolCall:
        rawSteps.add(
          prismHumanizeProgressText(part.content, strings, rawKind: 'tool'),
        );
      case ConversationEventPartKind.text:
        if (part.content.trim().isNotEmpty) {
          rawSteps.add(_prismTruncateLiveStep(part.content.trim()));
        }
      default:
        break;
    }
  }
  final unique = prismAppendUniqueSteps(rawSteps, maxItems: maxItems);
  if (unique.isNotEmpty) return unique;
  return [strings.dynamicRoomLiveThinking];
}

String _prismTruncateLiveStep(String text) {
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.length <= 92) return clean;
  return '${clean.substring(0, 92)}…';
}

@immutable
final class _SeatActivityItem {
  const _SeatActivityItem({
    required this.id,
    required this.agentId,
    required this.label,
    required this.modelLabel,
    required this.summary,
    required this.steps,
    required this.startedAtUnixMs,
    required this.waiting,
    this.target,
  });

  final String id;
  final String agentId;
  final String label;
  final String modelLabel;
  final String summary;

  /// Chronological rolling steps (oldest first, latest last).
  final List<String> steps;
  final int startedAtUnixMs;
  final bool waiting;
  final TargetCandidate? target;
}

/// Echoes live in-flight behavior of active room seats (such as the room
/// Assistant or direct member turns that do not already render a standalone
/// `dynamic-room.workcard`) right above the Prism composer dock.
///
/// Renders a calm rolling-subtitle ticker by default to reassure the user of
/// live progress without cluttering the conversation, with a one-click step
/// trail disclosure when the user actively wants to inspect recent actions.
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
          maxWidth: LicoPromptBubble.maxWidth + LicoContentSpacing.item * 2,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LicoContentSpacing.item,
            0,
            LicoContentSpacing.item,
            DsPrismRoomLiveActivity.padding,
          ),
          child: Column(
            key: const Key('prism-room-live-activity'),
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  const SizedBox(height: DsPrismRoomLiveActivity.seatGap),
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

  static List<String> _appendUniqueSteps(
    Iterable<String> candidates, {
    int maxItems = 8,
  }) => prismAppendUniqueSteps(candidates, maxItems: maxItems);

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
        if (pretty.modelLabel.isNotEmpty &&
            pretty.effortLabel.isNotEmpty &&
            pretty.modelLabel.toLowerCase().contains(
              '(${pretty.effortLabel.toLowerCase()})',
            ))
          pretty.modelLabel
        else ...[
          if (pretty.modelLabel.isNotEmpty) pretty.modelLabel,
          if (pretty.effortLabel.isNotEmpty) pretty.effortLabel,
        ],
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
      final humanizedProgress = prismLiveProgressSummary(run, strings);
      final latestCommentary = strings.localizeRuntimeProgressText(
        redactConversationPaths(run.latestCommentary.trim()),
      );
      final summary = humanizedProgress.isNotEmpty
          ? humanizedProgress
          : latestCommentary.isNotEmpty
          ? latestCommentary
          : strings.dynamicRoomWorking;
      final steps = _appendUniqueSteps([
        for (final entry in run.commentaryLog)
          prismHumanizeProgressText(entry, strings, runId: run.runId),
        if (latestCommentary.isNotEmpty) latestCommentary,
        summary,
      ]);
      items.add(
        _SeatActivityItem(
          id: membership?.id ?? agentId,
          agentId: agentId,
          label: resolveLabel(membership, target, agentId),
          modelLabel: formatModel(target, rawModel, rawEffort),
          summary: steps.isNotEmpty ? steps.last : summary,
          steps: steps.isNotEmpty ? steps : [summary],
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
        final steps = _extractTurnSteps(turn, strings);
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
            summary: steps.last,
            steps: steps,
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
      final steps = _extractUnfinalizedEventSteps(ev, strings);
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
          summary: steps.last,
          steps: steps,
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
        final initial = strings.isChinese
            ? '已收到消息，正在启动…'
            : strings.dynamicRoomWorking;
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
            summary: initial,
            steps: [initial],
            startedAtUnixMs: 0,
            waiting: false,
            target: target,
          ),
        );
      }
    }

    return items;
  }

  List<String> _extractTurnSteps(
    MembershipTurnProjection turn,
    LicoStrings strings,
  ) => prismTurnLiveSteps(turn, strings);

  List<String> _extractUnfinalizedEventSteps(
    ClientConversationEvent ev,
    LicoStrings strings,
  ) => prismUnfinalizedEventLiveSteps(ev, strings);
}

final class _PrismLiveSeatCard extends StatefulWidget {
  const _PrismLiveSeatCard({super.key, required this.item});

  final _SeatActivityItem item;

  @override
  State<_PrismLiveSeatCard> createState() => _PrismLiveSeatCardState();
}

final class _PrismLiveSeatCardState extends State<_PrismLiveSeatCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final statusColor = item.waiting ? colors.warning : colors.success;
    final statusText = item.waiting
        ? strings.memberStatusNeedsApproval
        : strings.memberStatusWorking;
    final steps = item.steps;
    final currentStep = steps.isNotEmpty ? steps.last : item.summary;
    final previousStep = steps.length >= 2 ? steps[steps.length - 2] : null;
    final canExpand = steps.length > 1;

    return LicoPromptBubble(
      leading: item.target != null
          ? MessagingAgentAvatar(
              target: item.target!,
              size: DsPrismLiveSeatCard.agentAvatarSize,
              iconSize: DsPrismLiveSeatCard.avatarIconSize,
            )
          : const Icon(
              Icons.auto_awesome_rounded,
              size: DsPrismLiveSeatCard.fallbackIconSize,
            ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: DsPrismLiveSeatCard.participantFontSize,
                    fontWeight: DsPrismLiveSeatCard.participantFontWeight,
                  ),
                ),
              ),
              if (item.modelLabel.isNotEmpty) ...[
                const SizedBox(width: DsPrismLiveSeatCard.modelGap),
                Flexible(
                  child: Container(
                    padding: DsPrismLiveSeatCard.modelPadding,
                    decoration: BoxDecoration(
                      color: colors.isDark
                          ? Colors.white.withValues(
                              alpha: DsPrismLiveSeatCard.darkModelAlpha,
                            )
                          : colors.surfaceRaised,
                      borderRadius: BorderRadius.circular(
                        DsPrismLiveSeatCard.modelRadius,
                      ),
                    ),
                    child: Text(
                      item.modelLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: DsPrismLiveSeatCard.modelFontSize,
                        fontWeight: DsPrismLiveSeatCard.modelFontWeight,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: DsPrismLiveSeatCard.statusDotGap),
              LicoStatusDot(
                color: statusColor,
                size: DsPrismLiveSeatCard.statusDotSize,
                pulsing: true,
              ),
              const SizedBox(width: DsPrismLiveSeatCard.statusTextGap),
              Text(
                statusText,
                maxLines: 1,
                style: TextStyle(
                  color: statusColor,
                  fontSize: DsPrismLiveSeatCard.statusFontSize,
                  fontWeight: DsPrismLiveSeatCard.statusFontWeight,
                ),
              ),
              if (item.startedAtUnixMs > 0) ...[
                const SizedBox(width: DsPrismLiveSeatCard.clockGap),
                _LiveSeatElapsedClock(startedAtUnixMs: item.startedAtUnixMs),
              ],
              const Spacer(),
              if (canExpand)
                InkWell(
                  key: Key('prism-live-seat-expand-${item.id}'),
                  borderRadius: BorderRadius.circular(
                    DsPrismLiveSeatCard.expandInkRadius,
                  ),
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Padding(
                    padding: DsPrismLiveSeatCard.expandPadding,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          strings.isChinese
                              ? '${steps.length} 步'
                              : '${steps.length} steps',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: DsPrismLiveSeatCard.stepCountFontSize,
                            fontWeight: DsPrismLiveSeatCard.stepCountFontWeight,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(
                          width: DsPrismLiveSeatCard.disclosureGap,
                        ),
                        Icon(
                          _expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: DsPrismLiveSeatCard.disclosureIconSize,
                          color: colors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (currentStep.isNotEmpty &&
              (currentStep != statusText || canExpand)) ...[
            const SizedBox(height: DsPrismLiveSeatCard.stepsGap),
            _expanded && steps.length > 1
                ? Column(
                    key: Key('prism-live-seat-trail-${item.id}'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < steps.length; i++)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: i == steps.length - 1
                                ? 0
                                : DsPrismLiveSeatCard.earlierStepBottomInset,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: DsPrismLiveSeatCard.stepDotPadding,
                                child: Container(
                                  width: DsPrismLiveSeatCard.stepDotWidth,
                                  height: DsPrismLiveSeatCard.stepDotHeight,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: i == steps.length - 1
                                        ? statusColor
                                        : colors.textMuted.withValues(
                                            alpha: DsPrismLiveSeatCard
                                                .earlierStepAlpha,
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(
                                width: DsPrismLiveSeatCard.stepTextGap,
                              ),
                              Expanded(
                                child: Text(
                                  steps[i],
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: i == steps.length - 1
                                        ? colors.text
                                        : colors.textMuted,
                                    fontSize: i == steps.length - 1
                                        ? DsPrismLiveSeatCard
                                              .currentStepFontSize
                                        : DsPrismLiveSeatCard
                                              .earlierStepFontSize,
                                    fontWeight: i == steps.length - 1
                                        ? DsPrismLiveSeatCard
                                              .currentStepFontWeight
                                        : DsPrismLiveSeatCard
                                              .earlierStepFontWeight,
                                    height: DsPrismLiveSeatCard
                                        .expandedStepLineHeight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  )
                : _RollingSubtitleViewport(
                    key: Key('prism-live-seat-marquee-${item.id}'),
                    previousStep: previousStep,
                    currentStep: currentStep,
                  ),
          ],
        ],
      ),
    );
  }
}

/// Vertical rolling-subtitle ticker showing the prior step fading above the
/// active step, smoothly rolling upward whenever the Agent advances.
final class _RollingSubtitleViewport extends StatelessWidget {
  const _RollingSubtitleViewport({
    super.key,
    required this.previousStep,
    required this.currentStep,
  });

  final String? previousStep;
  final String currentStep;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final motionDuration = context.motion(LicoMotion.short);
    final frameKey = ValueKey<String>('${previousStep ?? ''}\n$currentStep');

    final content = Column(
      key: frameKey,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (previousStep != null && previousStep!.isNotEmpty)
          Padding(
            padding: DsRollingSubtitleViewport.contentPadding,
            child: Text(
              previousStep!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textMuted.withValues(
                  alpha: DsRollingSubtitleViewport.previousStepAlpha,
                ),
                fontSize: DsRollingSubtitleViewport.previousStepFontSize,
                height: DsRollingSubtitleViewport.previousStepLineHeight,
              ),
            ),
          ),
        Text(
          currentStep,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.text,
            fontSize: DsRollingSubtitleViewport.currentStepFontSize,
            fontWeight: DsRollingSubtitleViewport.currentStepFontWeight,
            height: DsRollingSubtitleViewport.currentStepLineHeight,
          ),
        ),
      ],
    );

    if (motionDuration == Duration.zero) {
      return ClipRect(child: content);
    }

    return ClipRect(
      child: AnimatedSwitcher(
        duration: motionDuration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == frameKey;
          final offsetTween = isIncoming
              ? Tween<Offset>(begin: const Offset(0, 0.45), end: Offset.zero)
              : Tween<Offset>(begin: const Offset(0, -0.45), end: Offset.zero);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: offsetTween.animate(animation),
              child: child,
            ),
          );
        },
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.bottomLeft,
          children: [...previousChildren, ?currentChild],
        ),
        child: content,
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
          fontSize: DsLiveSeatElapsedClock.fontSize,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
