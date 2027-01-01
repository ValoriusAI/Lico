import 'package:material_ui/material_ui.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Both details share the same icon, text and chevron columns.
class PrismDisclosureHeader extends StatelessWidget {
  const PrismDisclosureHeader({
    super.key,
    required this.icon,
    required this.label,
    required this.expanded,
    required this.onToggle,
    this.action,
  });

  final IconData icon;
  final String label;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return Semantics(
      expanded: expanded,
      button: true,
      child: InkWell(
        onTap: onToggle,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: DsPrismDisclosureHeader.minHeight,
          ),
          child: Padding(
            padding: DsPrismDisclosureHeader.padding,
            child: Row(
              children: [
                Icon(
                  icon,
                  size: DsPrismDisclosureHeader.leadingIconSize,
                  color: colors.textMuted,
                ),
                const SizedBox(width: DsPrismDisclosureHeader.labelGap),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textSecondary,
                      fontSize: DsPrismDisclosureHeader.fontSize,
                      fontWeight: DsPrismDisclosureHeader.fontWeight,
                    ),
                  ),
                ),
                ?action,
                Icon(
                  expanded
                      ? Icons.expand_more_rounded
                      : Icons.chevron_right_rounded,
                  size: DsPrismDisclosureHeader.disclosureIconSize,
                  color: colors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
