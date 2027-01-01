import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_message_blocks/role_blocks.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_message_blocks/subagent.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_render_adapter.dart';

class AgentConversationMessageBlock extends StatelessWidget {
  const AgentConversationMessageBlock({
    super.key,
    required this.message,
    required this.adapter,
    this.conversationId = '',
    this.isStreaming = false,
  });

  final AgentConversationMessage message;
  final String conversationId;
  final AgentRenderAdapter adapter;

  /// Whether the message body is a partially written streamed reply. Only
  /// assistant blocks consume it; user and subagent card rendering is
  /// unchanged.
  final bool isStreaming;

  @override
  Widget build(BuildContext context) {
    if (message.isSubagentCard) {
      return AgentConversationSubagentCardBlock(
        conversationId: conversationId,
        message: message,
        adapter: adapter,
      );
    }
    return switch (message.kind) {
      AgentConversationMessageKind.user => AgentConversationUserMessageBlock(
        conversationId: conversationId,
        message: message,
        adapter: adapter,
      ),
      AgentConversationMessageKind.assistant =>
        adapter.assistantLayout == AgentAssistantLayout.bubble
            ? AgentConversationAssistantBubbleBlock(
                conversationId: conversationId,
                message: message,
                adapter: adapter,
                isStreaming: isStreaming,
              )
            : AgentConversationAssistantDocumentBlock(
                conversationId: conversationId,
                message: message,
                adapter: adapter,
                isStreaming: isStreaming,
              ),
      AgentConversationMessageKind.toolCall ||
      AgentConversationMessageKind.toolResult ||
      AgentConversationMessageKind.reasoning ||
      AgentConversationMessageKind.metadata ||
      AgentConversationMessageKind.error ||
      AgentConversationMessageKind.event => throw StateError(
        'Structured events must be rendered by the process timeline.',
      ),
      AgentConversationMessageKind.subagent =>
        AgentConversationSubagentCardBlock(
          message: message,
          adapter: adapter,
          conversationId: conversationId,
        ),
    };
  }
}
