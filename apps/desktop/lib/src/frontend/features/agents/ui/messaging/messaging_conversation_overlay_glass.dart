import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/layout_glass.dart';
import 'package:licoup/src/frontend/appearance/design_styles.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/lico_elevation.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass.dart';
import 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Shared clear-glass chrome for messaging conversation overlays: header
/// identity capsule, header icon buttons, and the floating composer field.
/// In dark, fill / blur / shadow come from [MessagingDesktopMetrics] overlay
/// tokens and the rim is the glass owner's broad specular light field. Light
/// presets paint an opaque palette surface: `surfaceRaised` for floating
/// cards, `surface` for the chrome that sits in the conversation.
class MessagingConversationOverlayGlass extends StatelessWidget {
  const MessagingConversationOverlayGlass({
    super.key,
    required this.child,
    required this.borderRadius,
    this.focused = false,
    this.readabilityVeil = false,
    this.veilFill,
    this.drawRim = true,
    this.frostedPopover = false,
    this.useConversationSlots = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool focused;
  final bool drawRim;

  /// Marks a floating card over live content. Dark layers a black readability
  /// veil under the shared overlay-glass wash; light needs none because its
  /// card is opaque. Defaults to
  /// [MessagingDesktopMetrics.conversationOverlayReadabilityVeilFill] unless
  /// [veilFill] is provided.
  final bool readabilityVeil;

  /// Optional override for the black readability veil (e.g. the stronger
  /// group-roster mask). Ignored when [readabilityVeil] is false.
  final Color? veilFill;

  /// Small interactive popovers keep their translucent smoky fill and live
  /// backdrop blur even over an animated ambient ground.
  final bool frostedPopover;
  final bool useConversationSlots;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final styles = context.designStyles;
    final isDark = colors.isDark;
    final veiled = readabilityVeil && isDark;
    // This renderer also hosts the independently owned composer, roster,
    // header and popovers. Only generic conversation surfaces opt in.
    final slots = useConversationSlots && !frostedPopover
        ? LayoutGlass.of(context).role(
            styles,
            readabilityVeil ? 'conversationVeiled' : 'conversationStandard',
          )
        : GlassSlots.defaults;
    final content = veiled
        ? Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(
                child: ColoredBox(
                  color: slots.value('fill', styles.overlayStandardFill),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  key: const Key(
                    'messaging-conversation-overlay-readability-veil',
                  ),
                  decoration: BoxDecoration(
                    color:
                        veilFill ??
                        slots.value(
                          'veil',
                          MessagingDesktopMetrics
                              .conversationOverlayReadabilityVeilFill,
                        ),
                    borderRadius: borderRadius,
                  ),
                ),
              ),
              child,
            ],
          )
        : child;
    final fill = !isDark
        ? (readabilityVeil ? colors.surfaceRaised : colors.surface)
        : veiled
        ? Colors.transparent
        : frostedPopover
        ? styles.overlayFrostedFill
        : slots.value('fill', styles.overlayStandardFill);
    final shadows = !isDark && readabilityVeil
        ? LicoElevation.raised.shadows(colors)
        : MessagingDesktopMetrics.conversationOverlayGlassShadows(
            isDark: isDark,
            slots: slots,
          );
    return LicoGlass(
      borderRadius: borderRadius,
      allowBackdropOverAmbient: frostedPopover,
      slots: slots,
      fill: fill,
      shadows: focused
          ? [
              BoxShadow(
                color: isDark ? colors.accentGlow : colors.brandGlow,
                blurRadius: DsOverlay.focusGlow,
              ),
              ...shadows,
            ]
          : shadows,
      size: LicoGlassSize.large,
      readBackdrop: true,
      debugBlurRole: frostedPopover
          ? 'overlay.frostedBlur'
          : 'overlay.standardBlur',
      blurSigma: frostedPopover
          ? styles.overlayFrostedBlur
          : slots.value('blur', styles.overlayStandardBlur),
      drawRim: drawRim,
      trackLight: true,
      gelPress: false,
      focused: focused,
      focusColor: focused
          ? colors.selectionInk.withValues(alpha: DsOverlay.focusAlpha)
          : null,
      focusWidth: DsMessagingConversationOverlayGlass.focusWidth,
      child: content,
    );
  }
}
