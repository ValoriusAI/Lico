import 'dart:convert';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation_execution_entry.dart';
import 'package:licoup/src/frontend/shared/messaging/conversation_motion/agent_waiting_indicator.dart';
import 'package:licoup/src/frontend/shared/messaging/conversation_motion_surface.dart';
import 'package:licoup/src/frontend/shared/messaging/messaging_self_avatar.dart';

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/frontend/features/continuous_assistant/continuous_assistant.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/acativa_renderer_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_participant_runtime_profile.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_message_blocks.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_render_adapter.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_avatar.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_bubble.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_bubble_edge_glow.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_message_decorations.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/prism_decision_request_card.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_sticker_panel.dart';
import 'package:licoup/src/frontend/shared/mascot/mascot_expression_motion.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_user_bubble_glass.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/mascot/mascot_catalog.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/lico_toast.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:presentation_flutter/presentation_flutter.dart';

/// One author group in the messaging participant flow: a header row with the
/// author avatar, display name, and AGENT badge for agent authors, followed
/// by every message in the group. Messages render with the shared markdown
/// content renderer inside a readable message bubble. Hovering a row applies
/// a subtle surface highlight and reveals that message's copy action
/// outside the bubble at its bottom-left corner and its timestamp outside the
/// bubble at its bottom-right corner.
class MessagingMessageGroup extends StatelessWidget {
  const MessagingMessageGroup({
    super.key,
    required this.authorIsUser,
    required this.participantLabel,
    required this.participantRole,
    required this.participantTarget,
    required this.messages,
    required this.target,
    required this.adapter,
    this.runtimeProfile,
    this.assistantActive = false,
    this.motionAvatar = false,
    this.conversationId = '',
    this.markdownConversationId = '',
    this.streamingMessageIds = const <String>{},
    this.onCopyText,
    this.onRetryMessage,
    this.onDeleteMessage,
    this.scrollController,
  });

  final bool authorIsUser;
  final String participantLabel;
  final String participantRole;
  final TargetCandidate? participantTarget;
  final List<AgentConversationMessage> messages;
  final TargetCandidate target;
  final AgentRenderAdapter adapter;
  final AgentParticipantRuntimeProfile? runtimeProfile;

  /// Whether the group assistant lane is active; an active assistant's
  /// message header carries its agent's brand mark instead of the generic
  /// sparkles.
  final bool assistantActive;
  final bool motionAvatar;

  /// Ids of messages whose body is a partially written streamed reply. The
  /// owning pane derives the set from the live turn state; it is never
  /// inferred from text shape.
  final Set<String> streamingMessageIds;

  /// Clipboard write routed through the platform boundary; message rows
  /// expose an explicit copy action when present.
  final Future<void> Function(String)? onCopyText;
  final Future<void> Function(String)? onRetryMessage;
  final Future<void> Function(String)? onDeleteMessage;

