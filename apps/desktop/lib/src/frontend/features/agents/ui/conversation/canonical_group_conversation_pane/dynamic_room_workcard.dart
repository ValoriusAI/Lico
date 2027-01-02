import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/persistent_turn_diagnostic.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/prism_tree.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/acativa_renderer_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_bubble.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_bubble_edge_glow.dart';
import 'package:licoup/src/frontend/features/continuous_assistant/continuous_assistant_host_scope.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/agent_brand_icon.dart';
import 'package:licoup/src/frontend/shared/ui/lico_icon_button.dart';
import 'package:licoup/src/frontend/shared/ui/lico_loading_indicator.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/lico_pane_card.dart';
import 'package:licoup/src/frontend/shared/ui/lico_status_dot.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';
import 'package:licoup/src/presentation/conversation/prism_tree_providers.dart';

import 'prism_approvals.dart';
import 'prism_disclosure_header.dart';
import 'room_blackboard.dart';

/// Scopes a callback that opens the third-column Prism Room and focuses a
/// specific run card when a workcard in the conversation timeline is tapped.
final class PrismRoomFocusScope extends InheritedWidget {
  const PrismRoomFocusScope({
    super.key,
    required this.onFocusRun,
    required super.child,
  });

  final ValueChanged<String> onFocusRun;

  static ValueChanged<String>? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PrismRoomFocusScope>()
      ?.onFocusRun;

  @override
  bool updateShouldNotify(PrismRoomFocusScope oldWidget) =>
      onFocusRun != oldWidget.onFocusRun;
}

class DynamicRoomWorkcard extends StatefulWidget {
  const DynamicRoomWorkcard({
    super.key,
    required this.message,
    this.conversationId = '',
    this.target,
    this.initiallyExpanded = true,
    this.onFocusInPrismRoom,
  });

  final AgentConversationMessage message;

  /// Canonical room id used to resolve the native activity tree lazily.
  final String conversationId;

  /// Real scanned target carrying the persisted modelCatalog for Pretty Print.
  final TargetCandidate? target;

  /// Workcards start expanded by default so conclusions are immediately readable.
  final bool initiallyExpanded;

  /// Optional explicit handler to open Prism Room and jump to this card's run.
  /// Falls back to [PrismRoomFocusScope.maybeOf] when omitted.
  final ValueChanged<String>? onFocusInPrismRoom;

  @override
  State<DynamicRoomWorkcard> createState() => _DynamicRoomWorkcardState();
}

class _DynamicRoomWorkcardState extends State<DynamicRoomWorkcard> {
  static const _bandPadding = DsDynamicRoomWorkcard.bandPadding;

  late bool _expanded = widget.initiallyExpanded;
  bool _userToggled = false;
  bool _hovered = false;

