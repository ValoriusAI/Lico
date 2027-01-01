import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';

final class OptionalCollaborationSettingsActionCard extends StatelessWidget {
  const OptionalCollaborationSettingsActionCard({
    super.key,
    required this.title,
    required this.confirmation,
    required this.buttonLabel,
    required this.value,
    required this.busy,
    required this.onChanged,
    required this.onPressed,
    this.detail = '',
    this.destructive = false,
  });

  final String title;
  final String detail;
  final String confirmation;
  final String buttonLabel;
  final bool value;
  final bool busy;
  final bool destructive;
  final ValueChanged<bool?> onChanged;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: DsOptionalCollaborationSettingsActionCard.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight:
                    DsOptionalCollaborationSettingsActionCard.fontWeight,
              ),
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(
                height: DsOptionalCollaborationSettingsActionCard.detailGap,
              ),
              SelectableText(detail),
            ],
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: value,
              onChanged: busy ? null : onChanged,
              title: Text(confirmation),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: destructive
                  ? OutlinedButton(
                      onPressed: busy ? null : onPressed,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      child: Text(buttonLabel),
                    )
                  : FilledButton(
                      onPressed: busy ? null : onPressed,
                      child: Text(buttonLabel),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
