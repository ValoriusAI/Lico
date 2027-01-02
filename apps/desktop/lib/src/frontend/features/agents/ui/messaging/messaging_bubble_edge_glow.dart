import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/shared/ui/agent_brand_palette.dart';
import 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

/// Rim-light palette for one bubble: a single crisp rim stroke — no fog.
class MessagingBubbleGlow {
  const MessagingBubbleGlow({required this.rimGradient});

  final Gradient rimGradient;
}

/// Resolve the rim-light palette for one bubble from an algorithmically
/// extracted [AgentBrandPalette] (or cached extraction for [agentKey]),
/// falling back cleanly to the default white light for own messages or
/// targets without a resolved palette.
MessagingBubbleGlow messagingBubbleGlow({
  required bool isDark,
  String agentKey = '',
  AgentBrandPalette? palette,
}) {
  final key = agentKey.trim();
  final resolved =
      palette ??
      (key.isEmpty
          ? null
          : listenAgentBrandPaletteByKey(key, isDark: isDark).value);

  if (resolved == null) {
    return MessagingBubbleGlow(
      rimGradient: MessagingDesktopMetrics.bubbleEdgeGlowBand(
        Colors.white,
        isDark: isDark,
      ),
    );
  }
  if (resolved.isMultiHue) {
    final alpha = isDark
        ? MessagingDesktopMetrics.bubbleEdgeGlowAlphaDark
        : MessagingDesktopMetrics.bubbleEdgeGlowAlphaLight;
    return MessagingBubbleGlow(
      rimGradient: SweepGradient(
        colors: [for (final stop in resolved.ringStops) stop.withAlpha(alpha)],
      ),
    );
  }
  return MessagingBubbleGlow(
    rimGradient: MessagingDesktopMetrics.bubbleEdgeGlowBand(
      resolved.primary,
      isDark: isDark,
    ),
  );
}

/// Glow key for one conversation target, resolved in the same order as the
/// brand-icon assets (`target` first, then `id`). Returns the empty string
/// when no brand asset resolves (own messages, generic targets).
String messagingAgentBubbleGlowKey(TargetCandidate? candidate) {
  if (candidate == null) {
    return '';
  }
  return resolveAgentBrandKey(candidate.target) ??
      resolveAgentBrandKey(candidate.id) ??
      '';
}

/// Rim-light for conversation bubbles: a thin, bright rim line and nothing
/// else — no lamp field, no fog. The bubble interior stays unchanged.
///
/// The light is **hover-lit**: it fades in while [lit] is true and fades back
/// out to the plain resting bubble when false. A fully unlit painter paints
/// nothing, so a resting transcript carries zero glow cost.
class MessagingBubbleEdgeGlow extends StatelessWidget {
  const MessagingBubbleEdgeGlow({
    super.key,
    required this.child,
    required this.borderRadius,
    this.agentKey = '',
    this.lit = true,
  });

  final Widget child;
  final BorderRadius borderRadius;

  /// Agent target key selecting the glow palette; empty is the default
  /// white light (own messages, unlisted agents).
  final String agentKey;

  /// Whether the edge light is on (row hover).
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final listenable = listenAgentBrandPaletteByKey(
      agentKey,
      isDark: colors.isDark,
    );
    return ValueListenableBuilder<AgentBrandPalette?>(
      valueListenable: listenable,
      child: child,
      builder: (context, palette, child) {
        final glow = messagingBubbleGlow(
          isDark: colors.isDark,
          agentKey: agentKey,
          palette: palette,
        );
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: lit ? 1 : 0, end: lit ? 1 : 0),
          duration: context.motion(LicoMotion.micro),
          curve: LicoMotion.standard,
          child: child,
          builder: (context, opacity, child) => CustomPaint(
            foregroundPainter: MessagingBubbleEdgeGlowPainter(
              borderRadius: borderRadius,
              rimGradient: glow.rimGradient,
              strokeWidth: MessagingDesktopMetrics.bubbleEdgeRimWidth,
              opacity: opacity,
            ),
            child: child,
          ),
        );
      },
    );
  }
}

/// Paints the hover rim light: one thin, bright, crisp line on the bubble's
/// silhouette. Nothing blurs outward — the light is the border itself. The
/// rim is a **foreground** pass: painted beneath the translucent bubble, the
/// bubble's own BackdropFilter smeared it inward as the fog users reported.
class MessagingBubbleEdgeGlowPainter extends CustomPainter {
  const MessagingBubbleEdgeGlowPainter({
    required this.borderRadius,
    required this.rimGradient,
    required this.strokeWidth,
    this.opacity = DsMessagingBubbleEdgeGlowPainter.opacity,
  });

  final BorderRadius borderRadius;
  final Gradient rimGradient;
  final double strokeWidth;

  /// Hover fade, 0–1. At 0 the painter is a no-op — resting bubbles carry
  /// zero glow cost.
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0.001) {
      return;
    }
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect).deflate(strokeWidth / 2);

    // A saveLayer only while fading; steady state (fully lit) draws directly.
    final fading = opacity < 0.999;
    if (fading) {
      canvas.saveLayer(
        rect.inflate(8),
        Paint()..color = Colors.white.withValues(alpha: opacity),
      );
    }
    final rim = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = rimGradient.createShader(rect);
    canvas.drawRRect(rrect, rim);
    if (fading) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(MessagingBubbleEdgeGlowPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.rimGradient != rimGradient ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.opacity != opacity;
}
