import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_message_blocks/disclosures.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_render_adapter.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

class AgentConversationUserMessageBlock extends StatelessWidget {
  const AgentConversationUserMessageBlock({
    super.key,
    required this.message,
    required this.adapter,
    this.conversationId = '',
  });

  final AgentConversationMessage message;
  final String conversationId;
  final AgentRenderAdapter adapter;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: adapter.userBubble.maxWidth),
        child: DecoratedBox(
          decoration: continuousHairlineDecoration(
            color: _bubbleColor(colors, adapter.userBubble.tone),
            borderRadius: BorderRadius.circular(adapter.userBubble.radius),
            stroke: colors.line,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: adapter.userBubble.paddingX,
              vertical: adapter.userBubble.paddingY,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (adapter.showUserRoleLabel) ...[
                  Text(
                    strings.you,
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize:
                          DsAgentConversationUserMessageBlock.userRoleFontSize,
                      fontWeight: DsAgentConversationUserMessageBlock
                          .userRoleFontWeight,
                    ),
                  ),
                  const SizedBox(
                    height: DsAgentConversationUserMessageBlock.messageGap,
                  ),
                ],
                AgentConversationMessageContent(
                  identity: agentMessageMarkdownIdentity(
                    message,
                    conversationId,
                  ),
                  data: message.text,
                  foreground: colors.text,
                  accent: colors.primary,
                  codeBackground: agentConversationToneColor(colors, 'subtle'),
                  blockBackground: agentConversationToneColor(
                    colors,
                    'surface',
                  ),
                  borderColor: colors.line,
                  renderStyle: adapter.markdownStyle,
                  images: message.images,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AgentConversationAssistantDocumentBlock extends StatelessWidget {
  const AgentConversationAssistantDocumentBlock({
    super.key,
    required this.message,
    required this.adapter,
    this.conversationId = '',
    this.isStreaming = false,
  });

  final AgentConversationMessage message;
  final String conversationId;
  final AgentRenderAdapter adapter;

  /// Whether the message body is a partially written streamed reply.
  final bool isStreaming;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: adapter.assistantMaxWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: adapter.assistantHorizontalInset,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (adapter.showAssistantRoleLabel) ...[
                Text(
                  strings.agent,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: DsAgentConversationAssistantDocumentBlock
                        .assistantRoleFontSize,
                    fontWeight: DsAgentConversationAssistantDocumentBlock
                        .assistantRoleFontWeight,
                  ),
                ),
                const SizedBox(
                  height: DsAgentConversationAssistantDocumentBlock.messageGap,
                ),
              ],
              AgentConversationMessageContent(
                identity: agentMessageMarkdownIdentity(message, conversationId),
                data: message.text,
                foreground: agentConversationMessageForeground(
                  colors,
                  message.role,
                ),
                accent: colors.primary,
                codeBackground: agentConversationToneColor(
                  colors,
                  adapter.codeTone,
                ),
                blockBackground: agentConversationToneColor(
                  colors,
                  adapter.quoteTone,
                ),
                borderColor: colors.line,
                renderStyle: adapter.markdownStyle,
                images: message.images,
                isStreaming: isStreaming,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AgentConversationAssistantBubbleBlock extends StatelessWidget {
  const AgentConversationAssistantBubbleBlock({
    super.key,
    required this.message,
    required this.adapter,
    this.conversationId = '',
    this.isStreaming = false,
  });

  final AgentConversationMessage message;
  final String conversationId;
  final AgentRenderAdapter adapter;

  /// Whether the message body is a partially written streamed reply.
  final bool isStreaming;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: adapter.assistantMaxWidth),
        child: DecoratedBox(
          decoration: continuousHairlineDecoration(
            color: (colors.surfaceLow),
            borderRadius: BorderRadius.circular(LicoRadius.card),
            stroke: colors.line,
          ),
          child: Padding(
            padding: DsAgentConversationAssistantBubbleBlock.padding,
            child: AgentConversationMessageContent(
              identity: agentMessageMarkdownIdentity(message, conversationId),
              data: message.text,
              foreground: agentConversationMessageForeground(
                colors,
                message.role,
              ),
              accent: colors.primary,
              codeBackground: agentConversationToneColor(
                colors,
                adapter.codeTone,
              ),
              blockBackground: agentConversationToneColor(
                colors,
                adapter.quoteTone,
              ),
              borderColor: colors.line,
              renderStyle: adapter.markdownStyle,
              images: message.images,
              isStreaming: isStreaming,
            ),
          ),
        ),
      ),
    );
  }
}

Color _bubbleColor(LicoThemeColors colors, String tone) {
  return switch (tone) {
    'primary' => colors.primary,
    'subtle' => colors.surfaceLow,
    'raised' => colors.surface,
    _ => colors.surfaceLow,
  };
}
