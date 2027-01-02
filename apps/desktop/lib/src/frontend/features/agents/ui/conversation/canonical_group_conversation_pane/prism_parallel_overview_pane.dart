import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/contracts/persistent_turn_diagnostic.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/prism_tree.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/acativa_renderer_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_avatar.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_icon_button.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/lico_status_dot.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';
import 'package:licoup/src/presentation/conversation/prism_tree_providers.dart';

import 'dynamic_room_workcard.dart';
import 'prism_approvals.dart';
import 'prism_disclosure_header.dart';
import 'prism_live_seat_activity.dart';
import 'strategy.dart';

enum _Phase {
  running,
  queued,
  checks,
  approval,
  completed,
  stopped;

  static _Phase of(PrismLiveRun run) {
    if (run.isTerminal) return run.state == 'completed' ? completed : stopped;
    if (run.needsAttention) return approval;
    if (run.isAwaitingDependency) return queued;
    if (run.isReviewing || run.isVerifying) return checks;
    return running;
  }

  String label(LicoStrings strings) => switch (this) {
    running => strings.prismRunning,
    queued => strings.prismQueued,
    checks => strings.prismChecks,
    approval => strings.prismPending,
    completed => strings.prismCompleted,
    stopped => strings.prismStopped,
  };

  Color tone(LicoThemeColors colors) => switch (this) {
    running => colors.selectionInk,
    queued => colors.textSecondary,
    checks => colors.accentStrong,
    approval => colors.warning,
    completed => colors.success,
    stopped => colors.error,
  };
}

class PrismParallelOverviewPane extends ConsumerStatefulWidget {
  const PrismParallelOverviewPane({
    super.key,
    required this.conversationId,
    required this.targets,
    required this.onClose,
    this.assistantMembershipId = '',
    this.handoffPromptsByEventId = const {},
    this.assistantTarget,
    this.assistantDisplayName = '',
    this.assistantActive = true,
    this.assistantStatus = GroupAssistantStatusLight.ready,
    this.assistantModel = '',
    this.assistantReasoningEffort = '',
    this.liveActivitySummary = '',
    this.assistantLiveRun,
    this.turns,
    this.canonical,
    this.focusedRunId,
    this.focusRevision = 0,
    this.onFollowUpRun,
  });

  final String conversationId;
  final List<TargetCandidate> targets;
  final VoidCallback onClose;
  final String assistantMembershipId;
  final Map<String, String> handoffPromptsByEventId;
  final TargetCandidate? assistantTarget;
  final String assistantDisplayName;
  final bool assistantActive;
  final GroupAssistantStatusLight assistantStatus;
  final String assistantModel;
  final String assistantReasoningEffort;
  final String liveActivitySummary;
  final PrismLiveRun? assistantLiveRun;
  final PersistentTurnProjection? turns;
  final CanonicalConversationProjection? canonical;
  final String? focusedRunId;
  final int focusRevision;
  final ValueChanged<PrismLiveRun>? onFollowUpRun;

  @override
  ConsumerState<PrismParallelOverviewPane> createState() =>
      _PrismParallelOverviewPaneState();
}

