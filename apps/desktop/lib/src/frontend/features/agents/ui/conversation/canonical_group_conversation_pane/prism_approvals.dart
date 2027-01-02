import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/l10n/lico_strings_prism_approvals.dart';
import 'package:licoup/src/frontend/shared/ui/assistant_sparkles_icon.dart';
import 'package:licoup/src/frontend/shared/ui/lico_approval_card.dart';
import 'package:licoup/src/frontend/shared/ui/lico_prompt_bubble.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';

/// Every request a Prism room is waiting on, above the composer: the task that
/// asks may be far up the transcript. Nothing while there are none.
final class PrismRoomApprovals extends ConsumerWidget {
  const PrismRoomApprovals({
    super.key,
    required this.conversationId,
    this.preceding,
  });
  final String conversationId;
  final Widget? preceding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = prismRoomRunsProvider(conversationId);
    final state = ref.watch(room);
    final waiting = [
      for (final run in state.runsById.values)
        if (run.isActive && !run.cancelRequested) ...run.pendingApprovals,
    ];
    if (waiting.isEmpty && preceding == null) return const SizedBox.shrink();
    return LicoPromptStack(
      label: LicoStrings.of(context).nativeApprovalWaiting,
      children: [
        ?preceding,
        for (final request in waiting)
          _PrismRequest(conversationId: conversationId, request: request),
      ],
    );
  }
}

final class PrismRunApprovals extends StatelessWidget {
  const PrismRunApprovals({
    super.key,
    required this.conversationId,
    required this.run,
  });
  final String conversationId;
  final PrismLiveRun run;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: LicoPromptBubble.gap,
    children: [
      for (final request in run.pendingApprovals)
        _PrismRequest(
          conversationId: conversationId,
          request: request,
          embedded: true,
        ),
    ],
  );
}

final class _PrismRequest extends ConsumerWidget {
  const _PrismRequest({
    required this.conversationId,
    required this.request,
    this.embedded = false,
  });
  final String conversationId;
  final PrismApprovalRequest request;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = prismRoomRunsProvider(conversationId);
    final (busy, failure) = ref.watch(
      room.select(
        (s) => (
          s.resolvingApprovals.contains(request.id),
          s.approvalFailures[request.id],
        ),
      ),
    );
    return LicoApprovalCard.request(
      context,
      keyPrefix: embedded ? 'prism-run-approval' : 'prism-approval',
      id: request.id,
      agent: agentProductDisplayName(request.agentId) ?? request.agentId,
      summary: request.summary,
      tools: request.requestedTools,
      busy: busy,
      failure: failure,
      embedded: embedded,
      decide: (allow) => unawaited(
        ref.read(room.notifier).resolveApproval(request, allow: allow),
      ),
    );
  }
}

/// What was settled in a run without asking the user: a line that says so, and
/// on request the whole path from the question to the answer, with a way to
/// stop the run.
final class PrismDecisionTrail extends StatefulWidget {
  const PrismDecisionTrail({super.key, required this.run, this.onStop});

  final PrismLiveRun run;

  /// Null once the run cannot be stopped.
  final VoidCallback? onStop;

  @override
  State<PrismDecisionTrail> createState() => _PrismDecisionTrailState();
}