  @override
  void didUpdateWidget(covariant DynamicRoomWorkcard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldWork = oldWidget.message.workcard;
    final nextWork = widget.message.workcard;
    if (oldWidget.initiallyExpanded != widget.initiallyExpanded &&
        !_userToggled &&
        nextWork?.status == RoomWorkStatus.completed) {
      _expanded = widget.initiallyExpanded;
    }
    final oldRun = oldWidget.message.prismRunId?.trim() ?? '';
    final nextRun = widget.message.prismRunId?.trim() ?? '';
    // The settled specialist-turn event is the native terminal notification;
    // refresh only that run's lazy tree instead of polling for it.
    if (oldRun.isNotEmpty &&
        oldRun == nextRun &&
        oldWork?.status == RoomWorkStatus.running &&
        nextWork?.status != RoomWorkStatus.running) {
      final conversationId = _resolvedConversationId();
      if (conversationId.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final container = _maybeContainer(context);
          if (container == null) return;
          container.invalidate(
            prismTreeProvider((conversationId: conversationId, runId: nextRun)),
          );
        });
      }
    }
  }

  ProviderContainer? _maybeContainer(BuildContext context) {
    try {
      return ProviderScope.containerOf(context, listen: false);
    } on Object {
      return null;
    }
  }

  String _resolvedConversationId() {
    final explicit = widget.conversationId.trim();
    if (explicit.isNotEmpty) return explicit;
    final scope =
        context
                .getElementForInheritedWidgetOfExactType<
                  ContinuousAssistantHostScope
                >()
                ?.widget
            as ContinuousAssistantHostScope?;
    return scope?.conversationId.trim() ?? '';
  }

  String _resolvedConversationIdInBuild(BuildContext context) {
    final explicit = widget.conversationId.trim();
    if (explicit.isNotEmpty) return explicit;
    return ContinuousAssistantHostScope.maybeOf(context)?.conversationId
            .trim() ??
        '';
  }

  void _toggleExpanded() {
    setState(() {
      _userToggled = true;
      _expanded = !_expanded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final runId = message.prismRunId?.trim() ?? '';
    final hasActivity = runId.isNotEmpty;
    final hasDetails = message.text.isNotEmpty || hasActivity;
    final conversationId = _resolvedConversationIdInBuild(context);
    final canUseProvider =
        hasActivity &&
        conversationId.isNotEmpty &&
        _maybeContainer(context) != null;

    // Keep expanded Markdown and the lazy tree stable across progress updates.
    final details = _reveal(
      context,
      _expanded && hasDetails
          ? _buildDetails(
              context,
              conversationId: conversationId,
              runId: runId,
              canUseProvider: canUseProvider,
            )
          : const SizedBox.shrink(),
    );
    Widget buildCard(PrismLiveRun? liveRun) => _buildCard(
      context,
      conversationId: conversationId,
      runId: runId,
      liveRun: liveRun,
      hasDetails: hasDetails,
      details: details,
    );
    if (!canUseProvider) return buildCard(null);
    return Consumer(
      builder: (context, ref, _) {
        final liveRun = ref.watch(
          prismLiveRunProvider((conversationId: conversationId, runId: runId)),
        );
        return buildCard(liveRun);
      },
    );
  }

  Widget _buildCard(
    BuildContext context, {
    required String conversationId,
    required String runId,
    required PrismLiveRun? liveRun,
    required bool hasDetails,
    required Widget details,
  }) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final message = widget.message;
    final work = message.workcard!;
    final radius = BorderRadius.circular(DsDynamicRoomWorkcard.cardRadius);
    final activeRun =
        work.status == RoomWorkStatus.running &&
            liveRun != null &&
            liveRun.isActive
        ? liveRun
        : null;
    final (statusTitle, tone, icon) = switch (work.status) {
      RoomWorkStatus.running when liveRun?.cancelRequested == true => (
        strings.dynamicRoomCancelling,
        colors.warning,
        null,
      ),
      _ when liveRun?.state == 'cancelled' => (
        strings.dynamicRoomCancelled,
        colors.textMuted,
        Icons.cancel_outlined,
      ),
      RoomWorkStatus.running when liveRun?.isWaitingApproval == true => (
        strings.dynamicRoomWaitingApproval,
        colors.warning,
        null,
      ),
      RoomWorkStatus.running when liveRun?.isVerifying == true => (
        strings.dynamicRoomVerifying,
        colors.selectionInk,
        null,
      ),
      RoomWorkStatus.running when liveRun?.isQueued == true => (
        strings.dynamicRoomQueued,
        colors.textSecondary,
        null,
      ),
      RoomWorkStatus.running when liveRun?.stalled == true => (
        strings.dynamicRoomStalled,
        colors.warning,
        null,
      ),
      RoomWorkStatus.running => (message.cardTitle, colors.selectionInk, null),
      RoomWorkStatus.completed => (
        message.cardTitle,
        colors.success,
        Icons.check_circle_rounded,
      ),
      RoomWorkStatus.failed => (
        message.cardTitle,
        colors.error,
        Icons.error_outline_rounded,
      ),
      RoomWorkStatus.escalated => (
        message.cardTitle,
        colors.warning,
        Icons.north_east_rounded,
      ),
    };
    final rawModel = work.model.isNotEmpty
        ? work.model
        : (message.runtimeModel.isNotEmpty
              ? message.runtimeModel
              : (liveRun?.model ?? ''));
    final rawEffort = message.workcardReasoningEffort.isNotEmpty
        ? message.workcardReasoningEffort
        : (message.runtimeReasoningEffort.isNotEmpty
              ? message.runtimeReasoningEffort
              : (liveRun?.reasoningEffort ?? ''));
    final prettyRuntime = prettyPrintPersistedModelAndEffort(
      target: widget.target,
      rawModel: rawModel,
      rawEffort: rawEffort,
      formatEffort: strings.reasoningEffortOptionLabel,
    );
    final showModel =
        prettyRuntime.modelLabel.isNotEmpty &&
        !message.participantLabel.toLowerCase().contains(
          prettyRuntime.modelLabel.toLowerCase(),
        );
    final effort = prettyRuntime.effortLabel;
    // A waiting request says what it is about on its own line.
    final summary = activeRun == null || activeRun.pendingApprovals.isNotEmpty
        ? ''
        : prismLiveProgressSummary(activeRun, strings);
    final commentary =
        activeRun == null || activeRun.pendingApprovals.isNotEmpty
        ? ''
        : strings.localizeRuntimeProgressText(
            redactConversationPaths(activeRun.latestCommentary.trim()),
          );
    final distinctSummary = summary.isNotEmpty && summary == commentary
        ? ''
        : summary;
    final showSubtitle =
        distinctSummary.isNotEmpty ||
        (message.cardSubtitle.isNotEmpty &&
            !(_expanded &&
                message.text.trim().isNotEmpty &&
                message.cardSubtitle.trim() == message.text.trim()));
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message.participantLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.text,
            fontWeight: DsDynamicRoomWorkcard.participantFontWeight,
            fontSize: DsDynamicRoomWorkcard.participantFontSize,
          ),
        ),
        const SizedBox(height: DsDynamicRoomWorkcard.runtimeStatusGap),
        Wrap(
          spacing: DsDynamicRoomWorkcard.infoSpacing,
          runSpacing: DsDynamicRoomWorkcard.infoRunSpacing,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (showModel) _workcardChip(prettyRuntime.modelLabel, colors),
            if (effort.isNotEmpty) _workcardChip(effort, colors),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon == null)
                  LicoStatusDot(
                    color: tone,
                    size: DsDynamicRoomWorkcard.statusDotSize,
                    pulsing: true,
                  )
                else
                  Icon(
                    icon,
                    color: tone,
                    size: DsDynamicRoomWorkcard.statusIconSize,
                  ),
                const SizedBox(width: DsDynamicRoomWorkcard.statusGap),
                Flexible(
                  child: Text(
                    statusTitle,
                    style: TextStyle(
                      fontSize: DsDynamicRoomWorkcard.statusFontSize,
                      fontWeight: DsDynamicRoomWorkcard.statusFontWeight,
                      color: tone,
                    ),
                  ),
                ),
              ],
            ),
            if (liveRun != null && liveRun.createdAtUnixMs > 0)
              if (activeRun != null)
                RepaintBoundary(
                  child: PrismElapsedBadge(
                    createdAtUnixMs: liveRun.createdAtUnixMs,
                  ),
                )
              else if (!liveRun.isActive &&
                  liveRun.updatedAtUnixMs - liveRun.createdAtUnixMs >= 1000)
                prismRunDuration(
                  (liveRun.updatedAtUnixMs - liveRun.createdAtUnixMs) ~/ 1000,
                  colors,
                ),
          ],
        ),
        if (commentary.isNotEmpty)
          Padding(
            padding: DsDynamicRoomWorkcard.commentaryPadding,
            child: Text.rich(
              _commentaryInlineMarkdownSpan(
                commentary,
                TextStyle(
                  color: colors.text,
                  fontSize: DsDynamicRoomWorkcard.commentaryFontSize,
                  height: DsDynamicRoomWorkcard.commentaryLineHeight,
                ),
                colors,
              ),
              key: Key('dynamic-room-workcard-live-commentary-$runId'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (showSubtitle)
          Padding(
            padding: EdgeInsets.only(
              top: commentary.isNotEmpty
                  ? DsDynamicRoomWorkcard.summaryWithCommentaryTopInset
                  : DsDynamicRoomWorkcard.summaryOnlyTopInset,
            ),
            child: Text(
              distinctSummary.isNotEmpty
                  ? distinctSummary
                  : message.cardSubtitle,
              key: distinctSummary.isNotEmpty
                  ? Key('dynamic-room-workcard-live-summary-$runId')
                  : null,
              maxLines: distinctSummary.isNotEmpty ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: commentary.isNotEmpty
                    ? colors.textMuted
                    : colors.textSecondary,
                fontSize: commentary.isNotEmpty
                    ? DsDynamicRoomWorkcard.summaryWithCommentaryFontSize
                    : DsDynamicRoomWorkcard.summaryOnlyFontSize,
                height: DsDynamicRoomWorkcard.summaryLineHeight,
              ),
            ),
          ),
      ],
    );
    final focusInPrismRoom =
        widget.onFocusInPrismRoom ?? PrismRoomFocusScope.maybeOf(context);
    final canFocusInPrismRoom = runId.isNotEmpty && focusInPrismRoom != null;
    void handleHeaderTap() {
      if (canFocusInPrismRoom) {
        focusInPrismRoom(runId);
      }
      if (hasDetails) {
        _toggleExpanded();
      }
    }

    final header = InkWell(
      key: Key('dynamic-room-workcard-toggle-${message.id}'),
      borderRadius: radius,
      onTap: (hasDetails || canFocusInPrismRoom) ? handleHeaderTap : null,
      excludeFromSemantics: true,
      child: Padding(
        padding: DsDynamicRoomWorkcard.headerPadding,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                key: Key('dynamic-room-workcard-semantics-${message.id}'),
                container: true,
                excludeSemantics: true,
                button: hasDetails || canFocusInPrismRoom,
                expanded: hasDetails ? _expanded : null,
                label: '${message.participantLabel}, $statusTitle',
                onTap: (hasDetails || canFocusInPrismRoom)
                    ? handleHeaderTap
                    : null,
                child: Row(
                  children: [
                    AgentBrandIcon(
                      target:
                          widget.target ??
                          TargetCandidate.synthesizedHistory(
                            message.participantAgentId,
                          ),
                      size: DsDynamicRoomWorkcard.agentTileSize,
                      iconSize: DsDynamicRoomWorkcard.agentIconSize,
                    ),
                    const SizedBox(width: DsDynamicRoomWorkcard.infoGap),
                    Expanded(child: info),
                  ],
                ),
              ),
            ),
            if (activeRun != null) ...[
              const SizedBox(width: DsDynamicRoomWorkcard.cancelGap),
              _cancelButton(context, activeRun, conversationId, runId),
              const SizedBox(width: DsDynamicRoomWorkcard.afterCancelGap),
            ],
            if (canFocusInPrismRoom) ...[
              LicoIconButton(
                key: Key('dynamic-room-workcard-focus-$runId'),
                tooltip: strings.prismFocusInRoom,
                size: LicoIconButtonSize.compact,
                onPressed: () => focusInPrismRoom(runId),
                icon: const Icon(Icons.open_in_new_rounded),
              ),
              if (hasDetails)
                const SizedBox(width: DsDynamicRoomWorkcard.statusGap),
            ],
            if (hasDetails)
              AnimatedRotation(
                turns: _expanded ? .5 : 0,
                duration: context.motion(LicoMotion.short),
                curve: LicoMotion.standard,
                child: Icon(
                  Icons.expand_more,
                  size: DsDynamicRoomWorkcard.disclosureIconSize,
                  color: colors.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
    final participantTarget =
        widget.target ??
        TargetCandidate.synthesizedHistory(message.participantAgentId);
    final bubbleGlowKey = messagingAgentBubbleGlowKey(participantTarget);
    final card = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: MessagingAgentBubble(
        key: Key('dynamic-room-workcard-surface-${message.id}'),
        borderRadius: radius,
        hovered: _hovered,
        agentKey: bubbleGlowKey,
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                if (activeRun != null &&
                    !activeRun.cancelRequested &&
                    activeRun.pendingApprovals.isNotEmpty)
                  Padding(
                    padding: _bandPadding,
                    child: PrismRunApprovals(
                      conversationId: conversationId,
                      run: activeRun,
                    ),
                  ),
                if (liveRun != null &&
                    liveRun.approvalDecisions.any((item) => item.delegated))
                  Padding(
                    padding: _bandPadding,
                    child: PrismDecisionTrail(
                      run: liveRun,
                      onStop: activeRun == null || !liveRun.canCancel
                          ? null
                          : () => _cancel(conversationId, runId),
                    ),
                  ),
                details,
              ],
            ),
          ),
        ),
      ),
    );
    return SizedBox(width: double.infinity, child: card);
  }

  Future<void> _cancel(String conversationId, String runId) async {
    final container = _maybeContainer(context);
    if (container == null) return;
    final agentLabel = widget.message.participantLabel.trim().isNotEmpty
        ? widget.message.participantLabel.trim()
        : widget.message.participantAgentId.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final dialogStrings = LicoStrings.of(dialogContext);
        final isZh = dialogStrings.isChinese;
        final title = isZh ? '确认取消当前专员任务？' : 'Cancel running specialist task?';
        final body = isZh
            ? (agentLabel.isNotEmpty
                  ? '取消后将中断 $agentLabel 当前正在执行的回合，已产生的部分输出会保留。'
                  : '取消后将中断当前正在执行的专员回合，已产生的部分输出会保留。')
            : (agentLabel.isNotEmpty
                  ? 'This will interrupt the in-flight turn for $agentLabel. Partial output will be preserved.'
                  : 'This will interrupt the in-flight specialist turn. Partial output will be preserved.');
        return AlertDialog(
          key: Key('dynamic-room-workcard-cancel-dialog-$runId'),
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              key: Key('dynamic-room-workcard-cancel-dismiss-$runId'),
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(isZh ? '继续运行' : 'Keep Running'),
            ),
            FilledButton(
              key: Key('dynamic-room-workcard-cancel-confirm-$runId'),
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
    if (confirmed != true || !mounted) return;
    unawaited(
      container
          .read(prismRoomRunsProvider(conversationId).notifier)
          .cancelRun(runId),
    );
  }

  Widget _cancelButton(
    BuildContext context,
    PrismLiveRun liveRun,
    String conversationId,
    String runId,
  ) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    return TextButton(
      key: Key('dynamic-room-workcard-cancel-$runId'),
      style: TextButton.styleFrom(
        foregroundColor: colors.textSecondary,
        backgroundColor: colors.isDark
            ? LicoPaneGlass.contentInnerCardRim
            : colors.text.withValues(
                alpha: DsDynamicRoomWorkcard.lightCancelButtonBackgroundAlpha,
              ),
        textStyle: const TextStyle(
          fontSize: DsDynamicRoomWorkcard.cancelButtonFontSize,
          fontWeight: DsDynamicRoomWorkcard.cancelButtonFontWeight,
        ),
        minimumSize: const Size(
          DsDynamicRoomWorkcard.cancelButtonMinWidth,
          DsDynamicRoomWorkcard.cancelButtonMinHeight,
        ),
        padding: DsDynamicRoomWorkcard.cancelButtonPadding,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: liveRun.canCancel
          ? () => _cancel(conversationId, runId)
          : null,
      child: liveRun.cancelRequested
          ? LicoLoadingIndicator(
              size: DsDynamicRoomWorkcard.cancelPendingSpinnerSize,
              color: colors.textMuted,
              semanticsLabel: strings.dynamicRoomCancelling,
            )
          : Text(strings.dynamicRoomCancelRun),
    );
  }

  Widget _buildDetails(
    BuildContext context, {
    required String conversationId,
    required String runId,
    required bool canUseProvider,
  }) {
    final colors = context.licoColors;
    final hasActivity = runId.isNotEmpty;
    final hasMarkdown = widget.message.text.isNotEmpty;
    final dividerColor = colors.isDark
        ? LicoPaneGlass.contentInnerCardRim
        : colors.line.withAlpha(
            DsDynamicRoomWorkcard.lightDetailsDividerAlphaByte,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(
          height: DsDynamicRoomWorkcard.detailsDividerHeight,
          color: dividerColor,
        ),
        if (hasMarkdown)
          Padding(
            key: Key(
              'dynamic-room-workcard-markdown-body-${widget.message.id}',
            ),
            padding: DsDynamicRoomWorkcard.detailsPadding,
            child: RoomMarkdown(
              data: widget.message.text,
              identity: 'workcard:${widget.message.id}',
            ),
          ),
        if (!hasMarkdown && hasActivity && canUseProvider)
          _PrismCommentaryTimelineSection(
            conversationId: conversationId,
            runId: runId,
            dividerColor: dividerColor,
          ),
        if (hasMarkdown && hasActivity)
          Divider(
            height: DsDynamicRoomWorkcard.activityDividerHeight,
            color: dividerColor,
          ),
        if (hasActivity)
          PrismActivitySection(
            key: ValueKey('prism-activity:$conversationId:$runId'),
            conversationId: conversationId,
            runId: runId,
            canUseProvider: canUseProvider,
          ),
      ],
    );
  }

  Widget _reveal(BuildContext context, Widget child) {
    final duration = context.motion(LicoMotion.medium);
    if (duration == Duration.zero) return child;
    return AnimatedSize(
      alignment: Alignment.topCenter,
      duration: duration,
      curve: LicoMotion.decelerate,
      child: child,
    );
  }
}