  /// This author's native/local conversation id, revealed on message hover
  /// immediately before the timestamp (agent bubbles only).
  final String conversationId;
  final String markdownConversationId;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final isAssistant = participantRole.trim().toLowerCase() == 'assistant';
    final resolvedHeaderRuntime = _resolveGroupRuntimePrettyPrint(
      strings: strings,
      target: participantTarget,
      messages: messages,
      fallbackProfile: runtimeProfile,
    );
    final bubbleGlowKey = authorIsUser
        ? ''
        : messagingAgentBubbleGlowKey(participantTarget ?? target);
    final authorName = authorIsUser
        ? strings.you
        : participantLabel.trim().isNotEmpty
        ? participantLabel.trim()
        : participantTarget != null
        ? agentConversationTargetDisplayName(participantTarget!)
        : agentConversationTargetDisplayName(target);
    return Column(
      key: Key(
        authorIsUser
            ? 'messaging-user-message-group'
            : 'messaging-agent-message-group',
      ),
      crossAxisAlignment: authorIsUser
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: DsMessagingMessageGroup.headerHeight,
          child: Row(
            mainAxisAlignment: authorIsUser
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: authorIsUser
                ? [
                    Flexible(
                      child: Text(
                        authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: DsMessagingMessageGroup.userNameFontSize,
                          fontWeight:
                              DsMessagingMessageGroup.userNameFontWeight,
                        ),
                      ),
                    ),
                    const SizedBox(
                      width: DsMessagingMessageGroup.userAvatarGap,
                    ),
                    _MessagingUserAvatar(accessibilityLabel: authorName),
                  ]
                : [
                    _avatar(),
                    const SizedBox(width: DsMessagingMessageGroup.agentNameGap),
                    Flexible(
                      child: Text(
                        authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: DsMessagingMessageGroup.agentNameFontSize,
                          fontWeight:
                              DsMessagingMessageGroup.agentNameFontWeight,
                        ),
                      ),
                    ),
                    const SizedBox(width: DsMessagingMessageGroup.badgeGap),
                    _MessagingAgentBadge(participantRole: participantRole),
                    if (resolvedHeaderRuntime.modelLabel.isNotEmpty ||
                        resolvedHeaderRuntime.effortLabel.isNotEmpty) ...[
                      const SizedBox(width: DsMessagingMessageGroup.runtimeGap),
                      Flexible(
                        child: _MessagingRuntimeModelCapsule(
                          key: Key(
                            isAssistant
                                ? 'messaging-assistant-runtime-capsule'
                                : 'messaging-subagent-runtime-profile',
                          ),
                          modelLabel: resolvedHeaderRuntime.modelLabel,
                          effortLabel: resolvedHeaderRuntime.effortLabel,
                        ),
                      ),
                    ],
                  ],
          ),
        ),
        const SizedBox(height: LicoContentSpacing.compact),
        for (var index = 0; index < messages.length; index++) ...[
          RepaintBoundary(
            key: ValueKey<String>(
              'messaging-group-message-${_messageIdentity(messages[index])}',
            ),
            child: ReadingPositionAnchor(
              controller: scrollController,
              anchorId: _messageIdentity(messages[index]),
              child: _MessagingGroupMessageRow(
                message: messages[index],
                markdownIdentity: agentMessageMarkdownIdentity(
                  messages[index],
                  conversationId.isEmpty
                      ? markdownConversationId
                      : conversationId,
                ),
                target: participantTarget ?? target,
                adapter: adapter,
                authorIsUser: authorIsUser,
                agentKey: bubbleGlowKey,
                conversationId: conversationId,
                isStreaming: streamingMessageIds.contains(messages[index].id),
                onCopyText: onCopyText,
                onRetryMessage: onRetryMessage,
                onDeleteMessage: onDeleteMessage,
              ),
            ),
          ),
          if (index != messages.length - 1)
            const SizedBox(height: LicoContentSpacing.compact),
        ],
      ],
    );
  }

  Widget _avatar() {
    final avatar = MessagingAgentAvatar(
      target: participantTarget ?? target,
      size: MessagingDesktopMetrics.conversationAvatarExtent,
      iconSize: MessagingDesktopMetrics.conversationAvatarMarkExtent,
    );
    return motionAvatar
        ? ConversationMotionAvatarTarget(child: avatar)
        : avatar;
  }

  ({String modelLabel, String effortLabel}) _resolveGroupRuntimePrettyPrint({
    required LicoStrings strings,
    required TargetCandidate? target,
    required List<AgentConversationMessage> messages,
    required AgentParticipantRuntimeProfile? fallbackProfile,
  }) {
    var rawModel = '';
    var rawEffort = '';
    for (var index = messages.length - 1; index >= 0; index--) {
      final msg = messages[index];
      if (rawModel.isEmpty && msg.runtimeModel.trim().isNotEmpty) {
        rawModel = msg.runtimeModel.trim();
      }
      if (rawEffort.isEmpty && msg.runtimeReasoningEffort.trim().isNotEmpty) {
        rawEffort = msg.runtimeReasoningEffort.trim();
      }
      if (rawModel.isNotEmpty && rawEffort.isNotEmpty) break;
    }
    if (rawModel.isEmpty && fallbackProfile != null) {
      rawModel = fallbackProfile.model.trim();
    }
    if (rawEffort.isEmpty && fallbackProfile != null) {
      rawEffort = fallbackProfile.reasoningEffort.trim();
    }
    return prettyPrintPersistedModelAndEffort(
      target: target,
      rawModel: rawModel,
      rawEffort: rawEffort,
      formatEffort: strings.reasoningEffortOptionLabel,
    );
  }
}

