import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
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
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';
import 'package:licoup/src/presentation/conversation/prism_tree_providers.dart';

import 'dynamic_room_workcard.dart';
import 'prism_approvals.dart';
import 'prism_disclosure_header.dart';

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

class PrismParallelOverviewPane extends ConsumerWidget {
  const PrismParallelOverviewPane({
    super.key,
    required this.conversationId,
    required this.targets,
    required this.onClose,
    this.assistantMembershipId = '',
    this.handoffPromptsByEventId = const {},
  });

  final String conversationId;
  final List<TargetCandidate> targets;
  final VoidCallback onClose;
  final String assistantMembershipId;
  final Map<String, String> handoffPromptsByEventId;

  String _resolveDelegatedPrompt(PrismLiveRun run) {
    if (run.delegatedPrompt.trim().isNotEmpty) {
      return run.delegatedPrompt.trim();
    }
    for (final eventId in run.sourceEventIds) {
      final found = handoffPromptsByEventId[eventId]?.trim() ?? '';
      if (found.isNotEmpty) return found;
    }
    return '';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    final runs = ref.watch(
      prismRoomRunsProvider(conversationId).select((s) => s.runsById),
    );
    final groups = <String, List<PrismLiveRun>>{};
    final counts = <_Phase, int>{};
    for (final run in runs.values) {
      (groups[run.groupId.trim()] ??= []).add(run);
      counts.update(_Phase.of(run), (n) => n + 1, ifAbsent: () => 1);
    }
    final activePhases = [
      for (final phase in _Phase.values)
        if ((counts[phase] ?? 0) > 0) phase,
    ];
    final agents = {for (final target in targets) target.target: target};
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
                      onPressed: onClose,
                      size: LicoIconButtonSize.compact,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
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
              _LoadedUsage(conversationId, runs.keys),
              Divider(
                height: DsPrismParallelOverviewPane.dividerHeight,
                color: colors.line,
              ),
              Expanded(
                child: runs.isEmpty
                    ? Center(
                        child: Text(
                          strings.prismEmpty,
                          style: TextStyle(color: colors.textMuted),
                        ),
                      )
                    : ListView(
                        primary: false,
                        padding: DsPrismParallelOverviewPane.listPadding,
                        children: [
                          for (final group in groups.entries) ...[
                            Padding(
                              padding: DsPrismParallelOverviewPane.groupPadding,
                              child: Text(
                                '${group.key.isEmpty ? strings.prismDirect : group.key} · ${group.value.length}',
                                key: ValueKey('prism-group-${group.key}'),
                                style: TextStyle(
                                  color: colors.textSecondary,
                                  fontSize:
                                      DsPrismParallelOverviewPane.groupFontSize,
                                  fontWeight: DsPrismParallelOverviewPane
                                      .groupFontWeight,
                                ),
                              ),
                            ),
                            for (final run in group.value)
                              _RunCard(
                                key: ValueKey('prism-run-${run.runId}'),
                                conversationId: conversationId,
                                run: run,
                                assistantMembershipId: assistantMembershipId,
                                delegatedPrompt: _resolveDelegatedPrompt(run),
                                target:
                                    agents[run.agentId] ??
                                    TargetCandidate.synthesizedHistory(
                                      run.agentId,
                                    ),
                              ),
                          ],
                        ],
                      ),
              ),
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
  });
  final String conversationId;
  final PrismLiveRun run;
  final TargetCandidate target;
  final String assistantMembershipId;
  final String delegatedPrompt;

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

    final commentary = redactConversationPaths(run.latestCommentary.trim());
    final liveProgress = prismLiveProgressSummary(run, strings);
    final primarySummary = commentary.isNotEmpty
        ? commentary
        : liveProgress.isNotEmpty
        ? liveProgress
        : status;
    final secondaryStep =
        commentary.isNotEmpty &&
            liveProgress.isNotEmpty &&
            liveProgress != commentary
        ? liveProgress
        : '';

    final agentName = agentConversationTargetDisplayName(widget.target);
    final titleText = run.displayName.isNotEmpty && run.displayName != agentName
        ? run.displayName
        : agentName;

    final process = run.activeSubprocess;
    final processLabel = [
      process['command'] ?? process['name'],
      process['pid'],
    ].nonNulls.join(' · ');

    Widget tag(String text, Color ink) => DecoratedBox(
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

    return RepaintBoundary(
      child: Container(
        margin: DsRunCard.margin,
        decoration: continuousHairlineDecoration(
          color: colors.surface,
          stroke: colors.line,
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
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: tag(status, tone),
                        ),
                      ),
                      if (run.canCancel ||
                          (run.opId.isNotEmpty && _undone != run.opId)) ...[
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
                  Wrap(
                    key: ValueKey('prism-capsules-${run.runId}'),
                    spacing: DsRunCard.spacing,
                    runSpacing: DsRunCard.runSpacing,
                    children: [
                      tag(roleLabel, roleInk),
                      if (modelLabel.isNotEmpty)
                        tag(modelLabel, colors.textSecondary),
                      if (showEffort) tag(effortLabel, colors.textSecondary),
                      if (processLabel.isNotEmpty)
                        tag(processLabel, colors.selectionInk),
                    ],
                  ),
                  if (primarySummary != status) ...[
                    const SizedBox(height: DsRunCard.summaryGap),
                    Tooltip(
                      message: run.runId,
                      child: Text(
                        primarySummary,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: DsRunCard.summaryFontSize,
                          height: DsRunCard.summaryLineHeight,
                        ),
                      ),
                    ),
                  ],
                  if (secondaryStep.isNotEmpty)
                    Padding(
                      padding: DsRunCard.secondaryStepPadding,
                      child: Text(
                        secondaryStep,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: DsRunCard.secondaryStepFontSize,
                          height: DsRunCard.secondaryStepLineHeight,
                        ),
                      ),
                    ),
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
                ],
              ),
            ),
            if (widget.delegatedPrompt.trim().isNotEmpty)
              _PrismPromptSection(
                runId: run.runId,
                prompt: widget.delegatedPrompt.trim(),
              ),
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