class _PrismParallelOverviewPaneState
    extends ConsumerState<PrismParallelOverviewPane> {
  final Map<String, GlobalKey> _cardKeys = <String, GlobalKey>{};
  int _handledFocusRevision = -1;
  String? _highlightedRunId;

  @override
  void initState() {
    super.initState();
    _armFocus(widget.focusedRunId, widget.focusRevision);
  }

  @override
  void didUpdateWidget(covariant PrismParallelOverviewPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _cardKeys.clear();
      _handledFocusRevision = -1;
      _highlightedRunId = null;
    }
    if (oldWidget.focusRevision != widget.focusRevision ||
        oldWidget.focusedRunId != widget.focusedRunId) {
      _armFocus(widget.focusedRunId, widget.focusRevision);
    }
  }

  GlobalKey _cardKeyFor(String runId) =>
      _cardKeys.putIfAbsent(runId, () => GlobalKey(debugLabel: 'card:$runId'));

  void _armFocus(String? runId, int revision) {
    final trimmed = runId?.trim() ?? '';
    if (trimmed.isEmpty) {
      _highlightedRunId = null;
      return;
    }
    _highlightedRunId = trimmed;
    _scheduleScrollToFocused(trimmed, revision);
  }

  void _scheduleScrollToFocused(String runId, int revision) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_handledFocusRevision == revision && _highlightedRunId == runId) {
        return;
      }
      final cardContext = _cardKeys[runId]?.currentContext;
      if (cardContext == null) return;
      _handledFocusRevision = revision;
      unawaited(
        Scrollable.ensureVisible(
          cardContext,
          duration: context.motion(LicoMotion.medium),
          curve: LicoMotion.standard,
          alignment: 0.12,
        ),
      );
    });
  }

  String _resolveDelegatedPrompt(PrismLiveRun run) {
    if (run.delegatedPrompt.trim().isNotEmpty) {
      return run.delegatedPrompt.trim();
    }
    for (final eventId in run.sourceEventIds) {
      final found = widget.handoffPromptsByEventId[eventId]?.trim() ?? '';
      if (found.isNotEmpty) return found;
    }
    return '';
  }

  bool _isAssistantSeatRun(PrismLiveRun run) {
    if (run.posture != 'seat') return false;
    if (widget.assistantMembershipId.isNotEmpty &&
        run.seatId == widget.assistantMembershipId) {
      return true;
    }
    final assistantAgentId = widget.assistantTarget?.target.trim() ?? '';
    if (assistantAgentId.isNotEmpty &&
        run.seatId.isEmpty &&
        run.agentId == assistantAgentId) {
      return true;
    }
    return false;
  }

  PrismLiveRun? _resolveAssistantLiveRun(Map<String, PrismLiveRun> runs) {
    final explicit = widget.assistantLiveRun;
    if (explicit != null && !isRetiredAgentProduct(explicit.agentId)) {
      return explicit;
    }
    PrismLiveRun? fallback;
    for (final run in runs.values) {
      if (isRetiredAgentProduct(run.agentId)) continue;
      if (!_isAssistantSeatRun(run)) continue;
      if (run.isActive) return run;
      fallback ??= run;
    }
    return fallback;
  }

  List<PrismLiveRun> _resolveActiveMemberTurnRuns({
    required LicoStrings strings,
    required Map<String, TargetCandidate> agents,
    required List<PrismLiveRun> visiblePrismRuns,
  }) {
    final memberships = widget.canonical?.conversation?.activeAgentMemberships;
    final membershipsById = <String, ClientConversationMembership>{
      if (memberships != null)
        for (final m in memberships) m.id: m,
    };
    final runtimeProfiles = widget.canonical?.participantRuntimeProfiles;
    final runtimeProfilesByAgent = <String, ({String model, String effort})>{
      if (runtimeProfiles != null)
        for (final profile in runtimeProfiles)
          profile.agentId: (
            model: profile.model,
            effort: profile.reasoningEffort,
          ),
    };
    final coveredSeats = <String>{
      if (widget.assistantMembershipId.isNotEmpty) widget.assistantMembershipId,
      for (final run in visiblePrismRuns)
        if (run.isActive && run.seatId.isNotEmpty) run.seatId,
    };
    final coveredAgents = <String>{
      for (final run in visiblePrismRuns)
        if (run.isActive && run.agentId.isNotEmpty) run.agentId,
    };
    final memberRuns = <PrismLiveRun>[];

    String resolveDisplayName(
      ClientConversationMembership? membership,
      TargetCandidate? target,
      String fallback,
    ) {
      final memberName = membership?.principal.displayName.trim() ?? '';
      if (target != null) {
        return agentProductDisplayName(target.target) ??
            (memberName.isNotEmpty
                ? memberName
                : agentConversationTargetDisplayName(target));
      }
      return agentProductDisplayName(fallback) ??
          (memberName.isNotEmpty ? memberName : fallback);
    }

    final activeTurns = widget.turns;
    if (activeTurns != null &&
        activeTurns.conversationId == widget.conversationId) {
      for (final turn in activeTurns.memberships) {
        if (turn.phase != PersistentTurnPhase.running &&
            turn.phase != PersistentTurnPhase.waiting) {
          continue;
        }
        if (turn.membershipId.isNotEmpty &&
            coveredSeats.contains(turn.membershipId)) {
          continue;
        }
        final membership = membershipsById[turn.membershipId];
        final agentId = membership?.principal.agentId.trim().isNotEmpty == true
            ? membership!.principal.agentId.trim()
            : turn.participantAgentId.trim();
        if (agentId.isEmpty ||
            isRetiredAgentProduct(agentId) ||
            coveredAgents.contains(agentId)) {
          continue;
        }
        final target = agents[agentId];
        final profile = runtimeProfilesByAgent[agentId];
        final steps = prismTurnLiveSteps(turn, strings, maxItems: 50);
        final id = turn.membershipId.isNotEmpty ? turn.membershipId : agentId;
        memberRuns.add(
          PrismLiveRun(
            runId: 'member-turn:$id',
            seatId: turn.membershipId,
            agentId: agentId,
            displayName: resolveDisplayName(
              membership,
              target,
              turn.agentLabel.trim().isNotEmpty ? turn.agentLabel : agentId,
            ),
            posture: 'seat',
            mode: 'live',
            state: turn.phase == PersistentTurnPhase.waiting
                ? 'waiting-approval'
                : 'running',
            model: profile?.model ?? '',
            reasoningEffort: profile?.effort ?? '',
            latestCommentary: steps.isNotEmpty
                ? steps.last
                : strings.dynamicRoomWorking,
            commentaryLog: steps,
          ),
        );
        if (turn.membershipId.isNotEmpty) coveredSeats.add(turn.membershipId);
        coveredAgents.add(agentId);
      }
    }

    final events = widget.canonical?.canonicalEvents;
    if (events != null) {
      for (final ev in events.reversed) {
        if (ev.finalized || ev.kind != ConversationEventKind.message) continue;
        final membership = membershipsById[ev.authorMembershipId];
        if (membership == null) continue;
        final agentId = membership.principal.agentId.trim();
        if (agentId.isEmpty ||
            isRetiredAgentProduct(agentId) ||
            coveredSeats.contains(membership.id) ||
            coveredAgents.contains(agentId)) {
          continue;
        }
        final target = agents[agentId];
        final profile = runtimeProfilesByAgent[agentId];
        final steps = prismUnfinalizedEventLiveSteps(ev, strings, maxItems: 50);
        memberRuns.add(
          PrismLiveRun(
            runId: 'member-event:${membership.id}',
            seatId: membership.id,
            agentId: agentId,
            displayName: resolveDisplayName(membership, target, agentId),
            posture: 'seat',
            mode: 'live',
            state: 'running',
            model: ev.runtimeModel.trim().isNotEmpty
                ? ev.runtimeModel
                : (profile?.model ?? ''),
            reasoningEffort: ev.runtimeReasoningEffort.trim().isNotEmpty
                ? ev.runtimeReasoningEffort
                : (profile?.effort ?? ''),
            createdAtUnixMs: ev.createdAtUnixMs,
            latestCommentary: steps.isNotEmpty
                ? steps.last
                : strings.dynamicRoomWorking,
            commentaryLog: steps,
          ),
        );
        coveredSeats.add(membership.id);
        coveredAgents.add(agentId);
      }
    }

    return memberRuns;
  }

  MembershipTurnProjection? _findActiveAssistantTurn() {
    final activeTurns = widget.turns;
    if (activeTurns == null ||
        activeTurns.conversationId != widget.conversationId) {
      return null;
    }
    final assistantAgentId = widget.assistantTarget?.target.trim() ?? '';
    for (final turn in activeTurns.memberships) {
      if (turn.phase != PersistentTurnPhase.running &&
          turn.phase != PersistentTurnPhase.waiting) {
        continue;
      }
      if (widget.assistantMembershipId.isNotEmpty &&
          turn.membershipId == widget.assistantMembershipId) {
        return turn;
      }
      if (widget.assistantMembershipId.isEmpty &&
          assistantAgentId.isNotEmpty &&
          turn.participantAgentId.trim() == assistantAgentId) {
        return turn;
      }
    }
    return null;
  }

  ClientConversationEvent? _findUnfinalizedAssistantEvent() {
    if (widget.assistantMembershipId.isEmpty) return null;
    final events = widget.canonical?.canonicalEvents;
    if (events == null) return null;
    for (final ev in events.reversed) {
      if (ev.finalized || ev.kind != ConversationEventKind.message) continue;
      if (ev.authorMembershipId == widget.assistantMembershipId) return ev;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    final runs = ref.watch(
      prismRoomRunsProvider(widget.conversationId).select((s) => s.runsById),
    );
    final agents = {for (final target in widget.targets) target.target: target};
    final effectiveAssistantRun = _resolveAssistantLiveRun(runs);
    final hasAssistant =
        widget.assistantTarget != null ||
        widget.assistantMembershipId.isNotEmpty ||
        widget.assistantDisplayName.trim().isNotEmpty ||
        effectiveAssistantRun != null;
    final visiblePrismRuns = [
      for (final run in runs.values)
        if (!isRetiredAgentProduct(run.agentId) && !_isAssistantSeatRun(run))
          run,
    ];
    final activeMemberRuns = _resolveActiveMemberTurnRuns(
      strings: strings,
      agents: agents,
      visiblePrismRuns: visiblePrismRuns,
    );
    final syntheticRunIds = {for (final run in activeMemberRuns) run.runId};
    final allCardRuns = [...visiblePrismRuns, ...activeMemberRuns];

    final pendingFocusId = widget.focusedRunId?.trim() ?? '';
    if (pendingFocusId.isNotEmpty &&
        _handledFocusRevision != widget.focusRevision &&
        allCardRuns.any((r) => r.runId == pendingFocusId)) {
      _scheduleScrollToFocused(pendingFocusId, widget.focusRevision);
    }

    final groups = <String, List<PrismLiveRun>>{};
    final counts = <_Phase, int>{};
    for (final run in allCardRuns) {
      (groups[run.groupId.trim()] ??= []).add(run);
      counts.update(_Phase.of(run), (n) => n + 1, ifAbsent: () => 1);
    }
    final activePhases = [
      for (final phase in _Phase.values)
        if ((counts[phase] ?? 0) > 0) phase,
    ];
    final resolvedAssistantTarget =
        widget.assistantTarget ??
        (effectiveAssistantRun != null
            ? (agents[effectiveAssistantRun.agentId] ??
                  TargetCandidate.synthesizedHistory(
                    effectiveAssistantRun.agentId,
                  ))
            : null);

    return RepaintBoundary(
      key: const Key('prism-parallel-overview'),
      child: Material(
        color: colors.background,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: colors.line,
                width: DsPrismParallelOverviewPane.borderLeftWidth,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: DsPrismParallelOverviewPane.headerPadding,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.prismOverview,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: DsPrismParallelOverviewPane.titleFontSize,
                          fontWeight:
                              DsPrismParallelOverviewPane.titleFontWeight,
                        ),
                      ),
                    ),
                    LicoIconButton(
                      tooltip: strings.close,
                      onPressed: widget.onClose,
                      size: LicoIconButtonSize.compact,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              if (hasAssistant)
                Padding(
                  padding: DsPrismParallelOverviewPane.listPadding,
                  child: _AssistantHeadlineBanner(
                    conversationId: widget.conversationId,
                    assistantTarget: resolvedAssistantTarget,
                    assistantDisplayName: widget.assistantDisplayName,
                    assistantActive: widget.assistantActive,
                    assistantStatus: widget.assistantStatus,
                    assistantModel: widget.assistantModel,
                    assistantReasoningEffort: widget.assistantReasoningEffort,
                    liveActivitySummary: widget.liveActivitySummary,
                    assistantLiveRun: effectiveAssistantRun,
                    assistantTurn: _findActiveAssistantTurn(),
                    assistantUnfinalizedEvent: _findUnfinalizedAssistantEvent(),
                    dispatching:
                        (widget.canonical?.sending ?? false) ||
                        (widget.canonical?.dispatchPending ?? false),
                  ),
                ),
              if (activePhases.isNotEmpty)
                Padding(
                  padding: DsPrismParallelOverviewPane.legendPadding,
                  child: Wrap(
                    spacing: DsPrismParallelOverviewPane.spacing,
                    runSpacing: DsPrismParallelOverviewPane.runSpacing,
                    children: [
                      for (final phase in activePhases)
                        DecoratedBox(
                          decoration: continuousHairlineDecoration(
                            color: phase
                                .tone(colors)
                                .withValues(
                                  alpha: DsPrismParallelOverviewPane
                                      .phaseFillAlpha,
                                ),
                            stroke: phase
                                .tone(colors)
                                .withValues(
                                  alpha: DsPrismParallelOverviewPane
                                      .phaseStrokeAlpha,
                                ),
                            borderRadius: BorderRadius.circular(
                              DsPrismParallelOverviewPane.phaseRadius,
                            ),
                          ),
                          child: Padding(
                            padding: DsPrismParallelOverviewPane.phasePadding,
                            child: Text(
                              '${phase.label(strings)} ${counts[phase]}',
                              style: TextStyle(
                                fontSize:
                                    DsPrismParallelOverviewPane.phaseFontSize,
                                fontWeight:
                                    DsPrismParallelOverviewPane.phaseFontWeight,
                                color: phase.tone(colors),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              _LoadedUsage(widget.conversationId, runs.keys),
              Divider(
                height: DsPrismParallelOverviewPane.dividerHeight,
                color: colors.line,
              ),
              Expanded(
                child: allCardRuns.isEmpty
                    ? Center(
                        child: Text(
                          strings.prismEmpty,
                          style: TextStyle(color: colors.textMuted),
                        ),
                      )
                    : SingleChildScrollView(
                        primary: false,
                        padding: DsPrismParallelOverviewPane.listPadding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final group in groups.entries) ...[
                              Padding(
                                padding:
                                    DsPrismParallelOverviewPane.groupPadding,
                                child: Text(
                                  '${group.key.isEmpty ? strings.prismDirect : group.key} · ${group.value.length}',
                                  key: ValueKey('prism-group-${group.key}'),
                                  style: TextStyle(
                                    color: colors.textSecondary,
                                    fontSize: DsPrismParallelOverviewPane
                                        .groupFontSize,
                                    fontWeight: DsPrismParallelOverviewPane
                                        .groupFontWeight,
                                  ),
                                ),
                              ),
                              for (final run in group.value)
                                KeyedSubtree(
                                  key: _cardKeyFor(run.runId),
                                  child: _RunCard(
                                    key: ValueKey('prism-run-${run.runId}'),
                                    conversationId: widget.conversationId,
                                    run: run,
                                    assistantMembershipId:
                                        widget.assistantMembershipId,
                                    delegatedPrompt: _resolveDelegatedPrompt(
                                      run,
                                    ),
                                    isPrismBacked: !syntheticRunIds.contains(
                                      run.runId,
                                    ),
                                    focused: run.runId == _highlightedRunId,
                                    onFollowUpRun: widget.onFollowUpRun,
                                    target:
                                        agents[run.agentId] ??
                                        TargetCandidate.synthesizedHistory(
                                          run.agentId,
                                        ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

List<String> _prismRunSteps(PrismLiveRun run, LicoStrings strings) {
  final commentary = strings.localizeRuntimeProgressText(
    redactConversationPaths(run.latestCommentary.trim()),
  );
  final liveProgress = prismLiveProgressSummary(run, strings);
  return prismAppendUniqueSteps([
    for (final entry in run.commentaryLog)
      prismHumanizeProgressText(entry, strings, runId: run.runId),
    if (commentary.isNotEmpty) commentary,
    if (liveProgress.isNotEmpty) liveProgress,
  ], maxItems: 50);
}

final class _PrismStepBulletsSection extends StatefulWidget {
  const _PrismStepBulletsSection({
    required this.id,
    required this.steps,
    required this.accentColor,
    this.tooltipMessage,
  });

  final String id;
  final List<String> steps;
  final Color accentColor;
  final String? tooltipMessage;

  @override
  State<_PrismStepBulletsSection> createState() =>
      _PrismStepBulletsSectionState();
}

final class _PrismStepBulletsSectionState
    extends State<_PrismStepBulletsSection> {
  static const int _collapsedLimit = 3;
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant _PrismStepBulletsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_expanded && widget.steps.length <= _collapsedLimit) {
      _expanded = false;
    }
  }

  Widget _bulletRow(
    BuildContext context, {
    required String step,
    required bool isLatest,
    required bool isFirst,
    required bool expanded,
  }) {
    final colors = context.licoColors;
    final fontSize = isLatest
        ? DsRunCard.summaryFontSize
        : DsRunCard.secondaryStepFontSize;
    final lineHeight = isLatest
        ? DsRunCard.summaryLineHeight
        : DsRunCard.secondaryStepLineHeight;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '•',
          style: TextStyle(
            color: isLatest ? widget.accentColor : colors.textMuted,
            fontSize: fontSize,
            height: lineHeight,
          ),
        ),
        const SizedBox(width: DsRunCard.spacing),
        Expanded(
          child: Text(
            step,
            maxLines: expanded ? null : 2,
            overflow: expanded ? null : TextOverflow.ellipsis,
            style: TextStyle(
              color: isLatest ? colors.text : colors.textSecondary,
              fontSize: fontSize,
              height: lineHeight,
            ),
          ),
        ),
      ],
    );
    if (isFirst) return row;
    return Padding(padding: DsRunCard.secondaryStepPadding, child: row);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) return const SizedBox.shrink();
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final hasMore = widget.steps.length > _collapsedLimit;

    final Widget body;
    if (_expanded) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            key: Key('prism-bullets-expanded-box-${widget.id}'),
            constraints: const BoxConstraints(
              maxHeight: DsPrismPromptSection.expandedMaxHeight,
            ),
            child: SelectionArea(
              child: SingleChildScrollView(
                key: Key('prism-bullets-scroll-${widget.id}'),
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < widget.steps.length; i++)
                      _bulletRow(
                        context,
                        step: widget.steps[i],
                        isLatest: i == widget.steps.length - 1,
                        isFirst: i == 0,
                        expanded: true,
                      ),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: DsRunCard.secondaryStepPadding,
              child: InkWell(
                key: Key('prism-bullets-collapse-${widget.id}'),
                borderRadius: BorderRadius.circular(DsRunCard.badgeRadius),
                onTap: () => setState(() => _expanded = false),
                child: Padding(
                  padding: DsRunCard.badgePadding,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.keyboard_arrow_up_rounded,
                        size: DsPrismDisclosureHeader.disclosureIconSize,
                        color: colors.textMuted,
                      ),
                      const SizedBox(width: DsRunCard.menuGap),
                      Text(
                        strings.prismBulletsCollapse,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: DsRunCard.badgeFontSize,
                          fontWeight: DsRunCard.badgeFontWeight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      final visibleSteps = hasMore
          ? widget.steps.sublist(widget.steps.length - _collapsedLimit)
          : widget.steps;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < visibleSteps.length; i++)
            _bulletRow(
              context,
              step: visibleSteps[i],
              isLatest: i == visibleSteps.length - 1,
              isFirst: i == 0,
              expanded: false,
            ),
          if (hasMore)
            Padding(
              padding: DsRunCard.secondaryStepPadding,
              child: InkWell(
                key: Key('prism-bullets-expand-${widget.id}'),
                borderRadius: BorderRadius.circular(DsRunCard.badgeRadius),
                onTap: () => setState(() => _expanded = true),
                child: Padding(
                  padding: DsRunCard.badgePadding,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: DsPrismDisclosureHeader.disclosureIconSize,
                        color: colors.textMuted,
                      ),
                      const SizedBox(width: DsRunCard.menuGap),
                      Text(
                        strings.prismBulletsExpand(widget.steps.length),
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: DsRunCard.badgeFontSize,
                          fontWeight: DsRunCard.badgeFontWeight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    }

    final tooltip = widget.tooltipMessage?.trim() ?? '';
    if (tooltip.isEmpty || _expanded) return body;
    return Tooltip(message: tooltip, child: body);
  }
}

Widget _prismRunTag(String text, Color ink) => DecoratedBox(
  decoration: continuousHairlineDecoration(
    color: ink.withValues(alpha: DsRunCard.badgeFillAlpha),
    stroke: ink.withValues(alpha: DsRunCard.badgeStrokeAlpha),
    borderRadius: BorderRadius.circular(DsRunCard.badgeRadius),
  ),
  child: Padding(
    padding: DsRunCard.badgePadding,
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: ink,
        fontSize: DsRunCard.badgeFontSize,
        fontWeight: DsRunCard.badgeFontWeight,
      ),
    ),
  ),
);

Widget _prismLiveStatusIndicator(
  String label,
  Color tone, {
  required bool pulsing,
}) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    LicoStatusDot(color: tone, pulsing: pulsing),
    const SizedBox(width: DsRunCard.spacing),
    Flexible(
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: tone,
          fontSize: DsRunCard.badgeFontSize,
          fontWeight: DsRunCard.badgeFontWeight,
        ),
      ),
    ),
  ],
);

Widget _prismMetadataRow({
  required Key key,
  required String roleLabel,
  required Color roleInk,
  required List<String> metadataParts,
  required LicoThemeColors colors,
}) => Wrap(
  key: key,
  crossAxisAlignment: WrapCrossAlignment.center,
  spacing: DsRunCard.spacing,
  runSpacing: DsRunCard.runSpacing,
  children: [
    _prismRunTag(roleLabel, roleInk),
    for (var i = 0; i < metadataParts.length; i++)
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (i > 0)
            Text(
              ' · ',
              style: TextStyle(
                color: colors.textMuted,
                fontSize: DsRunCard.badgeFontSize,
                fontWeight: DsRunCard.badgeFontWeight,
              ),
            ),
          Flexible(
            child: Text(
              metadataParts[i],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: DsRunCard.badgeFontSize,
                fontWeight: DsRunCard.badgeFontWeight,
              ),
            ),
          ),
        ],
      ),
  ],
);

final class _AssistantHeadlineBanner extends StatelessWidget {
  const _AssistantHeadlineBanner({
    required this.conversationId,
    required this.assistantTarget,
    required this.assistantDisplayName,
    required this.assistantActive,
    required this.assistantStatus,
    required this.assistantModel,
    required this.assistantReasoningEffort,
    required this.liveActivitySummary,
    required this.assistantLiveRun,
    required this.assistantTurn,
    required this.assistantUnfinalizedEvent,
    required this.dispatching,
  });

  final String conversationId;
  final TargetCandidate? assistantTarget;
  final String assistantDisplayName;
  final bool assistantActive;
  final GroupAssistantStatusLight assistantStatus;
  final String assistantModel;
  final String assistantReasoningEffort;
  final String liveActivitySummary;
  final PrismLiveRun? assistantLiveRun;
  final MembershipTurnProjection? assistantTurn;
  final ClientConversationEvent? assistantUnfinalizedEvent;
  final bool dispatching;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final liveRun = assistantLiveRun;
    final waitingApproval =
        liveRun?.isWaitingApproval == true ||
        assistantStatus == GroupAssistantStatusLight.waiting ||
        assistantTurn?.phase == PersistentTurnPhase.waiting;
    final isRunning =
        waitingApproval ||
        liveRun?.isActive == true ||
        assistantStatus == GroupAssistantStatusLight.working ||
        assistantTurn?.phase == PersistentTurnPhase.running ||
        assistantUnfinalizedEvent != null ||
        (assistantActive && dispatching);

    final (String statusLabel, Color statusTone) = switch (assistantStatus) {
      _ when waitingApproval => (
        strings.memberStatusNeedsApproval,
        colors.warning,
      ),
      _ when isRunning => (strings.memberStatusWorking, colors.selectionInk),
      GroupAssistantStatusLight.paused => (
        strings.memberStatusPaused,
        colors.textMuted,
      ),
      _ when !assistantActive => (strings.memberStatusPaused, colors.textMuted),
      GroupAssistantStatusLight.unconfigured => (
        strings.assistantNeedsConfigurationStatus,
        colors.textMuted,
      ),
      GroupAssistantStatusLight.failure => (
        strings.agentHubFailed,
        colors.error,
      ),
      _ => (strings.memberStatusOnline, colors.success),
    };

    final titleText = assistantDisplayName.trim().isNotEmpty
        ? assistantDisplayName.trim()
        : assistantTarget != null
        ? agentConversationTargetDisplayName(assistantTarget!)
        : strings.memberTagAssistant;

    final startedAtUnixMs = (liveRun?.createdAtUnixMs ?? 0) > 0
        ? liveRun!.createdAtUnixMs
        : (assistantUnfinalizedEvent?.createdAtUnixMs ?? 0);

    final rawModel = (liveRun?.model.trim().isNotEmpty == true)
        ? liveRun!.model
        : (assistantUnfinalizedEvent?.runtimeModel.trim().isNotEmpty == true)
        ? assistantUnfinalizedEvent!.runtimeModel
        : assistantModel;
    final rawEffort = (liveRun?.reasoningEffort.trim().isNotEmpty == true)
        ? liveRun!.reasoningEffort
        : (assistantUnfinalizedEvent?.runtimeReasoningEffort
                  .trim()
                  .isNotEmpty ==
              true)
        ? assistantUnfinalizedEvent!.runtimeReasoningEffort
        : assistantReasoningEffort;

    final prettyRuntime = prettyPrintPersistedModelAndEffort(
      target: assistantTarget,
      rawModel: rawModel,
      rawEffort: rawEffort,
      formatEffort: strings.reasoningEffortOptionLabel,
    );
    final modelLabel = prettyRuntime.modelLabel;
    final effortLabel = prettyRuntime.effortLabel;
    final showEffort =
        effortLabel.isNotEmpty &&
        !modelLabel.toLowerCase().contains('(${effortLabel.toLowerCase()})');

    final process = liveRun?.activeSubprocess ?? const <String, dynamic>{};
    final processLabel = [
      process['command'] ?? process['name'],
      process['pid'],
    ].nonNulls.join(' · ');

    final steps = <String>[];
    if (isRunning) {
      if (liveRun != null) {
        steps.addAll(_prismRunSteps(liveRun, strings));
      } else if (assistantTurn != null) {
        steps.addAll(prismTurnLiveSteps(assistantTurn!, strings, maxItems: 50));
      } else if (assistantUnfinalizedEvent != null) {
        steps.addAll(
          prismUnfinalizedEventLiveSteps(
            assistantUnfinalizedEvent!,
            strings,
            maxItems: 50,
          ),
        );
      } else if (liveActivitySummary.trim().isNotEmpty) {
        steps.addAll(
          prismAppendUniqueSteps([
            strings.localizeRuntimeProgressText(liveActivitySummary),
          ]),
        );
      } else if (dispatching) {
        steps.add(strings.localizeRuntimeProgressText('已收到消息，正在启动…'));
      }
    }

    final List<String> runningSteps = isRunning
        ? (steps.isNotEmpty
              ? steps
              : [
                  waitingApproval
                      ? strings.memberStatusNeedsApproval
                      : strings.dynamicRoomWorking,
                ])
        : const <String>[];
    final String idleSummary = isRunning
        ? ''
        : (!assistantActive ||
              assistantStatus == GroupAssistantStatusLight.paused)
        ? strings.assistantPausedStatus
        : assistantStatus == GroupAssistantStatusLight.unconfigured
        ? strings.assistantNeedsConfigurationStatus
        : strings.dynamicRoomAssistantReadySubtitle;

    return RepaintBoundary(
      child: Container(
        key: const Key('prism-assistant-headline-banner'),
        decoration: continuousHairlineDecoration(
          color: colors.surface,
          stroke: isRunning
              ? statusTone.withValues(alpha: DsRunCard.badgeStrokeAlpha)
              : colors.line,
          borderRadius: BorderRadius.circular(DsRunCard.surfaceRadius),
        ),
        child: Padding(
          padding: DsRunCard.contentPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (assistantTarget != null)
                    MessagingAgentAvatar(
                      target: assistantTarget!,
                      size: DsRunCard.messagingAgentAvatarSize,
                      iconSize: DsRunCard.avatarIconSize,
                    )
                  else
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: DsRunCard.avatarIconSize,
                      color: colors.accentStrong,
                    ),
                  const SizedBox(width: DsRunCard.titleGap),
                  Expanded(
                    flex: 3,
                    child: Text(
                      titleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: DsRunCard.titleFontSize,
                        fontWeight: DsRunCard.titleFontWeight,
                      ),
                    ),
                  ),
                  if (isRunning && startedAtUnixMs > 0) ...[
                    RepaintBoundary(
                      child: PrismElapsedBadge(
                        createdAtUnixMs: startedAtUnixMs,
                      ),
                    ),
                    const SizedBox(width: DsRunCard.statusGap),
                  ],
                  Expanded(
                    flex: 2,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: _prismLiveStatusIndicator(
                        statusLabel,
                        statusTone,
                        pulsing: isRunning && !waitingApproval,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DsRunCard.capsulesGap),
              _prismMetadataRow(
                key: const Key('prism-assistant-headline-capsules'),
                roleLabel: strings.memberTagAssistant,
                roleInk: colors.accentStrong,
                metadataParts: [
                  if (modelLabel.isNotEmpty) modelLabel,
                  if (showEffort) effortLabel,
                  if (processLabel.isNotEmpty) processLabel,
                ],
                colors: colors,
              ),
              if (runningSteps.isNotEmpty) ...[
                const SizedBox(height: DsRunCard.summaryGap),
                _PrismStepBulletsSection(
                  id: 'assistant',
                  steps: runningSteps,
                  accentColor: statusTone,
                ),
              ] else if (idleSummary.isNotEmpty) ...[
                const SizedBox(height: DsRunCard.summaryGap),
                Text(
                  idleSummary,
                  key: const Key('prism-assistant-headline-summary'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: DsRunCard.summaryFontSize,
                    height: DsRunCard.summaryLineHeight,
                  ),
                ),
              ],
              if (liveRun != null &&
                  liveRun.isActive &&
                  !liveRun.cancelRequested &&
                  liveRun.pendingApprovals.isNotEmpty)
                PrismRunApprovals(conversationId: conversationId, run: liveRun),
              const SizedBox(height: DsRunCard.summaryGap),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadedUsage extends ConsumerWidget {
  const _LoadedUsage(this.conversationId, this.runIds);
  final String conversationId;
  final Iterable<String> runIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = LicoStrings.of(context);
    final loaded = ref.watch(prismLoadedUsageProvider(conversationId));
    final usage = [for (final id in runIds) ?loaded[id]];
    if (usage.isEmpty) {
      return const SizedBox.shrink();
    }
    String sum(int? Function(PrismUsage) field) {
      final values = usage.map(field).nonNulls;
      return values.isEmpty ? '—' : values.reduce((a, b) => a + b).toString();
    }

    return Padding(
      padding: DsLoadedUsage.padding,
      child: Text(
        strings.prismUsage(
          usage.length,
          sum((u) => u.input),
          sum((u) => u.output),
          sum((u) => u.cacheRead),
        ),
        key: const Key('prism-loaded-usage'),
        style: TextStyle(
          fontSize: DsLoadedUsage.fontSize,
          color: context.licoColors.textMuted,
        ),
      ),
    );
  }
}

class _RunCard extends ConsumerStatefulWidget {
  const _RunCard({
    super.key,
    required this.conversationId,
    required this.run,
    required this.target,
    this.assistantMembershipId = '',
    this.delegatedPrompt = '',
    this.isPrismBacked = true,
    this.focused = false,
    this.onFollowUpRun,
  });
  final String conversationId;
  final PrismLiveRun run;
  final TargetCandidate target;
  final String assistantMembershipId;
  final String delegatedPrompt;
  final bool isPrismBacked;
  final bool focused;
  final ValueChanged<PrismLiveRun>? onFollowUpRun;

  @override
  ConsumerState<_RunCard> createState() => _RunCardState();
}

class _RunCardState extends ConsumerState<_RunCard> {
  bool _busy = false;
  bool _failed = false;
  String? _undone;

  String _humanHeadline(PrismLiveRun run, LicoStrings strings) {
    final commentary = redactConversationPaths(run.latestCommentary.trim());
    if (commentary.isNotEmpty) return commentary;
    final progress = prismLiveProgressSummary(run, strings);
    if (progress.isNotEmpty) return progress;
    return run.displayName.isNotEmpty ? run.displayName : strings.prismRunning;
  }

  Future<bool> _confirmCancel(PrismLiveRun run) async {
    final strings = LicoStrings.of(context);
    final agentLabel = agentConversationTargetDisplayName(widget.target).trim();
    final taskSummary = _humanHeadline(run, strings);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final dialogStrings = LicoStrings.of(dialogContext);
        final isZh = dialogStrings.isChinese;
        final title = isZh ? '确认取消当前专员任务？' : 'Cancel running specialist task?';
        final body = isZh
            ? '将中断 ${agentLabel.isNotEmpty ? agentLabel : '当前专员'} 正在执行的任务「$taskSummary」，已产生的部分输出会保留。'
            : 'This will interrupt ${agentLabel.isNotEmpty ? agentLabel : 'the specialist'} on "$taskSummary". Partial output will be preserved.';
        return AlertDialog(
          key: ValueKey('prism-cancel-dialog-${run.runId}'),
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              key: ValueKey('prism-cancel-dismiss-${run.runId}'),
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(isZh ? '继续运行' : 'Keep Running'),
            ),
            FilledButton(
              key: ValueKey('prism-cancel-confirm-${run.runId}'),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.error,
                foregroundColor: Theme.of(dialogContext).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(isZh ? '确认取消' : dialogStrings.dynamicRoomCancelRun),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }

  Future<bool> _confirmUndo(PrismLiveRun run) async {
    final strings = LicoStrings.of(context);
    final zh = strings.isChinese;
    final name = agentConversationTargetDisplayName(widget.target);
    final summary = redactConversationPaths(run.latestCommentary.trim());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        key: ValueKey('prism-undo-dialog-${run.runId}'),
        scrollable: true,
        title: Text(zh ? '撤销这次改动？' : 'Undo these changes?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              zh
                  ? '将撤销 $name 在本次任务中对工作区所做的改动。'
                  : 'This will undo the workspace changes made by $name in this task.',
            ),
            if (summary.isNotEmpty) ...[
              const SizedBox(height: DsRunCard.undoSummaryGap),
              Text(
                summary,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(dialog).textTheme.bodySmall,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            key: ValueKey('prism-undo-dismiss-${run.runId}'),
            autofocus: true,
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(zh ? '保留改动' : 'Keep changes'),
          ),
          FilledButton(
            key: ValueKey('prism-undo-confirm-${run.runId}'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialog).colorScheme.error,
              foregroundColor: Theme.of(dialog).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(zh ? '确认撤销' : 'Undo changes'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _act({required bool undo}) async {
    if (_busy) return;
    final run = widget.run;
    final room = widget.conversationId;
    final confirmed = await (undo ? _confirmUndo(run) : _confirmCancel(run));
    if (!confirmed ||
        !mounted ||
        _busy ||
        widget.conversationId != room ||
        widget.run.runId != run.runId) {
      return;
    }
    if (undo) {
      if (run.opId.isEmpty ||
          widget.run.opId != run.opId ||
          _undone == run.opId) {
        return;
      }
    } else if (!widget.run.canCancel) {
      return;
    }
    setState(() {
      _busy = true;
      _failed = false;
    });
    var ok = false;
    try {
      if (undo) {
        final action = ref.read(prismWorkspaceUndoProvider);
        final result = await action?.call(room, opId: run.opId);
        ok = result?['undone'] == true;
        if (ok) _undone = run.opId;
      } else {
        ok = await ref
            .read(prismRoomRunsProvider(room).notifier)
            .cancelRun(run.runId);
      }
    } on Object {
      ok = false;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = !ok;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.run;
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final phase = _Phase.of(run);
    final tone = phase.tone(colors);
    final status = switch (run.state) {
      'failed' => strings.agentHubFailed,
      'interrupted' => strings.replyInterrupted,
      'verifying' => strings.dynamicRoomVerifying,
      'reviewing' => strings.prismReviewing,
      'queued' => strings.dynamicRoomQueued,
      'deferred' => strings.prismBlocked,
      'cancelled' => strings.dynamicRoomCancelled,
      'escalated' => strings.dynamicRoomEscalated,
      _ when run.isActive && run.cancelRequested =>
        strings.dynamicRoomCancelling,
      _ => phase.label(strings),
    };

    const actionMenuWidth = 176.0;
    final isAssistant =
        widget.assistantMembershipId.isNotEmpty &&
        run.seatId == widget.assistantMembershipId;
    final roleLabel = isAssistant
        ? strings.prismRoleAssistant
        : (run.isVerifying || run.isReviewing)
        ? strings.prismRoleReviewer
        : strings.prismRoleSpecialist;
    final roleInk = isAssistant ? colors.accentStrong : colors.textSecondary;

    final prettyRuntime = prettyPrintPersistedModelAndEffort(
      target: widget.target,
      rawModel: run.model,
      rawEffort: run.reasoningEffort,
      formatEffort: strings.reasoningEffortOptionLabel,
    );
    final modelLabel = prettyRuntime.modelLabel;
    final effortLabel = prettyRuntime.effortLabel;
    final showEffort =
        effortLabel.isNotEmpty &&
        !modelLabel.toLowerCase().contains('(${effortLabel.toLowerCase()})');

    final steps = _prismRunSteps(run, strings);
    final bulletSteps = [
      for (final step in steps)
        if (step != status) step,
    ];

    final agentName = agentConversationTargetDisplayName(widget.target);
    final titleText = run.displayName.isNotEmpty && run.displayName != agentName
        ? run.displayName
        : agentName;

    final process = run.activeSubprocess;
    final processLabel = [
      process['command'] ?? process['name'],
      process['pid'],
    ].nonNulls.join(' · ');

    return RepaintBoundary(
      child: Container(
        margin: DsRunCard.margin,
        decoration: continuousHairlineDecoration(
          color: colors.surface,
          stroke: widget.focused ? colors.selectionInk : colors.line,
          borderRadius: BorderRadius.circular(DsRunCard.surfaceRadius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: DsRunCard.contentPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      MessagingAgentAvatar(
                        target: widget.target,
                        size: DsRunCard.messagingAgentAvatarSize,
                        iconSize: DsRunCard.avatarIconSize,
                      ),
                      const SizedBox(width: DsRunCard.titleGap),
                      Expanded(
                        flex: 2,
                        child: Text(
                          titleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: DsRunCard.titleFontSize,
                            fontWeight: DsRunCard.titleFontWeight,
                          ),
                        ),
                      ),
                      const SizedBox(width: DsRunCard.spacing),
                      if (run.createdAtUnixMs > 0) ...[
                        if (run.isActive)
                          RepaintBoundary(
                            child: PrismElapsedBadge(
                              createdAtUnixMs: run.createdAtUnixMs,
                            ),
                          )
                        else if (run.updatedAtUnixMs >= run.createdAtUnixMs)
                          prismRunDuration(
                            (run.updatedAtUnixMs - run.createdAtUnixMs) ~/ 1000,
                            colors,
                          ),
                        const SizedBox(width: DsRunCard.statusGap),
                      ],
                      Flexible(
                        flex: 2,
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          widthFactor: 1,
                          child: _prismLiveStatusIndicator(
                            status,
                            tone,
                            pulsing:
                                run.isActive &&
                                !run.needsAttention &&
                                !run.isAwaitingDependency,
                          ),
                        ),
                      ),
                      if (widget.isPrismBacked &&
                          (run.canCancel ||
                              (run.opId.isNotEmpty &&
                                  _undone != run.opId))) ...[
                        const SizedBox(width: DsRunCard.menuGap),
                        MenuAnchor(
                          key: ValueKey((run.runId, run.opId)),
                          alignmentOffset: const Offset(-actionMenuWidth, 4),
                          style: MenuStyle(
                            alignment: AlignmentDirectional.bottomEnd,
                            fixedSize: const WidgetStatePropertyAll(
                              Size.fromWidth(actionMenuWidth),
                            ),
                            padding: const WidgetStatePropertyAll(
                              DsRunCard.menuPadding,
                            ),
                            backgroundColor: WidgetStatePropertyAll(
                              colors.surfaceRaised,
                            ),
                            surfaceTintColor: const WidgetStatePropertyAll(
                              Colors.transparent,
                            ),
                            side: WidgetStatePropertyAll(
                              BorderSide(color: colors.line),
                            ),
                            shape: WidgetStatePropertyAll(
                              ContinuousRoundedBorder(
                                borderRadius: BorderRadius.circular(
                                  DsRunCard.menuRadius,
                                ),
                              ),
                            ),
                          ),
                          menuChildren: [
                            if (run.canCancel)
                              MenuItemButton(
                                key: ValueKey('prism-cancel-${run.runId}'),
                                leadingIcon: const Icon(
                                  Icons.stop_circle_outlined,
                                  size: DsRunCard.stopIconSize,
                                ),
                                onPressed: _busy
                                    ? null
                                    : () => _act(undo: false),
                                child: Text(
                                  strings.isChinese ? '取消任务…' : 'Cancel task…',
                                ),
                              ),
                            if (run.opId.isNotEmpty && _undone != run.opId)
                              MenuItemButton(
                                key: ValueKey('prism-undo-${run.runId}'),
                                leadingIcon: const Icon(
                                  Icons.undo_rounded,
                                  size: DsRunCard.undoIconSize,
                                ),
                                onPressed: _busy
                                    ? null
                                    : () => _act(undo: true),
                                child: Text('${strings.prismUndo}…'),
                              ),
                          ],
                          builder: (context, menu, _) => LicoIconButton(
                            key: ValueKey('prism-actions-${run.runId}'),
                            tooltip: strings.moreActions,
                            size: LicoIconButtonSize.compact,
                            busy: _busy,
                            selected: menu.isOpen,
                            onPressed: _busy
                                ? null
                                : () =>
                                      menu.isOpen ? menu.close() : menu.open(),
                            icon: const Icon(Icons.more_horiz_rounded),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: DsRunCard.capsulesGap),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _prismMetadataRow(
                          key: ValueKey('prism-capsules-${run.runId}'),
                          roleLabel: roleLabel,
                          roleInk: roleInk,
                          metadataParts: [
                            if (modelLabel.isNotEmpty) modelLabel,
                            if (showEffort) effortLabel,
                            if (processLabel.isNotEmpty) processLabel,
                          ],
                          colors: colors,
                        ),
                      ),
                      if (run.isActive && widget.onFollowUpRun != null) ...[
                        const SizedBox(width: DsRunCard.menuGap),
                        Tooltip(
                          message: strings.prismFollowUpRun,
                          waitDuration: LicoMotion.tooltipWait,
                          child: Material(
                            color: colors.accentStrong.withAlpha(
                              DsComposerQueueSection.targetBadgeFillAlphaByte,
                            ),
                            borderRadius: BorderRadius.circular(
                              DsComposerQueueSection.actionRadius,
                            ),
                            child: InkWell(
                              key: ValueKey('prism-followup-${run.runId}'),
                              borderRadius: BorderRadius.circular(
                                DsComposerQueueSection.actionRadius,
                              ),
                              onTap: () => widget.onFollowUpRun!(run),
                              child: Padding(
                                padding:
                                    DsComposerQueueSection.targetBadgePadding,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.reply_rounded,
                                      size:
                                          DsComposerQueueSection.actionIconSize,
                                      color: colors.accentStrong,
                                    ),
                                    const SizedBox(
                                      width: DsComposerQueueSection.actionGap,
                                    ),
                                    Text(
                                      strings.prismFollowUpRun,
                                      maxLines: 1,
                                      style: TextStyle(
                                        color: colors.accentStrong,
                                        fontSize: DsRunCard.badgeFontSize,
                                        fontWeight: DsRunCard.badgeFontWeight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (bulletSteps.isNotEmpty) ...[
                    const SizedBox(height: DsRunCard.summaryGap),
                    _PrismStepBulletsSection(
                      id: run.runId,
                      steps: bulletSteps,
                      accentColor: tone,
                      tooltipMessage: run.runId,
                    ),
                  ],
                  if (run.isActive &&
                      !run.cancelRequested &&
                      run.pendingApprovals.isNotEmpty)
                    PrismRunApprovals(
                      conversationId: widget.conversationId,
                      run: run,
                    ),
                  if (_failed)
                    Padding(
                      padding: DsRunCard.failurePadding,
                      child: Text(
                        strings.prismActionFailed,
                        style: TextStyle(
                          color: colors.error,
                          fontSize: DsRunCard.failureFontSize,
                        ),
                      ),
                    ),
                  if (_undone == run.opId)
                    Text(
                      strings.prismUndone,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: DsRunCard.undoneFontSize,
                      ),
                    ),
                  if (!widget.isPrismBacked)
                    const SizedBox(height: DsRunCard.summaryGap),
                ],
              ),
            ),
            if (widget.delegatedPrompt.trim().isNotEmpty)
              _PrismPromptSection(
                runId: run.runId,
                prompt: widget.delegatedPrompt.trim(),
              ),
            if (widget.isPrismBacked)
              PrismActivitySection(
                conversationId: widget.conversationId,
                runId: run.runId,
              ),
          ],
        ),
      ),
    );
  }
}

final class _PrismPromptSection extends StatefulWidget {
  const _PrismPromptSection({required this.runId, required this.prompt});

  final String runId;
  final String prompt;

  @override
  State<_PrismPromptSection> createState() => _PrismPromptSectionState();
}

final class _PrismPromptSectionState extends State<_PrismPromptSection> {
  bool _expanded = false;
  bool _copied = false;

  Future<void> _copyPrompt() async {
    await Clipboard.setData(ClipboardData(text: widget.prompt));
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(
          height: DsPrismPromptSection.dividerHeight,
          color: colors.line.withValues(
            alpha: DsPrismPromptSection.dividerAlpha,
          ),
        ),
        PrismDisclosureHeader(
          key: Key('prism-prompt-disclosure-${widget.runId}'),
          icon: Icons.notes_rounded,
          label: strings.prismDelegatedPrompt,
          expanded: _expanded,
          onToggle: () => setState(() => _expanded = !_expanded),
          action: _expanded
              ? LicoIconButton(
                  key: Key('prism-prompt-copy-${widget.runId}'),
                  tooltip: _copied
                      ? (strings.isChinese ? '已复制' : 'Copied')
                      : (strings.isChinese ? '复制' : 'Copy'),
                  onPressed: _copyPrompt,
                  size: LicoIconButtonSize.compact,
                  icon: Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: DsPrismPromptSection.actionIconSize,
                  ),
                )
              : null,
        ),
        if (_expanded)
          Padding(
            padding: DsPrismPromptSection.outerPadding,
            child: DecoratedBox(
              decoration: continuousHairlineDecoration(
                color: colors.background.withValues(
                  alpha: colors.isDark
                      ? DsPrismPromptSection.darkExpandedFillAlpha
                      : DsPrismPromptSection.lightExpandedFillAlpha,
                ),
                stroke: colors.line,
                borderRadius: BorderRadius.circular(
                  DsPrismPromptSection.expandedRadius,
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: DsPrismPromptSection.expandedMaxHeight,
                ),
                child: SingleChildScrollView(
                  padding: DsPrismPromptSection.scrollPadding,
                  child: Text(
                    redactConversationPaths(widget.prompt),
                    key: Key('prism-prompt-body-${widget.runId}'),
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: DsPrismPromptSection.expandedFontSize,
                      height: DsPrismPromptSection.expandedLineHeight,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