String formatMessagingHoverConversationId(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed == 'lico-group-default') {
    return '';
  }
  if (trimmed.startsWith('prism-')) {
    final hash = trimmed.substring(6);
    if (hash.length > 10) {
      return 'prism-${hash.substring(0, 10)}…';
    }
    return trimmed;
  }
  if (trimmed.length > 20) {
    return '${trimmed.substring(0, 14)}…';
  }
  return trimmed;
}

class _MessagingGroupMessageRow extends StatefulWidget {
  const _MessagingGroupMessageRow({
    required this.message,
    required this.markdownIdentity,
    required this.target,
    required this.adapter,
    required this.authorIsUser,
    this.agentKey = '',
    this.conversationId = '',
    this.isStreaming = false,
    this.onCopyText,
    this.onRetryMessage,
    this.onDeleteMessage,
  });

  final AgentConversationMessage message;
  final String markdownIdentity;
  final TargetCandidate target;
  final AgentRenderAdapter adapter;

  /// Drives the asymmetric treatment. Giving both authors an identical bordered
  /// bubble is why the surface did not read like a chat client: there was no
  /// visual cue for who is speaking beyond the avatar.
  final bool authorIsUser;

  /// Rim-light palette key for agent bubbles (the speaking agent's brand hue);
  /// empty selects the shared white light.
  final String agentKey;
  final String conversationId;

  /// Whether the message body is a partially written streamed reply.
  final bool isStreaming;

  /// Clipboard write routed through the platform boundary; hovering the bubble
  /// reveals an explicit copy action at its bottom-left corner when present.
  final Future<void> Function(String)? onCopyText;
  final Future<void> Function(String)? onRetryMessage;
  final Future<void> Function(String)? onDeleteMessage;

  @override
  State<_MessagingGroupMessageRow> createState() =>
      _MessagingGroupMessageRowState();
}

class _MessagingGroupMessageRowState extends State<_MessagingGroupMessageRow> {
  final FocusNode _executionReturnFocusNode = FocusNode();
  bool _hovered = false;
  bool _focused = false;

  bool get _actionsVisible => _hovered || _focused;

  DateTime? get _messageTime =>
      parseAgentConversationTimestamp(widget.message.createdAt);

  @override
  void dispose() {
    _executionReturnFocusNode.dispose();
    super.dispose();
  }

  Future<void> _copyMessageText(BuildContext context) async {
    final write = widget.onCopyText;
    if (write == null) return;
    final text = widget.message.text.trim();
    if (text.isEmpty) return;
    await write(text);
    if (!context.mounted) return;
    showLicoToast(
      context,
      message: LicoStrings.of(context).conversationMessageCopied,
      kind: LicoToastKind.success,
    );
  }

  Future<void> _showMessageMenu(
    BuildContext context,
    TapDownDetails details,
    MessagingMessageDecorations? decorations,
  ) async {
    final openExecution = widget.authorIsUser
        ? null
        : ConversationExecutionScope.maybeOf(context);
    final canReply =
        decorations?.onReply != null &&
        !widget.message.waitingForReply &&
        widget.message.replyTerminalState == null;
    final linkedRunId = decorations?.prismRunIdFor?.call(widget.message);
    await showTelegramMessageContextMenu(
      context: context,
      globalPosition: details.globalPosition,
      authorIsUser: widget.authorIsUser,
      text: widget.message.text,
      images: widget.message.images,
      onReply: canReply ? () => decorations!.onReply!(widget.message) : null,
      onCopyText: widget.onCopyText,
      linkedRunId: linkedRunId,
      onFocusRun: decorations?.onFocusRun,
      onOpenExecution: openExecution == null
          ? null
          : () => openExecution(
              context,
              widget.message,
              widget.target,
              _executionReturnFocusNode,
            ),
      onDelete: widget.authorIsUser && widget.onDeleteMessage != null
          ? () => widget.onDeleteMessage!(widget.message.id)
          : null,
    );
  }

