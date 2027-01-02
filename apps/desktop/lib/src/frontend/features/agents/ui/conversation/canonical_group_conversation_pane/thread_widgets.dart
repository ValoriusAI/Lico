import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_image_attachments.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_avatar.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_media_actions.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_message_decorations.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/messaging/conversation_motion/agent_waiting_indicator.dart';
import 'package:licoup/src/frontend/shared/messaging/messaging_self_avatar.dart';
import 'package:licoup/src/frontend/shared/ui/agent_brand_palette.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';
import 'package:licoup/src/frontend/shared/ui/lico_icon_button.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

import 'projection.dart';

/// Full-bleed Telegram-style in-bubble Thread footer embedded directly at the
/// bottom of a Thread root bubble: overlapping circular replier avatars, bold
/// brand-tinted reply count, Discord-style latest-reply micro-preview when
/// collapsed, right-aligned latest timestamp, and smooth rotating chevron.
final class GroupThreadInBubbleFooter extends StatefulWidget {
  const GroupThreadInBubbleFooter({
    super.key,
    required this.thread,
    required this.expanded,
    required this.hideWorkcards,
    required this.rootAuthorIsUser,
    required this.rootAuthorAgentId,
    required this.targets,
    required this.onToggleExpanded,
  });

  final CanonicalGroupThreadProjection thread;
  final bool expanded;
  final bool hideWorkcards;
  final bool rootAuthorIsUser;
  final String rootAuthorAgentId;
  final List<TargetCandidate> targets;
  final VoidCallback onToggleExpanded;

  @override
  State<GroupThreadInBubbleFooter> createState() =>
      _GroupThreadInBubbleFooterState();
}

