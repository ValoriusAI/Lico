import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/layout/layout_destination_presentation.dart';
import 'package:licoup/src/frontend/layout/layout_palette.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';

/// Desktop mobile's private non-flush Settings strategy.
final class DesktopMobileSettingsPresentation
    implements LayoutSettingsPresentation {
  const DesktopMobileSettingsPresentation();

  @override
  bool get indexHostedByNavigation => false;

  @override
  EdgeInsetsGeometry get contentPadding => const EdgeInsets.symmetric(
    vertical: LicoContentSpacing.item,
    horizontal: DsDesktopMobileSettingsPresentation.contentPaddingHorizontal,
  );

  @override
  EdgeInsetsGeometry get indexPadding =>
      const EdgeInsets.symmetric(vertical: LicoContentSpacing.item);

  @override
  EdgeInsetsGeometry get sectionHeaderPadding => const EdgeInsets.fromLTRB(
    LicoContentSpacing.item,
    LicoContentSpacing.item,
    LicoContentSpacing.item,
    LicoContentSpacing.compact,
  );

  @override
  EdgeInsetsGeometry get rowPadding => const EdgeInsets.fromLTRB(
    LicoContentSpacing.item,
    LicoContentSpacing.item,
    LicoContentSpacing.item,
    LicoContentSpacing.item,
  );

  @override
  EdgeInsetsGeometry get selectorGridPadding => const EdgeInsets.fromLTRB(
    LicoContentSpacing.item,
    LicoContentSpacing.item,
    LicoContentSpacing.item,
    0,
  );

  @override
  Widget frameIndex(
    BuildContext context, {
    required bool hovered,
    required Widget child,
  }) {
    final palette = context.layoutPalette;
    return AnimatedContainer(
      duration: DsDesktopMobileSettingsPresentation.frameIndexDuration,
      curve: Curves.easeOut,
      width:
          DsDesktopMobileSettingsPresentation.frameIndexAnimatedContainerWidth,
      decoration: BoxDecoration(
        color: hovered
            ? palette.surface.withAlpha(
                palette.isDark
                    ? DsDesktopMobileSettingsPresentation
                          .frameIndexColorDarkAlphaByte
                    : DsDesktopMobileSettingsPresentation
                          .frameIndexColorLightAlphaByte,
              )
            : Colors.transparent,
      ),
      child: CustomPaint(
        foregroundPainter: ContinuousEdgeHairlinePainter(
          color: palette.line.withAlpha(
            DsDesktopMobileSettingsPresentation
                .frameIndexForegroundPainterColorAlphaByte,
          ),
          edge: AxisDirection.right,
        ),
        child: child,
      ),
    );
  }

  @override
  Widget frameSection(
    BuildContext context, {
    required Key key,
    required Widget child,
  }) => KeyedSubtree(
    key: key,
    child: Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: LicoContentSpacing.compact,
        ),
        child: child,
      ),
    ),
  );

  @override
  Widget frameSelector(BuildContext context, {required Widget child}) => child;
}
