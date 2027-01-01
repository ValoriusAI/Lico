import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/lico_loading_indicator.dart';
import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_message_blocks/disclosures.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_message_blocks/native_subagent_history_scope.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_message_display.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_render_adapter.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/apple_control_metrics.dart';
import 'package:licoup/src/frontend/shared/ui/base_surface.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';

/// Height cap of the expanded card body. The delegated task content scrolls
/// inside this bounded frame like a page, instead of stretching the whole
/// conversation to the length of one subagent run.
const double _maxExpandedCardHeight = DsSubagent.maxExpandedCardHeight;

/// Native lineage cards own this treatment while the base supplies the active
/// theme's fill, opacity and continuous outline.
final class AgentConversationSubagentSurface extends BaseSurface {
  const AgentConversationSubagentSurface({super.key, required super.child})
    : super(radius: AppleControlMetrics.menuCornerRadius);
}

class AgentConversationSubagentCardBlock extends StatefulWidget {
  const AgentConversationSubagentCardBlock({
    super.key,
    required this.message,
    required this.adapter,
    this.conversationId = '',
    this.fullWidth = false,
  });

  final AgentConversationMessage message;
  final String conversationId;
  final AgentRenderAdapter adapter;
  final bool fullWidth;

  @override
  State<AgentConversationSubagentCardBlock> createState() =>
      _AgentConversationSubagentCardBlockState();
}

class _AgentConversationSubagentCardBlockState
    extends State<AgentConversationSubagentCardBlock> {
  late bool _expanded = !widget.message.collapsed;
  final _scrollController = ScrollController();
  (String, int, String)? _requestedChildVersion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _requestInitialPage();
  }

  @override
  void didUpdateWidget(AgentConversationSubagentCardBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.childMessageCount !=
            widget.message.childMessageCount ||
        oldWidget.message.childSessionId != widget.message.childSessionId) {
      _requestInitialPage();
    } else if (oldWidget.message.childSourceRevision !=
        widget.message.childSourceRevision) {
      _requestInitialPage();
    }
  }

  void _requestInitialPage() {
    final childId = widget.message.childSessionId;
    final scope = NativeSubagentHistoryScope.maybeOf(context, childId);
    final version = (
      childId,
      widget.message.childMessageCount,
      widget.message.childSourceRevision,
    );
    if (!_expanded ||
        childId.isEmpty ||
        scope == null ||
        _requestedChildVersion == version) {
      return;
    }
    final history = scope.histories[childId];
    if (history?.loading == true ||
        history?.errorCode.isNotEmpty == true ||
        (history?.session != null &&
            history!.session!.sourceMessageCount >=
                widget.message.childMessageCount &&
            history.session!.sourceRevision ==
                widget.message.childSourceRevision)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _expanded) {
        _requestedChildVersion = version;
        scope.onLoad(childId, false);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final childId = widget.message.childSessionId;
    final scope = NativeSubagentHistoryScope.maybeOf(context, childId);
    final history = scope?.histories[childId];
    final children = history?.session?.messages ?? widget.message.childMessages;
    final canLoad = childId.isNotEmpty && scope != null;
    final loading = history?.loading ?? false;
    final errorCode = history?.errorCode ?? '';
    final page =
        history?.session?.messagePage ?? widget.message.childMessagePage;
    final title = widget.message.cardTitle.trim().isEmpty
        ? strings.subagentTask
        : widget.message.cardTitle.trim();
    final subtitle = _subtitle(
      strings,
      children,
      history?.session?.sourceMessageCount,
    );
    final preview = conversationMessagePreviewText(
      widget.message.text,
      chinese: strings.isChinese,
    );
    // Native lineage owns the tree. Build each descendant only when its
    // parent is expanded so every recorded task remains reachable.
    final canExpandInline = children.isNotEmpty || canLoad;
    final card = AgentConversationSubagentSurface(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(
              AppleControlMetrics.menuCornerRadius,
            ),
            onTap: canExpandInline
                ? () {
                    setState(() => _expanded = !_expanded);
                    _requestInitialPage();
                  }
                : null,
            child: Padding(
              padding: DsAgentConversationSubagentCardBlock.headerPadding,
              child: Row(
                children: [
                  Icon(
                    Icons.account_tree_outlined,
                    color: colors.selectionInk.withAlpha(
                      DsAgentConversationSubagentCardBlock.cardAlphaByte,
                    ),
                    size: DsAgentConversationSubagentCardBlock.treeIconSize,
                  ),
                  const SizedBox(
                    width: DsAgentConversationSubagentCardBlock.identityGap,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.text,
                            fontWeight: DsAgentConversationSubagentCardBlock
                                .titleFontWeight,
                            fontSize: DsAgentConversationSubagentCardBlock
                                .titleFontSize,
                            letterSpacing: DsAgentConversationSubagentCardBlock
                                .titleLetterSpacing,
                          ),
                        ),
                        const SizedBox(
                          height:
                              DsAgentConversationSubagentCardBlock.subtitleGap,
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: DsAgentConversationSubagentCardBlock
                                .subtitleFontSize,
                            fontWeight: DsAgentConversationSubagentCardBlock
                                .subtitleFontWeight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canExpandInline) ...[
                    const SizedBox(
                      width: DsAgentConversationSubagentCardBlock.disclosureGap,
                    ),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: colors.textMuted,
                      size: DsAgentConversationSubagentCardBlock
                          .disclosureIconSize,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if ((!_expanded || !canExpandInline) && preview.isNotEmpty)
            Padding(
              padding: DsAgentConversationSubagentCardBlock.previewPadding,
              child: Text(
                preview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize:
                      DsAgentConversationSubagentCardBlock.previewFontSize,
                  height:
                      DsAgentConversationSubagentCardBlock.previewLineHeight,
                ),
              ),
            ),
          if (_expanded && canExpandInline) ...[
            Divider(
              height: DsAgentConversationSubagentCardBlock.detailsDividerHeight,
              color: colors.line,
            ),
            Padding(
              padding: DsAgentConversationSubagentCardBlock.expandedPadding,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: _maxExpandedCardHeight,
                ),
                child: children.isEmpty
                    ? Center(
                        child: loading || (canLoad && history == null)
                            ? const Padding(
                                padding: DsAgentConversationSubagentCardBlock
                                    .loadingPadding,
                                child: LicoLoadingIndicator(),
                              )
                            : errorCode.isNotEmpty
                            ? _ChildHistoryPageControl(
                                loading: false,
                                errorCode: errorCode,
                                onLoad: () => scope!.onLoad(childId, false),
                              )
                            : Text(strings.noMessagesInHistory),
                      )
                    : _SubagentChildList(
                        conversationId: childId.isNotEmpty
                            ? childId
                            : agentMessageMarkdownIdentity(
                                widget.message,
                                widget.conversationId,
                              ),
                        children: children,
                        adapter: widget.adapter,
                        controller: _scrollController,
                        loading: loading,
                        errorCode: errorCode,
                        onLoadEarlier: canLoad && (page?.hasEarlier ?? false)
                            ? () => scope.onLoad(childId, true)
                            : null,
                      ),
              ),
            ),
          ],
          if (widget.message.childMessagesTruncated && !canLoad)
            Padding(
              padding: DsAgentConversationSubagentCardBlock.truncationPadding,
              child: Text(
                strings.conversationDetailsTruncated,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize:
                      DsAgentConversationSubagentCardBlock.truncationFontSize,
                ),
              ),
            ),
        ],
      ),
    );

    if (widget.fullWidth) {
      return SizedBox(width: double.infinity, child: card);
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.adapter.assistantMaxWidth),
        child: card,
      ),
    );
  }

  /// Factual header line: the declared task type when the store recorded one,
  /// then how much work the task did. A task that is pure tool activity used to
  /// read as an empty message list, which said nothing about it.
  String _subtitle(
    LicoStrings strings,
    List<AgentConversationMessage> children,
    int? sourceMessageCount,
  ) {
    final declared = widget.message.cardSubtitle.trim();
    final toolCalls = children
        .where(
          (child) =>
              child.kind == AgentConversationMessageKind.toolCall ||
              child.kind == AgentConversationMessageKind.toolResult,
        )
        .length;
    final nested = children.where((child) => child.isSubagentCard).length;
    final parts = <String>[
      if (declared.isNotEmpty) declared,
      strings.subagentSteps(
        sourceMessageCount ??
            (widget.message.childSessionId.isNotEmpty
                ? widget.message.childMessageCount
                : children.length),
      ),
      if (toolCalls > 0) strings.subagentToolCalls(toolCalls),
      if (nested > 0) strings.subagentNestedTasks(nested),
    ];
    return parts.join(' · ');
  }
}