class _PrismCommentaryTimelineSection extends ConsumerWidget {
  const _PrismCommentaryTimelineSection({
    required this.conversationId,
    required this.runId,
    required this.dividerColor,
  });

  final String conversationId;
  final String runId;
  final Color dividerColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liveRun = ref.watch(
      prismLiveRunProvider((conversationId: conversationId, runId: runId)),
    );
    final items = liveRun?.commentaryLog ?? const <String>[];
    if (items.isEmpty) return const SizedBox.shrink();
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final isZh = strings.isChinese;
    return Column(
      key: Key('prism-commentary-timeline-$runId'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: DsPrismCommentaryTimelineSection.panelPadding,
          child: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isZh ? '阶段进展摘要' : 'Milestone Progress',
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: DsPrismCommentaryTimelineSection.titleFontSize,
                    fontWeight:
                        DsPrismCommentaryTimelineSection.titleFontWeight,
                  ),
                ),
                const SizedBox(
                  height: DsPrismCommentaryTimelineSection.listGap,
                ),
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    const SizedBox(
                      height: DsPrismCommentaryTimelineSection.entryGap,
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: DsPrismCommentaryTimelineSection.markerPadding,
                        child: Container(
                          width: DsPrismCommentaryTimelineSection.markerWidth,
                          height: DsPrismCommentaryTimelineSection.markerHeight,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i == items.length - 1
                                ? colors.selectionInk
                                : colors.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(
                        width: DsPrismCommentaryTimelineSection.textGap,
                      ),
                      Expanded(
                        child: Text.rich(
                          _commentaryInlineMarkdownSpan(
                            strings.localizeRuntimeProgressText(
                              redactConversationPaths(items[i]),
                            ),
                            TextStyle(
                              color: i == items.length - 1
                                  ? colors.text
                                  : colors.textSecondary,
                              fontSize: DsPrismCommentaryTimelineSection
                                  .entryFontSize,
                              height: DsPrismCommentaryTimelineSection
                                  .entryLineHeight,
                            ),
                            colors,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        Divider(
          height: DsPrismCommentaryTimelineSection.dividerHeight,
          color: dividerColor,
        ),
      ],
    );
  }
}

final RegExp _inlineCommentaryToken = RegExp(
  r'(``+)(.+?)\1|`([^`\n]+)`|\*\*([^*]+)\*\*|\[([^\]]+)\]\([^)]+\)',
);

TextSpan _commentaryInlineMarkdownSpan(
  String text,
  TextStyle baseStyle,
  LicoThemeColors colors,
) {
  final spans = <InlineSpan>[];
  var cursor = 0;
  final codeStyle = baseStyle.copyWith(
    fontFamily: 'SF Mono',
    fontFamilyFallback: const ['Menlo', 'Consolas', 'monospace'],
    fontSize: (baseStyle.fontSize ?? 12.5) - 0.5,
    backgroundColor: colors.surfaceSunken,
    color: colors.text,
  );
  for (final match in _inlineCommentaryToken.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, match.start)));
    }
    final multiCode = match.group(2);
    final singleCode = match.group(3);
    final boldText = match.group(4);
    final linkLabel = match.group(5);
    if (multiCode != null || singleCode != null) {
      final code = (multiCode ?? singleCode)!.trim();
      spans.add(TextSpan(text: ' $code ', style: codeStyle));
    } else if (boldText != null) {
      spans.add(
        TextSpan(
          text: boldText,
          style: baseStyle.copyWith(
            fontWeight: DsDynamicRoomWorkcard.commentaryBoldFontWeight,
            color: colors.text,
          ),
        ),
      );
    } else if (linkLabel != null) {
      spans.add(
        TextSpan(
          text: linkLabel,
          style: baseStyle.copyWith(color: colors.selectionInk),
        ),
      );
    }
    cursor = match.end;
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor)));
  }
  return TextSpan(style: baseStyle, children: spans);
}