  Widget _buildActionPill(
    BuildContext context, {
    required Key buttonKey,
    required String tooltip,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final colors = context.licoColors;
    return Tooltip(
      message: tooltip,
      waitDuration: LicoMotion.tooltipWait,
      child: DecoratedBox(
        decoration: continuousHairlineDecoration(
          color: colors.isDark
              ? colors.background.withValues(
                  alpha: DsPrismDecisionTrail.lightFillAlpha,
                )
              : colors.surfaceLow,
          borderRadius: BorderRadius.circular(
            DsConversationNotice.borderRadius,
          ),
          stroke: colors.line,
        ),
        child: InkWell(
          key: buttonKey,
          borderRadius: BorderRadius.circular(
            DsConversationNotice.borderRadius,
          ),
          onTap: onTap,
          child: Padding(
            padding: DsDynamicRoomActiveSeatPill.padding,
            child: Icon(
              icon,
              size: DsMessagingGroupMessageRow.copyActionIconSize,
              color: colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCopyAction(BuildContext context) {
    final strings = LicoStrings.of(context);
    return _buildActionPill(
      context,
      buttonKey: const Key('messaging-message-copy-action'),
      tooltip: strings.conversationCopyMessage,
      icon: Icons.copy_outlined,
      onTap: () => _copyMessageText(context),
    );
  }

  Widget _buildReplyAction(BuildContext context, VoidCallback onReply) {
    final strings = LicoStrings.of(context);
    return _buildActionPill(
      context,
      buttonKey: Key('messaging-message-reply-action-${widget.message.id}'),
      tooltip: strings.threadReplyAction,
      icon: Icons.reply_rounded,
      onTap: onReply,
    );
  }

  /// Short messages still read as a bubble instead of a cramped chip.
  static const double _bubbleMinWidth =
      DsMessagingGroupMessageRowState.bubbleMinWidth;

  Widget _buildMetaRow(
    BuildContext context, {
    required String rawConversationId,
    required String displayConversationId,
    required String? timestampLabel,
  }) {
    final colors = context.licoColors;
    final metaStyle = TextStyle(
      color: colors.textMuted.withAlpha(
        colors.isDark
            ? DsMessagingGroupMessageRow.metaDarkAlphaByte
            : DsMessagingGroupMessageRow.metaLightAlphaByte,
      ),
      fontSize: DsMessagingGroupMessageRow.metaFontSize,
      fontWeight: DsMessagingGroupMessageRow.metaFontWeight,
      height: DsMessagingGroupMessageRow.metaLineHeight,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: DsDynamicRoomActiveSeatPill.labelMaxWidth,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (displayConversationId.isNotEmpty) ...[
            Flexible(
              child: Tooltip(
                message: rawConversationId,
                waitDuration: LicoMotion.tooltipWait,
                child: Text(
                  displayConversationId,
                  key: const Key('messaging-message-hover-conversation-id'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: metaStyle,
                ),
              ),
            ),
            if (timestampLabel != null)
              const SizedBox(width: DsMessagingGroupMessageRow.timestampGap),
          ],
          if (timestampLabel != null)
            Text(
              timestampLabel,
              key: const Key('messaging-message-hover-timestamp'),
              style: metaStyle,
            ),
        ],
      ),
    );
  }

  Widget? _buildSideWhisperControls(
    BuildContext context,
    MessagingMessageDecorations? decorations,
  ) {
    final messageTime = _messageTime;
    final timestampLabel = messageTime == null
        ? null
        : MaterialLocalizations.of(context)
              .formatTimeOfDay(TimeOfDay.fromDateTime(messageTime));
    final rawConversationId = widget.conversationId.trim();
    final displayConversationId = formatMessagingHoverConversationId(
      rawConversationId,
    );
    final showMeta = timestampLabel != null || displayConversationId.isNotEmpty;
    final canCopy =
        widget.onCopyText != null && widget.message.text.trim().isNotEmpty;
    final onReply = decorations?.onReply;
    final canReply =
        onReply != null &&
        !widget.message.waitingForReply &&
        widget.message.replyTerminalState == null;
    if (!showMeta && !canCopy && !canReply) return null;

    final actionPills = <Widget>[
      if (canReply) _buildReplyAction(context, () => onReply(widget.message)),
      if (canReply && canCopy) const SizedBox(width: LicoContentSpacing.inline),
      if (canCopy) _buildCopyAction(context),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.authorIsUser
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        if (showMeta)
          AnimatedOpacity(
            opacity: _hovered
                ? DsMessagingGroupMessageRow.metaHoverOpacity
                : DsMessagingGroupMessageRow.metaHiddenOpacity,
            duration: context.motion(LicoMotion.micro),
            curve: LicoMotion.standard,
            child: _buildMetaRow(
              context,
              rawConversationId: rawConversationId,
              displayConversationId: displayConversationId,
              timestampLabel: timestampLabel,
            ),
          ),
        if (showMeta && actionPills.isNotEmpty)
          const SizedBox(height: LicoContentSpacing.inline),
        if (actionPills.isNotEmpty)
          AnimatedOpacity(
            opacity: _actionsVisible
                ? DsMessagingGroupMessageRow.copyHoverOpacity
                : DsMessagingGroupMessageRow.copyHiddenOpacity,
            duration: context.motion(LicoMotion.micro),
            curve: LicoMotion.standard,
            child: Row(mainAxisSize: MainAxisSize.min, children: actionPills),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.message.cardType == 'continuity-task-card') {
      return _ContinuousAssistantTimelineCard(message: widget.message);
    }
    if (widget.message.cardType == 'decision-request-card') {
      return PrismDecisionRequestCard(
        message: widget.message,
        fallbackConversationId: widget.conversationId,
      );
    }
    final colors = context.licoColors;
    final ownBlockInk = colors.isDark
        ? colors.textOnPrimary
        : colors.selectionInk;
    final waiting = !widget.authorIsUser && widget.message.waitingForReply;
    final terminal = widget.message.replyTerminalState;
    final strings = LicoStrings.of(context);
    final stickerExpressionId = waiting || terminal != null
        ? null
        : stickerExpressionIdFromCode(widget.message.text);
    final content = waiting
        ? const SizedBox(
            key: Key('conversation-agent-waiting-bubble'),
            width: DsMessagingGroupMessageRow.waitingWidth,
            height: DsMessagingGroupMessageRow.waitingHeight,
            child: Center(child: AgentWaitingIndicator()),
          )
        : terminal != null
        ? Text(
            switch (terminal) {
              AgentConversationReplyTerminalState.completed =>
                strings.replyCompletedWithoutText,
              AgentConversationReplyTerminalState.cancelled =>
                strings.replyCancelled,
              AgentConversationReplyTerminalState.interrupted =>
                strings.replyInterrupted,
              AgentConversationReplyTerminalState.failed => strings.replyFailed,
            },
            key: const Key('conversation-reply-terminal'),
            style: TextStyle(
              color: colors.textMuted,
              fontSize: DsMessagingGroupMessageRow.terminalFontSize,
              height: DsMessagingGroupMessageRow.terminalLineHeight,
            ),
          )
        : stickerExpressionId != null
        ? _MessagingStickerMessage(
            expressionId: stickerExpressionId,
            authorIsUser: widget.authorIsUser,
          )
        : AgentConversationMessageContent(
            identity: widget.markdownIdentity,
            data: widget.message.text,
            foreground: widget.authorIsUser
                ? colors.text
                : agentConversationMessageForeground(
                    colors,
                    widget.message.role,
                  ),
            accent: colors.selectionInk,
            // On the violet bubble the surface tones read as opaque slabs, so
            // inline code and blocks tint the bubble itself: with the dark
            // on-brand ink in dark, with the interaction violet in light.
            codeBackground: widget.authorIsUser
                ? ownBlockInk.withAlpha(
                    DsMessagingGroupMessageRow.userCodeBackgroundAlphaByte,
                  )
                : agentConversationToneColor(colors, widget.adapter.codeTone),
            blockBackground: widget.authorIsUser
                ? ownBlockInk.withAlpha(
                    DsMessagingGroupMessageRow.userBlockBackgroundAlphaByte,
                  )
                : agentConversationToneColor(colors, widget.adapter.quoteTone),
            borderColor: colors.line,
            renderStyle: widget.adapter.markdownStyle,
            images: widget.message.images,
            isStreaming: widget.isStreaming,
          );
    final decorations = MessagingMessageDecorations.maybeOf(context);
    final inBubbleQuote = decorations?.inBubbleQuoteBuilder?.call(
      context,
      widget.message,
    );
    final inBubbleFooter = decorations?.inBubbleFooterBuilder?.call(
      context,
      widget.message,
    );
    final expandedFooter = decorations?.footerBuilder?.call(
      context,
      widget.message,
    );
    final highlighted =
        decorations?.isHighlighted?.call(widget.message) ?? false;
    final anchorKey = decorations?.anchorKeyFor?.call(widget.message);
    final bubbleRadius = widget.authorIsUser
        ? const BorderRadius.only(
            topLeft: Radius.circular(
              MessagingDesktopMetrics.bubbleCornerRadius,
            ),
            topRight: Radius.circular(
              MessagingDesktopMetrics.bubbleCornerRadius,
            ),
            bottomLeft: Radius.circular(
              MessagingDesktopMetrics.bubbleCornerRadius,
            ),
            bottomRight: Radius.circular(
              MessagingDesktopMetrics.bubbleAnchorCornerRadius,
            ),
          )
        : BorderRadius.circular(DsMessagingGroupMessageRow.agentBubbleRadius);
    final bubblePadding = DsMessagingGroupMessageRow.bubblePadding;
    final linkedRunId = decorations?.prismRunIdFor?.call(widget.message);
    final canReply =
        decorations?.onReply != null && !waiting && terminal == null;
    final bubbleBody = inBubbleQuote == null
        ? content
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              inBubbleQuote,
              const SizedBox(height: LicoContentSpacing.compact),
              content,
            ],
          );
    final interactiveBody = MessageInteractionListener(
      onDoubleClick:
          linkedRunId != null &&
              linkedRunId.isNotEmpty &&
              decorations?.onFocusRun != null
          ? () => decorations!.onFocusRun!(linkedRunId)
          : null,
      onLongPress: canReply
          ? () => decorations!.onReply!(widget.message)
          : null,
      child: inBubbleFooter != null
          ? Padding(padding: bubblePadding, child: bubbleBody)
          : bubbleBody,
    );
    final bubbleInterior = inBubbleFooter == null
        ? interactiveBody
        : ClipRRect(
            borderRadius: bubbleRadius,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                interactiveBody,
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: colors.line,
                        width: DsMessagingDesktopMetrics.bubbleEdgeRimWidth,
                      ),
                    ),
                  ),
                  child: inBubbleFooter,
                ),
              ],
            ),
          );
    final effectivePadding = inBubbleFooter != null
        ? EdgeInsets.zero
        : bubblePadding;
    // A sticker renders as the bare expression image like the demo
    // transcript: no bubble chrome behind it.
    final rawBubble = stickerExpressionId != null
        ? bubbleInterior
        : widget.authorIsUser
        ? MessagingUserBubbleGlass(
            key: const Key('messaging-message-bubble'),
            borderRadius: bubbleRadius,
            padding: effectivePadding,
            hovered: _hovered,
            child: bubbleInterior,
          )
        : MessagingAgentBubble(
            key: const Key('messaging-message-bubble'),
            borderRadius: bubbleRadius,
            padding: effectivePadding,
            hovered: _hovered,
            agentKey: widget.agentKey,
            child: bubbleInterior,
          );
    final contextMenuBubble = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapDown: (details) =>
          _showMessageMenu(context, details, decorations),
      child: highlighted
          ? DecoratedBox(
              decoration: continuousHairlineDecoration(
                color: colors.selectionInk.withValues(
                  alpha: DsRunCard.badgeFillAlpha,
                ),
                borderRadius: bubbleRadius,
                stroke: colors.selectionInk.withValues(
                  alpha: DsDynamicRoomActiveSeatPill.strokeAlpha,
                ),
              ),
              child: rawBubble,
            )
          : rawBubble,
    );
    final sideWhisper = _buildSideWhisperControls(context, decorations);
    final failed =
        widget.authorIsUser &&
        widget.message.deliveryState ==
            AgentConversationMessageDeliveryState.failed;
    Widget buildAlignedRow(bool allowSideWhisper) {
      final visibleSideWhisper = allowSideWhisper ? sideWhisper : null;
      if (widget.authorIsUser) {
        return Align(
          alignment: Alignment.centerRight,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (failed && widget.onRetryMessage != null) ...[
                _MessagingFailedMessageRetry(
                  messageId: widget.message.id,
                  onRetry: widget.onRetryMessage!,
                ),
                const SizedBox(width: DsMessagingGroupMessageRow.retryGap),
              ],
              if (visibleSideWhisper != null) ...[
                visibleSideWhisper,
                const SizedBox(width: DsMessagingGroupMessageRow.actionsGap),
              ],
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: _bubbleMinWidth,
                    maxWidth: widget.adapter.userBubble.maxWidth,
                  ),
                  child: contextMenuBubble,
                ),
              ),
            ],
          ),
        );
      }
      return Align(
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: _bubbleMinWidth),
                child: contextMenuBubble,
              ),
            ),
            if (visibleSideWhisper != null) ...[
              const SizedBox(width: DsMessagingGroupMessageRow.actionsGap),
              visibleSideWhisper,
            ],
          ],
        ),
      );
    }

    final bubbleRegion = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: FocusableActionDetector(
        focusNode: _executionReturnFocusNode,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        child: Padding(
          padding: DsMessagingGroupMessageRow.rowPadding,
          child: sideWhisper == null
              ? buildAlignedRow(false)
              : LayoutBuilder(
                  builder: (context, constraints) => buildAlignedRow(
                    constraints.maxWidth >=
                        DsMessagingConversationHistoryMenu.width,
                  ),
                ),
        ),
      ),
    );
    final Widget assembled = expandedFooter == null
        ? bubbleRegion
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [bubbleRegion, expandedFooter],
          );
    return anchorKey == null
        ? assembled
        : KeyedSubtree(key: anchorKey, child: assembled);
  }
}

