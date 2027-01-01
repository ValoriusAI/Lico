import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryMouseButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/presentation/prism_decision_cooling_off_preference.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';

/// Interactive HITL decision card (`Law 5`) rendered inline inside a Prism
/// dynamic room timeline, supporting a configurable press-and-hold
/// "cooling-off period" ("冷静期") ring on the top-right of each option and
/// automatic folding of rejected options once resolved.
final class PrismDecisionRequestCard extends ConsumerStatefulWidget {
  const PrismDecisionRequestCard({
    super.key,
    required this.message,
    this.fallbackConversationId = '',
  });

  final AgentConversationMessage message;
  final String fallbackConversationId;

  @override
  ConsumerState<PrismDecisionRequestCard> createState() =>
      _PrismDecisionRequestCardState();
}

final class _DecisionOptionItem {
  const _DecisionOptionItem({
    required this.id,
    required this.label,
    required this.rationale,
    required this.impact,
    required this.recommended,
  });

  final String id;
  final String label;
  final String rationale;
  final String impact;
  final bool recommended;
}

final class _PrismDecisionRequestCardState
    extends ConsumerState<PrismDecisionRequestCard> {
  final TextEditingController _noteController = TextEditingController();
  String? _submittingOptionId;
  String? _optimisticChoiceId;
  String _optimisticNote = '';
  String? _failureCode;
  bool _showAllResolvedOptions = false;
  bool _showHoldHint = false;
  Timer? _holdHintTimer;

  @override
  void dispose() {
    _holdHintTimer?.cancel();
    _noteController.dispose();
    super.dispose();
  }

  void _pulseHoldHint() {
    _holdHintTimer?.cancel();
    if (!_showHoldHint && mounted) {
      setState(() => _showHoldHint = true);
    }
    _holdHintTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) {
        setState(() => _showHoldHint = false);
      }
    });
  }

  Future<void> _selectOption(
    String conversationId,
    String taskId,
    String optionId,
  ) async {
    if (_submittingOptionId != null) return;
    final note = _noteController.text.trim();
    setState(() {
      _submittingOptionId = optionId;
      _optimisticChoiceId = optionId;
      _optimisticNote = note;
      _failureCode = null;
      _showHoldHint = false;
    });
    final suppressAssistant = !ref.read(prismAssistantActiveProvider);
    final failure = await ref
        .read(prismDecisionPortProvider)
        .resolveDecision(
          conversationId,
          taskId: taskId,
          choiceId: optionId,
          note: note.isEmpty ? null : note,
          suppressAssistant: suppressAssistant,
        );
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _submittingOptionId = null;
        _optimisticChoiceId = null;
        _optimisticNote = '';
        _failureCode = failure;
      });
      return;
    }
    if (_submittingOptionId != null) {
      setState(() {
        _submittingOptionId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Map<String, dynamic> payload = const <String, dynamic>{};
    try {
      final decoded = jsonDecode(widget.message.text);
      if (decoded is Map) {
        payload = Map<String, dynamic>.from(decoded);
      }
    } on Object {
      return const SizedBox.shrink();
    }

    final taskId = (payload['taskId'] ?? '').toString().trim();
    final question = (payload['question'] ?? '').toString().trim();
    final impactScope = (payload['impactScope'] ?? '').toString().trim();
    final rawRoom = (payload['conversationId'] ?? '').toString().trim();
    final conversationId = rawRoom.isNotEmpty
        ? rawRoom
        : widget.fallbackConversationId.trim();
    final rawOptions = payload['options'];
    if (taskId.isEmpty || question.isEmpty || rawOptions is! List) {
      return const SizedBox.shrink();
    }

    final options = <_DecisionOptionItem>[];
    for (final item in rawOptions) {
      if (item is! Map) continue;
      final id = (item['id'] ?? '').toString().trim();
      final label = (item['label'] ?? '').toString().trim();
      if (id.isEmpty || label.isEmpty) continue;
      options.add(
        _DecisionOptionItem(
          id: id,
          label: label,
          rationale: (item['rationale'] ?? '').toString().trim(),
          impact: (item['impact'] ?? '').toString().trim(),
          recommended: item['recommended'] == true,
        ),
      );
    }
    if (options.isEmpty) return const SizedBox.shrink();

    final durableChoiceId = (payload['resolvedChoiceId'] ?? '')
        .toString()
        .trim();
    final durableNote = (payload['resolvedNote'] ?? '').toString().trim();
    final chosenId = durableChoiceId.isNotEmpty
        ? durableChoiceId
        : (_optimisticChoiceId ?? '');
    final chosenNote = durableChoiceId.isNotEmpty
        ? durableNote
        : _optimisticNote;
    final resolved = chosenId.isNotEmpty;

    final colors = context.licoColors;
    final strings = LicoStrings.of(context);
    final isZh = strings.isChinese;
    final portLive = ref.watch(
      prismDecisionPortProvider.select((port) => port.isLive),
    );
    final coolingOff = ref.watch(prismDecisionCoolingOffProvider);
    final interactive = !resolved && portLive && conversationId.isNotEmpty;

    final hasMatchedChoice =
        resolved && options.any((item) => item.id == chosenId);
    final hiddenResolvedCount = resolved && hasMatchedChoice
        ? options.length - 1
        : 0;
    final visibleIndexedOptions = <(int, _DecisionOptionItem)>[
      for (final (index, option) in options.indexed)
        if (!resolved ||
            !hasMatchedChoice ||
            _showAllResolvedOptions ||
            option.id == chosenId)
          (index, option),
    ];

    return SizedBox(
      key: Key('prism-decision-card-$taskId'),
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.only(bottom: LicoContentSpacing.compact),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.isDark
                ? DsPrismDecisionRequestCard.darkCardFillColor
                : colors.surface,
            borderRadius: BorderRadius.circular(LicoRadius.card),
            border: Border.all(
              color: resolved
                  ? (colors.isDark
                        ? DsPrismDecisionRequestCard.resolvedCardBorderDarkColor
                        : colors.line.withAlpha(
                            DsPrismDecisionRequestCard
                                .resolvedLightCardBorderAlphaByte,
                          ))
                  : colors.selectionInk.withAlpha(
                      colors.isDark
                          ? DsPrismDecisionRequestCard
                                .pendingCardBorderDarkAlphaByte
                          : DsPrismDecisionRequestCard
                                .pendingCardBorderLightAlphaByte,
                    ),
            ),
          ),
          child: Padding(
            padding: DsPrismDecisionRequestCard.bodyPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: DsPrismDecisionRequestCard.iconTilePadding,
                      decoration: BoxDecoration(
                        color: resolved
                            ? colors.textMuted.withAlpha(
                                DsPrismDecisionRequestCard
                                    .resolvedIconTileAlphaByte,
                              )
                            : colors.selectionInk.withAlpha(
                                DsPrismDecisionRequestCard
                                    .pendingIconTileAlphaByte,
                              ),
                        borderRadius: BorderRadius.circular(
                          DsPrismDecisionRequestCard.iconTileRadius,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            resolved
                                ? Icons.check_circle_outline_rounded
                                : Icons.tune_rounded,
                            size: DsPrismDecisionRequestCard.decisionIconSize,
                            color: resolved
                                ? colors.textSecondary
                                : colors.selectionInk,
                          ),
                          const SizedBox(
                            width: DsPrismDecisionRequestCard.titleGap,
                          ),
                          Text(
                            resolved
                                ? (isZh ? '已确认决策' : 'Decision recorded')
                                : (isZh ? '需要你的决策' : 'Needs your decision'),
                            style: TextStyle(
                              fontSize:
                                  DsPrismDecisionRequestCard.titleFontSize,
                              fontWeight:
                                  DsPrismDecisionRequestCard.titleFontWeight,
                              color: resolved
                                  ? colors.textSecondary
                                  : colors.selectionInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!resolved && coolingOff.enabled) ...[
                      const SizedBox(
                        width: DsPrismDecisionRequestCard.badgeGap,
                      ),
                      AnimatedContainer(
                        duration: DsPrismDecisionRequestCard
                            .coolingBadgeTransitionDuration,
                        padding: DsPrismDecisionRequestCard.badgePadding,
                        decoration: BoxDecoration(
                          color: _showHoldHint
                              ? colors.selectionInk.withAlpha(
                                  colors.isDark
                                      ? DsPrismDecisionRequestCard
                                            .darkHoldBadgeAlphaByte
                                      : DsPrismDecisionRequestCard
                                            .lightHoldBadgeAlphaByte,
                                )
                              : colors.textMuted.withAlpha(
                                  DsPrismDecisionRequestCard.idleBadgeAlphaByte,
                                ),
                          borderRadius: BorderRadius.circular(
                            DsPrismDecisionRequestCard.badgeRadius,
                          ),
                          border: _showHoldHint
                              ? Border.all(
                                  color: colors.selectionInk.withAlpha(
                                    DsPrismDecisionRequestCard
                                        .holdBadgeBorderAlphaByte,
                                  ),
                                )
                              : null,
                        ),
                        child: Text(
                          isZh ? '冷静期 · 长按确认' : 'Cooling-off · Hold to confirm',
                          key: Key('prism-decision-cooling-off-badge-$taskId'),
                          style: TextStyle(
                            fontSize: DsPrismDecisionRequestCard.badgeFontSize,
                            fontWeight: _showHoldHint
                                ? DsPrismDecisionRequestCard.holdBadgeFontWeight
                                : DsPrismDecisionRequestCard
                                      .restBadgeFontWeight,
                            color: _showHoldHint
                                ? colors.selectionInk
                                : colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                    if (impactScope.isNotEmpty) ...[
                      const SizedBox(
                        width: DsPrismDecisionRequestCard.impactGap,
                      ),
                      Expanded(
                        child: Text(
                          impactScope,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: DsPrismDecisionRequestCard.impactFontSize,
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    if (hiddenResolvedCount > 0) ...[
                      const SizedBox(
                        width: DsPrismDecisionRequestCard.toggleGap,
                      ),
                      InkWell(
                        key: Key('prism-decision-toggle-options-$taskId'),
                        borderRadius: BorderRadius.circular(
                          DsPrismDecisionRequestCard.toggleRadius,
                        ),
                        onTap: () => setState(
                          () => _showAllResolvedOptions =
                              !_showAllResolvedOptions,
                        ),
                        child: Padding(
                          padding: DsPrismDecisionRequestCard.togglePadding,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _showAllResolvedOptions
                                    ? (isZh ? '收起其余选项' : 'Collapse others')
                                    : (isZh
                                          ? '展开其余 $hiddenResolvedCount 项'
                                          : 'Show $hiddenResolvedCount more'),
                                style: TextStyle(
                                  fontSize:
                                      DsPrismDecisionRequestCard.toggleFontSize,
                                  fontWeight: DsPrismDecisionRequestCard
                                      .toggleFontWeight,
                                  color: colors.textSecondary,
                                ),
                              ),
                              const SizedBox(
                                width: DsPrismDecisionRequestCard.disclosureGap,
                              ),
                              Icon(
                                _showAllResolvedOptions
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: DsPrismDecisionRequestCard
                                    .disclosureIconSize,
                                color: colors.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: DsPrismDecisionRequestCard.questionGap),
                Text(
                  question,
                  style: TextStyle(
                    fontSize: DsPrismDecisionRequestCard.questionFontSize,
                    fontWeight: DsPrismDecisionRequestCard.questionFontWeight,
                    color: colors.text,
                    height: DsPrismDecisionRequestCard.questionLineHeight,
                  ),
                ),
                const SizedBox(
                  height: DsPrismDecisionRequestCard.optionsStartGap,
                ),
                for (
                  var row = 0;
                  row < visibleIndexedOptions.length;
                  row++
                ) ...[
                  if (row > 0)
                    const SizedBox(
                      height: DsPrismDecisionRequestCard.optionGap,
                    ),
                  _DecisionOptionTile(
                    key: Key(
                      'prism-decision-option-$taskId-${visibleIndexedOptions[row].$2.id}',
                    ),
                    taskId: taskId,
                    index: visibleIndexedOptions[row].$1 + 1,
                    option: visibleIndexedOptions[row].$2,
                    isChinese: isZh,
                    selected: chosenId == visibleIndexedOptions[row].$2.id,
                    resolved: resolved,
                    compactResolved: resolved && !_showAllResolvedOptions,
                    busy:
                        _submittingOptionId == visibleIndexedOptions[row].$2.id,
                    enabled: interactive && _submittingOptionId == null,
                    coolingOff: coolingOff,
                    onQuickTapHint: _pulseHoldHint,
                    onConfirm: () => unawaited(
                      _selectOption(
                        conversationId,
                        taskId,
                        visibleIndexedOptions[row].$2.id,
                      ),
                    ),
                  ),
                ],
                if (!resolved && interactive) ...[
                  const SizedBox(
                    height: DsPrismDecisionRequestCard.noteInputGap,
                  ),
                  SizedBox(
                    height: DsPrismDecisionRequestCard.noteInputHeight,
                    child: TextField(
                      key: Key('prism-decision-note-$taskId'),
                      controller: _noteController,
                      enabled: _submittingOptionId == null,
                      style: TextStyle(
                        fontSize: DsPrismDecisionRequestCard.noteInputFontSize,
                        color: colors.text,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: coolingOff.enabled
                            ? (isZh
                                  ? '补充备注（可选，填写后长按上方选项确认）'
                                  : 'Optional note before holding an option to confirm…')
                            : (isZh
                                  ? '补充备注（可选，填写后再点上方选项一并提交）'
                                  : 'Optional note before clicking an option…'),
                        hintStyle: TextStyle(
                          fontSize:
                              DsPrismDecisionRequestCard.noteInputHintFontSize,
                          color: colors.textMuted,
                        ),
                        contentPadding:
                            DsPrismDecisionRequestCard.noteInputPadding,
                        filled: true,
                        fillColor: colors.isDark
                            ? DsPrismDecisionRequestCard.darkNoteInputFillColor
                            : colors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            DsPrismDecisionRequestCard.noteInputBorderRadius,
                          ),
                          borderSide: BorderSide(
                            color: colors.line.withAlpha(
                              DsPrismDecisionRequestCard
                                  .noteInputBorderAlphaByte,
                            ),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            DsPrismDecisionRequestCard
                                .noteInputEnabledBorderRadius,
                          ),
                          borderSide: BorderSide(
                            color: colors.line.withAlpha(
                              DsPrismDecisionRequestCard
                                  .noteInputEnabledBorderAlphaByte,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (resolved && chosenNote.isNotEmpty) ...[
                  const SizedBox(height: DsPrismDecisionRequestCard.noteGap),
                  Text(
                    isZh ? '备注：$chosenNote' : 'Note: $chosenNote',
                    style: TextStyle(
                      fontSize: DsPrismDecisionRequestCard.noteFontSize,
                      color: colors.textSecondary,
                      height: DsPrismDecisionRequestCard.noteLineHeight,
                    ),
                  ),
                ],
                if (_failureCode != null) ...[
                  const SizedBox(height: DsPrismDecisionRequestCard.errorGap),
                  Text(
                    strings.nativeApprovalNotDelivered(_failureCode!),
                    key: Key('prism-decision-error-$taskId'),
                    style: TextStyle(
                      fontSize: DsPrismDecisionRequestCard.errorFontSize,
                      color: colors.error,
                      height: DsPrismDecisionRequestCard.errorLineHeight,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _DecisionOptionTile extends StatefulWidget {
  const _DecisionOptionTile({
    super.key,
    required this.taskId,
    required this.index,
    required this.option,
    required this.isChinese,
    required this.selected,
    required this.resolved,
    required this.compactResolved,
    required this.busy,
    required this.enabled,
    required this.coolingOff,
    required this.onQuickTapHint,
    required this.onConfirm,
  });

  final String taskId;
  final int index;
  final _DecisionOptionItem option;
  final bool isChinese;
  final bool selected;
  final bool resolved;
  final bool compactResolved;
  final bool busy;
  final bool enabled;
  final PrismDecisionCoolingOffPreference coolingOff;
  final VoidCallback onQuickTapHint;
  final VoidCallback onConfirm;

  @override
  State<_DecisionOptionTile> createState() => _DecisionOptionTileState();
}

final class _DecisionOptionTileState extends State<_DecisionOptionTile>
    with SingleTickerProviderStateMixin {
  static const Duration _releaseSnapDuration = Duration(milliseconds: 180);
  static const Cubic _strongEaseOut = Cubic(0.23, 1.0, 0.32, 1.0);

  late final AnimationController _holdController;

  bool _hovered = false;
  int? _activePointer;
  DateTime? _holdStartedAt;

  bool get _isHolding => _activePointer != null;

  @override
  void initState() {
    super.initState();
    _holdController =
        AnimationController(
            vsync: this,
            duration: widget.coolingOff.effectiveDuration,
          )
          ..addListener(_handleHoldProgress)
          ..addStatusListener(_handleHoldStatus);
  }

  @override
  void didUpdateWidget(covariant _DecisionOptionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected && !widget.selected) {
      _holdController.reset();
    }
    if (!widget.enabled && _activePointer != null) {
      _cancelHold(snapBack: false);
    }
    if (oldWidget.coolingOff.durationMs != widget.coolingOff.durationMs &&
        _activePointer == null) {
      _holdController.duration = widget.coolingOff.effectiveDuration;
    }
  }

  @override
  void dispose() {
    _holdController
      ..removeListener(_handleHoldProgress)
      ..removeStatusListener(_handleHoldStatus)
      ..dispose();
    super.dispose();
  }

  void _handleHoldProgress() {
    if (_activePointer != null && _holdController.value >= 1.0) {
      _completeHold();
    }
  }

  void _handleHoldStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _activePointer != null) {
      _completeHold();
    }
  }

  void _completeHold() {
    if (_activePointer == null) return;
    if (mounted) {
      setState(() {
        _activePointer = null;
        _holdStartedAt = null;
      });
    } else {
      _activePointer = null;
      _holdStartedAt = null;
    }
    _holdController.value = 1.0;
    if (!widget.enabled) return;
    unawaited(HapticFeedback.mediumImpact());
    widget.onConfirm();
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (!widget.enabled || !widget.coolingOff.enabled) return;
    if (_activePointer != null) return;
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != 0 &&
        (event.buttons & kPrimaryMouseButton) == 0) {
      return;
    }
    setState(() {
      _activePointer = event.pointer;
      _holdStartedAt = DateTime.now();
    });
    _holdController.duration = widget.coolingOff.effectiveDuration;
    unawaited(_holdController.forward(from: _holdController.value));
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (_activePointer != event.pointer) return;
    final startedAt = _holdStartedAt;
    final quickTap =
        startedAt != null &&
        DateTime.now().difference(startedAt) <
            const Duration(milliseconds: 280) &&
        _holdController.value < 0.25;
    _cancelHold(snapBack: true);
    if (quickTap && widget.enabled && widget.coolingOff.enabled) {
      widget.onQuickTapHint();
    }
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (_activePointer != event.pointer) return;
    _cancelHold(snapBack: true);
  }

  void _cancelHold({required bool snapBack}) {
    if (_activePointer != null || _holdStartedAt != null) {
      setState(() {
        _activePointer = null;
        _holdStartedAt = null;
      });
    }
    if (!snapBack) {
      _holdController.reset();
      return;
    }
    if (_holdController.value > 0) {
      unawaited(
        _holdController.animateBack(
          0,
          duration: _releaseSnapDuration,
          curve: _strongEaseOut,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final dimmed = widget.resolved && !widget.selected;
    final holdMode = widget.coolingOff.enabled;
    final subtitleParts = widget.compactResolved
        ? const <String>[]
        : <String>[
            if (widget.option.rationale.isNotEmpty) widget.option.rationale,
            if (widget.option.impact.isNotEmpty) widget.option.impact,
          ];

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) {
        setState(() => _hovered = false);
        if (_activePointer != null) {
          _cancelHold(snapBack: true);
        }
      },
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: holdMode ? _handlePointerDown : null,
        onPointerUp: holdMode ? _handlePointerUp : null,
        onPointerCancel: holdMode ? _handlePointerCancel : null,
        child: AnimatedScale(
          scale: !reducedMotion && _isHolding && widget.enabled ? 0.992 : 1.0,
          duration: DsDecisionOptionTile.pressDuration,
          curve: _strongEaseOut,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(
                DsDecisionOptionTile.inkRadius,
              ),
              onTap: widget.enabled && !holdMode ? widget.onConfirm : null,
              child: AnimatedBuilder(
                animation: _holdController,
                builder: (context, _) {
                  final progress = _holdController.value.clamp(0.0, 1.0);
                  final activeGlow = progress > 0 && !widget.resolved;
                  final borderColor = widget.selected || activeGlow
                      ? colors.selectionInk.withAlpha(
                          widget.selected
                              ? DsDecisionOptionTile
                                    .borderColorSelectedAlphaByte
                              : (150 + (105 * progress).round()),
                        )
                      : (_hovered && widget.enabled)
                      ? colors.selectionInk.withAlpha(
                          DsDecisionOptionTile.hoverBorderAlphaByte,
                        )
                      : (colors.isDark
                            ? DsDecisionOptionTile.darkIdleBorderColor
                            : colors.line.withAlpha(
                                DsDecisionOptionTile.lightIdleBorderAlphaByte,
                              ));
                  final fill = widget.selected
                      ? colors.selectionInk.withAlpha(
                          colors.isDark
                              ? DsDecisionOptionTile.selectedFillDarkAlphaByte
                              : DsDecisionOptionTile.selectedFillLightAlphaByte,
                        )
                      : (_hovered && widget.enabled)
                      ? (colors.isDark
                            ? DsDecisionOptionTile.hoverDarkFillColor
                            : colors.selectionInk.withAlpha(
                                DsDecisionOptionTile.lightHoverFillAlphaByte,
                              ))
                      : (colors.isDark
                            ? DsDecisionOptionTile.idleDarkFillColor
                            : colors.surface);

                  return ClipRRect(
                    borderRadius: BorderRadius.circular(
                      DsDecisionOptionTile.clipRadius,
                    ),
                    child: Stack(
                      children: [
                        if (activeGlow)
                          Positioned.fill(
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: progress,
                              child: ColoredBox(
                                color: colors.selectionInk.withAlpha(
                                  colors.isDark
                                      ? DsDecisionOptionTile
                                            .darkProgressFillAlphaByte
                                      : DsDecisionOptionTile
                                            .lightProgressFillAlphaByte,
                                ),
                              ),
                            ),
                          ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: fill,
                            borderRadius: BorderRadius.circular(
                              DsDecisionOptionTile.surfaceRadius,
                            ),
                            border: Border.all(color: borderColor),
                          ),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal:
                                  DsDecisionOptionTile.optionHorizontalInset,
                              vertical: widget.compactResolved
                                  ? DsDecisionOptionTile
                                        .compactResolvedVerticalInset
                                  : DsDecisionOptionTile.regularVerticalInset,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AnimatedContainer(
                                  duration: DsDecisionOptionTile.fillDuration,
                                  curve: _strongEaseOut,
                                  width: DsDecisionOptionTile.markerWidth,
                                  height: DsDecisionOptionTile.markerHeight,
                                  margin: DsDecisionOptionTile.markerMargin,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: widget.selected
                                        ? colors.selectionInk
                                        : colors.textMuted.withAlpha(
                                            DsDecisionOptionTile
                                                .unselectedMarkerAlphaByte,
                                          ),
                                  ),
                                  child: AnimatedSwitcher(
                                    duration: DsDecisionOptionTile
                                        .markerSwitchDuration,
                                    switchInCurve: _strongEaseOut,
                                    transitionBuilder: (child, animation) =>
                                        FadeTransition(
                                          opacity: animation,
                                          child: ScaleTransition(
                                            scale: Tween<double>(
                                              begin: reducedMotion ? 1.0 : 0.88,
                                              end: 1.0,
                                            ).animate(animation),
                                            child: child,
                                          ),
                                        ),
                                    child: widget.selected
                                        ? Icon(
                                            Icons.check_rounded,
                                            key: const ValueKey<String>(
                                              'selected-index-check',
                                            ),
                                            size: DsDecisionOptionTile
                                                .selectedCheckIconSize,
                                            color: colors.isDark
                                                ? colors.textOnPrimary
                                                : Colors.white,
                                          )
                                        : Text(
                                            '${widget.index}',
                                            key: ValueKey<int>(widget.index),
                                            style: TextStyle(
                                              fontSize: DsDecisionOptionTile
                                                  .unselectedMarkerFontSize,
                                              fontWeight: DsDecisionOptionTile
                                                  .unselectedMarkerFontWeight,
                                              color: dimmed
                                                  ? colors.textMuted
                                                  : colors.textSecondary,
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(
                                  width: DsDecisionOptionTile.contentGap,
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: DsDecisionOptionTile.spacing,
                                        runSpacing:
                                            DsDecisionOptionTile.runSpacing,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            widget.option.label,
                                            style: TextStyle(
                                              fontSize: DsDecisionOptionTile
                                                  .titleFontSize,
                                              fontWeight: DsDecisionOptionTile
                                                  .titleFontWeight,
                                              color: dimmed
                                                  ? colors.textMuted
                                                  : colors.text,
                                              height: DsDecisionOptionTile
                                                  .titleLineHeight,
                                            ),
                                          ),
                                          if (widget.option.recommended)
                                            Container(
                                              padding: DsDecisionOptionTile
                                                  .recommendationPadding,
                                              decoration: BoxDecoration(
                                                color: colors.selectionInk
                                                    .withAlpha(
                                                      DsDecisionOptionTile
                                                          .recommendationAlphaByte,
                                                    ),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      DsDecisionOptionTile
                                                          .recommendationRadius,
                                                    ),
                                              ),
                                              child: Text(
                                                widget.isChinese
                                                    ? '推荐'
                                                    : 'Recommended',
                                                style: TextStyle(
                                                  fontSize: DsDecisionOptionTile
                                                      .recommendationFontSize,
                                                  fontWeight: DsDecisionOptionTile
                                                      .recommendationFontWeight,
                                                  color: colors.selectionInk,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      if (subtitleParts.isNotEmpty) ...[
                                        const SizedBox(
                                          height:
                                              DsDecisionOptionTile.subtitleGap,
                                        ),
                                        Text(
                                          subtitleParts.join(' · '),
                                          style: TextStyle(
                                            fontSize: DsDecisionOptionTile
                                                .subtitleFontSize,
                                            color: dimmed
                                                ? colors.textMuted.withAlpha(
                                                    DsDecisionOptionTile
                                                        .dimmedSubtitleAlphaByte,
                                                  )
                                                : colors.textSecondary,
                                            height: DsDecisionOptionTile
                                                .subtitleLineHeight,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(
                                  width: DsDecisionOptionTile.holdRingGap,
                                ),
                                _CoolingOffHoldRing(
                                  key: Key(
                                    'prism-decision-hold-ring-${widget.taskId}-${widget.option.id}',
                                  ),
                                  progress: progress,
                                  holding: _isHolding,
                                  selected: widget.selected,
                                  resolved: widget.resolved,
                                  busy: widget.busy,
                                  hovered: _hovered && widget.enabled,
                                  coolingOff: widget.coolingOff,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Top-right circular confirmation indicator ("右上角圆环"):
/// - Idle: crisp `22x22` circle outline that brightens with a subtle center dot
///   on hover.
/// - Holding (cooling-off active): sweeps a pure 12-o'clock clockwise progress
///   ring (`0 -> 100%`) with zero numeric clutter.
/// - Confirmed (`selected == true`): morphs immediately on the exact completion
///   frame into a solid accent circle (`scale: 0.90 -> 1.0`, `180ms` strong
///   ease-out) while progressively drawing a crisp two-segment checkmark.
final class _CoolingOffHoldRing extends StatefulWidget {
  const _CoolingOffHoldRing({
    super.key,
    required this.progress,
    required this.holding,
    required this.selected,
    required this.resolved,
    required this.busy,
    required this.hovered,
    required this.coolingOff,
  });

  final double progress;
  final bool holding;
  final bool selected;
  final bool resolved;
  final bool busy;
  final bool hovered;
  final PrismDecisionCoolingOffPreference coolingOff;

  @override
  State<_CoolingOffHoldRing> createState() => _CoolingOffHoldRingState();
}

final class _CoolingOffHoldRingState extends State<_CoolingOffHoldRing>
    with SingleTickerProviderStateMixin {
  static const Duration _confirmMorphDuration = Duration(milliseconds: 180);
  static const Cubic _strongEaseOut = Cubic(0.23, 1.0, 0.32, 1.0);

  late final AnimationController _confirmController;

  @override
  void initState() {
    super.initState();
    _confirmController = AnimationController(
      vsync: this,
      duration: _confirmMorphDuration,
      value: widget.selected ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant _CoolingOffHoldRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.selected && widget.selected) {
      unawaited(_confirmController.forward(from: 0.0));
    } else if (oldWidget.selected && !widget.selected) {
      _confirmController.reset();
    }
  }

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    if (widget.resolved && !widget.selected) {
      return Container(
        width: DsCoolingOffHoldRing.resolvedUnselectedWidth,
        height: DsCoolingOffHoldRing.resolvedUnselectedHeight,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: colors.textMuted.withAlpha(
              DsCoolingOffHoldRing.resolvedUnselectedBorderAlphaByte,
            ),
            width: DsCoolingOffHoldRing.resolvedUnselectedBorderWidth,
          ),
        ),
      );
    }

    final checkColor = colors.isDark ? colors.textOnPrimary : Colors.white;

    return AnimatedBuilder(
      animation: _confirmController,
      builder: (context, _) {
        final rawConfirm = widget.selected
            ? (reducedMotion ? 1.0 : _confirmController.value.clamp(0.0, 1.0))
            : 0.0;
        final confirmT = _strongEaseOut.transform(rawConfirm);
        final scale = widget.selected && !reducedMotion
            ? 0.90 + (0.10 * confirmT)
            : 1.0;
        final ringProgress = widget.selected
            ? 1.0
            : widget.progress.clamp(0.0, 1.0);
        final fillAlpha = widget.selected
            ? (96 + (159 * confirmT).round()).clamp(0, 255)
            : (ringProgress > 0
                  ? (22 + (54 * ringProgress).round()).clamp(0, 88)
                  : 0);
        final checkDrawProgress = widget.selected
            ? _strongEaseOut.transform(
                ((rawConfirm - 0.08) / 0.92).clamp(0.0, 1.0),
              )
            : 0.0;
        final centerDotRadius = widget.selected
            ? 0.0
            : (ringProgress > 0
                  ? 2.0 + (1.2 * ringProgress)
                  : (widget.hovered ? 2.4 : 0.0));

        return Transform.scale(
          scale: scale,
          child: SizedBox(
            key: widget.selected
                ? ValueKey<String>(
                    'confirmed-ring-${widget.coolingOff.durationMs}',
                  )
                : null,
            width: DsCoolingOffHoldRing.progressWidth,
            height: DsCoolingOffHoldRing.progressHeight,
            child: CustomPaint(
              painter: _HoldRingPainter(
                progress: ringProgress,
                selected: widget.selected,
                checkProgress: checkDrawProgress,
                centerDotRadius: centerDotRadius,
                trackColor: widget.selected
                    ? colors.selectionInk
                    : (widget.hovered || widget.holding
                          ? colors.selectionInk.withAlpha(
                              DsCoolingOffHoldRing.hoverOrHoldTrackAlphaByte,
                            )
                          : colors.textMuted.withAlpha(
                              colors.isDark
                                  ? DsCoolingOffHoldRing.darkIdleTrackAlphaByte
                                  : DsCoolingOffHoldRing
                                        .lightIdleTrackAlphaByte,
                            )),
                activeColor: colors.selectionInk,
                fillColor: fillAlpha > 0
                    ? colors.selectionInk.withAlpha(fillAlpha)
                    : Colors.transparent,
                checkColor: checkColor,
              ),
            ),
          ),
        );
      },
    );
  }
}

final class _HoldRingPainter extends CustomPainter {
  const _HoldRingPainter({
    required this.progress,
    required this.selected,
    required this.checkProgress,
    required this.centerDotRadius,
    required this.trackColor,
    required this.activeColor,
    required this.fillColor,
    required this.checkColor,
  });

  final double progress;
  final bool selected;
  final double checkProgress;
  final double centerDotRadius;
  final Color trackColor;
  final Color activeColor;
  final Color fillColor;
  final Color checkColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 2.0;
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    if (fillColor.a > 0) {
      canvas.drawCircle(
        center,
        selected ? radius + (strokeWidth / 2) : radius,
        Paint()
          ..color = fillColor
          ..style = PaintingStyle.fill,
      );
    }

    if (!selected) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = trackColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );

      if (progress > 0) {
        final rect = Rect.fromCircle(center: center, radius: radius);
        canvas.drawArc(
          rect,
          -math.pi / 2,
          2 * math.pi * progress.clamp(0.0, 1.0),
          false,
          Paint()
            ..color = activeColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth + 0.3
            ..strokeCap = StrokeCap.round,
        );
      }

      if (centerDotRadius > 0) {
        canvas.drawCircle(
          center,
          centerDotRadius,
          Paint()
            ..color = activeColor.withAlpha(
              progress > 0
                  ? DsHoldRingPainter.progressAlphaByte
                  : DsHoldRingPainter.idleAlphaByte,
            )
            ..style = PaintingStyle.fill,
        );
      }
      return;
    }

    if (checkProgress <= 0) return;

    final p0 = Offset(size.width * 0.29, size.height * 0.52);
    final p1 = Offset(size.width * 0.44, size.height * 0.67);
    final p2 = Offset(size.width * 0.73, size.height * 0.36);
    final seg1 = (p1 - p0).distance;
    final seg2 = (p2 - p1).distance;
    final total = seg1 + seg2;
    final drawn = total * checkProgress.clamp(0.0, 1.0);

    final path = Path()..moveTo(p0.dx, p0.dy);
    if (drawn <= seg1) {
      final t = seg1 > 0 ? drawn / seg1 : 1.0;
      path.lineTo(p0.dx + ((p1.dx - p0.dx) * t), p0.dy + ((p1.dy - p0.dy) * t));
    } else {
      path.lineTo(p1.dx, p1.dy);
      final t = seg2 > 0 ? ((drawn - seg1) / seg2).clamp(0.0, 1.0) : 1.0;
      path.lineTo(p1.dx + ((p2.dx - p1.dx) * t), p1.dy + ((p2.dy - p1.dy) * t));
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = checkColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _HoldRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.selected != selected ||
      oldDelegate.checkProgress != checkProgress ||
      oldDelegate.centerDotRadius != centerDotRadius ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.checkColor != checkColor;
}
