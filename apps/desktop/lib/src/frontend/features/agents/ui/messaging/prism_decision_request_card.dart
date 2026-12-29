import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    setState(() {
      _submittingOptionId = null;
      if (failure == null) {
        _optimisticChoiceId = optionId;
        _optimisticNote = note;
      } else {
        _failureCode = failure;
      }
    });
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
            color: colors.isDark ? const Color(0xCC171722) : colors.surface,
            borderRadius: BorderRadius.circular(LicoRadius.card),
            border: Border.all(
              color: resolved
                  ? (colors.isDark
                        ? const Color(0x26FFFFFF)
                        : colors.line.withAlpha(140))
                  : colors.selectionInk.withAlpha(colors.isDark ? 120 : 95),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: resolved
                            ? colors.textMuted.withAlpha(32)
                            : colors.selectionInk.withAlpha(36),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            resolved
                                ? Icons.check_circle_outline_rounded
                                : Icons.tune_rounded,
                            size: 13,
                            color: resolved
                                ? colors.textSecondary
                                : colors.selectionInk,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            resolved
                                ? (isZh ? '已确认决策' : 'Decision recorded')
                                : (isZh ? '需要你的决策' : 'Needs your decision'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: resolved
                                  ? colors.textSecondary
                                  : colors.selectionInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!resolved && coolingOff.enabled) ...[
                      const SizedBox(width: 8),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: _showHoldHint
                              ? colors.selectionInk.withAlpha(
                                  colors.isDark ? 56 : 36,
                                )
                              : colors.textMuted.withAlpha(22),
                          borderRadius: BorderRadius.circular(6),
                          border: _showHoldHint
                              ? Border.all(
                                  color: colors.selectionInk.withAlpha(150),
                                )
                              : null,
                        ),
                        child: Text(
                          isZh
                              ? '冷静期 · 长按 ${coolingOff.formattedSeconds} 秒确认'
                              : 'Cooling-off · Hold ${coolingOff.formattedSeconds}s',
                          key: Key('prism-decision-cooling-off-badge-$taskId'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: _showHoldHint
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: _showHoldHint
                                ? colors.selectionInk
                                : colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                    if (impactScope.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          impactScope,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    if (hiddenResolvedCount > 0) ...[
                      const SizedBox(width: 8),
                      InkWell(
                        key: Key('prism-decision-toggle-options-$taskId'),
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => setState(
                          () => _showAllResolvedOptions =
                              !_showAllResolvedOptions,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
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
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: colors.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                _showAllResolvedOptions
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: 15,
                                color: colors.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  question,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                    height: 1.42,
                  ),
                ),
                const SizedBox(height: 12),
                for (
                  var row = 0;
                  row < visibleIndexedOptions.length;
                  row++
                ) ...[
                  if (row > 0) const SizedBox(height: 8),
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
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 34,
                    child: TextField(
                      key: Key('prism-decision-note-$taskId'),
                      controller: _noteController,
                      enabled: _submittingOptionId == null,
                      style: TextStyle(fontSize: 12.5, color: colors.text),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: coolingOff.enabled
                            ? (isZh
                                  ? '补充备注（可选，填写后长按上方选项 ${coolingOff.formattedSeconds} 秒确认）'
                                  : 'Optional note before holding an option to confirm…')
                            : (isZh
                                  ? '补充备注（可选，填写后再点上方选项一并提交）'
                                  : 'Optional note before clicking an option…'),
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        filled: true,
                        fillColor: colors.isDark
                            ? const Color(0x14FFFFFF)
                            : colors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(
                            color: colors.line.withAlpha(100),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(
                            color: colors.line.withAlpha(90),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (resolved && chosenNote.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    isZh ? '备注：$chosenNote' : 'Note: $chosenNote',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
                if (_failureCode != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    strings.nativeApprovalNotDelivered(_failureCode!),
                    key: Key('prism-decision-error-$taskId'),
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.error,
                      height: 1.35,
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

  late final AnimationController _holdController =
      AnimationController(
          vsync: this,
          duration: widget.coolingOff.effectiveDuration,
        )
        ..addListener(_handleHoldProgress)
        ..addStatusListener(_handleHoldStatus);

  bool _hovered = false;
  int? _activePointer;
  DateTime? _holdStartedAt;

  bool get _isHolding => _activePointer != null;

  @override
  void didUpdateWidget(covariant _DecisionOptionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    _activePointer = null;
    _holdStartedAt = null;
    _holdController.stop();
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
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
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
          scale: _isHolding && widget.enabled ? 0.992 : 1.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: widget.enabled && !holdMode ? widget.onConfirm : null,
              child: AnimatedBuilder(
                animation: _holdController,
                builder: (context, _) {
                  final progress = _holdController.value.clamp(0.0, 1.0);
                  final activeGlow = progress > 0 && !widget.resolved;
                  final borderColor = widget.selected || activeGlow
                      ? colors.selectionInk.withAlpha(
                          widget.selected
                              ? 255
                              : (150 + (105 * progress).round()),
                        )
                      : (_hovered && widget.enabled)
                      ? colors.selectionInk.withAlpha(150)
                      : (colors.isDark
                            ? const Color(0x26FFFFFF)
                            : colors.line.withAlpha(130));
                  final fill = widget.selected
                      ? colors.selectionInk.withAlpha(colors.isDark ? 42 : 26)
                      : (_hovered && widget.enabled)
                      ? (colors.isDark
                            ? const Color(0x1FFFFFFF)
                            : colors.selectionInk.withAlpha(14))
                      : (colors.isDark
                            ? const Color(0x0FFFFFFF)
                            : colors.surface);

                  return ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Stack(
                      children: [
                        if (activeGlow)
                          Positioned.fill(
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: progress,
                              child: ColoredBox(
                                color: colors.selectionInk.withAlpha(
                                  colors.isDark ? 38 : 24,
                                ),
                              ),
                            ),
                          ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: fill,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: borderColor),
                          ),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: widget.compactResolved ? 8 : 10,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 20,
                                  height: 20,
                                  margin: const EdgeInsets.only(top: 1),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: widget.selected
                                        ? colors.selectionInk
                                        : colors.textMuted.withAlpha(28),
                                  ),
                                  child: widget.selected
                                      ? Icon(
                                          Icons.check_rounded,
                                          size: 13,
                                          color: colors.isDark
                                              ? colors.textOnPrimary
                                              : Colors.white,
                                        )
                                      : Text(
                                          '${widget.index}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: dimmed
                                                ? colors.textMuted
                                                : colors.textSecondary,
                                          ),
                                        ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            widget.option.label,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: dimmed
                                                  ? colors.textMuted
                                                  : colors.text,
                                              height: 1.35,
                                            ),
                                          ),
                                          if (widget.option.recommended)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 1.5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: colors.selectionInk
                                                    .withAlpha(34),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                widget.isChinese
                                                    ? '推荐'
                                                    : 'Recommended',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: colors.selectionInk,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      if (subtitleParts.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          subtitleParts.join(' · '),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: dimmed
                                                ? colors.textMuted.withAlpha(
                                                    150,
                                                  )
                                                : colors.textSecondary,
                                            height: 1.38,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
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
/// - Idle: crisp circle outline (`22×22`) that brightens on hover.
/// - Holding (cooling-off active): sweeps a 12-o'clock clockwise progress ring
///   with live remaining seconds until 100%.
/// - Busy: circular loading spinner.
/// - Confirmed: solid accent circle with checkmark.
final class _CoolingOffHoldRing extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    if (busy) {
      return const SizedBox(
        width: 22,
        height: 22,
        child: Padding(
          padding: EdgeInsets.all(2),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (selected) {
      return Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.selectionInk,
        ),
        child: Icon(
          Icons.check_rounded,
          size: 14,
          color: colors.isDark ? colors.textOnPrimary : Colors.white,
        ),
      );
    }
    if (resolved) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: colors.textMuted.withAlpha(70), width: 1.5),
        ),
      );
    }

    final remainingSec = coolingOff.enabled && progress > 0
        ? ((1.0 - progress) * coolingOff.durationMs / 1000.0).clamp(0.0, 99.0)
        : 0.0;

    return SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(
        painter: _HoldRingPainter(
          progress: progress,
          trackColor: hovered || holding
              ? colors.selectionInk.withAlpha(95)
              : colors.textMuted.withAlpha(colors.isDark ? 120 : 140),
          activeColor: colors.selectionInk,
          fillColor: progress > 0
              ? colors.selectionInk.withAlpha(
                  (24 + (46 * progress).round()).clamp(0, 90),
                )
              : Colors.transparent,
        ),
        child: Center(
          child: progress > 0.02 && coolingOff.enabled
              ? Text(
                  remainingSec >= 10
                      ? '${remainingSec.ceil()}'
                      : remainingSec.toStringAsFixed(1),
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    color: colors.selectionInk,
                    height: 1,
                  ),
                )
              : AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: hovered ? 6 : 0,
                  height: hovered ? 6 : 0,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.selectionInk.withAlpha(hovered ? 180 : 0),
                  ),
                ),
        ),
      ),
    );
  }
}

final class _HoldRingPainter extends CustomPainter {
  const _HoldRingPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
    required this.fillColor,
  });

  final double progress;
  final Color trackColor;
  final Color activeColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 2.0;
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    if (fillColor.a > 0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = fillColor
          ..style = PaintingStyle.fill,
      );
    }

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
  }

  @override
  bool shouldRepaint(covariant _HoldRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.fillColor != fillColor;
}
