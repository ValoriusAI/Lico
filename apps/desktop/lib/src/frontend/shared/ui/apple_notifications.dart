import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/apple_control_metrics.dart';
import 'package:licoup/src/frontend/shared/ui/apple_glass.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Floating Apple-leaning snackbar / toast chrome for ephemeral notices.
SnackBar appleGlassSnackBar({
  required BuildContext context,
  required String message,
  Duration duration = const Duration(seconds: 2),
  SnackBarAction? action,
}) {
  final colors = context.licoColors;
  return SnackBar(
    behavior: SnackBarBehavior.floating,
    elevation: 0,
    duration: duration,
    backgroundColor: Colors.transparent,
    padding: EdgeInsets.zero,
    margin: DsAppleNotifications.appleGlassSnackBarMargin,
    action: null,
    content: AppleGlassSurface(
      key: const Key('apple-glass-snackbar'),
      borderRadius: BorderRadius.circular(AppleControlMetrics.menuCornerRadius),
      fillAlpha: colors.isDark ? 36 : 48,
      borderAlpha: colors.isDark ? 64 : 90,
      child: Padding(
        padding: DsAppleNotifications.appleGlassSnackBarContentPadding2,
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: colors.text.withAlpha(
                    DsAppleNotifications
                        .appleGlassSnackBarContentColorAlphaByte,
                  ),
                  fontSize:
                      DsAppleNotifications.appleGlassSnackBarContentFontSize,
                  fontWeight:
                      DsAppleNotifications.appleGlassSnackBarContentFontWeight,
                  letterSpacing: DsAppleNotifications
                      .appleGlassSnackBarContentLetterSpacing,
                ),
              ),
            ),
            if (action != null) ...[
              const SizedBox(
                width: DsAppleNotifications.appleGlassSnackBarContentWidth,
              ),
              TextButton(
                onPressed: action.onPressed,
                style: TextButton.styleFrom(
                  foregroundColor: colors.selectionInk,
                  visualDensity: VisualDensity.compact,
                  padding:
                      DsAppleNotifications.appleGlassSnackBarContentPadding,
                ),
                child: Text(action.label),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Compact inline notice banner (parity gates, soft warnings).
class AppleGlassNoticeBanner extends StatelessWidget {
  const AppleGlassNoticeBanner({
    super.key,
    required this.message,
    this.messageKey,
    this.action,
    this.tone = AppleGlassNoticeTone.neutral,
  });

  final String message;
  final Key? messageKey;
  final Widget? action;
  final AppleGlassNoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final accent = switch (tone) {
      AppleGlassNoticeTone.warning => colors.warning,
      AppleGlassNoticeTone.info => colors.selectionInk,
      AppleGlassNoticeTone.neutral => colors.textMuted,
    };
    return DecoratedBox(
      decoration: continuousHairlineDecoration(
        // A notice is a low wash of its own signal color over the neutral
        // surface, so the tone is legible without a second surface token.
        color: tone == AppleGlassNoticeTone.neutral
            ? colors.surfaceLow
            : Color.alphaBlend(
                accent.withValues(
                  alpha: colors.isDark
                      ? DsAppleGlassNoticeBanner.colorDarkAlpha
                      : DsAppleGlassNoticeBanner.colorLightAlpha,
                ),
                colors.surface,
              ),
        borderRadius: BorderRadius.circular(
          AppleControlMetrics.controlCornerRadius,
        ),
        stroke: tone == AppleGlassNoticeTone.neutral
            ? colors.line
            : accent.withValues(alpha: DsAppleGlassNoticeBanner.strokeAlpha),
        strokeWidth: AppleControlMetrics.hairline,
      ),
      child: Padding(
        padding: DsAppleGlassNoticeBanner.padding,
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                key: messageKey,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.textMuted,
                  fontSize: DsAppleGlassNoticeBanner.fontSize,
                  fontWeight: DsAppleGlassNoticeBanner.fontWeight,
                  letterSpacing: DsAppleGlassNoticeBanner.letterSpacing,
                ),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: DsAppleGlassNoticeBanner.width),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

enum AppleGlassNoticeTone { neutral, info, warning }