/// A sticker message renders the bundled expression without bubble chrome,
/// matching the demo transcript.
final class _MessagingStickerMessage extends StatelessWidget {
  const _MessagingStickerMessage({
    required this.expressionId,
    required this.authorIsUser,
  });

  final String expressionId;
  final bool authorIsUser;

  static const double _extent = DsMessagingStickerMessage.extent;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final name = MascotCatalog.expressionName(
      expressionId,
      chinese: strings.isChinese,
    );
    return Column(
      key: const Key('messaging-sticker-message'),
      crossAxisAlignment: authorIsUser
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          image: true,
          label: strings.stickerDeliveredNote(name),
          child: MascotExpressionMotion(
            expressionId: expressionId,
            size: _extent,
            child: MascotImage.expression(
              expressionId,
              size: _extent,
              semanticLabel: name,
            ),
          ),
        ),
      ],
    );
  }
}

/// Failure affordance layered beside the unchanged ordinary user bubble.
class _MessagingFailedMessageRetry extends StatelessWidget {
  const _MessagingFailedMessageRetry({
    required this.messageId,
    required this.onRetry,
  });

  final String messageId;
  final Future<void> Function(String) onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Padding(
      padding: DsMessagingFailedMessageRetry.padding,
      child: Tooltip(
        message: LicoStrings.of(context).retry,
        waitDuration: LicoMotion.tooltipWait,
        child: IconButton(
          key: Key('messaging-message-retry-action-$messageId'),
          constraints: const BoxConstraints.tightFor(
            width: DsMessagingFailedMessageRetry.retryButtonWidth,
            height: DsMessagingFailedMessageRetry.retryButtonHeight,
          ),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          onPressed: () => onRetry(messageId),
          icon: Icon(
            Icons.refresh_rounded,
            size: DsMessagingFailedMessageRetry.retryIconSize,
            color: colors.error,
          ),
        ),
      ),
    );
  }
}

