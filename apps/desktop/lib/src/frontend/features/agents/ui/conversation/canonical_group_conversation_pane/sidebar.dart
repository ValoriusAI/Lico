import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/continuous_assistant/continuous_assistant.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/continuous_stroke.dart';
import 'package:licoup/src/frontend/shared/ui/conversation_visual_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/lico_radius.dart';
import 'package:licoup/src/frontend/shared/ui/lico_list_typography.dart';
import 'package:licoup/src/frontend/shared/ui/lico_selection_highlight.dart';
import 'package:licoup/src/frontend/shared/ui/lico_section_header.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

import 'projection.dart';

class CanonicalGroupConversationSidebar extends StatelessWidget {
  const CanonicalGroupConversationSidebar({
    super.key,
    required this.conversations,
    required this.selectedConversationId,
    required this.onSelect,
    required this.onCreate,
    this.activeGroupSeats = 0,
    this.highlightedChildConversationId = '',
    this.targets = const <TargetCandidate>[],
  });

  final List<ClientConversationSummary> conversations;
  final String selectedConversationId;
  final ValueChanged<String> onSelect;
  final VoidCallback onCreate;
  final int activeGroupSeats;
  final String highlightedChildConversationId;
  final List<TargetCandidate> targets;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    return CustomPaint(
      painter: ContinuousEdgeHairlinePainter(
        color: colors.line,
        edge: AxisDirection.down,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: DsCanonicalGroupConversationSidebar.headerHeight,
            child: Padding(
              padding: DsCanonicalGroupConversationSidebar.headerPadding,
              child: Row(
                children: [
                  Icon(
                    Icons.push_pin_rounded,
                    size: DsCanonicalGroupConversationSidebar.pinIconSize,
                    color: colors.textMuted,
                  ),
                  const SizedBox(
                    width: DsCanonicalGroupConversationSidebar.titleGap,
                  ),
                  Expanded(
                    child: Text(
                      strings.groupConversation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize:
                            DsCanonicalGroupConversationSidebar.headingFontSize,
                        fontWeight: DsCanonicalGroupConversationSidebar
                            .headingFontWeight,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('canonical-group-sidebar-create'),
                    tooltip: strings.newGroupConversation,
                    onPressed: onCreate,
                    icon: const Icon(
                      Icons.add_rounded,
                      size: DsCanonicalGroupConversationSidebar.addIconSize,
                    ),
                    color: colors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          for (final conversation in conversations.take(3)) ...[
            _CanonicalGroupSidebarRow(
              conversation: conversation,
              activeSeats: conversation.id == selectedConversationId
                  ? activeGroupSeats
                  : 0,
              selected: conversation.id == selectedConversationId,
              targets: targets,
              onTap: () => onSelect(conversation.id),
            ),
            for (final child in conversation.children)
              Padding(
                padding: DsCanonicalGroupConversationSidebar.entryPadding,
                child: ContinuousAssistantChildEntry(
                  task: _childTaskView(conversation.id, child),
                  highlighted: highlightedChildConversationId == child.id,
                  onOpenChild: (_) => onSelect(child.id),
                ),
              ),
          ],
          CanonicalArchivedContinuityChildren(
            children: [
              for (final conversation in conversations.take(3))
                ...conversation.archivedChildren,
            ],
            highlightedChildConversationId: highlightedChildConversationId,
            onSelect: onSelect,
          ),
          if (conversations.isEmpty)
            Padding(
              padding: DsCanonicalGroupConversationSidebar.emptyPadding,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  strings.noGroupConversationsYet,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: DsCanonicalGroupConversationSidebar.emptyFontSize,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Collapsed footer for Continuity children that were archived by
/// `conversation.clear`. Hidden until the header is opened; a selected
/// child forces the section open so the current row stays visible.
class CanonicalArchivedContinuityChildren extends StatefulWidget {
  const CanonicalArchivedContinuityChildren({
    super.key,
    required this.children,
    required this.onSelect,
    this.highlightedChildConversationId = '',
    this.toggleKey = const Key('canonical-archived-continuity-toggle'),
  });

  final List<ClientConversationSummary> children;
  final ValueChanged<String> onSelect;
  final String highlightedChildConversationId;
  final Key toggleKey;

  @override
  State<CanonicalArchivedContinuityChildren> createState() =>
      _CanonicalArchivedContinuityChildrenState();
}

class _CanonicalArchivedContinuityChildrenState
    extends State<CanonicalArchivedContinuityChildren> {
  bool _expanded = false;

  bool get _containsHighlighted => widget.children.any(
    (child) => child.id == widget.highlightedChildConversationId,
  );

  @override
  void initState() {
    super.initState();
    _expanded = _containsHighlighted;
  }

  @override
  void didUpdateWidget(
    covariant CanonicalArchivedContinuityChildren oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);
    if (_containsHighlighted && !_expanded) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.children.isEmpty) return const SizedBox.shrink();
    final strings = LicoStrings.of(context);
    final visible = _expanded || _containsHighlighted;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LicoGroupHeader(
          label: strings.archivedContinuityChildren,
          count: widget.children.length,
          expanded: visible,
          onToggle: () => setState(() => _expanded = !_expanded),
          toggleKey: widget.toggleKey,
          padding: DsCanonicalArchivedContinuityChildren.togglePadding,
        ),
        if (visible)
          for (final child in widget.children)
            Padding(
              padding: DsCanonicalArchivedContinuityChildren.entryPadding,
              child: ContinuousAssistantChildEntry(
                task: _childTaskView(child.parentConversationId ?? '', child),
                highlighted: widget.highlightedChildConversationId == child.id,
                onOpenChild: (_) => widget.onSelect(child.id),
              ),
            ),
      ],
    );
  }
}

ContinuousAssistantTaskView _childTaskView(
  String parentId,
  ClientConversationSummary child,
) {
  return continuousAssistantTaskFromCardMetadata(
    metadata: <String, dynamic>{
      'goalId': child.taskGoalId ?? child.id,
      'childConversationId': child.id,
    },
    parentConversationId: parentId,
    eventId: child.id,
    sequence: child.eventCount,
  )!;
}

class _CanonicalGroupSidebarRow extends StatelessWidget {
  const _CanonicalGroupSidebarRow({
    required this.conversation,
    required this.activeSeats,
    required this.selected,
    required this.onTap,
    this.targets = const <TargetCandidate>[],
  });

  final ClientConversationSummary conversation;
  final int activeSeats;
  final bool selected;
  final VoidCallback onTap;
  final List<TargetCandidate> targets;

  @override
  Widget build(BuildContext context) {
    final strings = LicoStrings.of(context);
    final colors = context.licoColors;
    final ramp = LicoListTypeRamp.of(context);
    final count = resolveCanonicalGroupSummaryMemberCount(
      conversation,
      targets,
    );
    final title = conversation.title.trim().isEmpty
        ? strings.groupConversation
        : conversation.title.trim();
    final selectedInk = selected
        ? LicoSelectionLight.contentInk(context)
        : null;
    return Padding(
      padding: DsCanonicalGroupSidebarRow.outerPadding,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(LicoRadius.floating),
          hoverColor: LicoSelectionLight.hoverFill(context),
          child: LicoSelectionLight(
            selected: selected,
            radius: LicoRadius.floating,
            child: Container(
              height: DsCanonicalGroupSidebarRow.height,
              padding: DsCanonicalGroupSidebarRow.contentPadding,
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(LicoRadius.floating),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.groups_2_rounded,
                    size: DsCanonicalGroupSidebarRow.groupIconSize,
                    color:
                        selectedInk ??
                        ConversationVisualTokens.groupIdentityMark(colors),
                  ),
                  const SizedBox(width: DsCanonicalGroupSidebarRow.identityGap),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: selectedInk != null
                              ? ramp.childTitleSelected
                              : ramp.childTitle.copyWith(color: colors.text),
                        ),
                        Text(
                          activeSeats > 0
                              ? strings.dynamicRoomActiveStage(activeSeats)
                              : count > 2
                              ? strings.groupConversationMemberCount(count)
                              : strings.dynamicRoomSidebarSubtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: selectedInk != null
                              ? ramp.childMetaSelected
                              : ramp.childMeta.copyWith(
                                  color: LicoSelectionLight.supportingInk(
                                    colors,
                                    selected: selected,
                                  ),
                                ),
                        ),
                      ],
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
