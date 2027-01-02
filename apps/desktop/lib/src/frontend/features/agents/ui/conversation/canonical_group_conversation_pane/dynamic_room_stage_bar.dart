import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_avatar.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/agent_brand_palette.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';

import 'projection.dart';

final class DynamicRoomStageBar extends StatelessWidget {
  const DynamicRoomStageBar({
    super.key,
    required this.stage,
    this.onToggleOverview,
    this.onSelectAgent,
  });

  final DynamicRoomStageProjection stage;
  final VoidCallback? onToggleOverview;
  final ValueChanged<TargetCandidate>? onSelectAgent;

  @override
  Widget build(BuildContext context) {
    final activeTargets = stage.activeTargets;
    if (activeTargets.isEmpty) {
      return const SizedBox.shrink();
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      primary: false,
      child: Row(
        key: const Key('dynamic-room-stage-bar'),
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < activeTargets.length; index++)
            Padding(
              padding: EdgeInsets.only(
                right: index < activeTargets.length - 1
                    ? DsDynamicRoomActiveSeatPill.runningGap
                    : 0,
              ),
              child: _DynamicRoomActiveSeatPill(
                key: Key(
                  'dynamic-room-active-seat-${activeTargets[index].target}',
                ),
                target: activeTargets[index],
                onTap: onSelectAgent != null
                    ? () => onSelectAgent!(activeTargets[index])
                    : onToggleOverview,
                parallel:
                    stage.parallelByAgent[activeTargets[index].target] ??
                    stage.parallelByAgent[activeTargets[index].id],
                waiting:
                    stage.turnPhases[activeTargets[index].target] ==
                    PersistentTurnPhase.waiting,
              ),
            ),
        ],
      ),
    );
  }
}

final class _DynamicRoomActiveSeatPill extends StatefulWidget {
  const _DynamicRoomActiveSeatPill({
    super.key,
    required this.target,
    required this.waiting,
    required this.parallel,
    required this.onTap,
  });

  final TargetCandidate target;
  final bool waiting;
  final ({int count, int waiting})? parallel;
  final VoidCallback? onTap;

  @override
  State<_DynamicRoomActiveSeatPill> createState() =>
      _DynamicRoomActiveSeatPillState();
}

