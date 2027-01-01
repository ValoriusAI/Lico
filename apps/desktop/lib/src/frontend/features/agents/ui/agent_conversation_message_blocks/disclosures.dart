import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/agent_conversation_message.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_image_attachments.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_message_display.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/apple_control_metrics.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/message_markdown.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Names one message body across remounts. A projected stable identity is a
/// 32-bit hash, so the message id stays in the key: two bodies sharing one
/// binding would keep replacing each other's text.
String agentMessageMarkdownIdentity(
  AgentConversationMessage message,
  String conversationId,
) {
  final stable = message.stableIdentity;
  if (stable.isEmpty && message.id.isEmpty) return '';
  final key = jsonEncode([
    conversationId.isNotEmpty
        ? conversationId
        : message.executionReference?.conversationId,
    message.participantAgentId,
    stable,
    message.id,
    if (stable.isEmpty) message.createdAt,
  ]);
  return 'agent-message:$key';
}

class AgentConversationMessageContent extends StatelessWidget {
  const AgentConversationMessageContent({
    super.key,
    required this.data,
    required this.foreground,
    required this.accent,
    required this.codeBackground,
    required this.blockBackground,
    required this.borderColor,
    required this.renderStyle,
    this.identity = '',
    this.images = const [],
    this.isStreaming = false,
  });

  final String data;
  final String identity;
  final Color foreground;
  final Color accent;
  final Color codeBackground;
  final Color blockBackground;
  final Color borderColor;
  final MessageMarkdownStyle renderStyle;

  /// Whether the body is a partially written streamed reply. Streamed bodies
  /// render complete Markdown blocks with final styling and the still-growing
  /// tail in a quiet in-progress presentation; the default keeps the exact
  /// finalized rendering. Callers that cannot know the live state leave this
  /// false.
  final bool isStreaming;

  /// Typed image attachments rendered below the message body (local-only).
  final List<AgentConversationImageAttachment> images;

  @override
  Widget build(BuildContext context) {
    final display = splitMessageDisplayBlocks(data);
    final hasBody = display.body.trim().isNotEmpty;
    final hasDetails = display.metadataBlocks.isNotEmpty;
    final hasRecommendedPlugins = display.recommendedPluginsBlocks.isNotEmpty;
    final hasImages = images.isNotEmpty;
    if (!hasBody && !hasDetails && !hasRecommendedPlugins && !hasImages) {
      return MessageMarkdown(
        identity: identity,
        data: '',
        foreground: foreground,
        accent: accent,
        codeBackground: codeBackground,
        blockBackground: blockBackground,
        borderColor: borderColor,
        renderStyle: renderStyle,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasBody)
          MessageMarkdown(
            identity: identity,
            data: display.body,
            foreground: foreground,
            accent: accent,
            codeBackground: codeBackground,
            blockBackground: blockBackground,
            borderColor: borderColor,
            renderStyle: renderStyle,
            isStreaming: isStreaming,
          ),
        if (hasRecommendedPlugins) ...[
          if (hasBody) SizedBox(height: renderStyle.blockSpacing),
          _RecommendedPluginsDisclosure(
            identity: identity.isEmpty ? '' : '$identity:plugins',
            blocks: display.recommendedPluginsBlocks,
            codeBackground: codeBackground,
            blockBackground: blockBackground,
            renderStyle: renderStyle,
          ),
        ],
        if (hasDetails) ...[
          if (hasBody || hasRecommendedPlugins)
            SizedBox(height: renderStyle.blockSpacing),
          _MessageDetailsDisclosure(
            identity: identity.isEmpty ? '' : '$identity:details',
            details: display.metadataBlocks.join('\n\n'),
            detailsCount: display.metadataBlocks.length,
            codeBackground: codeBackground,
            blockBackground: blockBackground,
            renderStyle: renderStyle,
          ),
        ],
        if (hasImages) ...[
          if (hasBody || hasRecommendedPlugins || hasDetails)
            SizedBox(height: renderStyle.blockSpacing),
          AgentConversationImageAttachmentList(images: images),
        ],
      ],
    );
  }
}

Color agentConversationMessageForeground(LicoThemeColors colors, String role) {
  final normalized = role.toLowerCase();
  if (normalized == 'metadata' || normalized == 'system') {
    return colors.textMuted;
  }
  return colors.text;
}

Color agentConversationToneColor(LicoThemeColors colors, String tone) {
  return switch (tone) {
    'raised' => (colors.surfaceRaised),
    'surface' => colors.surface,
    'muted' => colors.surfaceLow,
    _ => colors.surfaceLow,
  };
}

class _MessageDetailsDisclosure extends StatefulWidget {
  const _MessageDetailsDisclosure({
    required this.identity,
    required this.details,
    required this.detailsCount,
    required this.codeBackground,
    required this.blockBackground,
    required this.renderStyle,
  });

