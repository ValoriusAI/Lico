import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';

final class OptionalCollaborationWorkflowCard extends StatelessWidget {
  const OptionalCollaborationWorkflowCard({
    super.key,
    required this.icon,
    required this.title,
    required this.policy,
    required this.isChinese,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String policy;
  final bool isChinese;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: DsOptionalCollaborationWorkflowCard.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: DsOptionalCollaborationWorkflowCard.iconSize,
                  color: scheme.primary,
                ),
                const SizedBox(
                  width: DsOptionalCollaborationWorkflowCard.titleGap,
                ),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight:
                          DsOptionalCollaborationWorkflowCard.fontWeight,
                    ),
                  ),
                ),
                _PolicyBadge(label: isChinese ? '仅手动' : 'Manual only'),
              ],
            ),
            const SizedBox(
              height: DsOptionalCollaborationWorkflowCard.policyGap,
            ),
            Text(policy, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(
              height: DsOptionalCollaborationWorkflowCard.contentGap,
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

final class _PolicyBadge extends StatelessWidget {
  const _PolicyBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(DsPolicyBadge.borderRadius),
      ),
      child: Padding(
        padding: DsPolicyBadge.padding,
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.onSecondaryContainer,
            fontWeight: DsPolicyBadge.fontWeight,
          ),
        ),
      ),
    );
  }
}
