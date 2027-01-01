import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

final class ConversationTruncationNotice extends StatelessWidget {
  const ConversationTruncationNotice({
    super.key,
    required this.historyTruncated,
    required this.messageTreeTruncated,
  });

  final bool historyTruncated;
  final bool messageTreeTruncated;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final message = historyTruncated && messageTreeTruncated
        ? strings.conversationHistoryAndDetailsTruncated
        : historyTruncated
        ? strings.conversationHistoryTruncated
        : strings.conversationDetailsTruncated;
    return Semantics(
      container: true,
      label: message,
      child: ExcludeSemantics(
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: DsConversationTruncationNotice.infoIconSize,
              color: colors.textMuted,
            ),
            const SizedBox(width: DsConversationTruncationNotice.messageGap),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: DsConversationTruncationNotice.fontSize,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
