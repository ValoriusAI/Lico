import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_prompt_bubble.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// A permission request supplies only the lock, text and decision semantics.
final class LicoApprovalCard extends LicoPromptBubble {
  LicoApprovalCard({
    super.key,
    required String message,
    required super.actions,
    String detail = '',
    super.busy,
    Key? messageKey,
    super.embedded,
  }) : super(
         leading: const Icon(
           Icons.lock_outline_rounded,
           size: DsApproval.lockSize,
         ),
         child: _RequestText(
           message: message,
           detail: detail,
           messageKey: messageKey,
         ),
       );

  factory LicoApprovalCard.request(
    BuildContext context, {
    required String keyPrefix,
    required String id,
    required String agent,
    required String summary,
    required List<String> tools,
    required bool busy,
    required ValueChanged<bool> decide,
    String? failure,
    bool embedded = false,
  }) {
    final strings = LicoStrings.of(context);
    return LicoApprovalCard(
      key: Key('$keyPrefix-$id'),
      embedded: embedded,
      message: embedded
          ? (summary.isEmpty ? strings.nativeApprovalWaiting : summary)
          : strings.nativeApprovalRequest(agent, summary),
      detail: failure != null
          ? strings.nativeApprovalNotDelivered(failure)
          : tools.isEmpty || embedded
          ? ''
          : strings.nativeApprovalTools(tools),
      busy: busy,
      actions: [
        LicoPromptAction(
          key: Key('$keyPrefix-deny-$id'),
          label: strings.conversationPermissionDenyAction,
          kind: LicoPromptActionKind.deny,
          onPressed: () => decide(false),
        ),
        LicoPromptAction(
          key: Key('$keyPrefix-allow-$id'),
          label: strings.nativeApprovalAllowOnceAction,
          kind: LicoPromptActionKind.primary,
          onPressed: () => decide(true),
        ),
      ],
    );
  }
}

class _RequestText extends StatelessWidget {
  const _RequestText({
    required this.message,
    required this.detail,
    this.messageKey,
  });
  final String message;
  final String detail;
  final Key? messageKey;
  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          key: messageKey,
          style: TextStyle(
            color: colors.text,
            fontSize: DsApproval.titleSize,
            height: DsApproval.lineHeight,
          ),
        ),
        if (detail.isNotEmpty)
          Text(
            detail,
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: DsApproval.detailSize,
              height: DsApproval.lineHeight,
            ),
          ),
      ],
    );
  }
}