  final String identity;
  final String details;
  final int detailsCount;
  final Color codeBackground;
  final Color blockBackground;
  final MessageMarkdownStyle renderStyle;

  @override
  State<_MessageDetailsDisclosure> createState() =>
      _MessageDetailsDisclosureState();
}

class _MessageDetailsDisclosureState extends State<_MessageDetailsDisclosure> {
  var _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final title = LicoStrings.of(context).details;
    final countSuffix = widget.detailsCount > 1
        ? ' · ${widget.detailsCount}'
        : '';
    return _DisclosureSurface(
      expanded: _expanded,
      onToggle: () => setState(() => _expanded = !_expanded),
      title: '$title$countSuffix',
      child: MessageMarkdown(
        identity: widget.identity,
        data: widget.details,
        foreground: colors.textMuted,
        accent: colors.selectionInk,
        codeBackground: widget.codeBackground,
        blockBackground: widget.blockBackground,
        borderColor: Colors.white.withAlpha(
          colors.isDark
              ? DsMessageDetailsDisclosure.borderDarkAlphaByte
              : DsMessageDetailsDisclosure.borderLightAlphaByte,
        ),
        renderStyle: widget.renderStyle,
      ),
    );
  }
}

class _RecommendedPluginsDisclosure extends StatefulWidget {
  const _RecommendedPluginsDisclosure({
    required this.identity,
    required this.blocks,
    required this.codeBackground,
    required this.blockBackground,
    required this.renderStyle,
  });

  final String identity;
  final List<String> blocks;
  final Color codeBackground;
  final Color blockBackground;
  final MessageMarkdownStyle renderStyle;

  @override
  State<_RecommendedPluginsDisclosure> createState() =>
      _RecommendedPluginsDisclosureState();
}

class _RecommendedPluginsDisclosureState
    extends State<_RecommendedPluginsDisclosure> {
  var _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final title = LicoStrings.of(context).recommendedPlugins;
    final pluginCount = recommendedPluginsCount(widget.blocks);
    final countSuffix = pluginCount > 0 ? ' · $pluginCount' : '';
    return _DisclosureSurface(
      expanded: _expanded,
      onToggle: () => setState(() => _expanded = !_expanded),
      title: '$title$countSuffix',
      leading: Icon(
        Icons.extension_outlined,
        size: DsRecommendedPluginsDisclosure.leadingIconSize,
        color: colors.textMuted,
      ),
      child: MessageMarkdown(
        identity: widget.identity,
        data: widget.blocks.join('\n\n'),
        foreground: colors.text,
        accent: colors.selectionInk,
        codeBackground: widget.codeBackground,
        blockBackground: widget.blockBackground,
        borderColor: Colors.white.withAlpha(
          colors.isDark
              ? DsRecommendedPluginsDisclosure.borderDarkAlphaByte
              : DsRecommendedPluginsDisclosure.borderLightAlphaByte,
        ),
        renderStyle: widget.renderStyle,
      ),
    );
  }
}

class _DisclosureSurface extends StatelessWidget {
  const _DisclosureSurface({
    required this.expanded,
    required this.onToggle,
    required this.title,
    required this.child,
    this.leading,
  });

  final bool expanded;
  final VoidCallback onToggle;
  final String title;
  final Widget child;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return DecoratedBox(
      decoration: continuousHairlineDecoration(
        color: Colors.white.withAlpha(
          colors.isDark
              ? DsDisclosureSurface.headerDarkAlphaByte
              : DsDisclosureSurface.headerLightAlphaByte,
        ),
        borderRadius: BorderRadius.circular(
          AppleControlMetrics.controlCornerRadius,
        ),
        stroke: Colors.white.withAlpha(
          colors.isDark
              ? DsDisclosureSurface.headerDarkStrokeAlphaByte
              : DsDisclosureSurface.headerLightStrokeAlphaByte,
        ),
        strokeWidth: AppleControlMetrics.hairline,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(
              AppleControlMetrics.controlCornerRadius,
            ),
            onTap: onToggle,
            child: Padding(
              padding: DsDisclosureSurface.headerPadding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    size: DsDisclosureSurface.iconSize,
                    color: colors.textMuted,
                  ),
                  const SizedBox(width: DsDisclosureSurface.disclosureGap),
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: DsDisclosureSurface.leadingGap),
                  ],
                  Flexible(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: DsDisclosureSurface.fontSize,
                        fontWeight: DsDisclosureSurface.fontWeight,
                        letterSpacing: DsDisclosureSurface.letterSpacing,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Divider(
              height: DsDisclosureSurface.dividerHeight,
              color: Colors.white.withAlpha(
                colors.isDark
                    ? DsDisclosureSurface.bodyDarkAlphaByte
                    : DsDisclosureSurface.bodyLightAlphaByte,
              ),
            ),
            Padding(padding: DsDisclosureSurface.bodyPadding, child: child),
          ],
        ],
      ),
    );
  }
}