class _SubagentChildList extends StatelessWidget {
  const _SubagentChildList({
    required this.conversationId,
    required this.children,
    required this.adapter,
    required this.controller,
    required this.loading,
    required this.errorCode,
    this.onLoadEarlier,
  });

  final String conversationId;
  final List<AgentConversationMessage> children;
  final AgentRenderAdapter adapter;
  final ScrollController controller;
  final bool loading;
  final String errorCode;
  final VoidCallback? onLoadEarlier;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final rows = <Widget>[];
    var pendingSteps = <AgentConversationMessage>[];

    void flushSteps() {
      if (pendingSteps.isEmpty) {
        return;
      }
      rows.add(
        _SubagentStepRun(
          steps: List.of(pendingSteps),
          adapter: adapter,
          conversationId: conversationId,
        ),
      );
      pendingSteps = <AgentConversationMessage>[];
    }

    for (final child in children) {
      if (child.isSubagentCard) {
        flushSteps();
        rows.add(
          AgentConversationSubagentCardBlock(
            key: ValueKey('subagent-child-${child.id}'),
            conversationId: conversationId,
            message: child,
            adapter: adapter,
            fullWidth: true,
          ),
        );
        continue;
      }
      if (child.isStructuredEvent) {
        pendingSteps.add(child);
        continue;
      }
      flushSteps();
      rows.add(
        _SubagentChildMessageBlock(
          key: ValueKey('subagent-text-${child.id}'),
          conversationId: conversationId,
          message: child,
          adapter: adapter,
        ),
      );
    }
    flushSteps();

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        final delta = switch (notification) {
          ScrollUpdateNotification(:final scrollDelta) => scrollDelta ?? 0,
          OverscrollNotification(:final overscroll) => overscroll,
          _ => 0.0,
        };
        if (notification.depth == 0 &&
            delta > 0 &&
            !loading &&
            errorCode.isEmpty &&
            notification.metrics.extentAfter < 120) {
          onLoadEarlier?.call();
        }
        return false;
      },
      child: ListView.separated(
        controller: controller,
        reverse: true,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount:
            rows.length +
            (onLoadEarlier != null || loading || errorCode.isNotEmpty ? 1 : 0),
        separatorBuilder: (context, index) => Padding(
          padding: DsSubagentChildList.dividerPadding,
          child: Divider(
            height: DsSubagentChildList.dividerHeight,
            color: colors.line,
          ),
        ),
        itemBuilder: (context, index) => index < rows.length
            ? rows[rows.length - 1 - index]
            : _ChildHistoryPageControl(
                loading: loading,
                errorCode: errorCode,
                onLoad: onLoadEarlier,
              ),
      ),
    );
  }
}

