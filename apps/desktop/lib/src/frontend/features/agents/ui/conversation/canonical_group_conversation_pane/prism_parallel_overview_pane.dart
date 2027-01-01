import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/prism_tree.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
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
  });

  final String conversationId;
  final List<TargetCandidate> targets;
  final VoidCallback onClose;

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
    final agents = {for (final target in targets) target.target: target};
    return RepaintBoundary(
      key: const Key('prism-parallel-overview'),
      child: Material(
        color: colors.background,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: colors.line, width: 0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.prismOverview,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    for (final phase in _Phase.values)
                      if (phase != _Phase.stopped || counts.containsKey(phase))
                        Text(
                          '${phase.label(strings)} ${counts[phase] ?? 0}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: counts.containsKey(phase)
                                ? phase.tone(colors)
                                : colors.textMuted,
                          ),
                        ),
                  ],
                ),
              ),
              _LoadedUsage(conversationId, runs.keys),
              Divider(height: 1, color: colors.line),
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
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        children: [
                          for (final group in groups.entries) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                              child: Text(
                                '${group.key.isEmpty ? strings.prismDirect : group.key} · ${group.value.length}',
                                key: ValueKey('prism-group-${group.key}'),
                                style: TextStyle(
                                  color: colors.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            for (final run in group.value)
                              _RunCard(
                                key: ValueKey('prism-run-${run.runId}'),
                                conversationId: conversationId,
                                run: run,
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
    String sum(int? Function(PrismUsage) field) {
      final values = usage.map(field).nonNulls;
      return values.isEmpty ? '—' : values.reduce((a, b) => a + b).toString();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Text(
        strings.prismUsage(
          usage.length,
          sum((u) => u.input),
          sum((u) => u.output),
          sum((u) => u.cacheRead),
        ),
        key: const Key('prism-loaded-usage'),
        style: TextStyle(fontSize: 11, color: context.licoColors.textMuted),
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
  });
  final String conversationId;
  final PrismLiveRun run;
  final TargetCandidate target;

  @override
  ConsumerState<_RunCard> createState() => _RunCardState();
}

class _RunCardState extends ConsumerState<_RunCard> {
  bool _busy = false;
  bool _failed = false;
  String? _undone;

  Future<bool> _confirmCancel(PrismLiveRun run) async {
    final agentLabel = agentConversationTargetDisplayName(widget.target).trim();
    final taskSummary = [
      run.lastProgressSummary,
      run.latestCommentary,
      run.runId,
    ].firstWhere((s) => s.trim().isNotEmpty, orElse: () => run.runId).trim();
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

  Future<void> _act({required bool undo}) async {
    if (_busy) return;
    final run = widget.run;
    if (!undo) {
      final confirmed = await _confirmCancel(run);
      if (!confirmed || !mounted || _busy) return;
    }
    final room = widget.conversationId;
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
    final task = [
      run.lastProgressSummary,
      run.latestCommentary,
      run.runId,
    ].firstWhere((s) => s.trim().isNotEmpty, orElse: () => run.runId);
    final process = run.activeSubprocess;
    final processLabel = [
      process['command'] ?? process['name'],
      process['pid'],
    ].nonNulls.join(' · ');
    Widget tag(String text, Color ink) => DecoratedBox(
      decoration: continuousHairlineDecoration(
        color: ink.withValues(alpha: .06),
        stroke: ink.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: ink,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: continuousHairlineDecoration(
          color: colors.surface,
          stroke: colors.line,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      MessagingAgentAvatar(
                        target: widget.target,
                        size: 24,
                        iconSize: 17,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          agentConversationTargetDisplayName(widget.target),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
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
                        const SizedBox(width: 8),
                      ],
                      Flexible(child: tag(status, tone)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Tooltip(
                    message: run.runId,
                    child: Text(
                      task,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                  if (run.model.isNotEmpty ||
                      run.reasoningEffort.isNotEmpty ||
                      processLabel.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (run.model.isNotEmpty)
                            tag(run.model, colors.textSecondary),
                          if (run.reasoningEffort.isNotEmpty)
                            tag(
                              strings.dynamicRoomReasoningEffortLabel(
                                run.reasoningEffort,
                              ),
                              colors.textSecondary,
                            ),
                          if (processLabel.isNotEmpty)
                            tag(processLabel, colors.selectionInk),
                        ],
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
                    Text(
                      strings.prismActionFailed,
                      style: TextStyle(color: colors.error, fontSize: 12),
                    ),
                  if (run.canCancel || run.opId.isNotEmpty)
                    Wrap(
                      children: [
                        if (run.canCancel)
                          TextButton(
                            key: ValueKey('prism-cancel-${run.runId}'),
                            onPressed: _busy ? null : () => _act(undo: false),
                            child: Text(strings.dynamicRoomCancelRun),
                          ),
                        if (run.opId.isNotEmpty)
                          TextButton(
                            key: ValueKey('prism-undo-${run.runId}'),
                            onPressed: _busy || _undone == run.opId
                                ? null
                                : () => _act(undo: true),
                            child: Text(
                              _undone == run.opId
                                  ? strings.prismUndone
                                  : strings.prismUndo,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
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