class _GroupThreadInBubbleFooterState extends State<GroupThreadInBubbleFooter> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final visibleReplies = widget.thread.visibleReplies(
      hideWorkcards: widget.hideWorkcards,
    );
    if (visibleReplies.isEmpty) return const SizedBox.shrink();

    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final repliers = widget.thread.replierIdentities(
      hideWorkcards: widget.hideWorkcards,
    );
    final latestReply = visibleReplies.last;
    final latestUnixMs = widget.thread.latestReplyUnixMs(
      hideWorkcards: widget.hideWorkcards,
    );
    final latestTimeLabel = latestUnixMs > 0
        ? MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(
              DateTime.fromMillisecondsSinceEpoch(latestUnixMs),
            ),
          )
        : '';
    final latestAuthor = latestReply.authorIsUser
        ? strings.you
        : latestReply.authorName.trim().isNotEmpty
        ? latestReply.authorName.trim()
        : latestReply.authorAgentId;
    final latestExcerpt = _quoteSummary(latestReply.toMessageRef(), strings);
    final latestPreview = latestExcerpt.isEmpty
        ? latestAuthor
        : '$latestAuthor: $latestExcerpt';

    return _AuthorAccentBuilder(
      authorIsUser: widget.rootAuthorIsUser,
      agentId: widget.rootAuthorAgentId,
      builder: (context, accent) {
        final fill = widget.expanded
            ? accent.withValues(alpha: DsPrismDecisionTrail.chipAlpha)
            : _hovered
            ? accent.withValues(
                alpha: DsDynamicRoomActiveSeatPill.backgroundAlpha,
              )
            : accent.withValues(alpha: DsPrismDecisionTrail.darkFillAlpha);
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: AnimatedContainer(
            duration: context.motion(LicoMotion.micro),
            curve: LicoMotion.standard,
            color: fill,
            child: InkWell(
              key: Key('group-thread-bar-${widget.thread.rootEventId}'),
              onTap: widget.onToggleExpanded,
              child: Padding(
                padding: DsPrismDisclosureHeader.padding,
                child: Row(
                  children: [
                    _OverlappingReplierAvatars(
                      repliers: repliers,
                      targets: widget.targets,
                      ringCutoutColor: colors.isDark
                          ? DsMessagingAgentBubble.fillDarkColor
                          : colors.surface,
                    ),
                    const SizedBox(width: DsRunCard.titleGap),
                    Text(
                      strings.threadReplyCount(visibleReplies.length),
                      style: TextStyle(
                        color: accent,
                        fontSize: DsPrismLiveSeatCard.statusFontSize,
                        fontWeight: DsRunCard.titleFontWeight,
                      ),
                    ),
                    if (!widget.expanded && latestPreview.isNotEmpty) ...[
                      const SizedBox(
                        width: DsDynamicRoomActiveSeatPill.identityGap,
                      ),
                      Expanded(
                        child: Text(
                          '· $latestPreview',
                          key: Key(
                            'group-thread-preview-${widget.thread.rootEventId}',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textSecondary,
                            fontSize: DsPrismLiveSeatCard.earlierStepFontSize,
                            height: DsRunCard.secondaryStepLineHeight,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    if (latestTimeLabel.isNotEmpty) ...[
                      const SizedBox(width: DsRunCard.spacing),
                      Text(
                        latestTimeLabel,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: DsMessagingGroupMessageRow.metaFontSize,
                          fontWeight: DsMessagingGroupMessageRow.metaFontWeight,
                          height: DsMessagingGroupMessageRow.metaLineHeight,
                        ),
                      ),
                    ],
                    const SizedBox(
                      width: DsDynamicRoomActiveSeatPill.warningGap,
                    ),
                    AnimatedRotation(
                      turns: widget.expanded ? 0.5 : 0.0,
                      duration: context.motion(LicoMotion.short),
                      curve: LicoMotion.standard,
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: DsPrismDisclosureHeader.disclosureIconSize,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Overlapping Telegram-style circular mini avatars (up to 3 repliers) with
/// subtle dark cutout rings between overlapping circles.
final class _OverlappingReplierAvatars extends StatelessWidget {
  const _OverlappingReplierAvatars({
    required this.repliers,
    required this.targets,
    required this.ringCutoutColor,
  });

  final List<CanonicalGroupThreadReplier> repliers;
  final List<TargetCandidate> targets;
  final Color ringCutoutColor;

  static const int _maxAvatars = 3;

  @override
  Widget build(BuildContext context) {
    final count = math.min(repliers.length, _maxAvatars);
    if (count == 0) return const SizedBox.shrink();
    const extent = DsDynamicRoomActiveSeatPill.messagingAgentAvatarSize;
    const overlap = DsDynamicRoomActiveSeatPill.identityGap;
    const step = extent - overlap;
    final totalWidth = extent + (count - 1) * step;
    final colors = context.licoColors;
    return SizedBox(
      width: totalWidth,
      height: extent,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var index = 0; index < count; index++)
            Positioned(
              left: index * step,
              top: 0,
              child: Container(
                width: extent,
                height: extent,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.isDark ? colors.surface : colors.surfaceLow,
                  border: Border.all(
                    color: ringCutoutColor,
                    width: DsMessagingDesktopMetrics.bubbleEdgeRimWidth,
                  ),
                ),
                child: ClipOval(
                  child: Center(
                    child: _ThreadMiniAvatar(
                      isUser: repliers[index].isUser,
                      agentId: repliers[index].agentId,
                      targets: targets,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Discord-style curved gradient `╰─` spine Thread replies stream anchored
/// flush against the root bubble's bottom rim (`top: 0`, zero vertical gap).
final class GroupThreadRepliesSection extends StatelessWidget {
  const GroupThreadRepliesSection({
    super.key,
    required this.thread,
    required this.expanded,
    required this.hideWorkcards,
    required this.rootAuthorIsUser,
    required this.rootAuthorAgentId,
    required this.refsByEventId,
    required this.targets,
    required this.liveRuns,
    required this.assistantMembershipId,
    required this.onToggleExpanded,
    required this.onReplyTo,
    required this.onFocusRun,
    required this.onJumpToMessage,
    required this.onCopyText,
    this.onDeleteReply,
    required this.replyKeyFor,
    this.highlightedReplyEventId,
  });

  final CanonicalGroupThreadProjection thread;
  final bool expanded;
  final bool hideWorkcards;
  final bool rootAuthorIsUser;
  final String rootAuthorAgentId;
  final Map<String, CanonicalGroupMessageRef> refsByEventId;
  final List<TargetCandidate> targets;
  final Iterable<PrismLiveRun> liveRuns;
  final String assistantMembershipId;
  final VoidCallback onToggleExpanded;
  final ValueChanged<CanonicalGroupMessageRef> onReplyTo;
  final ValueChanged<String> onFocusRun;
  final ValueChanged<String> onJumpToMessage;
  final Future<void> Function(String text) onCopyText;
  final Future<void> Function(String eventId)? onDeleteReply;
  final GlobalKey Function(String eventId) replyKeyFor;
  final String? highlightedReplyEventId;

  @override
  Widget build(BuildContext context) {
    final visibleReplies = thread.visibleReplies(hideWorkcards: hideWorkcards);
    if (visibleReplies.isEmpty) return const SizedBox.shrink();

    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final revealDuration = context.motion(LicoMotion.medium);
    final totalRows = visibleReplies.length + 1;
    const gutterWidth = DsDynamicRoomWorkcard.agentTileSize;
    const spineX = DsDynamicRoomActiveSeatPill.messagingAgentAvatarSize;
    const cornerRadius = DsRunCard.menuRadius;
    const replyTopInset = LicoContentSpacing.compact;
    const avatarCenterOffset =
        DsDynamicRoomActiveSeatPill.messagingAgentAvatarSize / 2;
    final replyElbowY =
        replyTopInset +
        DsDynamicRoomActiveSeatPill.padding.top +
        avatarCenterOffset;
    final collapseElbowY =
        LicoContentSpacing.inline +
        DsDynamicRoomActiveSeatPill.padding.top +
        DsPrismDisclosureHeader.disclosureIconSize / 2;

    final Widget expandedBody = expanded
        ? _AuthorAccentBuilder(
            authorIsUser: rootAuthorIsUser,
            agentId: rootAuthorAgentId,
            builder: (context, accent) {
              final spineTopColor = accent.withValues(
                alpha: DsPrismDecisionTrail.lightFillAlpha,
              );
              final spineBottomColor = colors.line;
              return Column(
                key: Key('group-thread-replies-${thread.rootEventId}'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (
                    var index = 0;
                    index < visibleReplies.length;
                    index++
                  ) ...[
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: gutterWidth,
                            child: CustomPaint(
                              painter: _DiscordThreadSpinePainter(
                                spineX: spineX,
                                elbowY: replyElbowY,
                                cornerRadius: cornerRadius,
                                strokeWidth: DsDockBadge.strokeWidth,
                                startColor: Color.lerp(
                                  spineTopColor,
                                  spineBottomColor,
                                  index / totalRows,
                                )!,
                                endColor: Color.lerp(
                                  spineTopColor,
                                  spineBottomColor,
                                  (index + 1) / totalRows,
                                )!,
                                isLast: false,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: replyTopInset,
                              ),
                              child: KeyedSubtree(
                                key: replyKeyFor(visibleReplies[index].eventId),
                                child: _GroupThreadReplyRow(
                                  reply: visibleReplies[index],
                                  quoted:
                                      visibleReplies[index]
                                          .replyToEventId
                                          .isEmpty
                                      ? null
                                      : refsByEventId[visibleReplies[index]
                                            .replyToEventId],
                                  targets: targets,
                                  linkedRunId: resolveThreadReplyPrismRunId(
                                    visibleReplies[index],
                                    liveRuns,
                                    assistantMembershipId:
                                        assistantMembershipId,
                                  ),
                                  highlighted:
                                      highlightedReplyEventId ==
                                      visibleReplies[index].eventId,
                                  onReplyTo: onReplyTo,
                                  onFocusRun: onFocusRun,
                                  onJumpToMessage: onJumpToMessage,
                                  onCopyText: onCopyText,
                                  onDeleteReply: onDeleteReply,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: gutterWidth,
                          child: CustomPaint(
                            painter: _DiscordThreadSpinePainter(
                              spineX: spineX,
                              elbowY: collapseElbowY,
                              cornerRadius: cornerRadius,
                              strokeWidth: DsDockBadge.strokeWidth,
                              startColor: Color.lerp(
                                spineTopColor,
                                spineBottomColor,
                                visibleReplies.length / totalRows,
                              )!,
                              endColor: spineBottomColor,
                              isLast: true,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(
                              top: LicoContentSpacing.inline,
                              bottom: LicoContentSpacing.inline,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: DecoratedBox(
                                decoration: continuousHairlineDecoration(
                                  color: colors.isDark
                                      ? colors.surfaceRaised.withValues(
                                          alpha: DsRunCard.badgeFillAlpha,
                                        )
                                      : colors.surfaceLow,
                                  borderRadius: BorderRadius.circular(
                                    DsConversationNotice.borderRadius,
                                  ),
                                  stroke: colors.line,
                                ),
                                child: InkWell(
                                  key: Key(
                                    'group-thread-collapse-${thread.rootEventId}',
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    DsConversationNotice.borderRadius,
                                  ),
                                  onTap: onToggleExpanded,
                                  child: Padding(
                                    padding:
                                        DsDynamicRoomActiveSeatPill.padding,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.expand_less_rounded,
                                          size: DsPrismDisclosureHeader
                                              .disclosureIconSize,
                                          color: colors.textMuted,
                                        ),
                                        const SizedBox(
                                          width: DsDynamicRoomActiveSeatPill
                                              .warningGap,
                                        ),
                                        Text(
                                          strings.threadCollapse,
                                          style: TextStyle(
                                            color: colors.textMuted,
                                            fontSize: DsRunCard.badgeFontSize,
                                            fontWeight:
                                                DsRunCard.badgeFontWeight,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          )
        : const SizedBox.shrink();

    if (revealDuration == Duration.zero) {
      return expandedBody;
    }
    return AnimatedSize(
      duration: revealDuration,
      curve: LicoMotion.decelerate,
      alignment: Alignment.topCenter,
      child: expandedBody,
    );
  }
}

/// Paints one seamless vertical slice of the Discord-style curved gradient
/// spine (`├─` / `╰─` rounded quarter-circle elbows) inside a Thread row's left
/// gutter so variable-height replies and photos align pixel-perfectly.
final class _DiscordThreadSpinePainter extends CustomPainter {
  const _DiscordThreadSpinePainter({
    required this.spineX,
    required this.elbowY,
    required this.cornerRadius,
    required this.strokeWidth,
    required this.startColor,
    required this.endColor,
    required this.isLast,
  });

  final double spineX;
  final double elbowY;
  final double cornerRadius;
  final double strokeWidth;
  final Color startColor;
  final Color endColor;
  final bool isLast;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final x = spineX.clamp(strokeWidth, size.width - strokeWidth).toDouble();
    final targetY = elbowY.clamp(strokeWidth, size.height).toDouble();
    final r = math.min(
      cornerRadius,
      math.min(targetY, math.max(0.0, size.width - x)),
    );
    final shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [startColor, endColor],
    ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    final paint = Paint()
      ..shader = shader
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    if (isLast) {
      final path = Path()
        ..moveTo(x, 0)
        ..lineTo(x, math.max(0, targetY - r))
        ..quadraticBezierTo(x, targetY, x + r, targetY)
        ..lineTo(size.width, targetY);
      canvas.drawPath(path, paint);
      return;
    }

    // Continuous vertical trunk from top (y = 0) to bottom (y = size.height).
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);

    // Smooth quarter-circle elbow curving horizontally toward the reply avatar.
    final elbowPath = Path()
      ..moveTo(x, math.max(0, targetY - r))
      ..quadraticBezierTo(x, targetY, x + r, targetY)
      ..lineTo(size.width, targetY);
    canvas.drawPath(elbowPath, paint);
  }

  @override
  bool shouldRepaint(covariant _DiscordThreadSpinePainter oldDelegate) =>
      spineX != oldDelegate.spineX ||
      elbowY != oldDelegate.elbowY ||
      cornerRadius != oldDelegate.cornerRadius ||
      strokeWidth != oldDelegate.strokeWidth ||
      startColor != oldDelegate.startColor ||
      endColor != oldDelegate.endColor ||
      isLast != oldDelegate.isLast;
}

final class _GroupThreadReplyRow extends StatefulWidget {
  const _GroupThreadReplyRow({
    required this.reply,
    required this.quoted,
    required this.targets,
    required this.linkedRunId,
    required this.highlighted,
    required this.onReplyTo,
    required this.onFocusRun,
    required this.onJumpToMessage,
    required this.onCopyText,
    this.onDeleteReply,
  });

  final CanonicalGroupThreadReply reply;
  final CanonicalGroupMessageRef? quoted;
  final List<TargetCandidate> targets;
  final String? linkedRunId;
  final bool highlighted;
  final ValueChanged<CanonicalGroupMessageRef> onReplyTo;
  final ValueChanged<String> onFocusRun;
  final ValueChanged<String> onJumpToMessage;
  final Future<void> Function(String text) onCopyText;
  final Future<void> Function(String eventId)? onDeleteReply;

  @override
  State<_GroupThreadReplyRow> createState() => _GroupThreadReplyRowState();
}

class _GroupThreadReplyRowState extends State<_GroupThreadReplyRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final reply = widget.reply;
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final timeLabel = reply.createdAtUnixMs > 0
        ? MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(
              DateTime.fromMillisecondsSinceEpoch(reply.createdAtUnixMs),
            ),
          )
        : '';
    final target = reply.authorIsUser
        ? null
        : _resolveTarget(widget.targets, reply.authorAgentId);
    final authorLabel = reply.authorIsUser
        ? strings.you
        : reply.authorName.trim().isNotEmpty
        ? reply.authorName.trim()
        : target != null
        ? agentConversationTargetDisplayName(target)
        : reply.authorAgentId;
    final runId = widget.linkedRunId;
    final bodyText = reply.text.isNotEmpty
        ? reply.text
        : reply.cardSubtitle.isNotEmpty
        ? reply.cardSubtitle
        : reply.cardTitle;

    final Decoration decoration = widget.highlighted
        ? continuousHairlineDecoration(
            color: colors.selectionInk.withValues(
              alpha: DsPrismDecisionTrail.chipAlpha,
            ),
            borderRadius: BorderRadius.circular(LicoRadius.floating),
            stroke: colors.selectionInk.withValues(
              alpha: DsDynamicRoomActiveSeatPill.strokeAlpha,
            ),
          )
        : _hovered
        ? continuousHairlineDecoration(
            color: colors.isDark
                ? colors.surfaceRaised.withValues(
                    alpha: DsDynamicRoomActiveSeatPill.backgroundAlpha,
                  )
                : colors.surfaceLow,
            borderRadius: BorderRadius.circular(LicoRadius.floating),
            stroke: colors.line,
          )
        : continuousHairlineDecoration(
            color: colors.isDark
                ? colors.background.withValues(
                    alpha: DsDynamicRoomActiveSeatPill.strokeAlpha,
                  )
                : colors.surfaceLow.withValues(
                    alpha: DsPrismDecisionTrail.lightFillAlpha,
                  ),
            borderRadius: BorderRadius.circular(LicoRadius.floating),
            stroke: colors.line.withValues(
              alpha: DsPrismLiveSeatCard.earlierStepAlpha,
            ),
          );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: MessageInteractionListener(
        onDoubleClick: runId != null && runId.isNotEmpty
            ? () => widget.onFocusRun(runId)
            : null,
        onLongPress: reply.waitingForReply
            ? null
            : () => widget.onReplyTo(reply.toMessageRef()),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapDown: (details) => showTelegramMessageContextMenu(
            context: context,
            globalPosition: details.globalPosition,
            authorIsUser: reply.authorIsUser,
            text: bodyText,
            images: reply.images,
            onReply: reply.waitingForReply
                ? null
                : () => widget.onReplyTo(reply.toMessageRef()),
            onCopyText: widget.onCopyText,
            linkedRunId: runId,
            onFocusRun: widget.onFocusRun,
            onDelete: reply.authorIsUser && widget.onDeleteReply != null
                ? () => widget.onDeleteReply!(reply.eventId)
                : null,
          ),
          child: AnimatedContainer(
            key: Key('group-thread-reply-${reply.eventId}'),
            duration: context.motion(LicoMotion.short),
            curve: LicoMotion.standard,
            decoration: decoration,
            child: Padding(
              padding: DsDynamicRoomActiveSeatPill.padding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _ThreadMiniAvatar(
                        isUser: reply.authorIsUser,
                        agentId: reply.authorAgentId,
                        targets: widget.targets,
                      ),
                      const SizedBox(
                        width: DsDynamicRoomActiveSeatPill.identityGap,
                      ),
                      Flexible(
                        child: Text(
                          authorLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: DsPrismLiveSeatCard.statusFontSize,
                            fontWeight: DsRunCard.titleFontWeight,
                          ),
                        ),
                      ),
                      if (reply.isWorkcard && reply.cardTitle.isNotEmpty) ...[
                        const SizedBox(width: DsRunCard.spacing),
                        Flexible(
                          child: Text(
                            reply.cardTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: DsRunCard.badgeFontSize,
                              fontWeight: DsRunCard.badgeFontWeight,
                            ),
                          ),
                        ),
                      ],
                      if (timeLabel.isNotEmpty) ...[
                        const SizedBox(width: DsRunCard.spacing),
                        Text(
                          timeLabel,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: DsMessagingGroupMessageRow.metaFontSize,
                            fontWeight:
                                DsMessagingGroupMessageRow.metaFontWeight,
                            height: DsMessagingGroupMessageRow.metaLineHeight,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (widget.quoted != null)
                    Padding(
                      padding: const EdgeInsets.only(
                        top: LicoContentSpacing.inline,
                        bottom: LicoContentSpacing.inline,
                      ),
                      child: GroupQuoteCallout(
                        key: Key('group-thread-reply-quote-${reply.eventId}'),
                        quoted: widget.quoted!,
                        onTap: () =>
                            widget.onJumpToMessage(widget.quoted!.eventId),
                      ),
                    ),
                  if (reply.images.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(
                        top: LicoContentSpacing.inline,
                      ),
                      child: AgentConversationImageAttachmentList(
                        images: reply.images,
                      ),
                    ),
                  if (reply.waitingForReply || bodyText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(
                        top: LicoContentSpacing.inline,
                      ),
                      child: reply.waitingForReply
                          ? const Align(
                              alignment: Alignment.centerLeft,
                              child: AgentWaitingIndicator(),
                            )
                          : Text(
                              bodyText,
                              style: TextStyle(
                                color: colors.text,
                                fontSize: DsRunCard.summaryFontSize,
                                height: DsRunCard.summaryLineHeight,
                              ),
                            ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Telegram-style inline quote callout rendered at the top of a quoted main
/// bubble or Thread reply. Clicking jumps to and briefly highlights the quoted
/// message.
final class GroupQuoteCallout extends StatelessWidget {
  const GroupQuoteCallout({super.key, required this.quoted, this.onTap});

  final CanonicalGroupMessageRef quoted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final summary = _quoteSummary(quoted, strings);

    return _AuthorAccentBuilder(
      authorIsUser: quoted.authorIsUser,
      agentId: quoted.authorAgentId,
      builder: (context, accent) => DecoratedBox(
        decoration: BoxDecoration(
          color: accent.withValues(
            alpha: DsDynamicRoomActiveSeatPill.backgroundAlpha,
          ),
          borderRadius: BorderRadius.circular(DsRunCard.badgeRadius),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(DsRunCard.badgeRadius),
          onTap: onTap,
          child: Padding(
            padding: DsDynamicRoomActiveSeatPill.padding,
            child: IntrinsicHeight(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: DsDynamicRoomActiveSeatPill.warningGap,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(LicoRadius.chip),
                    ),
                  ),
                  const SizedBox(width: DsRunCard.spacing),
                  if (quoted.images.isNotEmpty) ...[
                    Center(
                      child: _TelegramPhotoThumbnail(
                        image: quoted.images.first,
                      ),
                    ),
                    const SizedBox(width: DsRunCard.spacing),
                  ],
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          quoted.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: accent,
                            fontSize: DsPrismLiveSeatCard.statusFontSize,
                            fontWeight: DsRunCard.titleFontWeight,
                          ),
                        ),
                        if (summary.isNotEmpty)
                          Text(
                            summary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: DsPrismLiveSeatCard.earlierStepFontSize,
                              height: DsRunCard.secondaryStepLineHeight,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Telegram-style embedded reply header rendered inside the unified rounded
/// composer capsule directly above the text input (`composerReplyHeader`).
final class GroupComposerReplyHeader extends StatelessWidget {
  const GroupComposerReplyHeader({
    super.key,
    required this.target,
    required this.onCancel,
  });

  final CanonicalGroupMessageRef target;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final summary = _quoteSummary(target, strings);

    return _AuthorAccentBuilder(
      authorIsUser: target.authorIsUser,
      agentId: target.authorAgentId,
      builder: (context, accent) => DecoratedBox(
        key: const Key('group-composer-reply-chip'),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: colors.line,
              width: DsMessagingDesktopMetrics.bubbleEdgeRimWidth,
            ),
          ),
        ),
        child: Padding(
          padding: DsPrismDisclosureHeader.padding,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: DsDynamicRoomActiveSeatPill.warningGap,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(LicoRadius.chip),
                  ),
                ),
                const SizedBox(width: DsRunCard.statusGap),
                if (target.images.isNotEmpty) ...[
                  Center(
                    child: _TelegramPhotoThumbnail(
                      key: const Key('group-composer-reply-thumbnail'),
                      image: target.images.first,
                    ),
                  ),
                  const SizedBox(width: DsRunCard.statusGap),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        strings.threadReplyHeaderPrefix(target.authorName),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: accent,
                          fontSize: DsPrismLiveSeatCard.statusFontSize,
                          fontWeight: DsRunCard.titleFontWeight,
                        ),
                      ),
                      if (summary.isNotEmpty)
                        Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: DsPrismLiveSeatCard.earlierStepFontSize,
                            height: DsRunCard.secondaryStepLineHeight,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: DsRunCard.spacing),
                Center(
                  child: LicoIconButton(
                    key: const Key('group-composer-reply-cancel'),
                    tooltip: strings.cancel,
                    size: LicoIconButtonSize.compact,
                    onPressed: onCancel,
                    icon: const Icon(Icons.close_rounded),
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

/// Slim centered jump reminder chip rendered in main chat for a top-level
/// `dynamic-room.thread-notice` event.
final class GroupThreadNoticeChip extends StatelessWidget {
  const GroupThreadNoticeChip({
    super.key,
    required this.notice,
    required this.targets,
    required this.onJump,
  });

  final CanonicalGroupThreadNotice notice;
  final List<TargetCandidate> targets;
  final VoidCallback onJump;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final target = notice.authorIsUser
        ? null
        : _resolveTarget(targets, notice.authorAgentId);
    final authorLabel = notice.authorIsUser
        ? strings.you
        : notice.authorName.trim().isNotEmpty
        ? notice.authorName.trim()
        : target != null
        ? agentConversationTargetDisplayName(target)
        : notice.authorAgentId;
    final separator = strings.isChinese ? '：' : ': ';
    final localizedSummary = strings.localizeRuntimeProgressText(
      notice.summary,
    );
    final headline = localizedSummary.isEmpty
        ? '$authorLabel ${strings.threadNoticeRepliedPrefix}'
        : '$authorLabel ${strings.threadNoticeRepliedPrefix}$separator$localizedSummary';

    return Center(
      child: DecoratedBox(
        decoration: continuousHairlineDecoration(
          color: colors.isDark
              ? colors.surfaceRaised.withValues(alpha: DsRunCard.badgeFillAlpha)
              : colors.surfaceLow,
          borderRadius: BorderRadius.circular(
            DsConversationNotice.borderRadius,
          ),
          stroke: colors.line,
        ),
        child: InkWell(
          key: Key('group-thread-notice-${notice.eventId}'),
          borderRadius: BorderRadius.circular(
            DsConversationNotice.borderRadius,
          ),
          onTap: onJump,
          child: Padding(
            padding: DsConversationNotice.padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ThreadMiniAvatar(
                  isUser: notice.authorIsUser,
                  agentId: notice.authorAgentId,
                  targets: targets,
                ),
                const SizedBox(width: DsDynamicRoomActiveSeatPill.identityGap),
                Flexible(
                  child: Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: DsConversationNotice.fontSize,
                      height: DsConversationNotice.lineHeight,
                    ),
                  ),
                ),
                const SizedBox(width: DsRunCard.spacing),
                Text(
                  strings.threadNoticeView,
                  key: Key('group-thread-notice-view-${notice.eventId}'),
                  style: TextStyle(
                    color: colors.selectionInk,
                    fontSize: DsConversationNotice.fontSize,
                    fontWeight: DsRunCard.titleFontWeight,
                    height: DsConversationNotice.lineHeight,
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

final class _AuthorAccentBuilder extends StatelessWidget {
  const _AuthorAccentBuilder({
    required this.authorIsUser,
    required this.agentId,
    required this.builder,
  });

  final bool authorIsUser;
  final String agentId;
  final Widget Function(BuildContext context, Color accent) builder;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    if (authorIsUser || agentId.trim().isEmpty) {
      return builder(context, colors.selectionInk);
    }
    final listenable = listenAgentBrandPaletteByKey(
      agentId.trim(),
      isDark: colors.isDark,
    );
    return ValueListenableBuilder<AgentBrandPalette?>(
      valueListenable: listenable,
      builder: (context, palette, _) =>
          builder(context, palette?.primary ?? colors.selectionInk),
    );
  }
}

final class _TelegramPhotoThumbnail extends StatefulWidget {
  const _TelegramPhotoThumbnail({super.key, required this.image});

  final AgentConversationImageAttachment image;

  @override
  State<_TelegramPhotoThumbnail> createState() =>
      _TelegramPhotoThumbnailState();
}

class _TelegramPhotoThumbnailState extends State<_TelegramPhotoThumbnail> {
  Future<Uint8List?>? _bytesFuture;
  Object? _cacheKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncBytes();
  }

  @override
  void didUpdateWidget(covariant _TelegramPhotoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncBytes();
  }

  void _syncBytes() {
    final loader = ConversationImageLoaderScope.maybeOf(context);
    final key = (
      loader,
      widget.image.dataBase64,
      widget.image.filePath,
      widget.image.mediaType,
    );
    if (_cacheKey == key) return;
    _cacheKey = key;
    _bytesFuture = resolveConversationImageBytes(context, widget.image);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    const extent = DsDynamicRoomWorkcard.agentTileSize;
    return ClipRRect(
      borderRadius: BorderRadius.circular(DsRunCard.badgeRadius),
      child: SizedBox(
        width: extent,
        height: extent,
        child: FutureBuilder<Uint8List?>(
          future: _bytesFuture,
          builder: (context, snapshot) {
            final bytes = snapshot.data;
            if (bytes != null && bytes.isNotEmpty) {
              return Image.memory(
                bytes,
                width: extent,
                height: extent,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _placeholder(colors),
              );
            }
            return _placeholder(colors);
          },
        ),
      ),
    );
  }

  Widget _placeholder(LicoThemeColors colors) => DecoratedBox(
    decoration: BoxDecoration(color: colors.surfaceRaised),
    child: Center(
      child: Icon(
        Icons.image_outlined,
        size: DsPrismDisclosureHeader.leadingIconSize,
        color: colors.textMuted,
      ),
    ),
  );
}

final class _ThreadMiniAvatar extends StatelessWidget {
  const _ThreadMiniAvatar({
    required this.isUser,
    required this.agentId,
    required this.targets,
  });

  final bool isUser;
  final String agentId;
  final List<TargetCandidate> targets;

  @override
  Widget build(BuildContext context) {
    if (isUser) {
      return const MessagingSelfAvatar(
        size: DsDynamicRoomActiveSeatPill.messagingAgentAvatarSize,
      );
    }
    return MessagingAgentAvatar(
      target: _resolveTarget(targets, agentId),
      size: DsDynamicRoomActiveSeatPill.messagingAgentAvatarSize,
      iconSize: DsDynamicRoomActiveSeatPill.avatarIconSize,
    );
  }
}

String _quoteSummary(CanonicalGroupMessageRef ref, LicoStrings strings) {
  final excerpt = ref.excerpt.trim();
  if (excerpt.isNotEmpty) return excerpt;
  if (ref.images.isEmpty) return '';
  return ref.images.length > 1
      ? strings.threadReplyPhotosCount(ref.images.length)
      : strings.threadReplyPhotoLabel;
}

TargetCandidate? _resolveTarget(List<TargetCandidate> targets, String agentId) {
  final resolved = canonicalGroupParticipantTarget(targets, agentId);
  if (resolved != null) return resolved;
  final id = agentId.trim();
  if (id.isEmpty) return null;
  return TargetCandidate.synthesizedHistory(id);
}