final class _PrismDecisionTrailState extends State<PrismDecisionTrail> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    final decisions = widget.run.approvalDecisions;
    final delegated = [
      for (final decision in decisions)
        if (decision.delegated) decision,
    ];
    final latest = delegated.last;
    final ink = _assistantInk(colors);
    final label = strings.prismDecisionHeadline(latest);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.isDark
            ? colors.text.withValues(alpha: DsPrismDecisionTrail.darkFillAlpha)
            : colors.accentSurface.withValues(
                alpha: DsPrismDecisionTrail.lightFillAlpha,
              ),
        borderRadius: BorderRadius.circular(LicoRadius.floating),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            liveRegion: true,
            label: '$label${strings.prismDecisionCount(delegated.length)}',
            excludeSemantics: true,
            onTap: () => setState(() => _open = !_open),
            child: InkWell(
              key: Key('prism-decisions-${widget.run.runId}'),
              borderRadius: BorderRadius.circular(LicoRadius.floating),
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DsPrismDecisionTrail.summaryHorizontalInset,
                  vertical: LicoContentSpacing.compact,
                ),
                child: Row(
                  children: [
                    // A new decision draws a new mark.
                    _DecisionMark(
                      key: ValueKey(latest),
                      decision: latest,
                      ink: ink,
                    ),
                    const SizedBox(width: DsPrismDecisionTrail.labelGap),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: DsPrismDecisionTrail.spacing,
                            runSpacing: DsPrismDecisionTrail.runSpacing,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  color: colors.text,
                                  fontSize: DsPrismDecisionTrail.labelFontSize,
                                  fontWeight:
                                      DsPrismDecisionTrail.labelFontWeight,
                                  height: DsPrismDecisionTrail.labelLineHeight,
                                ),
                              ),
                              if (latest.lowRisk)
                                _chip(strings.prismDecisionLowRisk, colors),
                              if (delegated.length > 1)
                                Text(
                                  strings.prismDecisionCount(delegated.length),
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize:
                                        DsPrismDecisionTrail.countFontSize,
                                  ),
                                ),
                            ],
                          ),
                          if (_gist(latest).isNotEmpty)
                            Text(
                              _gist(latest),
                              maxLines: _open ? null : 1,
                              overflow: _open ? null : TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: DsPrismDecisionTrail.detailFontSize,
                                height: DsPrismDecisionTrail.detailLineHeight,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: DsPrismDecisionTrail.toggleGap),
                    Text(
                      _open
                          ? strings.prismDecisionHide
                          : strings.prismDecisionShow,
                      style: TextStyle(
                        color: colors.selectionInk,
                        fontSize: DsPrismDecisionTrail.toggleFontSize,
                        fontWeight: DsPrismDecisionTrail.toggleFontWeight,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: context.motion(LicoMotion.medium),
            curve: LicoMotion.decelerate,
            alignment: Alignment.topCenter,
            child: _open
                ? _path(context, decisions)
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  /// The reason when there is one; what was asked for otherwise.
  static String _gist(PrismApprovalDecision decision) =>
      decision.reason.isNotEmpty ? decision.reason : decision.summary;

  Widget _path(BuildContext context, List<PrismApprovalDecision> decisions) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    final agent =
        agentProductDisplayName(widget.run.agentId) ?? widget.run.agentId;
    return Padding(
      padding: DsPrismDecisionTrail.bodyPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final decision in decisions.reversed) ...[
            Divider(
              height: DsPrismDecisionTrail.decisionDividerHeight,
              color: colors.line,
            ),
            _DecisionSteps(agent: agent, decision: decision),
          ],
          Divider(
            height: DsPrismDecisionTrail.footerDividerHeight,
            color: colors.line,
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.onStop == null
                      ? strings.prismDecisionSettledNote
                      : strings.prismDecisionStopNote,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: DsPrismDecisionTrail.footerNoteFontSize,
                    height: DsPrismDecisionTrail.footerNoteLineHeight,
                  ),
                ),
              ),
              if (widget.onStop != null) ...[
                const SizedBox(width: DsPrismDecisionTrail.actionGap),
                OutlinedButton(
                  key: Key('prism-decisions-stop-${widget.run.runId}'),
                  onPressed: widget.onStop,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.error,
                    minimumSize: const Size(
                      0,
                      DsPrismDecisionTrail.stopButtonMinHeight,
                    ),
                    padding: DsPrismDecisionTrail.stopButtonPadding,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(strings.prismDecisionStop),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static Widget _chip(String label, LicoThemeColors colors) => DecoratedBox(
    decoration: BoxDecoration(
      color: colors.success.withValues(alpha: DsPrismDecisionTrail.chipAlpha),
      borderRadius: BorderRadius.circular(LicoRadius.well),
    ),
    child: Padding(
      padding: DsPrismDecisionTrail.chipPadding,
      child: Text(
        label,
        style: TextStyle(
          color: colors.success,
          fontSize: DsPrismDecisionTrail.chipFontSize,
          fontWeight: DsPrismDecisionTrail.chipFontWeight,
        ),
      ),
    ),
  );
}

Color _assistantInk(LicoThemeColors colors) =>
    colors.isDark ? colors.primaryStrong : colors.accent;

/// One decision as the steps it went through.
final class _DecisionSteps extends StatelessWidget {
  const _DecisionSteps({required this.agent, required this.decision});

  final String agent;
  final PrismApprovalDecision decision;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final steps = strings.prismDecisionSteps(agent, decision);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, step) in steps.indexed)
          _Step(
            title: step.title,
            body: step.body,
            time: switch (index) {
              0 when decision.requestedAtUnixMs > 0 => _clock(
                context,
                decision.requestedAtUnixMs,
              ),
              _
                  when index == steps.length - 1 &&
                      decision.decidedAtUnixMs > 0 =>
                _clock(context, decision.decidedAtUnixMs),
              _ => '',
            },
            last: index == steps.length - 1,
          ),
      ],
    );
  }

  static String _clock(BuildContext context, int millis) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(millis)),
        alwaysUse24HourFormat: true,
      );
}

final class _Step extends StatelessWidget {
  const _Step({
    required this.title,
    required this.body,
    required this.time,
    required this.last,
  });

