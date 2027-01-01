import 'package:material_ui/material_ui.dart';
import 'package:presentation_contract/presentation_contract.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_approval_card.dart';
import 'package:licoup/src/frontend/shared/ui/lico_prompt_bubble.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_intent.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';

/// Allow/Deny decisions for the local native permission requests an Agent
/// parked in the visible conversation: one card per request, above the
/// composer.
final class NativeApprovalCards extends StatelessWidget {
  const NativeApprovalCards({
    super.key,
    required this.approvals,
    required this.intents,
    this.errorCode = '',
  });

  final List<NativeApprovalRequestProjection> approvals;
  final IntentSink<ConversationIntent> intents;
  final String errorCode;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    return LicoPromptStack(
      key: const Key('native-approval-card'),
      label: strings.nativeApprovalWaiting,
      children: [
        for (final approval in approvals)
          LicoApprovalCard.request(
            context,
            keyPrefix: 'native-approval',
            id: approval.pendingOperationId,
            agent:
                agentProductDisplayName(approval.agentId) ?? approval.agentId,
            summary: approval.summary,
            tools: approval.requestedTools,
            busy: approval.resolving,
            decide: (allow) => intents.send(
              ResolveNativeApproval(approval.pendingOperationId, allow: allow),
            ),
          ),
        if (errorCode.isNotEmpty)
          LicoPromptBubble(
            leading: Icon(
              Icons.error_outline,
              size: DsNativeApprovalCards.leadingIconSize,
              color: context.licoColors.error,
            ),
            child: Text(
              strings.nativeApprovalNotDelivered(errorCode),
              key: const Key('native-approval-error'),
              style: TextStyle(
                color: context.licoColors.error,
                fontSize: DsNativeApprovalCards.errorFontSize,
                height: DsNativeApprovalCards.errorLineHeight,
              ),
            ),
          ),
      ],
    );
  }
}
