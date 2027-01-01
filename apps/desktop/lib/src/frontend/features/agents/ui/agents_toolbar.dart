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
      spacing: DsAgentsToolbar.toolbarSpacing,
      runSpacing: DsAgentsToolbar.toolbarRunSpacing,
      alignment: WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Wrap(
          spacing: DsAgentsToolbar.controlsSpacing,
          runSpacing: DsAgentsToolbar.controlsRunSpacing,
          children: [
            OutlinedButton.icon(
              onPressed: adding ? null : onAddTarget,
              icon: const Icon(Icons.add, size: DsAgentsToolbar.addIconSize),
              label: Text(adding ? strings.adding : strings.addTarget),
            ),
            FilledButton.icon(
              onPressed: scanning ? null : onRescan,
              icon: scanning
                  ? SizedBox(
                      width: DsAgentsToolbar.spinnerWidth,
                      height: DsAgentsToolbar.spinnerHeight,
                      child: LicoLoadingIndicator(
                        strokeWidth: DsAgentsToolbar.scanSpinnerStrokeWidth,
                        color: colors.selectionInk,
                      ),
                    )
                  : const Icon(
                      Icons.refresh,
                      size: DsAgentsToolbar.refreshIconSize,
                    ),
              label: Text(scanning ? strings.scanning : strings.rescan),
            ),
          ],
        ),
      ],
    );
  }
}