  final String title;
  final String body;
  final String time;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    return CustomPaint(
      painter: _StepRailPainter(
        dot: _assistantInk(colors),
        rail: last
            ? null
            : colors.lineStrong.withValues(alpha: DsStep.nonFinalRailAlpha),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          left: DsStep.railLeftInset,
          bottom: last ? 0 : DsStep.nonFinalStepBottomInset,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$title  ',
                      style: TextStyle(
                        color: colors.textMuted,
                        fontWeight: DsStep.titleFontWeight,
                      ),
                    ),
                    TextSpan(
                      text: body,
                      style: TextStyle(color: colors.text),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontSize: DsStep.bodyFontSize,
                  height: DsStep.bodyLineHeight,
                ),
              ),
            ),
            if (time.isNotEmpty)
              Padding(
                padding: DsStep.timePadding,
                child: Text(
                  time,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: DsStep.timeFontSize,
                    height: DsStep.timeLineHeight,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

final class _StepRailPainter extends CustomPainter {
  const _StepRailPainter({required this.dot, required this.rail});

  final Color dot;
  final Color? rail;

  @override
  void paint(Canvas canvas, Size size) {
    const center = Offset(4, 9);
    if (rail case final rail?) {
      canvas.drawLine(
        center.translate(0, 6),
        Offset(center.dx, size.height + 3),
        Paint()
          ..color = rail
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(center, 3, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_StepRailPainter old) =>
      old.dot != dot || old.rail != rail;
}

/// The Assistant's mark being stamped: a ring closes around it, a check is
/// drawn, and one ripple leaves. It plays once, when the decision arrives.
final class _DecisionMark extends StatefulWidget {
  const _DecisionMark({super.key, required this.decision, required this.ink});

  final PrismApprovalDecision decision;
  final Color ink;

  @override
  State<_DecisionMark> createState() => _DecisionMarkState();
}

final class _DecisionMarkState extends State<_DecisionMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _stamp = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final duration = context.motion(LicoMotion.loopShort);
    final arrived = DateTime.now().millisecondsSinceEpoch;
    // One that was already there when the card appeared has been seen.
    final fresh = arrived - widget.decision.decidedAtUnixMs < 5000;
    if (duration == Duration.zero || !fresh) {
      _stamp.value = 1;
    } else {
      unawaited(_stamp.animateTo(1, duration: duration));
    }
  }

  @override
  void dispose() {
    _stamp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: DsDecisionMark.markExtent,
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _DecisionMarkPainter(
          progress: _stamp,
          ink: widget.ink,
          ground: context.licoColors.surface,
          allowed: widget.decision.outcome == PrismApprovalOutcome.allowed,
        ),
        child: Center(
          child: switch (widget.decision.authority) {
            PrismApprovalAuthority.permissionMode => Icon(
              Icons.lock_open_rounded,
              size: DsDecisionMark.unlockIconSize,
              color: widget.ink,
            ),
            _ => AssistantSparklesIcon(
              color: widget.ink,
              size: DsDecisionMark.assistantSparklesIconSize,
            ),
          },
        ),
      ),
    ),
  );
}

final class _DecisionMarkPainter extends CustomPainter {
  _DecisionMarkPainter({
    required this.progress,
    required this.ink,
    required this.ground,
    required this.allowed,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Color ink;
  final Color ground;
  final bool allowed;

  static double _part(double value, double from, double to) =>
      Curves.easeOutCubic.transform(((value - from) / (to - from)).clamp(0, 1));

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 1;
    final ripple = _part(t, 0.45, 1);
    if (t < 1 && ripple > 0) {
      canvas.drawCircle(
        center,
        radius + 7 * ripple,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = ink.withValues(alpha: 0.45 * (1 - ripple)),
      );
    }
    canvas
      ..drawCircle(center, radius, Paint()..color = ground)
      ..drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -1.5707963,
        6.2831853 * _part(t, 0, 0.55),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.4
          ..color = ink,
      );
    final badge = _part(t, 0.5, 0.75);
    if (badge == 0) return;
    final at = Offset(size.width - 4, size.height - 4);
    canvas
      ..drawCircle(at, 6.2 * badge, Paint()..color = ground)
      ..drawCircle(at, 5 * badge, Paint()..color = ink);
    final drawn = _part(t, 0.7, 0.95);
    if (drawn == 0) return;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.4
      ..color = ground;
    final line = Path();
    if (allowed) {
      line
        ..moveTo(at.dx - 2.2, at.dy + 0.1)
        ..lineTo(at.dx - 0.6, at.dy + 1.7)
        ..lineTo(at.dx + 2.3, at.dy - 1.6);
    } else {
      line
        ..moveTo(at.dx - 1.7, at.dy - 1.7)
        ..lineTo(at.dx + 1.7, at.dy + 1.7)
        ..moveTo(at.dx + 1.7, at.dy - 1.7)
        ..lineTo(at.dx - 1.7, at.dy + 1.7);
    }
    for (final metric in line.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * drawn), stroke);
    }
  }

  @override
  bool shouldRepaint(_DecisionMarkPainter old) =>
      old.ink != ink || old.ground != ground || old.allowed != allowed;
}
