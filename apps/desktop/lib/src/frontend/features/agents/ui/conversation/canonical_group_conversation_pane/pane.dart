import 'dart:async';

import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation_execution_binding_viewer.dart';

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/contracts/persistent_turn_diagnostic.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/continuous_assistant/continuous_assistant.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/header.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/members_panel.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/projection.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/reveal.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/roster.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/strategy.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/support.dart';
import 'package:licoup/src/frontend/features/agents/ui/acativa_dialog.dart';
import 'package:licoup/src/frontend/features/agents/ui/acativa_renderer_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/assistant_configuration_dialog.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_display_names.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_pane.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_participant_runtime_profile.dart';
import 'package:licoup/src/frontend/features/agents/ui/history_session_models.dart';
import 'package:licoup/src/frontend/layout/layout_agents_strategy.dart';
import 'package:licoup/src/frontend/layout/layout_destination_presentation.dart';
import 'package:licoup/src/frontend/shared/mascot/self_mascot_identity.dart';
import 'package:licoup/src/frontend/shared/platform/client_platform.dart';
import 'package:licoup/src/frontend/shared/ui/lico_icon_button.dart';
import 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/panel_frame.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/presentation/agents/agents_binding.dart';
import 'package:licoup/src/presentation/agents/agents_intent.dart';
import 'package:licoup/src/presentation/conversation/conversation_binding.dart';
import 'package:licoup/src/presentation/conversation/conversation_intent.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';
import 'package:licoup/src/presentation/presentation_semantics.dart';
import 'package:presentation_flutter/presentation_flutter.dart';

import 'dynamic_room_workcard.dart';
import 'prism_approvals.dart';
import 'prism_parallel_overview_pane.dart';
import 'room_blackboard.dart';
import 'thread_widgets.dart';

import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_conversation_header_bar.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_message_decorations.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';

/// Canonical Conversation renderer. Durable Events and Parts stay distinct
/// from native catalog sessions; the live Membership turns only contribute
/// their transient messages to the shared visual timeline.
class CanonicalGroupConversationPane extends StatefulWidget {
  const CanonicalGroupConversationPane({
    super.key,
    required this.conversation,
    required this.agents,
    required this.canonical,
    required this.turns,
    required this.composer,
    required this.attachments,
    this.approvals,
    this.onOpenMemberHistory,
    this.onOpenSettings,
    this.onOpenAcativa,
    this.onPickComposerImages,
    this.onClearComposerImages,
    this.framed = true,
  });

  final ConversationBinding conversation;
  final AgentsBinding agents;
  final CanonicalConversationProjection canonical;
  final PersistentTurnProjection turns;
  final ComposerProjection composer;
  final ConversationAttachmentsProjection attachments;

  /// Requests that wait for the user, docked above the composer.
  final Widget? approvals;

  /// Opens the member's in-group conversation history anchored at the tap
  /// position; the workspace owns the member-session view it selects into.
  final void Function(TargetCandidate target, Offset globalPosition)?
  onOpenMemberHistory;

  /// Opens the settings destination from the member self profile card.
  final VoidCallback? onOpenSettings;
  final Future<void> Function(String? revision)? onOpenAcativa;
  final VoidCallback? onPickComposerImages;
  final VoidCallback? onClearComposerImages;
  final bool framed;

  @override
  State<CanonicalGroupConversationPane> createState() =>
      _CanonicalGroupConversationPaneState();
}

