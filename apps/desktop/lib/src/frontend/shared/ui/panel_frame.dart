import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

class PanelFrame extends StatelessWidget {
  const PanelFrame({super.key, required this.child, this.elevated = false});

  final Widget child;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return DecoratedBox(
      decoration: continuousHairlineDecoration(
        color: colors.surface,
        stroke: elevated
            ? colors.primary.withAlpha(DsPanelFrame.elevatedStrokeAlphaByte)
            : colors.line.withAlpha(DsPanelFrame.restingStrokeAlphaByte),
        borderRadius: BorderRadius.circular(LicoRadius.floating),
        shadows: elevated
            ? [
                BoxShadow(
                  color: colors.primary.withAlpha(
                    DsPanelFrame.elevatedShadowAlphaByte,
                  ),
                  blurRadius: DsPanelFrame.elevatedShadowBlurRadius,
                  offset: const Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}