Widget _workcardChip(String label, LicoThemeColors colors) => DecoratedBox(
  decoration: BoxDecoration(
    color: colors.isDark
        ? LicoPaneGlass.contentInnerCardRim
        : colors.text.withValues(
            alpha: DsDynamicRoomWorkcard.lightWorkcardChipAlpha,
          ),
    borderRadius: BorderRadius.circular(
      DsDynamicRoomWorkcard.workcardChipBorderRadius,
    ),
  ),
  child: Padding(
    padding: DsDynamicRoomWorkcard.workcardChipPadding,
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: colors.textSecondary,
        fontSize: DsDynamicRoomWorkcard.workcardChipFontSize,
      ),
    ),
  ),
);

final _progressToolName = RegExp(
  r'\btool(?:[ _]?name|[ _]call)?(?:\s*[:=]\s*|\s+)"?([a-z][\w-]*)',
  caseSensitive: false,
);
final _bareToolName = RegExp(r'^[a-zA-Z][\w-]*$');
final _wireApproval = RegExp(
  r'^[\w.-]+$|\b\w+(?:\.\w+){2,}\b|\bapproval_pending\b|\(\+\d+ bytes?\)|[{}\r\n]',
  caseSensitive: false,
);

/// Humanizes a single raw progress/step string so internal wire identifiers
/// (`agent.turn.processing`, `(+42 bytes)`, bare tool IDs) never leak to UI.
String prismHumanizeProgressText(
  String rawSummary,
  LicoStrings strings, {
  String rawKind = '',
  String runId = '',
}) {
  final kind = rawKind.trim().toLowerCase();
  final summary = rawSummary.trim();
  if (summary.isNotEmpty &&
      summary != runId &&
      !_wireApproval.hasMatch(summary) &&
      !_bareToolName.hasMatch(summary)) {
    final toolMatch = _progressToolName.firstMatch(summary)?.group(1);
    if (toolMatch != null && summary.toLowerCase().startsWith('tool')) {
      return '${strings.toolCall}: $toolMatch';
    }
    return strings.localizeRuntimeProgressText(
      redactConversationPaths(summary),
    );
  }
  final progress = '$kind $summary'.toLowerCase();
  if (progress.contains('approval_pending')) {
    return summary.isEmpty || _wireApproval.hasMatch(summary)
        ? strings.dynamicRoomWaitingApproval
        : strings.localizeRuntimeProgressText(redactConversationPaths(summary));
  }

  // Extract only the tool identifier. Arguments and raw events stay off the card.
  final toolName = _progressToolName.firstMatch(summary)?.group(1);
  if (toolName != null || kind.contains('tool')) {
    final name = toolName ?? (_bareToolName.hasMatch(summary) ? summary : '');
    return name.isEmpty ? strings.toolCall : '${strings.toolCall}: $name';
  }
  if (progress.contains('conversation.state.delta') ||
      progress.contains('dispatch.turn.bound')) {
    return strings.dynamicRoomLivePreparing;
  }
  if (progress.contains('processing') ||
      progress.contains('thinking') ||
      progress.contains('reasoning')) {
    return strings.dynamicRoomLiveThinking;
  }
  if (progress.contains('chunk') ||
      progress.contains('delta') ||
      progress.contains('message')) {
    return strings.dynamicRoomLiveResponding;
  }
  if (progress.contains('queued') || progress.contains('running')) {
    return strings.dynamicRoomLivePreparing;
  }
  return '';
}

String prismLiveProgressSummary(PrismLiveRun run, LicoStrings strings) {
  if (run.cancelRequested) return '';
  return prismHumanizeProgressText(
    run.lastProgressSummary,
    strings,
    rawKind: run.lastProgressKind,
    runId: run.runId,
  );
}

Widget prismRunDuration(int seconds, LicoThemeColors colors) {
  final label = seconds < 60
      ? '${seconds}s'
      : '${seconds ~/ 60}m ${(seconds % 60).toString().padLeft(2, '0')}s';
  return Text(
    label,
    maxLines: 1,
    style: TextStyle(
      color: colors.textMuted,
      fontSize: DsDynamicRoomWorkcard.prismRunDurationFontSize,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

class PrismElapsedBadge extends StatefulWidget {
  const PrismElapsedBadge({super.key, required this.createdAtUnixMs});

  final int createdAtUnixMs;

  @override
  State<PrismElapsedBadge> createState() => _PrismElapsedBadgeState();
}

class _PrismElapsedBadgeState extends State<PrismElapsedBadge> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsedMs =
        DateTime.now().millisecondsSinceEpoch - widget.createdAtUnixMs;
    return prismRunDuration(math.max(0, elapsedMs ~/ 1000), context.licoColors);
  }
}

class _PrismActivityUnavailable extends StatelessWidget {
  const _PrismActivityUnavailable();

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Padding(
      key: const Key('prism-tree-unavailable'),
      padding: DsPrismActivityUnavailable.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            strings.dynamicRoomNativeActivity,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: DsPrismActivityUnavailable.titleFontSize,
              fontWeight: DsPrismActivityUnavailable.titleFontWeight,
            ),
          ),
          const SizedBox(height: DsPrismActivityUnavailable.unavailableGap),
          Text(
            strings.dynamicRoomActivityUnavailable,
            style: TextStyle(
              color: colors.text,
              fontSize: DsPrismActivityUnavailable.unavailableFontSize,
              fontWeight: DsPrismActivityUnavailable.unavailableFontWeight,
            ),
          ),
          const SizedBox(height: DsPrismActivityUnavailable.detailGap),
          Text(
            strings.dynamicRoomActivityUnavailableDetail,
            style: TextStyle(
              color: colors.textMuted,
              fontSize: DsPrismActivityUnavailable.detailFontSize,
              height: DsPrismActivityUnavailable.detailLineHeight,
            ),
          ),
        ],
      ),
    );
  }
}