class _MessagingUserAvatar extends StatelessWidget {
  const _MessagingUserAvatar({required this.accessibilityLabel});

  final String accessibilityLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: accessibilityLabel,
      child: MessagingSelfAvatar(
        key: const Key('messaging-user-avatar'),
        size: MessagingDesktopMetrics.conversationAvatarExtent,
      ),
    );
  }
}

/// The small caps pill marking an agent participant, mirroring the BOT badge
/// in chat clients.
class _MessagingAgentBadge extends StatelessWidget {
  const _MessagingAgentBadge({required this.participantRole});

  final String participantRole;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final role = switch (participantRole.trim().toLowerCase()) {
      'assistant' => strings.assistantBadge,
      'specialist' => strings.dynamicRoomSpecialist,
      'member' || 'peer-agent' => strings.subagentBadge,
      'main-agent' => strings.mainAgentBadge,
      _ => strings.agentBadge,
    };
    return Container(
      key: const Key('messaging-agent-badge'),
      padding: DsMessagingAgentBadge.padding,
      decoration: continuousHairlineDecoration(
        borderRadius: BorderRadius.circular(DsMessagingAgentBadge.borderRadius),
        stroke: colors.isDark
            ? DsMessagingAgentBadge.strokeDarkColor
            : colors.line.withAlpha(DsMessagingAgentBadge.lightStrokeAlphaByte),
      ),
      child: Text(
        role,
        style: TextStyle(
          color: colors.textMuted,
          fontSize: DsMessagingAgentBadge.fontSize,
          fontWeight: DsMessagingAgentBadge.fontWeight,
          letterSpacing: DsMessagingAgentBadge.letterSpacing,
          height: DsMessagingAgentBadge.lineHeight,
        ),
      ),
    );
  }
}

