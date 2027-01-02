import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/layout_glass.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/appearance/design_styles.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// The unified dialog card shared by configuration surfaces (Assistant 配置,
/// Acativa 策略配置). Light presets paint an opaque raised card; dark paints the same smoky translucent fill, crisp
/// specular hairline rim and soft elevation the Desktop pane cards carry,
/// tuned one step more opaque because a dialog floats above every pane.
///
/// Unlike the ambient controls, the dark modal keeps its own backdrop.
class LicoGlassDialog extends StatelessWidget {
  const LicoGlassDialog({
    super.key,
    required this.child,
    this.insetPadding = DsLicoGlassDialog.padding,
  });

  final Widget child;
  final EdgeInsets insetPadding;

  /// The dark smoky fill: translucent enough for the blurred starfield and
  /// workspace behind the dialog to read cleanly through the glass.
  static const Color darkFill = DsLicoGlassDialog.darkFill;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final slots = GlassSlots.of(context, 'dialog');
    final radius = BorderRadius.circular(
      slots.value('radius', LicoRadius.floating),
    );
    Widget card = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.isDark
            ? slots.value('darkFill', darkFill)
            : colors.surfaceRaised,
        borderRadius: radius,
        border: Border.all(
          color: colors.isDark
              ? Colors.white.withValues(
                  alpha: slots.value(
                    'darkCardBorderAlpha',
                    DsLicoGlassDialog.darkCardBorderAlpha,
                  ),
                )
              : colors.line,
          width: slots.value(
            'cardBorderWidth',
            DsLicoGlassDialog.cardBorderWidth,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: colors.isDark
                  ? slots.value(
                      'cardBoxShadowDarkAlpha',
                      DsLicoGlassDialog.cardBoxShadowDarkAlpha,
                    )
                  : slots.value(
                      'cardBoxShadowLightAlpha',
                      DsLicoGlassDialog.cardBoxShadowLightAlpha,
                    ),
            ),
            blurRadius: slots.value(
              'cardBoxShadowBlurRadius',
              DsLicoGlassDialog.cardBoxShadowBlurRadius,
            ),
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          textStyle: DefaultTextStyle.of(context).style,
          child: child,
        ),
      ),
    );
    // A modal dialog blocks the scene behind it, so the frosted blur is
    // cheap enough to keep in every layout — this is what makes the glass
    // read as glass over the starfield instead of a flat dark panel.
    final highContrast = MediaQuery.highContrastOf(context);
    final blurX = slots.value('blur', context.designStyles.modalBlur);
    final blurY = slots.value('blur', context.designStyles.modalBlur);
    card = ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        enabled: colors.isDark && !highContrast && (blurX > 0 || blurY > 0),
        filter: ImageFilter.blur(sigmaX: blurX, sigmaY: blurY),
        child: card,
      ),
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: insetPadding,
      shape: RoundedRectangleBorder(borderRadius: radius),
      child: card,
    );
  }
}