final class _DynamicRoomActiveSeatPillState
    extends State<_DynamicRoomActiveSeatPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _cycleDuration,
  );
  late final Animation<double> _breathOpacity = _controller
      .drive(const _SineBreathAnimatable())
      .drive(Tween<double>(begin: 0.45, end: 1.0));

  bool get _running {
    final queued = widget.parallel?.waiting ?? (widget.waiting ? 1 : 0);
    return (widget.parallel?.count ?? 1) > queued;
  }

  Duration get _cycleDuration =>
      _running ? LicoMotion.loopLong * 1.5 : LicoMotion.loopLong;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _DynamicRoomActiveSeatPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    final desired = _cycleDuration;
    if (_controller.duration != desired) {
      _controller.duration = desired;
    }
    _syncAnimation();
  }

  void _syncAnimation() {
    final animate = context.allowsAmbientMotion;
    if (!animate) {
      _controller
        ..stop()
        ..value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final queued = widget.parallel?.waiting ?? (widget.waiting ? 1 : 0);
    final parallelCount = widget.parallel?.count ?? 0;
    final running = _running;
    final name = agentConversationTargetDisplayName(widget.target);
    final strings = LicoStrings.of(context);
    final status = widget.parallel == null
        ? (widget.waiting ? strings.waiting : strings.dynamicRoomWorking)
        : [
            if (running)
              '${strings.dynamicRoomWorking} ${widget.parallel!.count - queued}',
            if (queued > 0) '${strings.waiting} $queued',
          ].join(' · ');
    final paletteListenable = listenAgentBrandPalette(
      widget.target,
      isDark: colors.isDark,
    );
    final animate = context.allowsAmbientMotion;

    return Tooltip(
      message: '$name · $status',
      child: ValueListenableBuilder<AgentBrandPalette?>(
        valueListenable: paletteListenable,
        builder: (context, palette, _) {
          final primary =
              palette?.primary ??
              (running ? colors.selectionInk : colors.warning);
          final secondary =
              palette?.secondary ??
              (running ? colors.accentStrong : colors.warning);
          final ringStops = palette?.ringStops ?? const <Color>[];
          final isMultiHue = palette?.isMultiHue ?? false;
          final badgeStroke = running ? primary : colors.warning;

          final auraLayer = CustomPaint(
            painter: _ActiveSeatAuraPainter(
              color: running ? primary : colors.warning,
              fillAlpha: DsDynamicRoomActiveSeatPill.backgroundAlpha,
              strokeAlpha: DsDynamicRoomActiveSeatPill.strokeAlpha,
              strokeWidth: DsLicoTopEdgePulse.strokeWidth,
            ),
          );

          final ringLayer = AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => CustomPaint(
              painter: _ActiveSeatRingPainter(
                progress: animate ? _controller.value : 0,
                running: running,
                hasQueued: queued > 0,
                primary: primary,
                secondary: secondary,
                ringStops: ringStops,
                isMultiHue: isMultiHue,
                warningColor: colors.warning,
                strokeWidth: DsLicoTopEdgePulse.strokeWidth,
                trackAlpha: DsDynamicRoomActiveSeatPill.strokeAlpha,
                fillAlpha: DsDynamicRoomActiveSeatPill.backgroundAlpha,
              ),
            ),
          );

          return RepaintBoundary(
            child: InkWell(
              onTap: widget.onTap,
              customBorder: const CircleBorder(),
              child: SizedBox.square(
                dimension: DsDynamicRoomStageBar.parallelButtonMinHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: animate
                          ? FadeTransition(
                              opacity: _breathOpacity,
                              child: auraLayer,
                            )
                          : auraLayer,
                    ),
                    Positioned.fill(child: ringLayer),
                    MessagingAgentAvatar(
                      target: widget.target,
                      size:
                          DsDynamicRoomActiveSeatPill.messagingAgentAvatarSize,
                      iconSize: DsDynamicRoomActiveSeatPill.avatarIconSize,
                    ),
                    if (parallelCount > 1)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: DecoratedBox(
                          decoration: continuousHairlineDecoration(
                            color: colors.surfaceRaised,
                            stroke: badgeStroke.withValues(
                              alpha: DsDynamicRoomActiveSeatPill.strokeAlpha,
                            ),
                            borderRadius: BorderRadius.circular(
                              DsDynamicRoomActiveSeatPill.surfaceRadius,
                            ),
                          ),
                          child: Padding(
                            padding: DsDashboardRailBadge.padding,
                            child: Text(
                              '×$parallelCount',
                              style: TextStyle(
                                color: colors.text,
                                fontSize: DsDashboardRailBadge.fontSize,
                                fontWeight: DsDashboardRailBadge.fontWeight,
                                height: DsDashboardRailBadge.lineHeight,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

final class _SineBreathAnimatable extends Animatable<double> {
  const _SineBreathAnimatable();

  @override
  double transform(double t) => 0.5 - 0.5 * math.cos(t * 2 * math.pi);
}

final class _ActiveSeatAuraPainter extends CustomPainter {
  const _ActiveSeatAuraPainter({
    required this.color,
    required this.fillAlpha,
    required this.strokeAlpha,
    required this.strokeWidth,
  });

  final Color color;
  final double fillAlpha;
  final double strokeAlpha;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.max(0.0, size.shortestSide / 2 - strokeWidth / 2);
    if (radius <= 0) return;
    final fillPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = color.withValues(alpha: fillAlpha);
    canvas.drawCircle(center, radius, fillPaint);

    final haloPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = color.withValues(alpha: strokeAlpha);
    canvas.drawCircle(center, radius, haloPaint);
  }

  @override
  bool shouldRepaint(covariant _ActiveSeatAuraPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.fillAlpha != fillAlpha ||
      oldDelegate.strokeAlpha != strokeAlpha ||
      oldDelegate.strokeWidth != strokeWidth;
}

final class _ActiveSeatRingPainter extends CustomPainter {
  const _ActiveSeatRingPainter({
    required this.progress,
    required this.running,
    required this.hasQueued,
    required this.primary,
    required this.secondary,
    required this.ringStops,
    required this.isMultiHue,
    required this.warningColor,
    required this.strokeWidth,
    required this.trackAlpha,
    required this.fillAlpha,
  });

  final double progress;
  final bool running;
  final bool hasQueued;
  final Color primary;
  final Color secondary;
  final List<Color> ringStops;
  final bool isMultiHue;
  final Color warningColor;
  final double strokeWidth;
  final double trackAlpha;
  final double fillAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.max(0.0, size.shortestSide / 2 - strokeWidth / 2);
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final angle = progress * 2 * math.pi;
    final breath = 0.5 - 0.5 * math.cos(angle);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = (running ? primary : warningColor).withValues(
        alpha: trackAlpha,
      );
    canvas.drawCircle(center, radius, trackPaint);

    if (running) {
      final SweepGradient gradient;
      if (isMultiHue && ringStops.length >= 3) {
        final alpha = (0.72 + 0.28 * breath).clamp(0.0, 1.0);
        gradient = SweepGradient(
          colors: [for (final c in ringStops) c.withValues(alpha: alpha)],
          transform: GradientRotation(angle),
        );
      } else {
        final tailAlpha = (trackAlpha + fillAlpha * breath).clamp(0.0, 1.0);
        final bodyAlpha = (0.78 + 0.22 * breath).clamp(0.0, 1.0);
        gradient = SweepGradient(
          colors: [
            Colors.transparent,
            primary.withValues(alpha: tailAlpha),
            primary.withValues(alpha: bodyAlpha),
            secondary,
            Colors.transparent,
          ],
          stops: const [0.0, 0.32, 0.72, 0.94, 1.0],
          transform: GradientRotation(angle),
        );
      }
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..shader = gradient.createShader(rect);
      canvas.drawCircle(center, radius, ringPaint);

      if (hasQueued) {
        final cuePaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..color = warningColor.withValues(
            alpha: (0.65 + 0.35 * breath).clamp(0.0, 1.0),
          );
        canvas.drawArc(rect, -math.pi / 2, math.pi / 3, false, cuePaint);
      }
    } else {
      final blended =
          Color.lerp(primary, warningColor, 0.55 + 0.35 * breath) ??
          warningColor;
      final pulseAlpha = (0.58 + 0.42 * breath).clamp(0.0, 1.0);
      final glowAlpha = (fillAlpha + fillAlpha * breath).clamp(0.0, 1.0);
      final glowPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = warningColor.withValues(alpha: glowAlpha);
      canvas.drawCircle(center, radius, glowPaint);

      final waitingPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = blended.withValues(alpha: pulseAlpha);
      canvas.drawCircle(center, radius, waitingPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ActiveSeatRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.running != running ||
      oldDelegate.hasQueued != hasQueued ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.isMultiHue != isMultiHue ||
      oldDelegate.warningColor != warningColor ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.ringStops.length != ringStops.length;
}