class _MessagingRuntimeModelCapsule extends StatelessWidget {
  const _MessagingRuntimeModelCapsule({
    super.key,
    required this.modelLabel,
    required this.effortLabel,
  });

  final String modelLabel;
  final String effortLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final label = [
      if (modelLabel.isNotEmpty) modelLabel,
      if (effortLabel.isNotEmpty) effortLabel,
    ].join(' · ');
    return Container(
      padding: DsMessagingRuntimeModelCapsule.padding,
      decoration: continuousHairlineDecoration(
        borderRadius: BorderRadius.circular(
          DsMessagingRuntimeModelCapsule.borderRadius,
        ),
        stroke: colors.isDark
            ? DsMessagingRuntimeModelCapsule.strokeDarkColor
            : colors.line.withAlpha(
                DsMessagingRuntimeModelCapsule.lightStrokeAlphaByte,
              ),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: colors.textMuted,
          fontSize: DsMessagingRuntimeModelCapsule.fontSize,
          fontWeight: DsMessagingRuntimeModelCapsule.fontWeight,
          letterSpacing: DsMessagingRuntimeModelCapsule.letterSpacing,
          height: DsMessagingRuntimeModelCapsule.lineHeight,
        ),
      ),
    );
  }
}

class _ContinuousAssistantTimelineCard extends StatelessWidget {
  const _ContinuousAssistantTimelineCard({required this.message});

