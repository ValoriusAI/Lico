import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_content_spacing.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';

/// Interactive one-click HITL decision card (`Law 5`) rendered inline inside
/// a Prism dynamic room timeline.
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

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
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
    final interactive = !resolved && portLive && conversationId.isNotEmpty;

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
                for (final (index, option) in options.indexed) ...[
                  if (index > 0) const SizedBox(height: 8),
                  _DecisionOptionTile(
                    key: Key('prism-decision-option-$taskId-${option.id}'),
                    index: index + 1,
                    option: option,
                    isChinese: isZh,
                    selected: chosenId == option.id,
                    resolved: resolved,
                    busy: _submittingOptionId == option.id,
                    enabled: interactive && _submittingOptionId == null,
                    onTap: () => unawaited(
                      _selectOption(conversationId, taskId, option.id),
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
                        hintText: isZh
                            ? '补充备注（可选，填写后再点上方选项一并提交）'
                            : 'Optional note before clicking an option…',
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
    required this.index,
    required this.option,
    required this.isChinese,
    required this.selected,
    required this.resolved,
    required this.busy,
    required this.enabled,
    required this.onTap,
  });

  final int index;
  final _DecisionOptionItem option;
  final bool isChinese;
  final bool selected;
  final bool resolved;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_DecisionOptionTile> createState() => _DecisionOptionTileState();
}

final class _DecisionOptionTileState extends State<_DecisionOptionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.licoColors;
    final dimmed = widget.resolved && !widget.selected;
    final borderColor = widget.selected
        ? colors.selectionInk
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
        : (colors.isDark ? const Color(0x0FFFFFFF) : colors.surface);
    final subtitleParts = [
      if (widget.option.rationale.isNotEmpty) widget.option.rationale,
      if (widget.option.impact.isNotEmpty) widget.option.impact,
    ];

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: widget.enabled ? widget.onTap : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              widget.option.label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: dimmed ? colors.textMuted : colors.text,
                                height: 1.35,
                              ),
                            ),
                            if (widget.option.recommended)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.selectionInk.withAlpha(34),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  widget.isChinese ? '推荐' : 'Recommended',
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
                                  ? colors.textMuted.withAlpha(150)
                                  : colors.textSecondary,
                              height: 1.38,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (widget.busy)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else if (!widget.resolved)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: _hovered && widget.enabled
                            ? colors.selectionInk
                            : colors.textMuted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
