import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_glass_option_card.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_media_actions.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_toast.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Optional per-message hooks scoped by host panes (such as group chat
/// threads) without coupling [MessagingMessageGroup] or [ConversationNotice]
/// to group-conversation state.
final class MessagingMessageDecorations extends InheritedWidget {
  const MessagingMessageDecorations({
    super.key,
    this.inBubbleFooterBuilder,
    this.footerBuilder,
    this.inBubbleQuoteBuilder,
    this.onReply,
    this.prismRunIdFor,
    this.onFocusRun,
    this.isHighlighted,
    this.anchorKeyFor,
    this.noticeBuilder,
    this.stateToken,
    required super.child,
  });

  /// Builds the full-bleed Telegram-style in-bubble footer rendered inside the
  /// bottom of a Thread root bubble (separated by a crisp 1px hairline).
  final Widget? Function(
    BuildContext context,
    AgentConversationMessage message,
  )?
  inBubbleFooterBuilder;

  /// Builds the expanded Discord-style curved spine Thread replies stream
  /// rendered immediately beneath the root bubble (`top: 0`, zero vertical gap).
  final Widget? Function(
    BuildContext context,
    AgentConversationMessage message,
  )?
  footerBuilder;

  /// Builds a Telegram-style inline quote callout rendered at the top inside
  /// a bubble when that top-level message quotes another message.
  final Widget? Function(
    BuildContext context,
    AgentConversationMessage message,
  )?
  inBubbleQuoteBuilder;

  /// Invoked when the user triggers reply (side-edge pill, right-click menu,
  /// or stationary long-press on a bubble).
  final void Function(AgentConversationMessage message)? onReply;

  /// Resolves the 1:1 `PrismLiveRun.runId` bound to a main-chat bubble, if any.
  final String? Function(AgentConversationMessage message)? prismRunIdFor;

  /// Opens `棱镜房间` and focuses/highlights [runId].
  final ValueChanged<String>? onFocusRun;

  /// Whether a top-level bubble should briefly show a jump highlight ring.
  final bool Function(AgentConversationMessage message)? isHighlighted;

  /// Optional [GlobalKey] attached to a top-level bubble so quote callouts can
  /// scroll to it via [Scrollable.ensureVisible].
  final GlobalKey? Function(AgentConversationMessage message)? anchorKeyFor;

  /// Optional custom renderer for structured notice messages (such as
  /// `dynamic-room.thread-notice`). Returning null falls back to the default
  /// notice pill.
  final Widget? Function(
    BuildContext context,
    AgentConversationMessage message,
  )?
  noticeBuilder;

  /// Structural token capturing external state read by the builders (expanded
  /// threads, highlights, live runs, workcard filter) so dependent rows rebuild
  /// only when decoration state actually changes.
  final Object? stateToken;

  static MessagingMessageDecorations? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MessagingMessageDecorations>();

  @override
  bool updateShouldNotify(MessagingMessageDecorations oldWidget) =>
      stateToken != oldWidget.stateToken ||
      (inBubbleFooterBuilder == null) !=
          (oldWidget.inBubbleFooterBuilder == null) ||
      (footerBuilder == null) != (oldWidget.footerBuilder == null) ||
      (inBubbleQuoteBuilder == null) !=
          (oldWidget.inBubbleQuoteBuilder == null) ||
      (onReply == null) != (oldWidget.onReply == null) ||
      (prismRunIdFor == null) != (oldWidget.prismRunIdFor == null) ||
      (onFocusRun == null) != (oldWidget.onFocusRun == null) ||
      (noticeBuilder == null) != (oldWidget.noticeBuilder == null);
}

/// Shows the unified Telegram-style right-click context menu for any main-chat
/// bubble or inline Thread reply, differentiated cleanly for text vs photo
/// messages and surfacing `在棱镜房间查看`, `执行过程`, and destructive `删除`.
Future<void> showTelegramMessageContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required bool authorIsUser,
  required String text,
  List<AgentConversationImageAttachment> images = const [],
  VoidCallback? onReply,
  Future<void> Function(String text)? onCopyText,
  String? linkedRunId,
  ValueChanged<String>? onFocusRun,
  VoidCallback? onOpenExecution,
  Future<void> Function()? onDelete,
}) async {
  final colors = context.licoColors;
  final strings = LicoStrings.of(context);
  final trimmedText = text.trim();
  final hasImages = images.isNotEmpty;
  final hasText = trimmedText.isNotEmpty;
  final resolvedRunId = linkedRunId?.trim() ?? '';
  final hasPrism = resolvedRunId.isNotEmpty && onFocusRun != null;
  final hasExecution = !authorIsUser && onOpenExecution != null;
  final hasDelete = authorIsUser && onDelete != null;

  final actions = <MessagingGlassMenuAction<String>>[];
  if (onReply != null) {
    actions.add(
      MessagingGlassMenuAction<String>(
        value: 'reply',
        label: strings.threadReplyAction,
        shortcut: '⌘R',
        leading: Icon(
          Icons.reply_rounded,
          size: DsMessagingGroupMessageRow.messageMenuIconSize,
          color: colors.textSecondary,
        ),
      ),
    );
  }
  if (hasImages) {
    actions.add(
      MessagingGlassMenuAction<String>(
        value: 'copy-image',
        label: strings.threadReplyCopyImage,
        shortcut: '⌘C',
        leading: Icon(
          Icons.image_outlined,
          size: DsMessagingGroupMessageRow.messageMenuIconSize,
          color: colors.textSecondary,
        ),
      ),
    );
    actions.add(
      MessagingGlassMenuAction<String>(
        value: 'save-images',
        label: images.length > 1
            ? strings.threadReplySaveAllImagesAs
            : strings.threadReplySaveImageAs,
        shortcut: '⌘S',
        leading: Icon(
          Icons.download_rounded,
          size: DsMessagingGroupMessageRow.messageMenuIconSize,
          color: colors.textSecondary,
        ),
      ),
    );
    if (hasText && onCopyText != null) {
      actions.add(
        MessagingGlassMenuAction<String>(
          value: 'copy-text',
          label: strings.threadReplyCopyText,
          leading: Icon(
            Icons.copy_rounded,
            size: DsMessagingGroupMessageRow.messageMenuIconSize,
            color: colors.textSecondary,
          ),
        ),
      );
    }
  } else if (hasText && onCopyText != null) {
    actions.add(
      MessagingGlassMenuAction<String>(
        value: 'copy-text',
        label: strings.threadReplyCopyText,
        shortcut: '⌘C',
        leading: Icon(
          Icons.copy_rounded,
          size: DsMessagingGroupMessageRow.messageMenuIconSize,
          color: colors.textSecondary,
        ),
      ),
    );
  }

  if (hasPrism) {
    actions.add(
      MessagingGlassMenuAction<String>(
        value: 'prism-room',
        label: strings.prismFocusInRoom,
        dividerBefore: actions.isNotEmpty,
        leading: Icon(
          Icons.view_sidebar_outlined,
          size: DsMessagingGroupMessageRow.messageMenuIconSize,
          color: colors.textSecondary,
        ),
      ),
    );
  }
  if (hasExecution) {
    actions.add(
      MessagingGlassMenuAction<String>(
        value: 'execution',
        label: strings.executionProcess,
        dividerBefore: actions.isNotEmpty && !hasPrism,
        leading: Icon(
          Icons.visibility_outlined,
          size: DsMessagingGroupMessageRow.messageMenuIconSize,
          color: colors.textSecondary,
        ),
      ),
    );
  }
  if (hasDelete) {
    actions.add(
      MessagingGlassMenuAction<String>(
        value: 'delete',
        label: strings.delete,
        dividerBefore: actions.isNotEmpty,
        destructive: true,
        leading: const Icon(
          Icons.delete_outline_rounded,
          size: DsMessagingGroupMessageRow.messageMenuIconSize,
        ),
      ),
    );
  }

  if (actions.isEmpty) return;

  final selected = await showMessagingGlassMenu<String>(
    context: context,
    globalPosition: globalPosition,
    menuKey: const Key('messaging-message-context-menu'),
    actions: actions,
  );
  if (selected == null || !context.mounted) return;

  switch (selected) {
    case 'reply':
      onReply?.call();
    case 'copy-text':
      if (onCopyText != null && hasText) {
        await onCopyText(trimmedText);
        if (context.mounted) {
          showLicoToast(
            context,
            message: strings.conversationMessageCopied,
            kind: LicoToastKind.success,
          );
        }
      }
    case 'copy-image':
      if (hasImages) {
        await copyConversationImageToClipboard(context, images.first);
      }
    case 'save-images':
      if (hasImages) {
        await saveConversationImagesAs(context, images);
      }
    case 'prism-room':
      if (hasPrism) {
        onFocusRun(resolvedRunId);
      }
    case 'execution':
      onOpenExecution?.call();
    case 'delete':
      await onDelete?.call();
  }
}

