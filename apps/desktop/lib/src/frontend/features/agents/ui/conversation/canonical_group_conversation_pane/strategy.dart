import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/layout_glass.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_composer.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_composer_capsules.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_participant_runtime_profile.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_conversation_overlay_glass.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/lico_icon_button.dart';
import 'package:licoup/src/frontend/shared/ui/apple_glass.dart';
import 'package:licoup/src/frontend/shared/ui/lico_light_sweep.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/lico_status_dot.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';

final class GroupStrategyProjection {
  const GroupStrategyProjection({
    required this.revision,
    required this.agentIds,
    required this.runtimeProfiles,
  });

  final String revision;
  final Set<String> agentIds;
  final Map<String, AgentParticipantRuntimeProfile> runtimeProfiles;
}

/// The mention label the group dispatch parser recognizes for a membership:
/// the membership display name first, then the canonical product name.
String canonicalGroupMentionLabel(
  ClientConversationMembership membership,
  TargetCandidate target,
) {
  final displayName = membership.principal.displayName.trim();
  if (displayName.isNotEmpty) return displayName;
  final known =
      agentProductDisplayName(target.target) ??
      agentProductDisplayName(target.id);
  if (known != null) return known;
  return agentConversationTargetDisplayName(target);
}

/// Capsule label for the assistant identity: canonical product names first
/// ("Codex", "Kimi Code"), otherwise each word capitalized.
String canonicalGroupAssistantCapsuleLabel(
  ClientConversationMembership membership,
  TargetCandidate target,
) {
  final raw = canonicalGroupMentionLabel(membership, target);
  final known = agentProductDisplayName(raw);
  if (known != null) return known;
  final words = raw
      .split(RegExp(r'[\s\-_]+'))
      .where((word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) return raw;
  return words
      .map((word) => word[0].toUpperCase() + word.substring(1))
      .join(' ');
}

/// The assistant status light derivation, shared by the in-pane capsule and
/// host-owned composer capsules (the Desktop expanded composer box).
GroupAssistantStatusLight canonicalGroupAssistantStatus({
  required ClientConversation conversation,
  required bool assistantActive,
  required CanonicalConversationProjection canonical,
  required PersistentTurnProjection turns,
  bool liveSeatActive = false,
  bool liveSeatWaiting = false,
}) {
  final assistant = conversation.assistantMembership;
  if (assistant == null) {
    return GroupAssistantStatusLight.unconfigured;
  }
  if (!assistantActive) {
    return GroupAssistantStatusLight.paused;
  }
  if ((canonical.notice?.reasonCode ?? '').isNotEmpty) {
    return GroupAssistantStatusLight.failure;
  }
  if (liveSeatWaiting ||
      turns.memberships.any(
        (turn) => turn.phase == PersistentTurnPhase.waiting,
      )) {
    return GroupAssistantStatusLight.waiting;
  }
  final hasUnfinalizedAssistantEvent = canonical.canonicalEvents.any(
    (event) =>
        !event.finalized &&
        event.kind == ConversationEventKind.message &&
        event.authorMembershipId == assistant.id,
  );
  if (liveSeatActive ||
      canonical.sending ||
      canonical.dispatchPending ||
      hasUnfinalizedAssistantEvent ||
      turns.memberships.any(
        (turn) =>
            (turn.participantRole.trim() != 'assistant' &&
                turn.participantAgentId.trim().isNotEmpty) ||
            turn.phase == PersistentTurnPhase.running,
      )) {
    return GroupAssistantStatusLight.working;
  }
  return GroupAssistantStatusLight.ready;
}

/// Assistant readiness projected into name color and accessible status.
/// Every state derives from controller, profile, and turn signals.
enum GroupAssistantStatusLight {
  /// No assistant Membership is designated on the group.
  unconfigured,

  /// An assistant is designated but paused by the toggle.
  paused,

  /// Designated, active, and idle.
  ready,

  /// An assistant turn is live or a dispatch is pending.
  working,

  /// A live turn waits on the human (approval, permission, input).
  waiting,

  /// The conversation failure banner carries a group-operation failure.
  failure,
}

final class PrismCapsule extends StatelessWidget {
  const PrismCapsule({
    super.key,
    required this.selectedRevision,
    required this.onOpen,
    required this.active,
    required this.configured,
    required this.label,
    required this.status,
    required this.onTap,
    required this.onEdit,
  });

  final String? selectedRevision;
  final ValueChanged<String?> onOpen;
  final bool active;
  final bool configured;
  final String label;
  final GroupAssistantStatusLight status;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: AssistantToggleButton(
            active: active,
            configured: configured,
            label: label,
            status: status,
            onTap: onTap,
            onEdit: onEdit,
          ),
        ),
        const SizedBox(width: DsPrismCapsule.capsuleGap),
        AppleGlassSurface(
          borderRadius: kComposerCapsuleBorderRadius,
          fillAlpha: colors.isDark ? 22 : 10,
          child: Semantics(
            button: true,
            label: strings.prismStrategyTooltip,
            selected: selectedRevision != null,
            child: Tooltip(
              message: strings.prismStrategyTooltip,
              child: InkWell(
                key: const Key('canonical-group-strategy-picker'),
                onTap: () => onOpen(selectedRevision),
                borderRadius: kComposerCapsuleBorderRadius,
                child: SizedBox(
                  height: DsPrismCapsule.controlHeight,
                  child: Padding(
                    padding: DsPrismCapsule.padding,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: LinearGradient(
                            colors: _prismLoop(isDark: colors.isDark),
                          ).createShader,
                          child: Icon(
                            selectedRevision == null
                                ? Icons.diamond_outlined
                                : Icons.diamond,
                            size: DsPrismCapsule.iconSize,
                          ),
                        ),
                        const SizedBox(width: DsPrismCapsule.labelGap),
                        Text(
                          strings.acativa,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: DsPrismCapsule.fontSize,
                            fontWeight: DsPrismCapsule.fontWeight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

final class AssistantToggleButton extends StatelessWidget {
  const AssistantToggleButton({
    super.key,
    required this.active,
    required this.configured,
    required this.label,
    required this.status,
    required this.onTap,
    required this.onEdit,
    this.strategy,
  });

  final bool active;
  final bool configured;
  final String label;
  final GroupAssistantStatusLight status;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final Widget? strategy;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final enabled = active && configured;
    final statusLabel = switch (status) {
      GroupAssistantStatusLight.unconfigured =>
        strings.assistantNeedsConfigurationStatus,
      GroupAssistantStatusLight.paused => strings.assistantPausedStatus,
      GroupAssistantStatusLight.ready => strings.active,
      GroupAssistantStatusLight.working => strings.assistantWorkingAloneStatus,
      GroupAssistantStatusLight.waiting => strings.waiting,
      GroupAssistantStatusLight.failure => strings.lifecycleFailed,
    };
    final textColor = switch (status) {
      GroupAssistantStatusLight.waiting => colors.accent,
      GroupAssistantStatusLight.failure => colors.error,
      GroupAssistantStatusLight.paused ||
      GroupAssistantStatusLight.unconfigured => colors.textMuted,
      _ => colors.text,
    };
    const radius = kComposerCapsuleBorderRadius;
    return _PrismRim(
      active: enabled,
      borderRadius: radius,
      child: AppleGlassSurface(
        borderRadius: radius,
        fillAlpha: colors.isDark ? 22 : 10,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Semantics(
                button: true,
                label: label,
                hint: strings.configureAssistantTooltip,
                child: Tooltip(
                  message: strings.configureAssistantTooltip,
                  child: InkWell(
                    key: const Key('canonical-group-assistant-control'),
                    onTap: onEdit,
                    borderRadius: radius,
                    mouseCursor: SystemMouseCursors.click,
                    child: Padding(
                      padding: DsAssistantToggleButton.padding,
                      child: SizedBox(
                        height: DsAssistantToggleButton.capsuleHeight,
                        child: Center(
                          widthFactor: 1,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (enabled &&
                                  (status ==
                                          GroupAssistantStatusLight.working ||
                                      status ==
                                          GroupAssistantStatusLight
                                              .waiting)) ...[
                                LicoStatusDot(
                                  key: const Key(
                                    'canonical-group-assistant-working-dot',
                                  ),
                                  color:
                                      status ==
                                          GroupAssistantStatusLight.waiting
                                      ? colors.warning
                                      : colors.success,
                                  size: DsAssistantToggleButton.statusDotSize,
                                  pulsing: true,
                                ),
                                const SizedBox(
                                  width: DsAssistantToggleButton.identityGap,
                                ),
                              ],
                              Flexible(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth:
                                        DsAssistantToggleButton.nameMaxWidth,
                                  ),
                                  child: _AssistantNameLight(
                                    active: enabled,
                                    baseColor: textColor,
                                    child: Text(
                                      label,
                                      key: Key(
                                        'canonical-group-assistant-status-${status.name}',
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize:
                                            DsAssistantToggleButton.fontSize,
                                        fontWeight:
                                            DsAssistantToggleButton.fontWeight,
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                left: DsAssistantToggleButton.toggleLeftInset,
                right: strategy == null
                    ? DsAssistantToggleButton.standaloneRightInset
                    : DsAssistantToggleButton.withStrategyRightInset,
              ),
              child: _AssistantParticipationToggle(
                key: const Key('canonical-group-assistant-toggle'),
                enabled: enabled,
                interactive: configured,
                label: label,
                statusLabel: statusLabel,
                tooltip: enabled
                    ? strings.assistantActiveTooltip
                    : strings.assistantPausedTooltip,
                onTap: configured ? onTap : null,
              ),
            ),
            if (strategy != null) ...[
              SizedBox(
                width: DsAssistantToggleButton.strategyDividerWidth,
                height: DsAssistantToggleButton.strategyDividerHeight,
                child: ColoredBox(color: colors.line),
              ),
              strategy!,
            ],
          ],
        ),
      ),
    );
  }
}

List<Color> _prismSpectrum(Color baseColor, {required bool isDark}) => isDark
    ? [
        baseColor,
        DsStrategy.darkSkyColor,
        DsStrategy.darkIndigoColor,
        DsStrategy.darkVioletColor,
        DsStrategy.darkRoseColor,
        DsStrategy.darkAmberColor,
        DsStrategy.darkYellowColor,
        baseColor,
      ]
    : [
        baseColor,
        DsStrategy.lightSkyColor,
        DsStrategy.lightIndigoColor,
        DsStrategy.lightVioletColor,
        DsStrategy.lightRoseColor,
        DsStrategy.lightAmberColor,
        DsStrategy.lightOchreColor,
        baseColor,
      ];

const _prismStops = [0.0, 0.18, 0.32, 0.46, 0.60, 0.72, 0.82, 1.0];

List<Color> _prismLoop({required bool isDark}) {
  final chroma = _prismSpectrum(
    DsStrategy.loopEndpointPlaceholderColor,
    isDark: isDark,
  ).sublist(1, 7);
  return [...chroma, chroma.first];
}

/// The spectrum travels the
/// silhouette while the assistant participates. Paused or unconfigured
/// capsules rest as plain glass; reduced motion keeps a static rim.
final class _PrismRim extends StatefulWidget {
  const _PrismRim({
    required this.active,
    required this.borderRadius,
    required this.child,
  });

  final bool active;
  final BorderRadius borderRadius;
  final Widget child;

  @override
  State<_PrismRim> createState() => _PrismRimState();
}

final class _PrismRimState extends State<_PrismRim>
    with SingleTickerProviderStateMixin {
  late final AnimationController _light = AnimationController(
    vsync: this,
    duration: DsPrismRim.lightCycleDuration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_PrismRim oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.active && context.allowsAmbientMotion) {
      if (!_light.isAnimating) _light.repeat();
    } else {
      _light.stop();
    }
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    final animate = context.allowsAmbientMotion;
    // The rim never rests; without its own boundary every frame of it would
    // repaint the transcript and the composer beside it.
    return RepaintBoundary(
      child: CustomPaint(
        key: const Key('canonical-group-assistant-sunset-rim'),
        foregroundPainter: _PrismRimPainter(
          progress: _light,
          animate: animate,
          borderRadius: widget.borderRadius,
          colors: _prismLoop(isDark: context.licoColors.isDark),
        ),
        child: widget.child,
      ),
    );
  }
}

final class _PrismRimPainter extends CustomPainter {
  const _PrismRimPainter({
    required this.progress,
    required this.animate,
    required this.borderRadius,
    required this.colors,
  }) : super(repaint: animate ? progress : null);

  /// Overall quieting factor for the rim sweep.
  static const _quiet = 0.7;

  final Animation<double> progress;
  final bool animate;
  final BorderRadius borderRadius;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const width = 1.0;
    final rect = Offset.zero & size;
    final path = Path()
      ..addRRect(continuousStrokeRRect(size, borderRadius, width));
    final rotation = GradientRotation(
      (animate ? progress.value : 0.5) * math.pi * 2,
    );
    canvas.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2)
        ..shader = SweepGradient(
          colors: [
            for (final color in colors)
              color.withValues(alpha: color.a * 0.32 * _quiet),
          ],
          transform: rotation,
        ).createShader(rect),
    );
    canvas.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = SweepGradient(
          colors: [
            for (final color in colors)
              color.withValues(alpha: color.a * _quiet),
          ],
          transform: rotation,
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_PrismRimPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.animate != animate ||
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.colors != colors;
}

/// Small trailing switch for Assistant participation: a purple track while
/// on, a muted track while off. The name and pencil own editing; this owns
/// dispatch.
final class _AssistantParticipationToggle extends StatelessWidget {
  const _AssistantParticipationToggle({
    super.key,
    required this.enabled,
    required this.interactive,
    required this.label,
    required this.statusLabel,
    required this.tooltip,
    required this.onTap,
  });

  final bool enabled;
  final bool interactive;
  final String label;
  final String statusLabel;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    // Dark keeps the violet accent; light uses primaryStrong — the role the
    // composer paints violet for its focus border — since light `accent`
    // is the brown waffle tone.
    final track = enabled
        ? (colors.isDark ? colors.accent : colors.primaryStrong)
        : (colors.isDark
              ? Colors.white.withValues(
                  alpha: DsAssistantParticipationToggle.darkDisabledTrackAlpha,
                )
              : colors.textMuted.withAlpha(
                  DsAssistantParticipationToggle.lightDisabledTrackAlphaByte,
                ));
    final duration = context.motion(LicoMotion.micro);
    return Semantics(
      button: true,
      enabled: interactive,
      toggled: enabled,
      label: label,
      value: statusLabel,
      hint: tooltip,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: DsAssistantParticipationToggle.hitTargetWidth,
            height: DsAssistantParticipationToggle.hitTargetHeight,
            child: Center(
              child: AnimatedContainer(
                duration: duration,
                curve: LicoMotion.standard,
                width: DsAssistantParticipationToggle.trackWidth,
                height: DsAssistantParticipationToggle.trackHeight,
                padding: DsAssistantParticipationToggle.trackPadding,
                decoration: BoxDecoration(
                  color: track.withValues(
                    alpha: interactive ? track.a : track.a * 0.5,
                  ),
                  borderRadius: BorderRadius.circular(LicoRadius.chip),
                ),
                child: AnimatedAlign(
                  duration: duration,
                  curve: LicoMotion.standard,
                  alignment: enabled
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(LicoRadius.well),
                      boxShadow: const [
                        BoxShadow(
                          color:
                              DsAssistantParticipationToggle.thumbShadowColor,
                          blurRadius: DsAssistantParticipationToggle
                              .thumbShadowBlurRadius,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: const SizedBox(
                      width: DsAssistantParticipationToggle.thumbWidth,
                      height: DsAssistantParticipationToggle.thumbHeight,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet readout of the assistant's selected model and reasoning effort,
/// placed before the send button: the model name in the readable text color,
/// the effort muted behind it. Visible only while the assistant participates;
/// tapping opens the assistant editor.
final class AssistantModelReadout extends StatelessWidget {
  const AssistantModelReadout({
    super.key,
    required this.visible,
    required this.modelLabel,
    required this.effortLabel,
    this.permissionLabel = '',
    required this.tooltip,
    required this.onTap,
  });

  final bool visible;
  final String modelLabel;

  /// Localized reasoning-effort label; empty hides the muted half.
  final String effortLabel;

  /// Localized permission-mode label; empty when the assistant's agent has no
  /// selectable permission control.
  final String permissionLabel;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final colors = context.licoColors;
    final semanticLabel = [
      modelLabel,
      if (effortLabel.isNotEmpty) effortLabel,
      if (permissionLabel.isNotEmpty) permissionLabel,
    ].join(' ');
    return Semantics(
      button: true,
      label: semanticLabel,
      hint: tooltip,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          key: const Key('canonical-group-assistant-model-readout'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(LicoRadius.chip),
          mouseCursor: SystemMouseCursors.click,
          child: Padding(
            padding: DsAssistantModelReadout.padding,
            child: Builder(
              builder: (context) {
                final compact = ComposerCompactScope.of(context);
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        modelLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: DsAssistantModelReadout.modelFontSize,
                          fontWeight: DsAssistantModelReadout.modelFontWeight,
                        ),
                      ),
                    ),
                    if (effortLabel.isNotEmpty) ...[
                      const SizedBox(width: DsAssistantModelReadout.effortGap),
                      Text(
                        effortLabel,
                        maxLines: 1,
                        style: TextStyle(
                          color: colors.textMuted,
                          fontSize: DsAssistantModelReadout.effortFontSize,
                          fontWeight: DsAssistantModelReadout.effortFontWeight,
                        ),
                      ),
                    ],
                    if (permissionLabel.isNotEmpty) ...[
                      const SizedBox(
                        width: DsAssistantModelReadout.permissionHintGap,
                      ),
                      Tooltip(
                        message: permissionLabel,
                        child: Icon(
                          Icons.shield_outlined,
                          size: DsAssistantModelReadout.shieldIconSize,
                          color: colors.textMuted,
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(
                          width: DsAssistantModelReadout.permissionGap,
                        ),
                        Text(
                          permissionLabel,
                          maxLines: 1,
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize:
                                DsAssistantModelReadout.permissionFontSize,
                            fontWeight:
                                DsAssistantModelReadout.permissionFontWeight,
                          ),
                        ),
                      ],
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

final class _AssistantNameLight extends StatefulWidget {
  const _AssistantNameLight({
    required this.active,
    required this.baseColor,
    required this.child,
  });
  final bool active;
  final Color baseColor;
  final Widget child;
  @override
  State<_AssistantNameLight> createState() => _AssistantNameLightState();
}

final class _AssistantNameLightState extends State<_AssistantNameLight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _light = AnimationController(
    vsync: this,
    duration: DsAssistantNameLight.lightCycleDuration,
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_AssistantNameLight oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.active && !MediaQuery.disableAnimationsOf(context)) {
      if (!_light.isAnimating) _light.repeat();
    } else {
      _light.stop();
    }
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    final spectrum = _prismSpectrum(
      widget.baseColor,
      isDark: context.licoColors.isDark,
    );
    return LicoLightSweep(
      light: _light,
      shader: (bounds, light) {
        final center = -1.0 + light * 3.0;
        return LinearGradient(
          begin: Alignment(center * 2 - 1 - 1.8, 0),
          end: Alignment(center * 2 - 1 + 1.8, 0),
          colors: spectrum,
          stops: _prismStops,
        ).createShader(bounds);
      },
      child: widget.child,
    );
  }
}

/// Detached floating action menu for the canonical group composer, anchored to
/// a quiet plus icon before the assistant name. The menu
/// is a plain transparent overlay child (no glass card) of circular
/// overlay-glass action buttons stacked exactly above the trigger:
/// discard-pending-images nearest the button while images are staged, and the
/// archive action on top. Hovering a circle expands it rightward into a
/// highlighted capsule — the icon stays pinned in a fixed left slot and the
/// label extends right. Tapping outside dismisses the menu.
final class CanonicalGroupAssistantActions extends StatefulWidget {
  const CanonicalGroupAssistantActions({
    super.key,
    this.onArchive,
    this.onDiscardImages,
    this.showDiscardImages = false,
  });

  /// Archives the current group with everything it involves and opens a fresh
  /// assistant conversation after confirmation in the group pane.
  final VoidCallback? onArchive;

  /// Abandons the staged images (scope clear, which also releases the files).
  final VoidCallback? onDiscardImages;

  /// Whether the discard circle is visible (images are currently staged).
  final bool showDiscardImages;

  /// Extent of the detached menu actions; the toolbar trigger uses its own recipe.
  static const double circleExtent =
      DsCanonicalGroupAssistantActions.circleExtent;

  @override
  State<CanonicalGroupAssistantActions> createState() =>
      _CanonicalGroupAssistantActionsState();
}

final class _CanonicalGroupAssistantActionsState
    extends State<CanonicalGroupAssistantActions> {
  final LayerLink _layerLink = LayerLink();
  late LayoutGlass _origin;
  final OverlayPortalController _portalController = OverlayPortalController();
  final Object _tapRegionGroup = Object();
  bool _open = false;

  void _toggle() {
    setState(() => _open = !_open);
    _syncPortal();
  }

  void _close() {
    if (!_open) return;
    setState(() => _open = false);
    _syncPortal();
  }

  void _syncPortal() {
    if (_open) {
      if (!_portalController.isShowing) {
        _origin = LayoutGlass.capture(context);
        _portalController.show();
      }
    } else if (_portalController.isShowing) {
      _portalController.hide();
    }
  }

  void _runAction(VoidCallback? action) {
    _close();
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    return OverlayPortal(
      controller: _portalController,
      overlayChildBuilder: (context) {
        final overlay = Align(
          alignment: Alignment.topLeft,
          child: CompositedTransformFollower(
            link: _layerLink,
            targetAnchor: Alignment.topLeft,
            followerAnchor: Alignment.bottomLeft,
            offset: const Offset(0, -8),
            showWhenUnlinked: false,
            child: TapRegion(
              groupId: _tapRegionGroup,
              onTapOutside: (_) => _close(),
              // An open action menu claims its own bounds: taps inside it must
              // never fall through a gap to the composer field beneath.
              child: GestureDetector(
                key: const Key('canonical-group-assistant-actions-menu'),
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  verticalDirection: VerticalDirection.up,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.showDiscardImages) ...[
                      _AssistantActionCircle(
                        actionKey: const Key(
                          'canonical-group-action-discard-images',
                        ),
                        icon: Icons.delete_outline_rounded,
                        label: strings.discardPendingImages,
                        onTap: () => _runAction(widget.onDiscardImages),
                      ),
                      const SizedBox(
                        height: DsCanonicalGroupAssistantActions.actionGap,
                      ),
                    ],
                    _AssistantActionCircle(
                      actionKey: const Key('canonical-group-action-archive'),
                      icon: Icons.archive_outlined,
                      label: strings.archive,
                      onTap: widget.onArchive == null
                          ? null
                          : () => _runAction(widget.onArchive),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        return _origin.wrap(overlay);
      },
      child: TapRegion(
        groupId: _tapRegionGroup,
        child: CompositedTransformTarget(
          link: _layerLink,
          child: SizedBox(
            key: const Key('canonical-group-assistant-actions'),
            child: LicoIconButton(
              key: const Key('canonical-group-assistant-actions-trigger'),
              tooltip: strings.assistantActionsTooltip,
              onPressed: _toggle,
              icon: Icon(_open ? Icons.close_rounded : Icons.add_rounded),
            ),
          ),
        ),
      ),
    );
  }
}

/// One circular overlay-glass action. Collapsed it is a 40 px circle with a
/// centered icon; on hover it expands rightward into a highlighted capsule
/// whose icon stays pinned in the fixed left slot while the label extends
/// right. The width animates intrinsically through [AnimatedSize].
final class _AssistantActionCircle extends StatefulWidget {
  const _AssistantActionCircle({
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Key actionKey;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  State<_AssistantActionCircle> createState() => _AssistantActionCircleState();
}

final class _AssistantActionCircleState extends State<_AssistantActionCircle> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final enabled = widget.onTap != null;
    const radius = BorderRadius.all(
      Radius.circular(CanonicalGroupAssistantActions.circleExtent / 2),
    );
    final duration = context.motion(LicoMotion.short);
    final content = SizedBox(
      height: CanonicalGroupAssistantActions.circleExtent,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: CanonicalGroupAssistantActions.circleExtent,
            child: Center(
              child: Icon(
                widget.icon,
                size: DsAssistantActionCircle.actionIconSize,
                color: enabled
                    ? (_hovering ? colors.text : colors.textMuted)
                    : colors.textMuted.withAlpha(
                        DsAssistantActionCircle.disabledIconAlphaByte,
                      ),
              ),
            ),
          ),
          if (_hovering)
            Padding(
              padding: DsAssistantActionCircle.hoverLabelPadding,
              child: Text(
                widget.label,
                maxLines: 1,
                style: TextStyle(
                  color: colors.text,
                  fontSize: DsAssistantActionCircle.hoverLabelFontSize,
                  fontWeight: DsAssistantActionCircle.hoverLabelFontWeight,
                  letterSpacing:
                      DsAssistantActionCircle.hoverLabelLetterSpacing,
                  height: DsAssistantActionCircle.hoverLabelLineHeight,
                ),
              ),
            ),
        ],
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: MessagingConversationOverlayGlass(
        useConversationSlots: true,
        borderRadius: radius,
        child: Material(
          color: _hovering ? colors.hoverOverlay : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            key: widget.actionKey,
            customBorder: const RoundedRectangleBorder(borderRadius: radius),
            onTap: widget.onTap,
            child: duration == Duration.zero
                ? content
                : AnimatedSize(
                    duration: duration,
                    curve: LicoMotion.standard,
                    alignment: Alignment.centerLeft,
                    child: content,
                  ),
          ),
        ),
      ),
    );
  }
}