class PrismActivitySection extends StatefulWidget {
  const PrismActivitySection({
    super.key,
    required this.conversationId,
    required this.runId,
    this.canUseProvider = true,
  });

  final String conversationId;
  final String runId;
  final bool canUseProvider;

  @override
  State<PrismActivitySection> createState() => _PrismActivitySectionState();
}

class _PrismActivitySectionState extends State<PrismActivitySection> {
  bool _activityExpanded = false;

  void _toggleActivity() {
    setState(() => _activityExpanded = !_activityExpanded);
  }

  Widget _buildHeader(BuildContext context, {VoidCallback? onRefresh}) {
    final strings = LicoStrings.of(context);
    return PrismDisclosureHeader(
      key: const Key('prism-activity-disclosure'),
      icon: Icons.account_tree_outlined,
      label: strings.dynamicRoomNativeActivity,
      expanded: _activityExpanded,
      onToggle: _toggleActivity,
      action: _activityExpanded && onRefresh != null
          ? LicoIconButton(
              key: const Key('prism-tree-refresh'),
              tooltip: strings.refresh,
              size: LicoIconButtonSize.compact,
              icon: const Icon(
                Icons.refresh_rounded,
                size: DsPrismActivitySection.expandedRefreshIconSize,
              ),
              onPressed: onRefresh,
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_activityExpanded) {
      return _buildHeader(context);
    }
    if (!widget.canUseProvider) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [_buildHeader(context), const _PrismActivityUnavailable()],
      );
    }
    return _PrismActivityProviderBody(
      conversationId: widget.conversationId,
      runId: widget.runId,
      headerBuilder: (onRefresh) => _buildHeader(context, onRefresh: onRefresh),
    );
  }
}

class _PrismActivityProviderBody extends ConsumerStatefulWidget {
  const _PrismActivityProviderBody({
    required this.conversationId,
    required this.runId,
    required this.headerBuilder,
  });

  final String conversationId;
  final String runId;
  final Widget Function(VoidCallback onRefresh) headerBuilder;

  @override
  ConsumerState<_PrismActivityProviderBody> createState() =>
      _PrismActivityProviderBodyState();
}

class _PrismActivityProviderBodyState
    extends ConsumerState<_PrismActivityProviderBody> {
  static const int _liveRefreshThrottleMs = 2500;

  final Set<String> _collapsedNodeIds = <String>{};
  final Set<String> _expandedDetailIds = <String>{};
  int _lastLiveRefreshMs = 0;

  PrismTreeKey get _treeKey =>
      (conversationId: widget.conversationId, runId: widget.runId);

  void _toggleNode(String nodeId) {
    setState(() {
      if (!_collapsedNodeIds.add(nodeId)) {
        _collapsedNodeIds.remove(nodeId);
      }
    });
  }

  void _toggleDetail(String nodeId) {
    setState(() {
      if (!_expandedDetailIds.add(nodeId)) {
        _expandedDetailIds.remove(nodeId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final provider = prismTreeProvider(_treeKey);
    ref.listen<PrismLiveRun?>(prismLiveRunProvider(_treeKey), (previous, next) {
      if (next == null) return;
      final becameTerminal = (previous?.isActive ?? false) && !next.isActive;
      if (becameTerminal) {
        ref.invalidate(provider);
        return;
      }
      if (!next.isActive ||
          next.progressEventsCount <= (previous?.progressEventsCount ?? 0)) {
        return;
      }
      final kind = next.lastProgressKind.toLowerCase();
      if (kind.contains('chunk') || kind.contains('delta')) {
        return;
      }
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (nowMs - _lastLiveRefreshMs < _liveRefreshThrottleMs) {
        return;
      }
      _lastLiveRefreshMs = nowMs;
      ref.invalidate(provider);
    });
    final header = widget.headerBuilder(() => ref.invalidate(provider));
    final async = ref.watch(provider);
    final data = async.value;
    final hasError = async.hasError;
    final error = hasError ? async.error : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        if (async.isLoading && data != null)
          const Padding(
            padding: DsPrismActivityProviderBody.refreshProgressPadding,
            child: LinearProgressIndicator(
              minHeight: DsPrismActivityProviderBody.refreshProgressMinHeight,
            ),
          ),
        if (async.isLoading && !async.hasValue)
          _loadingState(strings, colors)
        else if (hasError)
          _errorState(strings, colors, error)
        else if (data == null)
          _loadingState(strings, colors)
        else
          _dataState(strings, colors, data),
      ],
    );
  }

  Widget _loadingState(LicoStrings strings, LicoThemeColors colors) {
    return Padding(
      key: const Key('prism-tree-loading'),
      padding: DsPrismActivityProviderBody.initialLoadingPadding,
      child: Row(
        children: [
          LicoLoadingIndicator(
            size: DsPrismActivityProviderBody.initialSpinnerSize,
            strokeWidth: DsPrismActivityProviderBody.initialSpinnerStrokeWidth,
            color: colors.textMuted,
          ),
          const SizedBox(width: DsPrismActivityProviderBody.loadingLabelGap),
          Expanded(
            child: Text(
              strings.dynamicRoomActivityLoading,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: DsPrismActivityProviderBody.initialLoadingFontSize,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorState(
    LicoStrings strings,
    LicoThemeColors colors,
    Object? error,
  ) {
    final code = prismFailureCode(error ?? const FormatException());
    if (code == 'prism_context_unavailable') {
      return Padding(
        key: const Key('prism-tree-unavailable'),
        padding: DsPrismActivityProviderBody.errorUnavailablePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              strings.dynamicRoomActivityUnavailable,
              style: TextStyle(
                color: colors.text,
                fontSize:
                    DsPrismActivityProviderBody.errorUnavailableTitleFontSize,
                fontWeight:
                    DsPrismActivityProviderBody.errorUnavailableTitleFontWeight,
              ),
            ),
            const SizedBox(
              height: DsPrismActivityProviderBody.errorUnavailableDetailGap,
            ),
            Text(
              strings.dynamicRoomActivityUnavailableDetail,
              style: TextStyle(
                color: colors.textMuted,
                fontSize:
                    DsPrismActivityProviderBody.errorUnavailableDetailFontSize,
                height: DsPrismActivityProviderBody
                    .errorUnavailableDetailLineHeight,
              ),
            ),
            const SizedBox(
              height: DsPrismActivityProviderBody.unavailableRetryGap,
            ),
            TextButton(
              key: const Key('prism-tree-retry'),
              onPressed: () => ref.invalidate(prismTreeProvider(_treeKey)),
              child: Text(strings.retry),
            ),
          ],
        ),
      );
    }
    return Padding(
      key: const Key('prism-tree-error'),
      padding: DsPrismActivityProviderBody.failurePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            strings.dynamicRoomActivityFailed,
            style: TextStyle(
              color: colors.error,
              fontSize: DsPrismActivityProviderBody.failureFontSize,
            ),
          ),
          const SizedBox(height: DsPrismActivityProviderBody.retryGap),
          TextButton(
            key: const Key('prism-tree-retry'),
            onPressed: () => ref.invalidate(prismTreeProvider(_treeKey)),
            child: Text(strings.retry),
          ),
        ],
      ),
    );
  }

  Widget _dataState(
    LicoStrings strings,
    LicoThemeColors colors,
    PrismTreeViewState data,
  ) {
    final coverage = data.coverage.trim().toLowerCase();
    if (coverage == 'unavailable') {
      return Padding(
        key: const Key('prism-tree-unavailable'),
        padding: DsPrismActivityProviderBody.unavailablePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              strings.dynamicRoomActivityUnavailable,
              style: TextStyle(
                color: colors.text,
                fontSize: DsPrismActivityProviderBody.unavailableTitleFontSize,
                fontWeight:
                    DsPrismActivityProviderBody.unavailableTitleFontWeight,
              ),
            ),
            const SizedBox(
              height: DsPrismActivityProviderBody.unavailableDetailGap,
            ),
            Text(
              strings.dynamicRoomActivityUnavailableDetail,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: DsPrismActivityProviderBody.unavailableDetailFontSize,
                height: DsPrismActivityProviderBody.unavailableDetailLineHeight,
              ),
            ),
          ],
        ),
      );
    }
    if (data.nodes.isEmpty) {
      return Padding(
        key: const Key('prism-tree-empty'),
        padding: DsPrismActivityProviderBody.emptyPadding,
        child: Text(
          strings.dynamicRoomActivityEmpty,
          style: TextStyle(
            color: colors.textMuted,
            fontSize: DsPrismActivityProviderBody.emptyFontSize,
          ),
        ),
      );
    }
    final rows = _flattenVisibleRows(data.nodes, _collapsedNodeIds);
    final plaintextRecords = prismPlaintextRecordsFor(data.nodes);
    final maxHeight = (MediaQuery.sizeOf(context).height * .38).clamp(
      160.0,
      340.0,
    );
    final hasValidRollup = _hasAnyUsageMetric(data.rollup);
    final needsInnerTreeScroll = rows.length > 8 || plaintextRecords.length > 6;
    final treeList = ListView(
      key: Key('prism-tree-list-${widget.runId}'),
      shrinkWrap: true,
      primary: false,
      physics: needsInnerTreeScroll
          ? const ClampingScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      padding: DsPrismActivityProviderBody.treePadding,
      children: [
        for (final row in rows)
          _PrismNodeRow(
            row: row,
            detail: prismNodeDetailFor(data.nodes, row.node.id),
            expanded: !_collapsedNodeIds.contains(row.node.id),
            detailExpanded: _expandedDetailIds.contains(row.node.id),
            onToggle: () => _toggleNode(row.node.id),
            onToggleDetail: () => _toggleDetail(row.node.id),
            colors: colors,
            strings: strings,
          ),
        if (plaintextRecords.isNotEmpty)
          _PrismPlaintextTranscriptSection(
            records: plaintextRecords,
            colors: colors,
            strings: strings,
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasValidRollup)
          Padding(
            padding: DsPrismActivityProviderBody.coveragePadding,
            child: Wrap(
              spacing: DsPrismActivityProviderBody.coverageSpacing,
              runSpacing: DsPrismActivityProviderBody.coverageRunSpacing,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _coverageBadge(strings, colors, data.coverage),
                _PrismStructuredUsageBar(
                  key: const Key('prism-tree-usage'),
                  usage: data.rollup!,
                  strings: strings,
                  colors: colors,
                ),
              ],
            ),
          ),
        if (needsInnerTreeScroll)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: _WorkcardScrollBoundaryHandoff(child: treeList),
          )
        else
          treeList,
        if (data.loadingMore)
          Padding(
            padding: DsPrismActivityProviderBody.loadMoreProgressPadding,
            child: Row(
              key: const Key('prism-tree-load-more-loading'),
              children: [
                LicoLoadingIndicator(
                  size: DsPrismActivityProviderBody.loadMoreSpinnerSize,
                  strokeWidth:
                      DsPrismActivityProviderBody.loadMoreSpinnerStrokeWidth,
                  color: colors.textMuted,
                ),
                const SizedBox(
                  width: DsPrismActivityProviderBody.loadMoreLabelGap,
                ),
                Text(
                  strings.dynamicRoomActivityLoading,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize:
                        DsPrismActivityProviderBody.loadMoreProgressFontSize,
                  ),
                ),
              ],
            ),
          )
        else if (data.loadMoreFailure.isNotEmpty)
          Padding(
            padding: DsPrismActivityProviderBody.loadMoreErrorPadding,
            child: Row(
              key: const Key('prism-tree-load-more-error'),
              children: [
                Expanded(
                  child: Text(
                    strings.dynamicRoomActivityLoadMoreFailed,
                    style: TextStyle(
                      color: colors.error,
                      fontSize:
                          DsPrismActivityProviderBody.loadMoreErrorFontSize,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('prism-tree-load-more-retry'),
                  onPressed: () {
                    unawaited(
                      ref.read(prismTreeProvider(_treeKey).notifier).loadMore(),
                    );
                  },
                  child: Text(strings.retry),
                ),
              ],
            ),
          )
        else if (data.hasMore)
          Padding(
            padding: DsPrismActivityProviderBody.loadMoreActionPadding,
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('prism-tree-load-more'),
                onPressed: () {
                  unawaited(
                    ref.read(prismTreeProvider(_treeKey).notifier).loadMore(),
                  );
                },
                child: Text(strings.dynamicRoomActivityLoadMore),
              ),
            ),
          ),
        const SizedBox(height: DsPrismActivityProviderBody.loadMoreBottomGap),
      ],
    );
  }

  Widget _coverageBadge(
    LicoStrings strings,
    LicoThemeColors colors,
    String coverage,
  ) {
    final tone = _coverageTone(coverage, colors);
    return Tooltip(
      message: strings.dynamicRoomCoverageLabel(coverage),
      child: DecoratedBox(
        key: const Key('prism-tree-coverage'),
        decoration: BoxDecoration(
          color: tone.withValues(
            alpha: DsPrismActivityProviderBody.coverageBadgeAlpha,
          ),
          borderRadius: BorderRadius.circular(
            DsPrismActivityProviderBody.coverageBadgeBorderRadius,
          ),
        ),
        child: Padding(
          padding: DsPrismActivityProviderBody.coverageBadgePadding,
          child: Icon(
            Icons.equalizer_rounded,
            size: DsPrismActivityProviderBody.coverageBadgeIconSize,
            color: tone,
          ),
        ),
      ),
    );
  }
}