/// Non-intrusive pointer listener implementing Telegram/Prism bubble & thread
/// gestures without adding single-tap latency or interfering with text drag
/// selection:
/// - **Single click / drag**: passes through cleanly (reading & text selection).
/// - **Double-click**: invokes [onDoubleClick] (opens & focuses `棱镜房间`).
/// - **Stationary long-press (~450ms, <= 6px drift)**: invokes [onLongPress].
final class MessageInteractionListener extends StatefulWidget {
  const MessageInteractionListener({
    super.key,
    this.onDoubleClick,
    this.onLongPress,
    required this.child,
  });

  final VoidCallback? onDoubleClick;
  final VoidCallback? onLongPress;
  final Widget child;

  static const Duration longPressDelay = Duration(milliseconds: 450);
  static const double maxLongPressDrift = 6;

  @override
  State<MessageInteractionListener> createState() =>
      _MessageInteractionListenerState();
}

class _MessageInteractionListenerState
    extends State<MessageInteractionListener> {
  int? _activePointer;
  Offset _downPosition = Offset.zero;
  bool _movedBeyondSlop = false;
  bool _longPressFired = false;
  Timer? _longPressTimer;
  Duration? _lastTapTimeStamp;
  Offset? _lastTapPosition;

  void _cancelLongPress() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
  }

  @override
  void dispose() {
    _cancelLongPress();
    super.dispose();
  }

  void _handlePointerDown(PointerDownEvent event) {
    if ((event.buttons & kPrimaryButton) == 0) return;
    _cancelLongPress();
    _activePointer = event.pointer;
    _downPosition = event.position;
    _movedBeyondSlop = false;
    _longPressFired = false;
    if (widget.onLongPress != null) {
      _longPressTimer = Timer(MessageInteractionListener.longPressDelay, () {
        if (!mounted || _activePointer != event.pointer || _movedBeyondSlop) {
          return;
        }
        _longPressFired = true;
        _lastTapTimeStamp = null;
        _lastTapPosition = null;
        // Cancel competing tap recognizers (such as photo lightbox InkWells)
        // so releasing after a stationary long-press does not also fire onTap.
        GestureBinding.instance.cancelPointer(event.pointer);
        widget.onLongPress?.call();
      });
    }
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (_activePointer != event.pointer) return;
    if (!_movedBeyondSlop &&
        (event.position - _downPosition).distance >
            MessageInteractionListener.maxLongPressDrift) {
      _movedBeyondSlop = true;
      _cancelLongPress();
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (_activePointer != event.pointer) return;
    _cancelLongPress();
    final moved = _movedBeyondSlop;
    final longPressed = _longPressFired;
    _activePointer = null;
    if (moved || longPressed || widget.onDoubleClick == null) return;
    final previousTime = _lastTapTimeStamp;
    final previousPosition = _lastTapPosition;
    if (previousTime != null && previousPosition != null) {
      final elapsed = event.timeStamp - previousTime;
      final distance = (event.position - previousPosition).distance;
      if (elapsed >= Duration.zero &&
          elapsed <= kDoubleTapTimeout &&
          distance <= kDoubleTapSlop) {
        _lastTapTimeStamp = null;
        _lastTapPosition = null;
        widget.onDoubleClick?.call();
        return;
      }
    }
    _lastTapTimeStamp = event.timeStamp;
    _lastTapPosition = event.position;
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (_activePointer != event.pointer) return;
    _cancelLongPress();
    _activePointer = null;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onDoubleClick == null && widget.onLongPress == null) {
      return widget.child;
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: _handlePointerUp,
      onPointerCancel: _handlePointerCancel,
      child: widget.child,
    );
  }
}
