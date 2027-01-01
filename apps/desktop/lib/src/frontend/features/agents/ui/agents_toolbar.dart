import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/lico_loading_indicator.dart';
import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

class AgentsToolbar extends StatelessWidget {
  const AgentsToolbar({
    super.key,
    required this.scanning,
    required this.adding,
    required this.onRescan,
    required this.onAddTarget,
  });

  final bool scanning;
  final bool adding;
  final VoidCallback onRescan;
  final VoidCallback onAddTarget;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Wrap(
      spacing: DsAgentsToolbar.spacing2,
      runSpacing: DsAgentsToolbar.runSpacing2,
      alignment: WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Wrap(
          spacing: DsAgentsToolbar.spacing,
          runSpacing: DsAgentsToolbar.runSpacing,
          children: [
            OutlinedButton.icon(
              onPressed: adding ? null : onAddTarget,
              icon: const Icon(Icons.add, size: DsAgentsToolbar.iconSize2),
              label: Text(adding ? strings.adding : strings.addTarget),
            ),
            FilledButton.icon(
              onPressed: scanning ? null : onRescan,
              icon: scanning
                  ? SizedBox(
                      width: DsAgentsToolbar.iconWidth,
                      height: DsAgentsToolbar.iconHeight,
                      child: LicoLoadingIndicator(
                        strokeWidth: DsAgentsToolbar.iconStrokeWidth,
                        color: colors.selectionInk,
                      ),
                    )
                  : const Icon(Icons.refresh, size: DsAgentsToolbar.iconSize),
              label: Text(scanning ? strings.scanning : strings.rescan),
            ),
          ],
        ),
      ],
    );
  }
}