bool _hasAnyUsageMetric(PrismUsage? usage) =>
    usage != null &&
    (usage.input != null ||
        usage.output != null ||
        usage.cacheRead != null ||
        (usage.cacheWrite != null && usage.cacheWrite! > 0));

String _formatTokenNumber(int value) {
  final raw = value.toString();
  final buffer = StringBuffer();
  for (var index = 0; index < raw.length; index++) {
    final fromEnd = raw.length - index;
    buffer.write(raw[index]);
    if (fromEnd > 1 && fromEnd % 3 == 1) {
      buffer.write(',');
    }
  }
  return buffer.toString();
}

class _PrismStructuredUsageBar extends StatelessWidget {
  const _PrismStructuredUsageBar({
    super.key,
    required this.usage,
    required this.strings,
    required this.colors,
  });

  final PrismUsage usage;
  final LicoStrings strings;
  final LicoThemeColors colors;

  @override
  Widget build(BuildContext context) {
    final zh = strings.isChinese;
    final items = <({IconData icon, String label, int count})>[
      if (usage.input != null)
        (
          icon: Icons.south_west_rounded,
          label: zh ? '输入' : 'In',
          count: usage.input!,
        ),
      if (usage.output != null)
        (
          icon: Icons.north_east_rounded,
          label: zh ? '输出' : 'Out',
          count: usage.output!,
        ),
      if (usage.cacheRead != null)
        (
          icon: Icons.bolt_rounded,
          label: zh ? '缓存' : 'Cache',
          count: usage.cacheRead!,
        ),
      if (usage.cacheWrite != null && usage.cacheWrite! > 0)
        (
          icon: Icons.save_alt_rounded,
          label: zh ? '写入' : 'Write',
          count: usage.cacheWrite!,
        ),
    ];
    return Wrap(
      spacing: DsPrismStructuredUsageBar.spacing,
      runSpacing: DsPrismStructuredUsageBar.runSpacing,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final item in items)
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.isDark
                  ? DsPrismStructuredUsageBar.darkFillColor
                  : colors.text.withValues(
                      alpha: DsPrismStructuredUsageBar.lightFillAlpha,
                    ),
              borderRadius: BorderRadius.circular(
                DsPrismStructuredUsageBar.borderRadius,
              ),
              border: Border.all(
                color: colors.isDark
                    ? DsPrismStructuredUsageBar.borderDarkColor
                    : colors.line.withValues(
                        alpha: DsPrismStructuredUsageBar.lightBorderAlpha,
                      ),
                width: DsPrismStructuredUsageBar.outlineWidth,
              ),
            ),
            child: Padding(
              padding: DsPrismStructuredUsageBar.padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.icon,
                    size: DsPrismStructuredUsageBar.iconSize,
                    color: colors.textMuted,
                  ),
                  const SizedBox(width: DsPrismStructuredUsageBar.labelGap),
                  Text(
                    item.label,
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: DsPrismStructuredUsageBar.labelFontSize,
                      fontWeight: DsPrismStructuredUsageBar.labelFontWeight,
                    ),
                  ),
                  const SizedBox(width: DsPrismStructuredUsageBar.countGap),
                  Text(
                    _formatTokenNumber(item.count),
                    style: TextStyle(
                      color: colors.text,
                      fontSize: DsPrismStructuredUsageBar.countFontSize,
                      fontWeight: DsPrismStructuredUsageBar.countFontWeight,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

Color _coverageTone(String coverage, LicoThemeColors colors) =>
    switch (coverage.trim().toLowerCase()) {
      'observed' => colors.success,
      'partial' || 'unverified' => colors.warning,
      'unsupported' || 'unavailable' => colors.error,
      _ => colors.textMuted,
    };

Color _nodeStateTone(String state, LicoThemeColors colors) =>
    switch (state.trim().toLowerCase()) {
      'running' => colors.selectionInk,
      'completed' => colors.success,
      'failed' => colors.error,
      'cancelled' || 'interrupted' => colors.warning,
      _ => colors.textMuted,
    };

String? _formatPrismUsage(PrismUsage? usage, LicoStrings strings) {
  if (usage == null) return null;
  final parts = <String>[
    if (usage.input != null)
      strings.dynamicRoomUsageField('input', usage.input!),
    if (usage.output != null)
      strings.dynamicRoomUsageField('output', usage.output!),
    if (usage.cacheRead != null)
      strings.dynamicRoomUsageField('cacheRead', usage.cacheRead!),
    if (usage.cacheWrite != null)
      strings.dynamicRoomUsageField('cacheWrite', usage.cacheWrite!),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

typedef _PrismRow = ({PrismNode node, int depth, bool hasChildren});

/// Iteratively flattens the visible tree rows in depth-first pre-order.
List<_PrismRow> _flattenVisibleRows(
  List<PrismNode> nodes,
  Set<String> collapsedNodeIds,
) {
  final knownIds = <String>{for (final node in nodes) node.id};
  final children = <String, List<PrismNode>>{};
  final roots = <PrismNode>[];
  for (final node in nodes) {
    final parentId = node.parentId;
    if (parentId != null && knownIds.contains(parentId)) {
      children.putIfAbsent(parentId, () => <PrismNode>[]).add(node);
    } else {
      roots.add(node);
    }
  }
  final rows = <_PrismRow>[];
  final visited = <String>{};
  final stack = <(PrismNode, int)>[];
  for (var index = roots.length - 1; index >= 0; index -= 1) {
    stack.add((roots[index], 0));
  }
  while (stack.isNotEmpty) {
    final (node, depth) = stack.removeLast();
    if (!visited.add(node.id)) continue;
    final nodeChildren = children[node.id] ?? const <PrismNode>[];
    rows.add((node: node, depth: depth, hasChildren: nodeChildren.isNotEmpty));
    if (!collapsedNodeIds.contains(node.id)) {
      for (var index = nodeChildren.length - 1; index >= 0; index -= 1) {
        stack.add((nodeChildren[index], depth + 1));
      }
    }
  }
  return rows;
}

class _PrismNodeRow extends StatelessWidget {
  const _PrismNodeRow({
    required this.row,
    required this.detail,
    required this.expanded,
    required this.detailExpanded,
    required this.onToggle,
    required this.onToggleDetail,
    required this.colors,
    required this.strings,
  });

  final _PrismRow row;
  final PrismNodeDetail? detail;
  final bool expanded;
  final bool detailExpanded;
  final VoidCallback onToggle;
  final VoidCallback onToggleDetail;
  final LicoThemeColors colors;
  final LicoStrings strings;

  @override
  Widget build(BuildContext context) {
    final node = row.node;
    final label = node.label.trim().isEmpty
        ? strings.dynamicRoomNativeActivity
        : node.label.trim();
    final stateLabel = strings.dynamicRoomNodeStateLabel(node.state);
    final coverageLabel = strings.dynamicRoomCoverageLabel(node.coverage);
    final hasUsage = _hasAnyUsageMetric(node.usage);
    final usageSummary = hasUsage
        ? _formatPrismUsage(node.usage, strings)
        : null;
    final semanticLabel = [
      label,
      stateLabel,
      coverageLabel,
      ?usageSummary,
    ].join(', ');
    final tone = _nodeStateTone(node.state, colors);
    final coverageTone = _coverageTone(node.coverage, colors);
    final hasDetail =
        detail != null &&
        (detail!.input.trim().isNotEmpty ||
            (detail!.output?.trim().isNotEmpty ?? false));
    final interactive = row.hasChildren || hasDetail;
    void handleTap() {
      if (hasDetail) {
        onToggleDetail();
      } else if (row.hasChildren) {
        onToggle();
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          key: Key('prism-tree-node-${node.id}'),
          container: true,
          excludeSemantics: true,
          button: interactive,
          expanded: hasDetail
              ? detailExpanded
              : (row.hasChildren ? expanded : null),
          label: semanticLabel,
          onTap: interactive ? handleTap : null,
          child: InkWell(
            key: Key('prism-tree-node-toggle-${node.id}'),
            onTap: interactive ? handleTap : null,
            child: Padding(
              padding: EdgeInsets.only(
                left: 10 + row.depth * 16,
                right: DsPrismNodeRow.rowRightInset,
                top: DsPrismNodeRow.rowTopInset,
                bottom: DsPrismNodeRow.rowBottomInset,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: DsPrismNodeRow.disclosureSlotWidth,
                    child: row.hasChildren
                        ? GestureDetector(
                            onTap: onToggle,
                            child: Icon(
                              expanded
                                  ? Icons.expand_more_rounded
                                  : Icons.chevron_right_rounded,
                              size: DsPrismNodeRow.childrenIconSize,
                              color: colors.textMuted,
                            ),
                          )
                        : hasDetail
                        ? Icon(
                            detailExpanded
                                ? Icons.expand_more_rounded
                                : Icons.chevron_right_rounded,
                            size: DsPrismNodeRow.detailIconSize,
                            color: colors.textMuted,
                          )
                        : const SizedBox.shrink(),
                  ),
                  Container(
                    width: DsPrismNodeRow.statusDotWidth,
                    height: DsPrismNodeRow.statusDotHeight,
                    decoration: BoxDecoration(
                      color: tone,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: DsPrismNodeRow.contentGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          maxLines: detailExpanded ? 4 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: DsPrismNodeRow.titleFontSize,
                            fontWeight: DsPrismNodeRow.titleFontWeight,
                          ),
                        ),
                        const SizedBox(height: DsPrismNodeRow.stateGap),
                        Wrap(
                          spacing: DsPrismNodeRow.spacing,
                          runSpacing: DsPrismNodeRow.runSpacing,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              stateLabel,
                              style: TextStyle(
                                color: tone,
                                fontSize: DsPrismNodeRow.stateFontSize,
                                fontWeight: DsPrismNodeRow.stateFontWeight,
                              ),
                            ),
                            Tooltip(
                              message: coverageLabel,
                              child: Icon(
                                Icons.equalizer_rounded,
                                size: DsPrismNodeRow.coverageIconSize,
                                color: coverageTone,
                              ),
                            ),
                            if (hasUsage)
                              _PrismStructuredUsageBar(
                                usage: node.usage!,
                                strings: strings,
                                colors: colors,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (hasDetail && detailExpanded)
          Padding(
            key: Key('prism-node-detail-${node.id}'),
            padding: EdgeInsets.fromLTRB(
              32 + row.depth * 16,
              DsPrismNodeRow.detailTopInset,
              DsPrismNodeRow.detailRightInset,
              DsPrismNodeRow.detailBottomInset,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.isDark
                    ? DsPrismNodeRow.darkDetailFillColor
                    : colors.surfaceSunken,
                borderRadius: BorderRadius.circular(
                  DsPrismNodeRow.expandedDetailRadius,
                ),
                border: Border.all(
                  color: colors.isDark
                      ? DsPrismNodeRow.darkDetailBorderColor
                      : colors.line.withValues(
                          alpha: DsPrismNodeRow.lightDetailBorderAlpha,
                        ),
                  width: DsPrismNodeRow.expandedDetailBorderWidth,
                ),
              ),
              child: Padding(
                padding: DsPrismNodeRow.detailPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (detail!.input.trim().isNotEmpty) ...[
                      Text(
                        strings.isChinese ? '执行命令 / 参数' : 'Input / Arguments',
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: DsPrismNodeRow.inputLabelFontSize,
                          fontWeight: DsPrismNodeRow.inputLabelFontWeight,
                        ),
                      ),
                      const SizedBox(height: DsPrismNodeRow.inputGap),
                      SelectableText(
                        detail!.input.trim(),
                        style: TextStyle(
                          color: colors.text,
                          fontSize: DsPrismNodeRow.inputFontSize,
                          height: DsPrismNodeRow.inputLineHeight,
                          fontFamily: 'Menlo',
                        ),
                      ),
                    ],
                    if (detail!.output?.trim().isNotEmpty ?? false) ...[
                      if (detail!.input.trim().isNotEmpty)
                        const SizedBox(height: DsPrismNodeRow.outputLabelGap),
                      Text(
                        strings.isChinese ? '明文输出' : 'Output',
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: DsPrismNodeRow.outputLabelFontSize,
                          fontWeight: DsPrismNodeRow.outputLabelFontWeight,
                        ),
                      ),
                      const SizedBox(height: DsPrismNodeRow.outputGap),
                      SelectableText(
                        detail!.output!.trim(),
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: DsPrismNodeRow.outputFontSize,
                          height: DsPrismNodeRow.outputLineHeight,
                          fontFamily: 'Menlo',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PrismPlaintextTranscriptSection extends StatefulWidget {
  const _PrismPlaintextTranscriptSection({
    required this.records,
    required this.colors,
    required this.strings,
  });

  final List<PrismPlaintextRecord> records;
  final LicoThemeColors colors;
  final LicoStrings strings;

  @override
  State<_PrismPlaintextTranscriptSection> createState() =>
      _PrismPlaintextTranscriptSectionState();
}

class _PrismPlaintextTranscriptSectionState
    extends State<_PrismPlaintextTranscriptSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final zh = widget.strings.isChinese;
    return Column(
      key: const Key('prism-plaintext-transcript'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          key: const Key('prism-plaintext-transcript-toggle'),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: DsPrismPlaintextTranscriptSection.headerPadding,
            child: Row(
              children: [
                Icon(
                  Icons.notes_rounded,
                  size: DsPrismPlaintextTranscriptSection.notesIconSize,
                  color: colors.textMuted,
                ),
                const SizedBox(
                  width: DsPrismPlaintextTranscriptSection.titleGap,
                ),
                Expanded(
                  child: Text(
                    zh
                        ? '完整明文对话与工具记录 (${widget.records.length})'
                        : 'Full plaintext transcript (${widget.records.length})',
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: DsPrismPlaintextTranscriptSection.titleFontSize,
                      fontWeight:
                          DsPrismPlaintextTranscriptSection.titleFontWeight,
                    ),
                  ),
                ),
                Icon(
                  _open
                      ? Icons.expand_less_rounded
                      : Icons.chevron_right_rounded,
                  size: DsPrismPlaintextTranscriptSection.disclosureIconSize,
                  color: colors.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: DsPrismPlaintextTranscriptSection.bodyPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final record in widget.records)
                  Padding(
                    padding: DsPrismPlaintextTranscriptSection.cardPadding,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.isDark
                            ? DsPrismPlaintextTranscriptSection
                                  .darkRecordFillColor
                            : colors.surfaceSunken,
                        borderRadius: BorderRadius.circular(
                          DsPrismPlaintextTranscriptSection.recordRadius,
                        ),
                        border: Border.all(
                          color: colors.isDark
                              ? DsPrismPlaintextTranscriptSection
                                    .darkRecordBorderColor
                              : colors.line.withValues(
                                  alpha: DsPrismPlaintextTranscriptSection
                                      .lightRecordBorderAlpha,
                                ),
                          width: DsPrismPlaintextTranscriptSection
                              .recordBorderWidth,
                        ),
                      ),
                      child: Padding(
                        padding:
                            DsPrismPlaintextTranscriptSection.recordPadding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              switch (record.kind) {
                                'user' => zh ? '输入提示词' : 'User Prompt',
                                'assistant' => zh ? '智能体回复' : 'Assistant',
                                'tool-call' => zh ? '工具调用' : 'Tool Call',
                                'tool-result' => zh ? '执行结果' : 'Tool Output',
                                _ => record.kind,
                              },
                              style: TextStyle(
                                color: switch (record.kind) {
                                  'user' => colors.selectionInk,
                                  'assistant' => colors.success,
                                  _ => colors.textMuted,
                                },
                                fontSize: DsPrismPlaintextTranscriptSection
                                    .stateFontSize,
                                fontWeight: DsPrismPlaintextTranscriptSection
                                    .stateFontWeight,
                              ),
                            ),
                            const SizedBox(
                              height:
                                  DsPrismPlaintextTranscriptSection.recordGap,
                            ),
                            SelectableText(
                              record.text.trim(),
                              style: TextStyle(
                                color: colors.text,
                                fontSize: DsPrismPlaintextTranscriptSection
                                    .recordFontSize,
                                height: DsPrismPlaintextTranscriptSection
                                    .recordLineHeight,
                                fontFamily: record.kind.startsWith('tool-')
                                    ? 'Menlo'
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _WorkcardClampingScrollBehavior extends MaterialScrollBehavior {
  const _WorkcardClampingScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// Hands off unconsumed boundary scroll (macOS trackpad pan-zoom, drag, and
/// ballistic overscroll) from an expanded workcard inner scrollable directly
/// to the ancestor conversation scrollable instead of rubber-banding inside.
class _WorkcardScrollBoundaryHandoff extends StatelessWidget {
  const _WorkcardScrollBoundaryHandoff({required this.child});

  final Widget child;

  void _forwardOverscroll(
    BuildContext context,
    OverscrollNotification notification,
  ) {
    final outer = Scrollable.maybeOf(context);
    if (outer == null) return;
    final position = outer.position;
    if (!position.hasPixels || !position.hasContentDimensions) return;
    final reversed = axisDirectionIsReversed(outer.axisDirection);
    final overscroll = notification.overscroll;
    if (overscroll != 0) {
      final signedDelta = reversed ? -overscroll : overscroll;
      final target = (position.pixels + signedDelta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (target != position.pixels) {
        position.jumpTo(target);
      }
    }
    if (notification.dragDetails == null &&
        notification.velocity.abs() > 50 &&
        position is ScrollPositionWithSingleContext) {
      position.goBallistic(
        reversed ? -notification.velocity : notification.velocity,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: const _WorkcardClampingScrollBehavior(),
      child: NotificationListener<OverscrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0) {
            _forwardOverscroll(context, notification);
            return true;
          }
          return false;
        },
        child: child,
      ),
    );
  }
}