class _CanonicalGroupConversationPaneState
    extends State<CanonicalGroupConversationPane> {
  /// The user's last explicit choice; the panel starts collapsed until the
  /// header toggle or the panel's own collapse affordance changes it.
  bool _rosterVisible = false;
  bool _overviewVisible = false;
  bool _hideWorkcards = false;
  String? _focusedOverviewRunId;
  int _overviewFocusRevision = 0;
  final Set<String> _expandedThreadRootIds = <String>{};
  CanonicalGroupMessageRef? _replyTarget;
  String? _highlightedMessageEventId;
  Timer? _highlightClearTimer;
  final Map<String, GlobalKey> _messageAnchorKeys = <String, GlobalKey>{};
  int _threadDecorationRevision = 0;
  int _composerFocusRevision = 0;
  Map<String, String> _cachedSessionEventIdsByMessageId = const {};

  /// The self avatar identity is shared session state — see
  /// [selfMascotIdentity]; the pane only writes the picker's choice back to
  /// it so every surface stays on the same face.

  /// Members side-panel width, adjusted by dragging its left edge.
  double _membersPanelWidth = canonicalGroupMembersPanelExtent;
  static const double _membersPanelMinWidth =
      DsCanonicalGroupConversationPaneState.membersPanelMinWidth;
  static const double _membersPanelMaxWidth =
      DsCanonicalGroupConversationPaneState.membersPanelMaxWidth;
  double _overviewPanelWidth = DsPane.overviewPanelWidth;
  static const double _overviewPanelMinWidth =
      DsCanonicalGroupConversationPaneState.overviewPanelMinWidth;
  static const double _overviewPanelMaxWidth =
      DsCanonicalGroupConversationPaneState.overviewPanelMaxWidth;
  double? _topChromeExtent;
  double _composerExtent =
      MessagingDesktopMetrics.conversationComposerOverlayExtent;
  final _messageScrollController = ReadingPositionScrollController();
  final Map<String, bool> _assistantActiveByConversation = <String, bool>{};
  List<RoomSpecialist> _roster = const [];
  bool _rosterLoading = false;
  int _rosterGeneration = 0;
  AgentConversationSession? _cachedSession;
  ClientConversation? _cachedSessionConversation;
  List<ClientConversationEvent>? _cachedSessionEvents;
  String _cachedSessionLocale = '';
  Set<String> _cachedSessionTurnHandles = const <String>{};
  List<AgentConversationMessage>? _cachedLiveMessages;
  List<List<AgentConversationMessage>>? _cachedLiveParts;

  @override
  void initState() {
    super.initState();
    _scheduleSurfaceRefresh(attach: true);
  }

  void _scheduleSurfaceRefresh({bool attach = false}) {
    final conversation = widget.conversation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(conversation, widget.conversation)) return;
      if (attach) {
        conversation.intents.send(
          const SetCanonicalConversationSurfaceAttached(true),
        );
      }
      // Refresh publishes projections, so it must follow the mounting frame.
      conversation.intents.send(const RefreshCanonicalAssistantProfile());
      widget.agents.intents.send(const ReadAcativaAssistantProfile());
      final conv = widget.canonical.conversation;
      if (conv != null) {
        final targetsByAgent = <String, TargetCandidate>{
          for (final t in widget.agents.projection.current.targetDetails)
            t.target: t,
        };
        final uncachedAgents = <String>{
          for (final m in conv.activeAgentMemberships)
            if (m.principal.agentId.trim().isNotEmpty &&
                !(targetsByAgent[m.principal.agentId.trim()]
                        ?.hasSelectedAgentModelCatalog ??
                    false))
              m.principal.agentId.trim(),
        };
        if (uncachedAgents.isNotEmpty) {
          widget.agents.intents.send(
            RefreshAcativaModelCatalogs(agentIds: uncachedAgents),
          );
        }
      }
    });
  }

  @override
  void didUpdateWidget(covariant CanonicalGroupConversationPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.canonical.conversationId != widget.canonical.conversationId) {
      _overviewVisible = false;
      _focusedOverviewRunId = null;
      _expandedThreadRootIds.clear();
      _replyTarget = null;
      _highlightedMessageEventId = null;
      _highlightClearTimer?.cancel();
      _highlightClearTimer = null;
      _messageAnchorKeys.clear();
      _threadDecorationRevision += 1;
      _composerFocusRevision = 0;
      _rosterGeneration++;
      _rosterLoading = false;
      _roster = const [];
    }
    if (!identical(oldWidget.conversation, widget.conversation)) {
      oldWidget.conversation.intents.send(
        const SetCanonicalConversationSurfaceAttached(false),
      );
      _scheduleSurfaceRefresh(attach: true);
    } else if (oldWidget.canonical.conversation?.assistantMembershipId !=
        widget.canonical.conversation?.assistantMembershipId) {
      _scheduleSurfaceRefresh();
    }
  }

  @override
  void dispose() {
    _highlightClearTimer?.cancel();
    _highlightClearTimer = null;
    widget.conversation.intents.send(
      const SetCanonicalConversationSurfaceAttached(false),
    );
    _messageScrollController.dispose();
    super.dispose();
  }

  bool _assistantActive(ClientConversation conversation) =>
      _assistantActiveByConversation[conversation.id] ??
      conversation.assistantMembership != null;

  void _toggleAssistant(ClientConversation conversation) {
    final nextActive = !_assistantActive(conversation);
    setState(() {
      _assistantActiveByConversation[conversation.id] = nextActive;
    });
  }

  String _mentionLabel(
    ClientConversationMembership membership,
    TargetCandidate target,
  ) => canonicalGroupMentionLabel(membership, target);

  String _assistantCapsuleLabel(
    ClientConversationMembership membership,
    TargetCandidate target,
  ) => canonicalGroupAssistantCapsuleLabel(membership, target);

  TargetCandidate? _assistantTarget(
    ClientConversation conversation,
    List<TargetCandidate> targets,
  ) {
    final agentId =
        conversation.assistantMembership?.principal.agentId.trim() ?? '';
    if (agentId.isEmpty) return null;
    for (final target in targets) {
      if (target.target == agentId) return target;
    }
    return null;
  }

  String _assistantModelLabel(
    CanonicalConversationProjection canonical,
    TargetCandidate? assistantTarget,
    LicoStrings strings,
  ) {
    final pretty = prettyPrintPersistedModelAndEffort(
      target: assistantTarget,
      rawModel: canonical.assistantModel,
      rawEffort: canonical.assistantReasoningEffort,
      formatEffort: strings.reasoningEffortOptionLabel,
    );
    return pretty.modelLabel;
  }

  String _assistantEffortLabel(
    CanonicalConversationProjection canonical,
    TargetCandidate? assistantTarget,
    LicoStrings strings,
  ) {
    final pretty = prettyPrintPersistedModelAndEffort(
      target: assistantTarget,
      rawModel: canonical.assistantModel,
      rawEffort: canonical.assistantReasoningEffort,
      formatEffort: strings.reasoningEffortOptionLabel,
    );
    return pretty.effortLabel;
  }

  /// Localized permission-mode label for the readout; empty unless the stored
  /// mode is one the assistant's agent can still execute.
  String _assistantPermissionLabel(
    CanonicalConversationProjection canonical,
    TargetCandidate? assistantTarget,
    LicoStrings strings,
  ) {
    final mode = canonical.assistantPermissionMode.trim();
    if (mode.isEmpty) return '';
    final modes = assistantTarget?.conversationPermissionModes ?? const [];
    if (!modes.contains(mode)) return '';
    return strings.permissionModeOptionLabel(mode, mode);
  }

  Map<String, AgentParticipantRuntimeProfile> get _runtimeProfiles {
    final map = <String, AgentParticipantRuntimeProfile>{
      for (final profile in widget.canonical.participantRuntimeProfiles)
        profile.agentId: AgentParticipantRuntimeProfile(
          model: profile.model,
          reasoningEffort: profile.reasoningEffort,
        ),
    };
    final assistantAgentId =
        widget.canonical.conversation?.assistantMembership?.principal.agentId
            .trim() ??
        '';
    final assistantModel = widget.canonical.assistantModel.trim();
    final assistantEffort = widget.canonical.assistantReasoningEffort.trim();
    if (assistantAgentId.isNotEmpty &&
        (assistantModel.isNotEmpty || assistantEffort.isNotEmpty)) {
      map[assistantAgentId] = AgentParticipantRuntimeProfile(
        model: assistantModel,
        reasoningEffort: assistantEffort,
      );
    }
    return map;
  }

  GroupAssistantStatusLight _assistantStatus(
    ClientConversation conversation, {
    bool liveSeatActive = false,
    bool liveSeatWaiting = false,
  }) => canonicalGroupAssistantStatus(
    conversation: conversation,
    assistantActive: _assistantActive(conversation),
    canonical: widget.canonical,
    turns: widget.turns,
    liveSeatActive: liveSeatActive,
    liveSeatWaiting: liveSeatWaiting,
  );

  List<AgentConversationMessage> get _timelineMessages {
    final history = widget.canonical.dynamicRoomHistory;
    final parts = <List<AgentConversationMessage>>[
      for (final membership in widget.turns.memberships)
        if (!history.hidesLiveBubble(
          membership.membershipId,
          membership.turnHandle,
        ))
          canonicalGroupLiveTurnMessages(membership.messages),
    ];
    final cachedParts = _cachedLiveParts;
    final cachedMessages = _cachedLiveMessages;
    var unchanged =
        cachedParts != null &&
        cachedMessages != null &&
        cachedParts.length == parts.length;
    if (unchanged) {
      for (var index = 0; index < parts.length; index += 1) {
        if (identical(cachedParts[index], parts[index])) continue;
        unchanged = false;
        break;
      }
    }
    final live = unchanged
        ? cachedMessages!
        : List<AgentConversationMessage>.unmodifiable([
            for (final part in parts) ...part,
          ]);
    if (!unchanged) {
      _cachedLiveParts = List<List<AgentConversationMessage>>.unmodifiable(
        parts,
      );
      _cachedLiveMessages = live;
    }
    if (widget.attachments.attachments.isEmpty) return live;
    final identity = 'draft:${widget.canonical.conversationId}:attachments';
    return List<AgentConversationMessage>.unmodifiable([
      ...live,
      AgentConversationMessage(
        id: identity,
        role: 'user',
        text: widget.composer.draft,
        createdAt: DateTime.now().toUtc().toIso8601String(),
        stableIdentity: identity,
        images: [
          for (final attachment in widget.attachments.attachments)
            AgentConversationImageAttachment(
              mediaType: attachment.mediaKind,
              dataBase64: attachment.dataBase64,
              name: attachment.displayName,
            ),
        ],
      ),
    ]);
  }

  bool get _turnActive =>
      widget.canonical.dispatchPending ||
      widget.turns.memberships.any(
        (turn) =>
            turn.phase == PersistentTurnPhase.running ||
            turn.phase == PersistentTurnPhase.waiting,
      );

  Future<void> _openAcativa(String? revision) async {
    final override = widget.onOpenAcativa;
    if (override != null) {
      await override(revision);
    } else {
      await showAcativaDialog(
        context,
        conversation: widget.conversation,
        agents: widget.agents,
        initialRevision: revision ?? '',
      );
    }
  }

  Future<void> _openAssistantConfiguration() async {
    await showAssistantConfigurationDialog(
      context,
      conversation: widget.conversation,
      agents: widget.agents,
    );
    if (!mounted) return;
    widget.conversation.intents.send(const RefreshCanonicalAssistantProfile());
  }

  void _archiveAndReopen() {
    if (_turnActive || widget.canonical.sending) {
      widget.conversation.intents.send(
        SurfaceConversationFailure(
          stage: 'canonical-archive',
          reasonCode: 'conversation_clear_blocked',
          conversationId: widget.canonical.conversationId,
        ),
      );
      return;
    }
    unawaited(_confirmAndArchive());
  }

  Future<void> _confirmAndArchive() async {
    final conversation = widget.canonical.conversation;
    if (conversation == null) return;
    final strings = LicoStrings.of(context);
    final title = conversation.title.trim().isEmpty
        ? strings.groupConversation
        : conversation.title.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final dialogStrings = LicoStrings.of(dialogContext);
        final isReservedDefaultGroup =
            conversation.id == ClientConversation.defaultLocalAgentGroupId;
        return AlertDialog(
          title: Text(dialogStrings.archiveGroupConversationTitle),
          content: Text(
            isReservedDefaultGroup
                ? dialogStrings.archiveDefaultGroupConversationMessage(title)
                : dialogStrings.archiveGroupConversationMessage(title),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(dialogStrings.cancel),
            ),
            FilledButton(
              key: const Key('canonical-group-archive-confirm'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(dialogStrings.archive),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      widget.conversation.intents.send(const ArchiveAndReopenConversation());
    }
  }

  Future<void> _loadMentionRoster() async {
    if (_rosterLoading) return;
    final generation = ++_rosterGeneration;
    final id = widget.canonical.conversationId;
    final local = widget.agents.projection.current.targetDetails
        .where(
          (target) =>
              target.visibleInClient &&
              target.location == 'local' &&
              target.isConversationAgent,
        )
        .map((target) => target.target)
        .toSet();
    if (local.isNotEmpty) {
      widget.agents.intents.send(RefreshAcativaModelCatalogs(agentIds: local));
    }
    setState(() => _rosterLoading = true);
    final result = Completer<List<RoomSpecialist>>();
    widget.conversation.intents.send(
      LoadRoomRoster(id, result, refreshModels: local.isEmpty),
    );
    try {
      final roster = await result.future;
      if (!mounted || generation != _rosterGeneration) return;
      _roster = roster;
      final missing = roster
          .map((agent) => agent.agentId)
          .where((agent) => !local.contains(agent))
          .toList();
      if (local.isNotEmpty && missing.isNotEmpty) {
        widget.agents.intents.send(
          RefreshAcativaModelCatalogs(agentIds: missing),
        );
      }
    } on Object {
      // Discovery and existing memberships remain usable on older hosts.
    } finally {
      if (mounted && generation == _rosterGeneration) {
        setState(() => _rosterLoading = false);
      }
    }
  }

  void _updateDraft(String text, [RoomMention? mention]) {
    widget.conversation.intents.send(
      UpdateConversationDraft(
        widget.composer.conversationId,
        text,
        mention: mention,
      ),
    );
  }

  Future<bool?> _sendComposerMessage(
    ClientConversation conversation,
    String text, {
    ConversationDeliveryMode deliveryMode = ConversationDeliveryMode.auto,
  }) async {
    if (widget.attachments.attachments.isNotEmpty &&
        !widget.attachments.acceptsImages) {
      widget.conversation.intents.send(
        SurfaceConversationFailure(
          stage: 'send',
          reasonCode: 'attachment_transport_unsupported',
          conversationId: widget.canonical.conversationId,
        ),
      );
      return false;
    }
    final assistant = conversation.assistantMembership;
    final assistantActive = _assistantActive(conversation);
    // Native dispatch resolves explicit mentions from the posted event.
    // Roster membership alone never addresses a subsequent plain turn.
    final explicitMention = RegExp(r'(?:^|\s)@\S').hasMatch(text);
    // An immediate Enter can precede the next frame's composer projection.
    final composer = widget.conversation.composer.current;
    if (composer.conversationId != widget.composer.conversationId) return false;
    final replyTarget = _replyTarget;
    final threadRootEventId = replyTarget == null
        ? ''
        : replyTarget.resolvedThreadRootId;
    final replyToEventId = replyTarget?.eventId ?? '';
    widget.conversation.intents.send(
      PostConversationMessage(
        conversationId: widget.composer.conversationId,
        content: text,
        mentions: composer.mentions.where((item) => item.matchesDraft(text)),
        addressedMembershipIds: [
          if (!conversation.group)
            for (final member in conversation.activeAgentMemberships) member.id
          else if (!explicitMention && assistantActive && assistant != null)
            assistant.id,
        ],
        dispatchCanonical: true,
        suppressAssistant: !assistantActive,
        deliveryMode: deliveryMode,
        threadRootEventId: threadRootEventId,
        replyToEventId: replyToEventId,
      ),
    );
    if (replyTarget != null) {
      setState(() {
        _replyTarget = null;
        if (threadRootEventId.isNotEmpty) {
          _expandedThreadRootIds.add(threadRootEventId);
        }
        _threadDecorationRevision += 1;
      });
    }
    return null;
  }

  Future<void> _cancelVisibleTurn() async {
    final cancellable = widget.turns.memberships
        .where((membership) => membership.cancelEnabled)
        .toList(growable: false);
    if (cancellable.isEmpty) return;
    for (final membership in cancellable) {
      widget.conversation.intents.send(
        InterruptConversationTurn(
          widget.canonical.conversationId,
          membership.membershipId,
        ),
      );
    }
  }

  void _mentionAgent(ClientConversation conversation, TargetCandidate target) {
    final membership = canonicalGroupAgentMembership(conversation, target);
    final label = membership == null
        ? agentConversationTargetDisplayName(target)
        : _mentionLabel(membership, target);
    final separator =
        widget.composer.draft.isEmpty ||
            RegExp(r'\s$').hasMatch(widget.composer.draft)
        ? ''
        : ' ';
    _updateDraft(
      '${widget.composer.draft}$separator@$label ',
      RoomMention(agentId: target.target, displayName: label),
    );
  }

  void _continueConversationScroll(double overscroll) {
    if (!_messageScrollController.hasClients || overscroll == 0) return;
    final position = _messageScrollController.position;
    _messageScrollController.jumpTo(
      (position.pixels - overscroll).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  void _focusRunInPrismRoom(String runId) {
    final trimmed = runId.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _rosterVisible = false;
      _overviewVisible = true;
      _focusedOverviewRunId = trimmed;
      _overviewFocusRevision += 1;
    });
  }

  GlobalKey _messageAnchorKeyFor(String eventId) =>
      _messageAnchorKeys.putIfAbsent(
        eventId,
        () => GlobalKey(debugLabel: 'group-message:$eventId'),
      );

  void _toggleThreadExpanded(String rootEventId) {
    final trimmed = rootEventId.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      if (!_expandedThreadRootIds.remove(trimmed)) {
        _expandedThreadRootIds.add(trimmed);
      }
      _threadDecorationRevision += 1;
    });
  }

  void _selectReplyTarget(CanonicalGroupMessageRef target) {
    setState(() {
      _replyTarget = target;
    });
  }

  void _followUpPrismRun(
    ClientConversation conversation,
    PrismLiveRun run,
    CanonicalGroupThreadsProjection threadsProjection,
    List<TargetCandidate> allTargets,
    List<TargetCandidate> rosterTargets,
  ) {
    final runId = run.runId.trim();
    final runAgentId = run.agentId.trim();
    final runRootId = run.threadRootEventId.trim();
    final runBrand = canonicalAgentBrandKey(runAgentId);

    CanonicalGroupThreadReply? matchedReply;
    bool agentMatches(String candidate) {
      final id = candidate.trim();
      if (id.isEmpty || runAgentId.isEmpty) return false;
      if (id == runAgentId) return true;
      return runBrand != null && canonicalAgentBrandKey(id) == runBrand;
    }

    for (final thread in threadsProjection.threadsByRootId.values) {
      for (final reply in thread.replies.reversed) {
        if (reply.authorIsUser) continue;
        final exactRun =
            runId.isNotEmpty &&
            (reply.correlationId.trim() == runId ||
                reply.explicitRunId.trim() == runId);
        if (exactRun) {
          matchedReply = reply;
          break;
        }
        if (matchedReply == null &&
            runRootId.isNotEmpty &&
            reply.threadRootEventId.trim() == runRootId &&
            agentMatches(reply.authorAgentId)) {
          matchedReply = reply;
        }
      }
      if (matchedReply != null &&
          runId.isNotEmpty &&
          (matchedReply.correlationId.trim() == runId ||
              matchedReply.explicitRunId.trim() == runId)) {
        break;
      }
    }

    if (matchedReply != null) {
      setState(() {
        _replyTarget = matchedReply!.toMessageRef();
        _expandedThreadRootIds.add(matchedReply.threadRootEventId);
        _threadDecorationRevision += 1;
        _composerFocusRevision += 1;
      });
      return;
    }

    final resolvedTarget =
        canonicalGroupParticipantTarget(rosterTargets, runAgentId) ??
        canonicalGroupParticipantTarget(allTargets, runAgentId) ??
        (runAgentId.isNotEmpty
            ? TargetCandidate.synthesizedHistory(runAgentId)
            : null);
    if (resolvedTarget != null) {
      _mentionAgent(conversation, resolvedTarget);
    }
    setState(() {
      _composerFocusRevision += 1;
    });
  }

  String _resolveTargetedComposerAgentId(
    ClientConversation conversation,
    Map<String, String> mentionLabels,
  ) {
    final draft = widget.composer.draft;
    if (draft.trim().isNotEmpty) {
      for (final mention in widget.composer.mentions) {
        if (mention.agentId.trim().isNotEmpty && mention.matchesDraft(draft)) {
          return mention.agentId.trim();
        }
      }
      for (final entry in mentionLabels.entries) {
        final displayName = entry.value.trim();
        if (displayName.isEmpty) continue;
        if (RoomMention(
          agentId: entry.key,
          displayName: displayName,
        ).matchesDraft(draft)) {
          return entry.key.trim();
        }
      }
      for (final membership in conversation.activeAgentMemberships) {
        final agentId = membership.principal.agentId.trim();
        final displayName = membership.principal.displayName.trim();
        if (agentId.isEmpty) continue;
        final label = displayName.isNotEmpty ? displayName : agentId;
        if (RoomMention(
          agentId: agentId,
          displayName: label,
        ).matchesDraft(draft)) {
          return agentId;
        }
      }
    }
    final replyTarget = _replyTarget;
    if (replyTarget != null &&
        !replyTarget.authorIsUser &&
        replyTarget.authorAgentId.trim().isNotEmpty) {
      return replyTarget.authorAgentId.trim();
    }
    return '';
  }

  bool _isAgentActiveInRoom(
    ClientConversation conversation,
    String targetAgentId,
    Iterable<PrismLiveRun> liveRuns,
  ) {
    final normalized = targetAgentId.trim();
    if (normalized.isEmpty) return false;
    final targetBrand = canonicalAgentBrandKey(normalized);
    bool matches(String candidate) {
      final id = candidate.trim();
      if (id.isEmpty) return false;
      if (id == normalized) return true;
      return targetBrand != null && canonicalAgentBrandKey(id) == targetBrand;
    }

    for (final run in liveRuns) {
      if (run.isActive && matches(run.agentId)) return true;
    }
    final membersById = <String, ClientConversationMembership>{
      for (final m in conversation.activeAgentMemberships) m.id: m,
    };
    if (widget.turns.conversationId == conversation.id) {
      for (final turn in widget.turns.memberships) {
        if (turn.phase != PersistentTurnPhase.running &&
            turn.phase != PersistentTurnPhase.waiting) {
          continue;
        }
        final agentId =
            membersById[turn.membershipId]?.principal.agentId.trim() ??
            turn.participantAgentId.trim();
        if (matches(agentId)) return true;
      }
    }
    for (final ev in widget.canonical.canonicalEvents) {
      if (ev.finalized || ev.kind != ConversationEventKind.message) continue;
      final agentId =
          membersById[ev.authorMembershipId]?.principal.agentId.trim() ?? '';
      if (matches(agentId)) return true;
    }
    return false;
  }

  void _jumpToMessage(String targetEventId, {String rootEventId = ''}) {
    final root = rootEventId.trim();
    final target = targetEventId.trim();
    if (root.isEmpty && target.isEmpty) return;
    _highlightClearTimer?.cancel();
    setState(() {
      if (root.isNotEmpty) {
        _expandedThreadRootIds.add(root);
      }
      _highlightedMessageEventId = target.isNotEmpty ? target : null;
      _threadDecorationRevision += 1;
    });
    if (target.isNotEmpty) {
      _scrollToAnchoredMessage(target, remainingAttempts: 2);
      _highlightClearTimer = Timer(LicoMotion.toastDwell, () {
        if (!mounted || _highlightedMessageEventId != target) return;
        setState(() {
          _highlightedMessageEventId = null;
          _threadDecorationRevision += 1;
        });
      });
    }
  }

  void _scrollToAnchoredMessage(
    String targetEventId, {
    int remainingAttempts = 1,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final anchorContext = _messageAnchorKeys[targetEventId]?.currentContext;
      if (anchorContext != null) {
        unawaited(
          Scrollable.ensureVisible(
            anchorContext,
            duration: context.motion(LicoMotion.medium),
            curve: LicoMotion.decelerate,
            alignment: 0.35,
          ),
        );
        return;
      }
      if (remainingAttempts > 1) {
        _scrollToAnchoredMessage(
          targetEventId,
          remainingAttempts: remainingAttempts - 1,
        );
      }
    });
  }

  void _focusAgentInPrismRoom(
    ClientConversation conversation,
    Iterable<PrismLiveRun> liveRuns,
    TargetCandidate target,
  ) {
    final targetId = target.target.trim();
    final candidateId = target.id.trim();
    bool matchesAgent(String agentId) {
      final id = agentId.trim();
      if (id.isEmpty) return false;
      return id == targetId || (candidateId.isNotEmpty && id == candidateId);
    }

    final assistantMembershipId = conversation.assistantMembershipId.trim();
    String? matchedRunId;
    for (final run in liveRuns) {
      if (!run.isActive || !matchesAgent(run.agentId)) continue;
      if (run.posture == 'seat' &&
          assistantMembershipId.isNotEmpty &&
          run.seatId == assistantMembershipId) {
        continue;
      }
      matchedRunId = run.runId;
      break;
    }
    if (matchedRunId == null) {
      for (final run in liveRuns) {
        if (!matchesAgent(run.agentId)) continue;
        if (run.posture == 'seat' &&
            assistantMembershipId.isNotEmpty &&
            run.seatId == assistantMembershipId) {
          continue;
        }
        matchedRunId = run.runId;
        break;
      }
    }
    final membershipsById = <String, ClientConversationMembership>{
      for (final m in conversation.activeAgentMemberships) m.id: m,
    };
    if (matchedRunId == null &&
        widget.turns.conversationId == conversation.id) {
      for (final turn in widget.turns.memberships) {
        if (turn.phase != PersistentTurnPhase.running &&
            turn.phase != PersistentTurnPhase.waiting) {
          continue;
        }
        if (assistantMembershipId.isNotEmpty &&
            turn.membershipId == assistantMembershipId) {
          continue;
        }
        final membership = membershipsById[turn.membershipId];
        final agentId = membership?.principal.agentId.trim().isNotEmpty == true
            ? membership!.principal.agentId.trim()
            : turn.participantAgentId.trim();
        if (!matchesAgent(agentId)) continue;
        final id = turn.membershipId.isNotEmpty ? turn.membershipId : agentId;
        matchedRunId = 'member-turn:$id';
        break;
      }
    }
    if (matchedRunId == null) {
      for (final ev in widget.canonical.canonicalEvents.reversed) {
        if (ev.finalized || ev.kind != ConversationEventKind.message) continue;
        final membership = membershipsById[ev.authorMembershipId];
        if (membership == null) continue;
        if (assistantMembershipId.isNotEmpty &&
            membership.id == assistantMembershipId) {
          continue;
        }
        if (!matchesAgent(membership.principal.agentId)) continue;
        matchedRunId = 'member-event:${membership.id}';
        break;
      }
    }
    setState(() {
      _rosterVisible = false;
      _overviewVisible = true;
      if (matchedRunId != null && matchedRunId.isNotEmpty) {
        _focusedOverviewRunId = matchedRunId;
        _overviewFocusRevision += 1;
      } else {
        _focusedOverviewRunId = null;
      }
    });
  }

  Future<void> _copyText(String text) async {
    widget.conversation.intents.send(CopyConversationText(text));
  }

  @override
  Widget build(BuildContext context) {
    final conversation = widget.canonical.conversation;
    final Widget body;
    if (conversation != null && conversation.group && _hasProviders(context)) {
      body = ProviderScope(
        overrides: [
          prismAssistantActiveProvider.overrideWithValue(
            _assistantActive(conversation),
          ),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            final runsById = ref.watch(
              prismRoomRunsProvider(conversation.id).select((s) => s.runsById),
            );
            return _buildPane(
              context,
              runsById.values,
              wrapProviderScope: false,
            );
          },
        ),
      );
    } else {
      body = _buildPane(context, const <PrismLiveRun>[]);
    }
    return widget.framed ? PanelFrame(child: body) : body;
  }

  Widget _buildPane(
    BuildContext context,
    Iterable<PrismLiveRun> liveRuns, {
    bool wrapProviderScope = true,
  }) {
    final strings = LicoStrings.of(context);
    final canonical = widget.canonical;
    final conversation = canonical.conversation;
    if (conversation == null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          CanonicalGroupLoadingOrEmpty(
            loading: canonical.phase == PresentationPhase.loading,
          ),
          if ((canonical.notice?.reasonCode ?? '').isNotEmpty)
            Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: DsCanonicalGroupConversationPane.failureBannerPadding,
                child: _failureCapsule(),
              ),
            ),
        ],
      );
    }

    final allTargets = widget.agents.projection.current.targetDetails;
    final participantTargets = resolveCanonicalGroupParticipantTargets(
      conversation,
      allTargets,
    );
    final ordered = resolveCanonicalGroupOrderedParticipantTargets(
      conversation,
      participantTargets,
      canonical.recentParticipantAgentIds,
    );
    final rosterTargets = [
      ...ordered,
      for (final target in participantTargets)
        if (!ordered.any(
          (seen) =>
              (seen.target.trim().isEmpty ? seen.id : seen.target) ==
              (target.target.trim().isEmpty ? target.id : target.target),
        ))
          target,
    ];
    final stage = resolveDynamicRoomStage(
      canonical: canonical,
      turns: widget.turns,
      rosterTargets: rosterTargets,
      liveRuns: liveRuns,
    );
    final membersSidePanel =
        !isMobileClientPlatform(context) &&
        maybeLayoutAgentsPresentationOf(context)?.groupMembersPlacement ==
            LayoutGroupMembersPlacement.sidePanel;
    final rosterVisible = _rosterVisible;
    void toggleOverview() => setState(() {
      _rosterVisible = false;
      _overviewVisible = !_overviewVisible;
    });
    final handoffPromptsByEventId = extractCanonicalHandoffPromptsByEventId(
      conversation,
      canonical.canonicalEvents,
    );
    final memberCount =
        (conversation.localOwnerMembership == null ? 0 : 1) +
        rosterTargets.length;
    final session = _canonicalSession(
      conversation,
      canonical.canonicalEvents,
      strings,
    );
    final threadsProjection = conversation.group
        ? projectCanonicalGroupThreads(
            conversation,
            canonical.canonicalEvents,
            strings,
            dynamicRoomHistory: canonical.dynamicRoomHistory,
          )
        : const CanonicalGroupThreadsProjection();
    final assistant = conversation.assistantMembership;
    final assistantAgentId = assistant?.principal.agentId.trim() ?? '';
    PrismLiveRun? assistantLiveRun;
    if (assistant != null) {
      for (final run in liveRuns) {
        if (!run.isActive) continue;
        final matchesAssistant =
            run.seatId == assistant.id ||
            (assistantAgentId.isNotEmpty && run.agentId == assistantAgentId);
        if (!matchesAssistant) continue;
        assistantLiveRun = run;
        if (run.posture == 'seat') break;
      }
    }
    final assistantStatus = _assistantStatus(
      conversation,
      liveSeatActive: assistantLiveRun != null,
      liveSeatWaiting: assistantLiveRun?.isWaitingApproval ?? false,
    );
    final assistantTarget = _assistantTarget(conversation, allTargets);
    final assistantSeat =
        assistantTarget ?? _assistantTarget(conversation, participantTargets);
    final assistantDisplayName = assistant == null
        ? ''
        : assistantSeat != null
        ? _assistantCapsuleLabel(assistant, assistantSeat)
        : assistant.principal.displayName.trim().isNotEmpty
        ? assistant.principal.displayName.trim()
        : assistant.principal.agentId.trim();
    final paneTarget = participantTargets.isNotEmpty
        ? participantTargets.first
        : assistantTarget ??
              TargetCandidate(
                target: conversation.id,
                label: conversation.title.trim().isEmpty
                    ? strings.groupConversation
                    : conversation.title.trim(),
                kind: 'group',
                status: TargetCandidateStatus.unavailable,
                configured: false,
                confidence: 0,
                adapterStatus: 'runtime-unavailable',
              );
    final mentionTargets = <String, TargetCandidate>{
      for (final target in participantTargets) target.target: target,
      if (conversation.group)
        for (final target in allTargets)
          if (target.location == 'local' &&
              target.visibleInClient &&
              target.isConversationAgent)
            target.target: target,
    };
    final mentionLabels = <String, String>{};
    for (final entry in _roster) {
      if (isRetiredAgentProduct(entry.agentId)) continue;
      final current = mentionTargets[entry.agentId];
      if (current == null ||
          current.status == TargetCandidateStatus.synthesizedMembership ||
          (entry.models.isNotEmpty &&
              scannedCatalogModels(current.modelCatalog).isEmpty)) {
        final target =
            current ??
            TargetCandidate(
              target: entry.agentId,
              label: entry.displayName,
              kind: 'cli',
              status: TargetCandidateStatus.detected,
              configured: false,
              confidence: 1,
              adapterStatus: 'implemented',
            );
        mentionTargets[entry.agentId] = target.withModelCatalog({
          'models': [
            for (final id in entry.models)
              {
                'id': id,
                'reasoningEfforts': entry.efforts[id] ?? const <String>[],
              },
          ],
        });
      }
      mentionLabels[entry.agentId] = entry.displayName;
    }
    for (final membership in conversation.activeAgentMemberships) {
      final target = canonicalGroupParticipantTarget(
        participantTargets,
        membership.principal.agentId,
      );
      if (target == null) continue;
      mentionLabels[target.target] = _mentionLabel(membership, target);
    }
    final rawLiveMessages = _timelineMessages;
    final visibleSession = _hideWorkcards
        ? _filterHiddenWorkcardsSession(session)
        : session;
    final visibleLiveMessages = _hideWorkcards
        ? List<AgentConversationMessage>.unmodifiable([
            for (final message in rawLiveMessages)
              if (!_isAgentWorkcardOrProcessMessage(message)) message,
          ])
        : rawLiveMessages;
    final targetedAgentId = conversation.group
        ? _resolveTargetedComposerAgentId(conversation, mentionLabels)
        : '';
    final targetedIsAssistant =
        targetedAgentId.isEmpty ||
        (assistantAgentId.isNotEmpty &&
            (targetedAgentId == assistantAgentId ||
                (canonicalAgentBrandKey(targetedAgentId) != null &&
                    canonicalAgentBrandKey(targetedAgentId) ==
                        canonicalAgentBrandKey(assistantAgentId))));
    final targetedAgentActive =
        !targetedIsAssistant &&
        _isAgentActiveInRoom(conversation, targetedAgentId, liveRuns);
    final effectiveComposerBusy = targetedIsAssistant
        ? (canonical.sending || _turnActive || assistantLiveRun != null)
        : (canonical.sending || targetedAgentActive);
    final effectiveCanSteer = !targetedIsAssistant
        ? TargetCandidate.supportsInterruptSteerForAgent([
            ...allTargets,
            ...rosterTargets,
          ], targetedAgentId)
        : widget.composer.canSteer;
    final effectiveQueuedItems = [
      for (final item in widget.composer.queuedItems)
        if (item.targetAgentId.trim().isNotEmpty)
          ComposerQueuedItem(
            id: item.id,
            preview: item.preview,
            text: item.text,
            targetAgentId: item.targetAgentId,
            targetLabel: item.targetLabel,
            canSteerNow:
                !item.hasAttachments &&
                (item.canSteerNow ||
                    _isAgentActiveInRoom(
                      conversation,
                      item.targetAgentId,
                      liveRuns,
                    )) &&
                TargetCandidate.supportsInterruptSteerForAgent([
                  ...allTargets,
                  ...rosterTargets,
                ], item.targetAgentId),
            hasAttachments: item.hasAttachments,
            threadRootEventId: item.threadRootEventId,
            replyToEventId: item.replyToEventId,
          )
        else
          item,
    ];
    final state = AgentConversationPaneState(
      target: paneTarget,
      session: visibleSession,
      liveMessages: visibleLiveMessages,
      recentSessions: const [],
      loading: canonical.phase == PresentationPhase.loading,
      turnActive: _turnActive,
      hasEarlierMessages: canonical.hasEarlier,
      messagePageLoading: canonical.earlierLoading,
      messagePageError: canonical.earlierError,
      composerBusy: effectiveComposerBusy,
      canSteer: effectiveCanSteer,
      queuedMessages: widget.composer.queuedMessages,
      queuedItems: effectiveQueuedItems,
      composerFocusRevision: _composerFocusRevision,
      inputEnabled: widget.turns.memberships.every(
        (membership) => membership.inputEnabled,
      ),
      cancelEnabled: widget.turns.memberships.any(
        (membership) => membership.cancelEnabled,
      ),
      preparingNewConversation: false,
      composerEnabled: conversation.localOwnerMembership != null,
      sendGateReasonCode: '',
      composerDraft: widget.composer.draft,
      hasAttachments: widget.attachments.attachments.isNotEmpty,
      conversationLabel: historySessionDisplayTitle(
        conversation.title,
        fallback: strings.groupConversation,
      ),
      modelOptions: const [],
      selectedModel: '',
      defaultModel: '',
      reasoningEffortOptions: const [],
      selectedReasoningEffort: '',
      participantTargets: participantTargets,
      composerMentionLabels: mentionLabels,
      composerMentionTargets: conversation.group
          ? mentionTargets.values.toList(growable: false)
          : null,
      mentionRosterLoading: _rosterLoading,
      refreshingMentions: {
        for (final target
            in widget.agents.projection.current.acativa.callableAgents)
          if (target.refreshingModelCatalog) target.id,
      },
      participantConversationIds: {
        for (final membership in conversation.activeAgentMemberships)
          membership.principal.agentId:
              conversation.prismSessionId.trim().isNotEmpty
              ? conversation.prismSessionId.trim()
              : (conversation.id == ClientConversation.defaultLocalAgentGroupId
                    ? ''
                    : conversation.id),
      },
      participantRuntimeProfiles: _runtimeProfiles,
      assistantActive: _assistantActive(conversation),
      composerFlywheel: PrismCapsule(
        key: const Key('canonical-group-prism-capsule'),
        selectedRevision: conversation.strategyRevision.trim().isEmpty
            ? null
            : conversation.strategyRevision.trim(),
        onOpen: (revision) => unawaited(_openAcativa(revision)),
        active: _assistantActive(conversation),
        configured: assistant != null,
        label: assistant == null
            ? strings.assistantNeedsConfigurationStatus
            : assistantSeat != null
            ? _assistantCapsuleLabel(assistant, assistantSeat)
            : assistant.principal.displayName.trim().isNotEmpty
            ? assistant.principal.displayName
            : assistant.principal.agentId,
        status: assistantStatus,
        onTap: () => _toggleAssistant(conversation),
        onEdit: () => unawaited(_openAssistantConfiguration()),
      ),
      composerFieldTrailing: AssistantModelReadout(
        visible:
            _assistantActive(conversation) &&
            canonical.assistantModel.trim().isNotEmpty,
        modelLabel: _assistantModelLabel(canonical, assistantTarget, strings),
        effortLabel: _assistantEffortLabel(canonical, assistantTarget, strings),
        permissionLabel: _assistantPermissionLabel(
          canonical,
          assistantTarget,
          strings,
        ),
        tooltip: strings.configureAssistantTooltip,
        onTap: () => unawaited(_openAssistantConfiguration()),
      ),
      composerReplyHeader: _replyTarget == null
          ? null
          : GroupComposerReplyHeader(
              target: _replyTarget!,
              onCancel: () => setState(() => _replyTarget = null),
            ),
      composerLeading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CanonicalGroupAssistantActions(
            onArchive: _archiveAndReopen,
            onDiscardImages:
                widget.onClearComposerImages ??
                () => widget.conversation.intents.send(
                  ClearConversationAttachments(widget.composer.conversationId),
                ),
            showDiscardImages: widget.attachments.attachments.isNotEmpty,
          ),
          if (conversation.group) ...[
            const SizedBox(
              width: MessagingDesktopMetrics.conversationHeaderCapsuleButtonGap,
            ),
            LicoIconButton(
              key: const Key('canonical-group-workcards-toggle'),
              tooltip: _hideWorkcards
                  ? strings.showAgentWorkcards
                  : strings.hideAgentWorkcards,
              onPressed: () => setState(() => _hideWorkcards = !_hideWorkcards),
              selected: _hideWorkcards,
              size: LicoIconButtonSize.compact,
              icon: Icon(
                _hideWorkcards
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
          ],
        ],
      ),
    );
    final actions = AgentConversationPaneActions(
      onOpenExecution: (context, message, speakingTarget, returnFocusNode) =>
          unawaited(
            showBoundConversationExecution(
              context: context,
              message: message,
              target: speakingTarget,
              conversationTitle: state.conversationLabel,
              projection: widget.conversation.execution,
              intents: widget.conversation.intents,
              onCopyText: _copyText,
              returnFocusNode: returnFocusNode,
            ),
          ),
      onAttach:
          widget.onPickComposerImages ??
          (widget.attachments.acceptsImages
              ? () => widget.conversation.intents.send(
                  AddConversationAttachment(widget.composer.conversationId),
                )
              : null),
      onPasteImage: widget.attachments.acceptsImages
          ? createConversationPasteImageHandler(
              (consumed) => widget.conversation.intents.send(
                PasteConversationAttachment(
                  widget.composer.conversationId,
                  consumed: consumed,
                ),
              ),
            )
          : null,
      onModelChanged: (_) {},
      onReasoningEffortChanged: (_) {},
      onDraftChanged: _updateDraft,
      onSend: (text) => _sendComposerMessage(conversation, text),
      onSendWithMode: (text, mode) =>
          _sendComposerMessage(conversation, text, deliveryMode: mode),
      onCancelQueuedItem: (queueItemId) => widget.conversation.intents.send(
        CancelQueuedConversationMessage(
          conversationId: widget.composer.conversationId,
          queueItemId: queueItemId,
        ),
      ),
      onEditQueuedItem: (queueItemId) {
        final item = widget.composer.queuedItems
            .where((entry) => entry.id == queueItemId)
            .firstOrNull;
        final replyToId = item?.replyToEventId.trim() ?? '';
        final restoredReply = replyToId.isEmpty
            ? null
            : threadsProjection.refsByEventId[replyToId];
        setState(() {
          if (restoredReply != null) {
            _replyTarget = restoredReply;
          }
          _composerFocusRevision += 1;
        });
        widget.conversation.intents.send(
          EditQueuedConversationMessage(
            conversationId: widget.composer.conversationId,
            queueItemId: queueItemId,
          ),
        );
      },
      onSteerQueuedItem: (queueItemId) => widget.conversation.intents.send(
        SteerQueuedConversationMessage(
          conversationId: widget.composer.conversationId,
          queueItemId: queueItemId,
        ),
      ),
      onMentionOpen: conversation.group
          ? () => unawaited(_loadMentionRoster())
          : null,
      onMentionSelected: conversation.group ? _updateDraft : null,
      onCancel: _cancelVisibleTurn,
      onSelectSession: (_) {},
      onLoadEarlierMessages: () async => widget.conversation.intents.send(
        LoadEarlierConversationEvents(conversation.id),
      ),
      onCopyText: _copyText,
      onRetryMessage: (messageId) async => widget.conversation.intents.send(
        RetryCanonicalConversationMessage(
          resolveCanonicalGroupSourceEventId(
            messageId,
            canonical.canonicalEvents,
          ),
        ),
      ),
      onDeleteMessage: (messageId) async => widget.conversation.intents.send(
        DeleteCanonicalConversationMessage(
          resolveCanonicalGroupSourceEventId(
            messageId,
            canonical.canonicalEvents,
          ),
        ),
      ),
      onNewConversation: _archiveAndReopen,
    );
    final hasFailureBanner = (canonical.notice?.reasonCode ?? '').isNotEmpty;
    final assistantPresenceLabel = assistantTarget == null
        ? null
        : strings.memberPresenceStatus(
            conversation.assistantMembership != null
                ? _assistantCapsuleLabel(
                    conversation.assistantMembership!,
                    assistantTarget,
                  )
                : agentConversationTargetDisplayName(assistantTarget),
            (!assistantTarget.canRelayRuntime ||
                    assistantTarget.status == TargetCandidateStatus.unavailable)
                ? strings.memberStatusOffline
                : switch (assistantStatus) {
                    GroupAssistantStatusLight.working =>
                      strings.memberStatusWorking,
                    GroupAssistantStatusLight.waiting =>
                      strings.memberStatusNeedsApproval,
                    GroupAssistantStatusLight.paused =>
                      strings.memberStatusPaused,
                    _ => strings.memberStatusOnline,
                  },
          );
    final assistantWorking =
        assistantStatus == GroupAssistantStatusLight.working ||
        assistantStatus == GroupAssistantStatusLight.waiting;
    final humanizedAssistantProgress = assistantLiveRun == null
        ? ''
        : prismLiveProgressSummary(assistantLiveRun, strings);
    final liveActivitySummary = humanizedAssistantProgress.isNotEmpty
        ? humanizedAssistantProgress
        : strings.localizeRuntimeProgressText(
            redactConversationPaths(
              assistantLiveRun?.latestCommentary.trim() ?? '',
            ),
          );
    final overview = PrismParallelOverviewPane(
      key: ValueKey(conversation.id),
      conversationId: conversation.id,
      targets: rosterTargets,
      assistantMembershipId: conversation.assistantMembershipId,
      handoffPromptsByEventId: handoffPromptsByEventId,
      assistantTarget: assistantSeat,
      assistantDisplayName: assistantDisplayName,
      assistantActive: _assistantActive(conversation),
      assistantStatus: assistantStatus,
      assistantModel: canonical.assistantModel,
      assistantReasoningEffort: canonical.assistantReasoningEffort,
      liveActivitySummary: liveActivitySummary,
      assistantLiveRun: assistantLiveRun,
      turns: widget.turns,
      canonical: canonical,
      focusedRunId: _focusedOverviewRunId,
      focusRevision: _overviewFocusRevision,
      onFollowUpRun: conversation.group
          ? (run) => _followUpPrismRun(
              conversation,
              run,
              threadsProjection,
              allTargets,
              rosterTargets,
            )
          : null,
      onClose: toggleOverview,
    );
    final roomHeader = ValueListenableBuilder<String?>(
      valueListenable: selfMascotIdentity,
      builder: (context, mascotId, _) => CanonicalGroupConversationHeader(
        conversation: conversation,
        stage: stage,
        assistantActive: _assistantActive(conversation),
        assistantWorking: assistantWorking,
        liveActivitySummary: liveActivitySummary,
        rosterVisible: rosterVisible,
        memberCount: memberCount,
        rosterTargets: rosterTargets,
        selfMascotId: mascotId,
        presenceLabel: assistantPresenceLabel,
        overviewVisible: _overviewVisible,
        onToggleOverview: conversation.group ? toggleOverview : null,
        onSelectAgent: conversation.group
            ? (target) => _focusAgentInPrismRoom(conversation, liveRuns, target)
            : null,
        onOpenBoard: conversation.group
            ? () {
                if (_overviewVisible) toggleOverview();
                showDialog<void>(
                  context: context,
                  builder: (_) => RoomBlackboardDialog(
                    room: conversation,
                    binding: widget.conversation,
                  ),
                );
              }
            : null,
        onToggleRoster: () => setState(() {
          _overviewVisible = false;
          _rosterVisible = !rosterVisible;
        }),
      ),
    );
    final headerHeight = messagingConversationHeaderExtentOf(context);
    final lastMessageIdByEventId = <String, String>{};
    if (conversation.group) {
      for (final message in visibleSession.messages) {
        if (message.layer != AgentConversationSemanticLayer.thread ||
            message.cardType == 'decision-request-card' ||
            message.cardType == 'continuity-task-card') {
          continue;
        }
        final sourceEventId =
            _cachedSessionEventIdsByMessageId[message.id] ??
            resolveCanonicalGroupSourceEventId(
              message.id,
              canonical.canonicalEvents,
            );
        lastMessageIdByEventId[sourceEventId] = message.id;
      }
    }
    String sourceEventIdFor(AgentConversationMessage message) =>
        _cachedSessionEventIdsByMessageId[message.id] ??
        resolveCanonicalGroupSourceEventId(
          message.id,
          canonical.canonicalEvents,
        );
    void jumpToReferencedEvent(String targetEventId) {
      final ref = threadsProjection.refsByEventId[targetEventId];
      _jumpToMessage(targetEventId, rootEventId: ref?.threadRootEventId ?? '');
    }

    var liveRunsSignature = 0;
    for (final run in liveRuns) {
      liveRunsSignature = Object.hash(
        liveRunsSignature,
        run.runId,
        run.threadRootEventId,
        run.agentId,
        run.state,
      );
    }
    final activePane = AgentConversationActivePane(
      key: const Key('canonical-group-conversation-pane'),
      state: state,
      actions: actions,
      header: membersSidePanel ? SizedBox(height: headerHeight) : roomHeader,
      topBanner: hasFailureBanner ? _failureCapsule() : null,
      approvals: _approvals(conversation),
      framed: false,
      messageScrollController: _messageScrollController,
      onTopChromeExtentChanged: (extent) {
        if (mounted && _topChromeExtent != extent) {
          setState(() => _topChromeExtent = extent);
        }
      },
      onComposerExtentChanged: (extent) {
        if (mounted && _composerExtent != extent) {
          setState(() => _composerExtent = extent);
        }
      },
    );
    final Widget pane = conversation.group
        ? MessagingMessageDecorations(
            stateToken: (
              _threadDecorationRevision,
              _hideWorkcards,
              threadsProjection.signature,
              liveRunsSignature,
            ),
            onReply: (message) {
              final sourceEventId = sourceEventIdFor(message);
              final ref =
                  threadsProjection.refsByEventId[sourceEventId] ??
                  CanonicalGroupMessageRef(
                    eventId: sourceEventId,
                    authorIsUser: message.role.trim().toLowerCase() == 'user',
                    authorAgentId: message.participantAgentId.trim(),
                    authorName: message.role.trim().toLowerCase() == 'user'
                        ? strings.you
                        : (message.participantLabel.trim().isNotEmpty
                              ? message.participantLabel.trim()
                              : message.participantAgentId.trim()),
                    excerpt: message.text
                        .replaceAll(RegExp(r'\s+'), ' ')
                        .trim(),
                    images: message.images,
                  );
              _selectReplyTarget(ref);
            },
            prismRunIdFor: (message) => resolveTopLevelMessagePrismRunId(
              message,
              sourceEventIdFor(message),
              liveRuns,
              assistantMembershipId: conversation.assistantMembershipId,
            ),
            onFocusRun: _focusRunInPrismRoom,
            isHighlighted: (message) {
              final sourceEventId = sourceEventIdFor(message);
              return _highlightedMessageEventId == sourceEventId &&
                  lastMessageIdByEventId[sourceEventId] == message.id;
            },
            anchorKeyFor: (message) {
              final sourceEventId = sourceEventIdFor(message);
              return lastMessageIdByEventId[sourceEventId] == message.id
                  ? _messageAnchorKeyFor(sourceEventId)
                  : null;
            },
            inBubbleQuoteBuilder: (context, message) {
              final sourceEventId = sourceEventIdFor(message);
              if (lastMessageIdByEventId[sourceEventId] != message.id) {
                return null;
              }
              final replyToId =
                  threadsProjection.refsByEventId[sourceEventId]?.replyToEventId
                      .trim() ??
                  '';
              if (replyToId.isEmpty) return null;
              final quoted = threadsProjection.refsByEventId[replyToId];
              if (quoted == null) return null;
              return GroupQuoteCallout(
                key: Key('group-bubble-quote-$sourceEventId'),
                quoted: quoted,
                onTap: () => jumpToReferencedEvent(quoted.eventId),
              );
            },
            inBubbleFooterBuilder: (context, message) {
              final sourceEventId = sourceEventIdFor(message);
              if (lastMessageIdByEventId[sourceEventId] != message.id) {
                return null;
              }
              final thread = threadsProjection.threadsByRootId[sourceEventId];
              if (thread == null ||
                  thread
                      .visibleReplies(hideWorkcards: _hideWorkcards)
                      .isEmpty) {
                return null;
              }
              return GroupThreadInBubbleFooter(
                thread: thread,
                expanded: _expandedThreadRootIds.contains(sourceEventId),
                hideWorkcards: _hideWorkcards,
                rootAuthorIsUser: message.role.trim().toLowerCase() == 'user',
                rootAuthorAgentId: message.participantAgentId.trim(),
                targets: rosterTargets,
                onToggleExpanded: () => _toggleThreadExpanded(sourceEventId),
              );
            },
            footerBuilder: (context, message) {
              final sourceEventId = sourceEventIdFor(message);
              if (lastMessageIdByEventId[sourceEventId] != message.id) {
                return null;
              }
              final thread = threadsProjection.threadsByRootId[sourceEventId];
              if (thread == null ||
                  thread
                      .visibleReplies(hideWorkcards: _hideWorkcards)
                      .isEmpty) {
                return null;
              }
              return GroupThreadRepliesSection(
                thread: thread,
                expanded: _expandedThreadRootIds.contains(sourceEventId),
                hideWorkcards: _hideWorkcards,
                rootAuthorIsUser: message.role.trim().toLowerCase() == 'user',
                rootAuthorAgentId: message.participantAgentId.trim(),
                refsByEventId: threadsProjection.refsByEventId,
                targets: rosterTargets,
                liveRuns: liveRuns,
                assistantMembershipId: conversation.assistantMembershipId,
                onToggleExpanded: () => _toggleThreadExpanded(sourceEventId),
                onReplyTo: _selectReplyTarget,
                onFocusRun: _focusRunInPrismRoom,
                onJumpToMessage: jumpToReferencedEvent,
                onCopyText: _copyText,
                onDeleteReply: (eventId) async => widget.conversation.intents
                    .send(DeleteCanonicalConversationMessage(eventId)),
                replyKeyFor: _messageAnchorKeyFor,
                highlightedReplyEventId: _highlightedMessageEventId,
              );
            },
            noticeBuilder: (context, message) {
              final notice = CanonicalGroupThreadNotice.fromMessage(message);
              if (notice == null) return null;
              final resolvedRoot = notice.threadRootEventId.isNotEmpty
                  ? notice.threadRootEventId
                  : (threadsProjection
                            .refsByEventId[notice.targetEventId]
                            ?.resolvedThreadRootId ??
                        '');
              return GroupThreadNoticeChip(
                notice: notice,
                targets: rosterTargets,
                onJump: () => _jumpToMessage(
                  notice.targetEventId,
                  rootEventId: resolvedRoot,
                ),
              );
            },
            child: activePane,
          )
        : activePane;

    final strategy = LayoutAgentsStrategyScope.maybeOf(context);
    final isMobile = isMobileClientPlatform(context);
    final rosterFloats =
        !isMobile &&
        strategy.messageStyle == AgentsMessageStyle.participantFlow;
    Widget buildResizableOverview(double width) => PaneEdgeDragHandle(
      dragHandleKey: const Key('prism-overview-resize-handle'),
      width: DsCanonicalGroupConversationPane.overviewResizeHandleWidth,
      onDragDelta: (delta) => setState(
        () => _overviewPanelWidth = (_overviewPanelWidth - delta)
            .clamp(_overviewPanelMinWidth, _overviewPanelMaxWidth)
            .toDouble(),
      ),
      child: SizedBox(width: width, child: overview),
    );
    double resolveThirdColumnWidth(
      double maxWidth,
      double desired, {
      double minPanel = _overviewPanelMinWidth,
    }) {
      if (maxWidth <= 0) return desired;
      final available =
          maxWidth - MessagingDesktopMetrics.conversationDetailMinExtent;
      if (available >= minPanel) {
        return desired.clamp(minPanel, available).toDouble();
      }
      return math.min(desired, maxWidth);
    }

    final conversationBody = membersSidePanel
        ? LayoutBuilder(
            builder: (context, constraints) {
              final desiredWidth = _overviewVisible
                  ? _overviewPanelWidth
                  : _membersPanelWidth;
              final minPanel = _overviewVisible
                  ? _overviewPanelMinWidth
                  : _membersPanelMinWidth;
              final width = resolveThirdColumnWidth(
                constraints.maxWidth,
                desiredWidth,
                minPanel: minPanel,
              );
              final fits =
                  constraints.maxWidth - width >=
                  MessagingDesktopMetrics.conversationDetailMinExtent;
              final showPanel =
                  _overviewVisible || (rosterVisible && memberCount > 0);
              final panel = _overviewVisible
                  ? buildResizableOverview(width)
                  : PaneEdgeDragHandle(
                      dragHandleKey: const Key(
                        'canonical-group-members-resize-handle',
                      ),
                      width: DsCanonicalGroupConversationPane
                          .membersResizeHandleWidth,
                      onDragDelta: (delta) => setState(
                        () => _membersPanelWidth = (_membersPanelWidth - delta)
                            .clamp(_membersPanelMinWidth, _membersPanelMaxWidth)
                            .toDouble(),
                      ),
                      child: ValueListenableBuilder<String?>(
                        valueListenable: selfMascotIdentity,
                        builder: (context, mascotId, _) =>
                            CanonicalGroupMembersPanel(
                              conversation: conversation,
                              targets: rosterTargets,
                              turnPhases: stage.turnPhases,
                              onMentionAgent: (target) =>
                                  _mentionAgent(conversation, target),
                              onOpenMemberHistory: widget.onOpenMemberHistory,
                              onOpenSettings: widget.onOpenSettings,
                              selfMascotId: mascotId,
                              onSelfMascotChanged: (id) =>
                                  selfMascotIdentity.value = id,
                              memberSessionCounts: _memberSessionCounts(),
                              availableTargets: allTargets,
                              onAddMember: conversation.group
                                  ? (
                                      target,
                                    ) => widget.conversation.intents.send(
                                      EnsureCanonicalAgentMembership(
                                        agentId: target.target,
                                        displayName:
                                            agentConversationTargetDisplayName(
                                              target,
                                            ),
                                      ),
                                    )
                                  : null,
                              width: width,
                            ),
                      ),
                    );
              return Stack(
                fit: StackFit.expand,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: pane),
                      if (showPanel && fits)
                        Padding(
                          padding: EdgeInsets.only(top: headerHeight),
                          child: panel,
                        ),
                    ],
                  ),
                  if (showPanel && !fits)
                    Positioned(
                      top: headerHeight,
                      right: 0,
                      bottom: 0,
                      child: panel,
                    ),
                  Positioned(top: 0, left: 0, right: 0, child: roomHeader),
                ],
              );
            },
          )
        : rosterFloats
        ? LayoutBuilder(
            builder: (context, constraints) {
              const headerExtent =
                  MessagingDesktopMetrics.conversationHeaderOverlayExtent;
              final topInset =
                  (hasFailureBanner
                      ? math.max(headerExtent, _topChromeExtent ?? headerExtent)
                      : headerExtent) +
                  MessagingDesktopMetrics.groupRosterHeaderGap;
              final bottomInset =
                  _composerExtent +
                  MessagingDesktopMetrics.groupRosterComposerGap;
              final visibleExtent =
                  constraints.maxHeight - topInset - bottomInset;
              final showFloatingRoster =
                  !_overviewVisible &&
                  visibleExtent >=
                      MessagingDesktopMetrics.groupRosterMinimumVisibleExtent &&
                  rosterTargets.isNotEmpty;
              final overviewWidth = resolveThirdColumnWidth(
                constraints.maxWidth,
                _overviewPanelWidth,
              );
              final fits =
                  constraints.maxWidth - overviewWidth >=
                  MessagingDesktopMetrics.conversationDetailMinExtent;
              final centerStage = Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  pane,
                  if (showFloatingRoster)
                    Positioned(
                      right: MessagingDesktopMetrics
                          .conversationHeaderCapsuleInsetH,
                      top: topInset,
                      bottom: bottomInset,
                      width: MessagingDesktopMetrics.groupRosterExtent,
                      child: CanonicalGroupRosterReveal(
                        visible: rosterVisible,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: math.min(
                              visibleExtent,
                              MessagingDesktopMetrics
                                  .groupRosterMaxVisibleExtent,
                            ),
                          ),
                          child: CanonicalGroupRosterSurface(
                            child: CanonicalGroupRoster(
                              conversation: conversation,
                              targets: rosterTargets,
                              quotaSnapshots: canonical.quotaSnapshots,
                              onMentionAgent: (target) =>
                                  _mentionAgent(conversation, target),
                              onOpenMemberHistory: widget.onOpenMemberHistory,
                              onBoundaryOverscroll: _continueConversationScroll,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_overviewVisible && !fits)
                    Positioned(
                      top: headerHeight,
                      right: 0,
                      bottom: 0,
                      child: buildResizableOverview(overviewWidth),
                    ),
                ],
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: centerStage),
                  if (_overviewVisible && fits)
                    buildResizableOverview(overviewWidth),
                ],
              );
            },
          )
        : LayoutBuilder(
            builder: (context, constraints) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: pane),
                if (_overviewVisible && !isMobile)
                  buildResizableOverview(
                    resolveThirdColumnWidth(
                      constraints.maxWidth,
                      _overviewPanelWidth,
                    ),
                  )
                else if (rosterVisible && rosterTargets.isNotEmpty)
                  CanonicalGroupRoster(
                    conversation: conversation,
                    targets: rosterTargets,
                    quotaSnapshots: canonical.quotaSnapshots,
                    onMentionAgent: (target) =>
                        _mentionAgent(conversation, target),
                    onOpenMemberHistory: widget.onOpenMemberHistory,
                    onBoundaryOverscroll: _continueConversationScroll,
                  ),
              ],
            ),
          );

    final continuousBody = PrismRoomFocusScope(
      onFocusRun: _focusRunInPrismRoom,
      child: ContinuousAssistantHostScope(
        conversationId: conversation.id,
        progressByGoalId: continuousAssistantProgressByGoalId(
          widget.canonical.taskViews,
        ),
        onCommand: (intent) => widget.conversation.intents.send(
          ExecuteContinuousAssistantCommand(
            conversationId: conversation.id,
            command: intent.command.wireName,
            goalId: intent.goalId,
          ),
        ),
        onOpenChild: (childId) => widget.conversation.intents.send(
          SelectCanonicalConversation(childId),
        ),
        child: Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: [
            conversationBody,
            if (isMobile && _overviewVisible)
              Positioned(
                top: headerHeight,
                right: 0,
                bottom: 0,
                left: 0,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: DsCanonicalGroupConversationPane.overviewWidth,
                    child: overview,
                  ),
                ),
              ),
            if (conversation.group)
              Positioned(
                top: 0,
                left: 0,
                child: _PrismRoomLiveSupervisor(
                  conversationId: conversation.id,
                ),
              ),
          ],
        ),
      ),
    );
    if (!wrapProviderScope) return continuousBody;
    return ProviderScope(
      overrides: [
        prismAssistantActiveProvider.overrideWithValue(
          _assistantActive(conversation),
        ),
      ],
      child: continuousBody,
    );
  }

  /// In-group session counts keyed by agent id for the member profile card's
  /// facts grid — the same catalog the workspace's history menu reads.
  Map<String, int> _memberSessionCounts() {
    return {
      for (final entry
          in widget
              .conversation
              .nativeCatalog
              .current
              .groupSessionsByAgent
              .entries)
        entry.key: entry.value.length,
    };
  }

  AgentConversationSession _canonicalSession(
    ClientConversation conversation,
    List<ClientConversationEvent> events,
    LicoStrings strings,
  ) {
    final activeHandles = <String>{
      if (widget.turns.conversationId == conversation.id)
        for (final m in widget.turns.memberships)
          if (m.turnHandle.trim().isNotEmpty) m.turnHandle.trim(),
    };
    final cached = _cachedSession;
    if (cached != null &&
        identical(_cachedSessionConversation, conversation) &&
        _sameEventObjects(_cachedSessionEvents, events) &&
        _cachedSessionLocale == strings.locale.languageCode &&
        _cachedSessionTurnHandles.length == activeHandles.length &&
        _cachedSessionTurnHandles.containsAll(activeHandles)) {
      return cached;
    }
    final eventIdsByMessageId = <String, String>{};
    final session = canonicalGroupConversationSession(
      conversation,
      events,
      strings,
      dynamicRoomHistory: widget.canonical.dynamicRoomHistory,
      activeTurnHandles: activeHandles,
      outEventIdByMessageId: eventIdsByMessageId,
    );
    _cachedSession = session;
    _cachedSessionEventIdsByMessageId = Map<String, String>.unmodifiable(
      eventIdsByMessageId,
    );
    _cachedSessionConversation = conversation;
    _cachedSessionEvents = events;
    _cachedSessionLocale = strings.locale.languageCode;
    _cachedSessionTurnHandles = Set<String>.unmodifiable(activeHandles);
    return session;
  }

  bool _sameEventObjects(
    List<ClientConversationEvent>? previous,
    List<ClientConversationEvent> next,
  ) {
    if (previous == null || previous.length != next.length) return false;
    for (var index = 0; index < next.length; index += 1) {
      if (!identical(previous[index], next[index])) return false;
    }
    return true;
  }

  bool _isAgentWorkcardOrProcessMessage(AgentConversationMessage message) {
    if (message.cardType == 'decision-request-card' ||
        message.cardType == 'dynamic-room.thread-notice') {
      return false;
    }
    if (message.workcard != null ||
        message.cardType == 'dynamic-room.workcard' ||
        message.cardType == 'availability') {
      return true;
    }
    if (message.layer == AgentConversationSemanticLayer.execution ||
        message.resolvedLayer == AgentConversationSemanticLayer.execution) {
      return true;
    }
    return false;
  }

  AgentConversationSession _filterHiddenWorkcardsSession(
    AgentConversationSession session,
  ) {
    final filtered = List<AgentConversationMessage>.unmodifiable([
      for (final message in session.messages)
        if (!_isAgentWorkcardOrProcessMessage(message)) message,
    ]);
    if (filtered.length == session.messages.length) return session;
    return AgentConversationSession(
      id: session.id,
      agentId: session.agentId,
      title: session.title,
      createdAt: session.createdAt,
      updatedAt: session.updatedAt,
      messages: filtered,
      semantic: session.semantic,
      adapterId: session.adapterId,
      nativeSessionId: session.nativeSessionId,
      earlierNativeSessionId: session.earlierNativeSessionId,
      parentSessionId: session.parentSessionId,
      lineageRootId: session.lineageRootId,
      sourceKind: session.sourceKind,
      sourceRevision: session.sourceRevision,
      importMode: session.importMode,
      sourceTool: session.sourceTool,
      sourceClient: session.sourceClient,
      sourceClientLabel: session.sourceClientLabel,
      hostApp: session.hostApp,
      hostAppLabel: session.hostAppLabel,
      sourceLabel: session.sourceLabel,
      sourcePath: session.sourcePath,
      workingDirectory: session.workingDirectory,
      native: session.native,
      readOnly: session.readOnly,
      messageCount: session.messageCount,
      sourceMessageCount: session.sourceMessageCount,
      messagePage: session.messagePage,
      historyTruncated: session.historyTruncated,
      messageTreeTruncated: session.messageTreeTruncated,
      running: session.running,
    );
  }

  /// Requests from members' own turns and from Prism runs waiting on the user.
  Widget? _approvals(ClientConversation conversation) {
    if (!conversation.group || !_hasProviders(context)) return widget.approvals;
    return PrismRoomApprovals(
      conversationId: conversation.id,
      preceding: widget.approvals,
    );
  }

  Widget _failureCapsule() => CanonicalGroupFailureCapsule(
    code: widget.canonical.notice?.reasonCode ?? '',
    failureRef: widget.canonical.failureRef,
    recovery: widget.canonical.failureRecovery,
    copyBlob: widget.canonical.failureCopyBlob,
    onCopy: _copyText,
    onDismiss: () => widget.conversation.intents.send(
      DismissConversationFailure(widget.canonical.conversationId, ''),
    ),
  );
}

bool _hasProviders(BuildContext context) {
  try {
    ProviderScope.containerOf(context, listen: false);
    return true;
  } on Object {
    return false;
  }
}

/// Keep the room subscription alive even when its workcards scroll offscreen.
class _PrismRoomLiveSupervisor extends StatelessWidget {
  const _PrismRoomLiveSupervisor({required this.conversationId});

  final String conversationId;

  @override
  Widget build(BuildContext context) {
    if (!_hasProviders(context)) return const SizedBox.shrink();
    return Consumer(
      builder: (context, ref, _) {
        ref.watch(
          prismRoomRunsProvider(conversationId).select((s) => s.activeCount),
        );
        return const SizedBox.shrink();
      },
    );
  }
}