class _ChildHistoryPageControl extends StatelessWidget {
  const _ChildHistoryPageControl({
    required this.loading,
    required this.errorCode,
    required this.onLoad,
  });

  final bool loading;
  final String errorCode;
  final VoidCallback? onLoad;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (errorCode.isNotEmpty)
          Text(errorCode, style: Theme.of(context).textTheme.bodySmall),
        SizedBox(
          height: DsChildHistoryPageControl.rowHeight,
          child: loading
              ? const Center(
                  child: SizedBox(
                    width: DsChildHistoryPageControl.spinnerWidth,
                    height: DsChildHistoryPageControl.spinnerHeight,
                    child: LicoLoadingIndicator(
                      strokeWidth: DsChildHistoryPageControl.spinnerStrokeWidth,
                    ),
                  ),
                )
              : TextButton.icon(
                  onPressed: onLoad,
                  icon: Icon(
                    errorCode.isEmpty ? Icons.expand_less : Icons.refresh,
                    size: DsChildHistoryPageControl.historyActionIconSize,
                  ),
                  label: Text(
                    errorCode.isEmpty ? strings.earlier : strings.retry,
                  ),
                ),
        ),
      ],
    );
  }
}

/// A run of consecutive tool and reasoning steps inside one delegated task.
/// Collapsed by default: the task's outcome matters more than each step, and an
/// exploration task can be hundreds of steps long.
class _SubagentStepRun extends StatefulWidget {
  const _SubagentStepRun({
    required this.steps,
    required this.adapter,
    required this.conversationId,
  });

  final String conversationId;
  final List<AgentConversationMessage> steps;
  final AgentRenderAdapter adapter;

  @override
  State<_SubagentStepRun> createState() => _SubagentStepRunState();
}

class _SubagentStepRunState extends State<_SubagentStepRun> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('subagent-step-run-toggle'),
          borderRadius: BorderRadius.circular(LicoRadius.well),
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: DsSubagentStepRun.panelPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bolt_outlined,
                      size: DsSubagentStepRun.boltIconSize,
                      color: colors.textMuted.withAlpha(
                        DsSubagentStepRun.boltAlphaByte,
                      ),
                    ),
                    const SizedBox(width: DsSubagentStepRun.countGap),
                    Text(
                      strings.subagentSteps(widget.steps.length),
                      style: TextStyle(
                        color: colors.textMuted.withAlpha(
                          DsSubagentStepRun.countAlphaByte,
                        ),
                        fontSize: DsSubagentStepRun.fontSize,
                      ),
                    ),
                    const SizedBox(width: DsSubagentStepRun.disclosureGap),
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: DsSubagentStepRun.disclosureIconSize,
                      color: colors.textMuted.withAlpha(
                        DsSubagentStepRun.disclosureAlphaByte,
                      ),
                    ),
                  ],
                ),
                if (_expanded)
                  for (final step in widget.steps)
                    Padding(
                      padding: DsSubagentStepRun.stepsPadding,
                      child: _SubagentChildMessageBlock(
                        conversationId: widget.conversationId,
                        message: step,
                        adapter: widget.adapter,
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SubagentChildMessageBlock extends StatelessWidget {
  const _SubagentChildMessageBlock({
    super.key,
    required this.conversationId,
    required this.message,
    required this.adapter,
  });

  final AgentConversationMessage message;
  final String conversationId;
  final AgentRenderAdapter adapter;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return AgentConversationMessageContent(
      identity: agentMessageMarkdownIdentity(message, conversationId),
      data: message.text,
      foreground: agentConversationMessageForeground(colors, message.role),
      accent: colors.primary,
      codeBackground: agentConversationToneColor(colors, adapter.codeTone),
      blockBackground: agentConversationToneColor(colors, adapter.quoteTone),
      borderColor: colors.line,
      renderStyle: adapter.markdownStyle,
      images: message.images,
    );
  }
}