  final AgentConversationMessage message;

  @override
  Widget build(BuildContext context) {
    final scope = ContinuousAssistantHostScope.maybeOf(context);
    Map<String, dynamic> metadata = const <String, dynamic>{};
    try {
      final decoded = jsonDecode(message.text);
      if (decoded is Map) {
        metadata = Map<String, dynamic>.from(decoded);
      }
    } on Object {
      metadata = <String, dynamic>{
        'goalId': message.cardTitle,
        'childConversationId': message.text,
      };
    }
    final sequence = int.tryParse((metadata['sequence'] ?? '').toString()) ?? 0;
    final task = continuousAssistantTaskFromCardMetadata(
      metadata: metadata,
      parentConversationId: scope?.conversationId ?? '',
      eventId: message.id,
      sequence: sequence,
    );
    if (task == null) {
      return const SizedBox.shrink();
    }
    final live = scope?.progressFor(task.relation.goalId);
    final resolved = live == null
        ? task
        : ContinuousAssistantTaskView(
            relation: task.relation,
            progress: live,
            contract: task.contract,
            matter: task.matter,
            childWorkContexts: task.childWorkContexts,
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: LicoContentSpacing.item),
      child: ContinuousAssistantParentCard(
        task: resolved,
        onOpenChild: scope == null
            ? null
            : (_) => scope.onOpenChild(resolved.relation.childConversationId),
        onCommand: scope?.onCommand,
      ),
    );
  }
}

Object _messageIdentity(AgentConversationMessage message) =>
    message.stableIdentity.isNotEmpty
    ? message.stableIdentity
    : (message.id, message.createdAt);
