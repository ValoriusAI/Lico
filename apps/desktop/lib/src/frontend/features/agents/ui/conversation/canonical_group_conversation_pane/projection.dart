import 'dart:convert';

import 'package:licoup/src/contracts/conversation_execution.dart';
import 'package:licoup/src/contracts/persistent_turn_diagnostic.dart';

import 'package:licoup/src/presentation/agents/agent_product_identity.dart';
import 'package:licoup/src/presentation/conversation/canonical_conversation_event_metadata.dart';
import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';

final class DynamicRoomStageProjection {
  const DynamicRoomStageProjection({
    this.activeTargets = const [],
    this.recentCastCount = 0,
    this.turnPhases = const {},
    this.parallelByAgent = const {},
  });

  final List<TargetCandidate> activeTargets;
  final int recentCastCount;
  final Map<String, PersistentTurnPhase> turnPhases;
  final Map<String, ({int count, int waiting})> parallelByAgent;
  int get parallelCount =>
      parallelByAgent.values.fold(0, (sum, item) => sum + item.count);
  bool get hasExternalSpecialists =>
      activeTargets.isNotEmpty || recentCastCount > 0;
}

DynamicRoomStageProjection resolveDynamicRoomStage({
  required CanonicalConversationProjection canonical,
  required PersistentTurnProjection turns,
  required List<TargetCandidate> rosterTargets,
  Iterable<PrismLiveRun> liveRuns = const [],
}) {
  final conversation = canonical.conversation;
  if (conversation == null || !conversation.group) {
    return const DynamicRoomStageProjection();
  }
  final members = {
    for (final m in conversation.activeAgentMemberships) m.id: m,
  };
  final byAgent = {for (final m in members.values) m.principal.agentId: m};
  final phases = <String, PersistentTurnPhase>{};
  if (turns.conversationId == conversation.id) {
    for (final turn in turns.memberships) {
      final id =
          members[turn.membershipId]?.principal.agentId ??
          turn.participantAgentId;
      if (id.isEmpty || phases[id] == PersistentTurnPhase.waiting) continue;
      if (phases[id] != PersistentTurnPhase.running ||
          turn.phase == PersistentTurnPhase.waiting) {
        phases[id] = turn.phase;
      }
    }
  }
  for (final event in canonical.canonicalEvents) {
    if (event.finalized || event.kind != ConversationEventKind.message) {
      continue;
    }
    final agent = members[event.authorMembershipId]?.principal.agentId ?? '';
    if (agent.isNotEmpty && phases[agent] == null) {
      phases[agent] = PersistentTurnPhase.running;
    }
  }
  final parallel = <String, ({int count, int waiting})>{};
  for (final run in liveRuns) {
    if (!run.isActive) continue;
    final agent = run.agentId.isNotEmpty
        ? run.agentId
        : (members[run.seatId]?.principal.agentId ?? run.seatId);
    final waiting = run.needsAttention || run.isAwaitingDependency;
    final prior = parallel[agent];
    parallel[agent] = (
      count: (prior?.count ?? 0) + 1,
      waiting: (prior?.waiting ?? 0) + (waiting ? 1 : 0),
    );
    if (phases[agent] != PersistentTurnPhase.waiting) {
      phases[agent] = waiting
          ? PersistentTurnPhase.waiting
          : PersistentTurnPhase.running;
    }
  }
  if ((canonical.sending || canonical.dispatchPending) &&
      conversation.assistantMembership != null) {
    final assistantAgent = conversation.assistantMembership!.principal.agentId;
    if (assistantAgent.isNotEmpty && phases[assistantAgent] == null) {
      phases[assistantAgent] = PersistentTurnPhase.running;
    }
  }
  // A backstage run may have no roster seat or installed runtime yet.
  final active = <TargetCandidate>[
    for (final agent in parallel.keys)
      rosterTargets
              .where((t) => t.target == agent || t.id == agent)
              .firstOrNull ??
          TargetCandidate.synthesizedHistory(agent),
  ];
  var recent = 0;
  final history = canonical.dynamicRoomHistory;
  final seen = parallel.keys.toSet();
  for (final target in rosterTargets) {
    final member = byAgent[target.target] ?? byAgent[target.id];
    if (member == null) {
      continue;
    }
    final isAssistant = member.id == conversation.assistantMembershipId;
    final agent = member.principal.agentId;
    if (!seen.add(agent)) continue;
    final phase = phases[agent];
    final working =
        history.isActive(agent) ||
        phase == PersistentTurnPhase.running ||
        phase == PersistentTurnPhase.waiting;
    if (working) {
      active.add(target);
    } else if (!isAssistant && history.participated(member)) {
      recent++;
    }
  }
  return DynamicRoomStageProjection(
    activeTargets: active,
    parallelByAgent: parallel,
    recentCastCount: recent,
    turnPhases: phases,
  );
}

Iterable<AgentConversationMessage> _dynamicRoomMessages(
  ClientConversationEvent event,
  Map<String, dynamic> metadata,
  DynamicRoomHistory history,
  LicoStrings strings,
) sync* {
  final kind = metadata['kind'];
  final posture = metadata['posture'];
  final name = metadata['displayName'];
  final agentId = metadata['agentId'];
  final agent = agentId is String ? agentId.trim() : '';
  final label = name is String && name.trim().isNotEmpty ? name.trim() : agent;
  final pending = kind == DynamicRoomHistory.summon;
  final createdAt = _iso(event.createdAtUnixMs);
  if (kind == DynamicRoomHistory.promoted ||
      (pending && (posture == 'speech' || posture == 'workcard'))) {
    final openSummon = history.isOpen(event.id);
    if (pending && posture == 'workcard' && !openSummon) return;
    final files = metadata['promotedFiles'];
    yield AgentConversationMessage(
      id: event.id,
      stableIdentity: event.id,
      role: 'event',
      cardType: 'availability',
      createdAt: createdAt,
      text: !pending
          ? strings.dynamicRoomSandboxPromoted(files is List ? files.length : 0)
          : posture == 'speech'
          ? strings.dynamicRoomSummonedSpeech(label)
          : strings.dynamicRoomSummonedWorkcard(label),
    );
    if (!openSummon) return;
  }
  if (posture != 'speech' && posture != 'workcard') return;
  final failed = metadata['ok'] == false;
  final failure = metadata['failure'];
  final code = failure is Map ? failure['code'] : failure;
  final reason = failure is Map ? failure['message'] : null;
  final failureDetail = !failed
      ? ''
      : reason is String && reason.trim().isNotEmpty
      ? redactConversationPaths(reason)
      : code is String && RegExp(r'^[\w.-]+$').hasMatch(code)
      ? code
      : '';
  final output = pending
      ? ''
      : event.parts
            .where((part) => part.kind == ConversationEventPartKind.text)
            .map((part) => part.content)
            .join()
            .trim();
  final model = metadata['model'] is String
      ? (metadata['model'] as String).trim()
      : '';
  final reasoningEffort = metadata['reasoningEffort'] is String
      ? (metadata['reasoningEffort'] as String).trim()
      : '';
  final permissionMode = metadata['permissionMode'] is String
      ? (metadata['permissionMode'] as String).trim()
      : '';
  if (!pending && posture == 'speech') {
    yield AgentConversationMessage(
      id: event.id,
      stableIdentity: event.id,
      role: 'assistant',
      participantAgentId: agent,
      participantLabel: label,
      participantRole: 'specialist',
      runtimeModel: model,
      runtimeReasoningEffort: reasoningEffort,
      runtimePermissionMode: permissionMode,
      createdAt: createdAt,
      text: failureDetail.isNotEmpty
          ? failureDetail
          : output.isNotEmpty
          ? output
          : failed
          ? strings.lifecycleFailed
          : strings.lifecycleCompleted,
    );
    return;
  }
  final changedFiles = metadata['changedFiles'];
  final diff = metadata['diffStat'] is String
      ? (metadata['diffStat'] as String).trim()
      : '';
  final summary = diff
      .split('\n')
      .last
      .trim()
      .replaceFirst(RegExp(r'^\d+ files? changed,?\s*'), '');
  final prismRunId = history.prismRunIdFor(metadata);
  final status = pending
      ? RoomWorkStatus.running
      : metadata['escalation'] is Map
      ? RoomWorkStatus.escalated
      : failed
      ? RoomWorkStatus.failed
      : RoomWorkStatus.completed;
  final diagnostics = <String>{
    if (failed && code is String) code,
    for (final part in event.parts)
      if (_isFailureDiagnosticPart(part))
        _canonicalGroupPartPresentation(part).cardTitle,
  };
  final identity = prismRunId != null
      ? 'dynamic-room-workcard:$prismRunId'
      : (pending ? '${event.id}:workcard' : event.id);
  yield AgentConversationMessage(
    id: identity,
    stableIdentity: identity,
    role: 'event',
    cardType: 'dynamic-room.workcard',
    workcard: (model: model, status: status),
    workcardReasoningEffort: reasoningEffort,
    workcardPermissionMode: permissionMode,
    prismRunId: prismRunId,
    participantAgentId: agent,
    participantLabel: label,
    createdAt: createdAt,
    cardTitle: switch (status) {
      RoomWorkStatus.running => strings.dynamicRoomWorking,
      RoomWorkStatus.escalated => strings.dynamicRoomEscalated,
      RoomWorkStatus.failed => strings.lifecycleFailed,
      RoomWorkStatus.completed => strings.lifecycleCompletedShort,
    },
    cardSubtitle: [
      if (failureDetail.isNotEmpty) failureDetail,
      if (changedFiles is List && changedFiles.isNotEmpty)
        strings.dynamicRoomChangedFiles(changedFiles.length),
      if (summary.isNotEmpty) summary,
    ].join(' · '),
    text: <String>{
      if (failureDetail.isNotEmpty) failureDetail,
      for (final diagnostic in diagnostics)
        if (RegExp(r'^[\w.-]+$').hasMatch(diagnostic)) diagnostic,
      if (output.isNotEmpty &&
          output != '$label completed the task.' &&
          output != '$label could not complete the task.')
        output,
      if (diff.contains('\n')) '```diff\n$diff\n```',
    }.join('\n\n'),
  );
}

String _iso(int unixMs) => unixMs <= 0
    ? ''
    : DateTime.fromMillisecondsSinceEpoch(
        unixMs,
        isUtc: true,
      ).toIso8601String();

/// Current-adapter seats for the group roster. Memberships whose Agent is no
/// longer packaged, including leftover Kimi Desktop records, stay in the
/// Canonical store and transcript; they are not synthesized back onto the
/// roster.
List<TargetCandidate> resolveCanonicalGroupParticipantTargets(
  ClientConversation conversation,
  List<TargetCandidate> targets,
) {
  final resolved = <TargetCandidate>[];
  for (final membership in conversation.activeAgentMemberships) {
    final target = canonicalGroupParticipantTarget(
      targets,
      membership.principal.agentId,
    );
    if (target != null) {
      resolved.add(target);
      continue;
    }
    final agentId = membership.principal.agentId.trim();
    // Synthesize a seat only for a recognized, current adapter. Retired
    // adapters and unknown ids keep their Membership and Events in the
    // Canonical store but never reappear on the roster.
    if (agentId.isEmpty ||
        !_canonicalGroupRosterShowsAgent(agentId) ||
        agentProductDisplayName(agentId) == null) {
      continue;
    }
    final displayName = membership.principal.displayName.trim();
    resolved.add(
      TargetCandidate(
        target: agentId,
        label: displayName.isEmpty ? agentId : displayName,
        kind: 'conversation-member',
        status: TargetCandidateStatus.synthesizedMembership,
        configured: false,
        confidence: 1,
        adapterStatus: 'runtime-unavailable',
        scanSource: 'canonical-conversation',
      ),
    );
  }
  return List<TargetCandidate>.unmodifiable(resolved);
}

/// The one member count every surface agrees on: the local owner seat plus
/// the roster-resolved member seats, so the sidebar row, the group profile
/// card and the conversation header never report different numbers for one
/// conversation. Retired-adapter memberships stay in the store but count
/// nowhere, exactly like they never appear on the roster.
int resolveCanonicalGroupSummaryMemberCount(
  ClientConversationSummary conversation,
  List<TargetCandidate> targets,
) {
  final resolved = resolveCanonicalGroupSummaryMemberTargets(
    conversation.memberAgentIds,
    targets,
  );
  final seen = <String>{};
  var count = conversation.hasLocalOwner ? 1 : 0;
  for (final target in resolved) {
    final key = target.target.trim().isEmpty ? target.id : target.target;
    if (seen.add(key)) count++;
  }
  return count;
}

List<TargetCandidate> resolveCanonicalGroupOrderedParticipantTargets(
  ClientConversation conversation,
  List<TargetCandidate> targets,
  List<String> orderedAgentIds,
) {
  if (orderedAgentIds.isEmpty) return const [];
  final resolved = <TargetCandidate>[];
  final seen = <String>{};
  for (final agentId in orderedAgentIds) {
    final target = canonicalGroupParticipantTarget(targets, agentId);
    if (target == null) continue;
    final key = target.target.trim().isEmpty ? target.id : target.target;
    if (!seen.add(key)) continue;
    resolved.add(target);
  }
  return List<TargetCandidate>.unmodifiable(resolved);
}

/// Mosaic seats for a conversation-list summary: resolves the stored member
/// agent ids (join order) against the live catalog, synthesizing seats for
/// current adapters the catalog does not expose — the same rule the pane
/// roster applies to memberships.
List<TargetCandidate> resolveCanonicalGroupSummaryMemberTargets(
  List<String> memberAgentIds,
  List<TargetCandidate> targets,
) {
  final resolved = <TargetCandidate>[];
  for (final agentId in memberAgentIds) {
    final target = canonicalGroupParticipantTarget(targets, agentId);
    if (target != null) {
      resolved.add(target);
      continue;
    }
    final id = agentId.trim();
    if (id.isEmpty ||
        !_canonicalGroupRosterShowsAgent(id) ||
        agentProductDisplayName(id) == null) {
      continue;
    }
    resolved.add(
      TargetCandidate(
        target: id,
        label: id,
        kind: 'conversation-member',
        status: TargetCandidateStatus.synthesizedMembership,
        configured: false,
        confidence: 1,
        adapterStatus: 'runtime-unavailable',
        scanSource: 'canonical-conversation',
      ),
    );
  }
  return List<TargetCandidate>.unmodifiable(resolved);
}

/// Live catalog match for a group member. Retired adapters and synthesized
/// placeholders are omitted so the roster only shows Agents that still have
/// a current adapter.
TargetCandidate? canonicalGroupParticipantTarget(
  List<TargetCandidate> targets,
  String agentId,
) {
  final id = agentId.trim();
  if (id.isEmpty || !_canonicalGroupRosterShowsAgent(id)) {
    return null;
  }
  for (final candidate in targets) {
    if ((candidate.target == id || candidate.id == id) &&
        _canonicalGroupRosterShowsTarget(candidate)) {
      return candidate;
    }
  }
  final brand = canonicalAgentBrandKey(id);
  if (brand != null) {
    for (final candidate in targets) {
      if ((canonicalAgentBrandKey(candidate.target) == brand ||
              canonicalAgentBrandKey(candidate.id) == brand) &&
          _canonicalGroupRosterShowsTarget(candidate)) {
        return candidate;
      }
    }
  }
  return null;
}

bool _canonicalGroupRosterShowsTarget(TargetCandidate target) {
  if (target.manual) return true;
  if (target.status == TargetCandidateStatus.synthesizedMembership) {
    return false;
  }
  return _canonicalGroupRosterShowsAgent(target.target) &&
      _canonicalGroupRosterShowsAgent(target.id);
}

bool _canonicalGroupRosterShowsAgent(String agentId) =>
    !isRetiredAgentProduct(agentId);

ClientConversationMembership? canonicalGroupAgentMembership(
  ClientConversation conversation,
  TargetCandidate target,
) {
  // Exact adapter-target matches bind directly; a candidate's record id may
  // collide with a retired adapter's membership id, so the id fallback skips
  // retired adapters instead of reviving them.
  for (final membership in conversation.activeAgentMemberships) {
    if (membership.principal.agentId == target.target) return membership;
  }
  for (final membership in conversation.activeAgentMemberships) {
    final agentId = membership.principal.agentId;
    if (agentId == target.id && _canonicalGroupRosterShowsAgent(agentId)) {
      return membership;
    }
  }
  return null;
}

AgentConversationSession canonicalGroupConversationSession(
  ClientConversation conversation,
  List<ClientConversationEvent> events,
  LicoStrings strings, {
  DynamicRoomHistory? dynamicRoomHistory,
  Set<String> activeTurnHandles = const <String>{},
  Map<String, String>? outEventIdByMessageId,
}) {
  final history = dynamicRoomHistory ?? DynamicRoomHistory(events);
  final memberships = {
    for (final membership in conversation.memberships)
      membership.id: membership,
  };
  final membershipsByPrincipal = {
    for (final membership in conversation.memberships)
      membership.principal.id: membership,
  };
  final failedSourceEventIds = {
    for (final event in events)
      if (event.finalized &&
          event.causationId.trim().isNotEmpty &&
          event.parts.any(_isFailureDiagnosticPart))
        event.causationId.trim(),
  };
  final resolvedDecisionsByTaskId =
      <String, ({String choiceId, String note})>{};
  for (final event in events) {
    for (final part in event.parts) {
      final response = _decisionResponseMetadata(part);
      if (response != null) {
        resolvedDecisionsByTaskId[response.taskId] = (
          choiceId: response.choiceId,
          note: response.note,
        );
      }
    }
  }
  final messages = <AgentConversationMessage>[];
  void addMessage(AgentConversationMessage message, String sourceEventId) {
    messages.add(message);
    if (outEventIdByMessageId != null) {
      outEventIdByMessageId[message.id] = sourceEventId;
    }
  }

  for (final event in events) {
    // Thread replies render inline under their Thread root, never as top-level
    // bubbles in the main chat timeline.
    if (event.threadRootEventId.trim().isNotEmpty) {
      continue;
    }
    final threadNotice = _threadNoticeMetadata(event);
    if (threadNotice != null) {
      final author = memberships[event.authorMembershipId];
      final user = author?.principal.kind == ConversationPrincipalKind.human;
      final agentId = user
          ? ''
          : (author?.principal.agentId.trim().isNotEmpty == true
                ? author!.principal.agentId.trim()
                : threadNotice.agentId);
      final displayName = user
          ? strings.you
          : (author?.principal.displayName.trim().isNotEmpty == true
                ? author!.principal.displayName.trim()
                : threadNotice.authorName.isNotEmpty
                ? threadNotice.authorName
                : agentId);
      final fallbackText = _plainEventText(event);
      final summary = threadNotice.summary.isNotEmpty
          ? threadNotice.summary
          : fallbackText;
      final payload = <String, dynamic>{
        'threadRootEventId': threadNotice.threadRootEventId,
        'targetEventId': threadNotice.targetEventId,
        'summary': summary,
        'authorIsUser': user,
        if (agentId.isNotEmpty) 'agentId': agentId,
        if (displayName.isNotEmpty) 'authorName': displayName,
      };
      addMessage(
        AgentConversationMessage(
          id: event.id,
          stableIdentity: event.id,
          role: 'event',
          cardType: 'dynamic-room.thread-notice',
          createdAt: _iso(event.createdAtUnixMs),
          text: jsonEncode(payload),
          participantAgentId: agentId,
          participantLabel: displayName,
        ),
        event.id,
      );
      continue;
    }
    final metadata = history.metadataFor(event.id);
    if (metadata != null) {
      for (final msg in _dynamicRoomMessages(
        event,
        metadata,
        history,
        strings,
      )) {
        addMessage(msg, event.id);
      }
      continue;
    }
    if (event.kind == ConversationEventKind.message &&
        event.parts.any((part) => _decisionResponseMetadata(part) != null)) {
      continue;
    }
    final author = memberships[event.authorMembershipId];
    if (event.kind != ConversationEventKind.message) {
      final presentation = _canonicalGroupEventPresentation(
        event,
        memberships: memberships,
        membershipsByPrincipal: membershipsByPrincipal,
        strings: strings,
      );
      addMessage(
        AgentConversationMessage(
          id: event.id,
          role: 'event',
          text: presentation.detail,
          createdAt: _iso(event.createdAtUnixMs),
          layer: AgentConversationSemanticLayer.execution,
          cardType: event.kind.wireName,
          cardTitle: presentation.title,
          stableIdentity: event.id,
        ),
        event.id,
      );
      continue;
    }
    final user = author?.principal.kind == ConversationPrincipalKind.human;
    final participantRole = user
        ? ''
        : (author != null && author.id == conversation.assistantMembershipId
              ? 'assistant'
              : 'member');
    final decisionRequest = _decisionRequestMetadata(event);
    if (decisionRequest != null) {
      final taskId = (decisionRequest['taskId'] ?? '').toString().trim();
      final resolved = resolvedDecisionsByTaskId[taskId];
      final enriched = <String, dynamic>{
        ...decisionRequest,
        'conversationId': event.conversationId,
        'sequence': event.sequence,
        if (resolved != null) ...{
          'status': 'resolved',
          'resolvedChoiceId': resolved.choiceId,
          if (resolved.note.isNotEmpty) 'resolvedNote': resolved.note,
        },
      };
      addMessage(
        AgentConversationMessage(
          id: event.id,
          role: user ? 'user' : 'assistant',
          text: jsonEncode(enriched),
          createdAt: _iso(event.createdAtUnixMs),
          layer: AgentConversationSemanticLayer.thread,
          cardType: 'decision-request-card',
          cardTitle: taskId,
          stableIdentity: event.id,
          participantAgentId: user
              ? ''
              : author?.principal.agentId.trim() ?? '',
          participantLabel: user
              ? ''
              : author?.principal.displayName.trim() ?? '',
          participantRole: participantRole,
          runtimeModel: user ? '' : event.runtimeModel,
          runtimeReasoningEffort: user ? '' : event.runtimeReasoningEffort,
          runtimePermissionMode: user ? '' : event.runtimePermissionMode,
        ),
        event.id,
      );
      continue;
    }
    // Assistant-authored Prism `handoff` prompts belong inside the Subagent's
    // parallel overview card disclosure ("传入提示词"), never as raw bubbles
    // cluttering the main conversation timeline.
    if (!user && isCanonicalHandoffPromptEvent(event)) {
      continue;
    }
    final correlationId = event.correlationId.trim();
    final turnIdentity = correlationId.isEmpty ? '' : correlationId;
    final executionReference = !user && correlationId.isNotEmpty
        ? ConversationExecutionReference(
            conversationId: event.conversationId,
            membershipId: event.authorMembershipId,
            turnHandle: correlationId,
          )
        : null;
    var processIndex = 0;
    final textChunks = <String>[];
    // Posted image Event Parts collect here and land on the flushed text
    // message as typed attachments — the same message shape the pending
    // composer draft renders. An image-only post flushes no text, so its
    // images close the event as a standalone message instead.
    final pendingImages = <AgentConversationImageAttachment>[];
    var completedSnapshotPending = false;
    var completedSnapshotBase = '';
    var insideMessageUnit = false;
    String? currentMessageUnit;
    var textCreatedAt = event.createdAtUnixMs;
    var textFlush = 0;
    AgentConversationReplyTerminalState? terminalState;
    final emittedThreadTexts = <String>[];
    String? completedReplayText;
    var completedReplayCreatedAt = event.createdAtUnixMs;

    void flushText() {
      if (textChunks.isEmpty) return;
      final text = textChunks.join();
      if (text.trim().isEmpty && pendingImages.isEmpty) {
        textChunks.clear();
        return;
      }
      final unit = currentMessageUnit;
      if (unit != null &&
          unit.startsWith('completed:') &&
          pendingImages.isEmpty &&
          emittedThreadTexts.isNotEmpty &&
          emittedThreadTexts.last == text.trim()) {
        textChunks.clear();
        completedSnapshotPending = false;
        return;
      }
      final identity = textFlush == 0
          ? (executionReference == null ? event.id : '$correlationId-assistant')
          : '${event.id}:text:$textFlush';
      addMessage(
        AgentConversationMessage(
          id: identity,
          role: user ? 'user' : 'assistant',
          text: text,
          createdAt: _iso(textCreatedAt),
          layer: AgentConversationSemanticLayer.thread,
          stableIdentity: identity,
          images: List<AgentConversationImageAttachment>.unmodifiable(
            pendingImages,
          ),
          participantAgentId: user
              ? ''
              : author?.principal.agentId.trim() ?? '',
          participantLabel: user
              ? ''
              : author?.principal.displayName.trim() ?? '',
          participantRole: participantRole,
          runtimeModel: user ? '' : event.runtimeModel,
          runtimeReasoningEffort: user ? '' : event.runtimeReasoningEffort,
          runtimePermissionMode: user ? '' : event.runtimePermissionMode,
          executionReference: executionReference,
          deliveryState: user && failedSourceEventIds.contains(event.id)
              ? AgentConversationMessageDeliveryState.failed
              : AgentConversationMessageDeliveryState.ordinary,
        ),
        event.id,
      );
      emittedThreadTexts.add(text.trim());
      textChunks.clear();
      pendingImages.clear();
      completedSnapshotPending = false;
      textFlush += 1;
    }

    for (final eventPart in event.parts) {
      if (eventPart.kind == ConversationEventPartKind.metadata) {
        try {
          final decoded = jsonDecode(eventPart.content);
          if (decoded is Map &&
              decoded['event'] == 'agent.message.completed' &&
              decoded['payload'] is Map) {
            final payload = decoded['payload'] as Map;
            final rawText = payload['text'];
            if (rawText is String && rawText.trim().isNotEmpty) {
              var resolved = rawText;
              if (rawText.trimLeft().startsWith('{')) {
                try {
                  final inner = jsonDecode(rawText);
                  if (inner is Map) {
                    final nested = inner['replyText'] ?? inner['reply_text'];
                    if (nested is String && nested.trim().isNotEmpty) {
                      resolved = nested;
                    } else {
                      resolved = '';
                    }
                  }
                } on Object {
                  resolved = '';
                }
              }
              if (resolved.trim().isNotEmpty) {
                completedReplayText = resolved;
                if (eventPart.createdAtUnixMs != 0) {
                  completedReplayCreatedAt = eventPart.createdAtUnixMs;
                }
              }
            }
          }
        } on Object {
          // Non-JSON metadata carries no recoverable reply text.
        }
      }
      if (_isCanonicalRuntimeReplayPart(eventPart)) {
        continue;
      }
      if (eventPart.kind == ConversationEventPartKind.image) {
        final attachment = _canonicalGroupImageAttachment(eventPart);
        if (attachment != null) {
          pendingImages.add(attachment);
          continue;
        }
        // Unreadable attachment metadata keeps the generic card fallback so
        // the part still surfaces instead of vanishing.
      }
      if (eventPart.kind == ConversationEventPartKind.text) {
        if (completedSnapshotPending &&
            (eventPart.content == completedSnapshotBase ||
                eventPart.content.trim() == completedSnapshotBase.trim())) {
          completedSnapshotPending = false;
          continue;
        }
        completedSnapshotPending = false;
        if (textChunks.isEmpty && eventPart.createdAtUnixMs != 0) {
          textCreatedAt = eventPart.createdAtUnixMs;
        }
        textChunks.add(eventPart.content);
        continue;
      }
      final messageUnit = _canonicalMessageUnit(eventPart);
      if (messageUnit != null) {
        flushText();
        currentMessageUnit = messageUnit;
        completedSnapshotPending = false;
        insideMessageUnit = true;
        continue;
      }
      var presentation = _canonicalGroupPartPresentation(eventPart);
      if (presentation.cardType == 'lifecycle') {
        terminalState = switch (presentation.text) {
          'completed' => AgentConversationReplyTerminalState.completed,
          'failed' => AgentConversationReplyTerminalState.failed,
          'cancelled' => AgentConversationReplyTerminalState.cancelled,
          _ => terminalState,
        };
      }
      if (presentation.cardType == 'continuity-task-card') {
        try {
          final decoded = jsonDecode(presentation.text);
          if (decoded is Map) {
            decoded['sequence'] = event.sequence;
            presentation = (
              cardType: presentation.cardType,
              cardTitle: presentation.cardTitle,
              text: jsonEncode(decoded),
            );
          }
        } on Object {
          // Keep the stored part text when the metadata is not an object.
        }
      }
      if (!insideMessageUnit && presentation.cardType != 'lifecycle') {
        flushText();
      }
      if (presentation.cardTitle == 'lifecycle.completed') {
        completedSnapshotPending = true;
        completedSnapshotBase = textChunks.join();
      }
      final stableIdentity = turnIdentity.isEmpty
          ? event.id
          : presentation.cardType == 'lifecycle'
          ? '$turnIdentity-lifecycle'
          : '$turnIdentity-process-${processIndex++}';
      addMessage(
        AgentConversationMessage(
          id: eventPart.id.isEmpty
              ? '${event.id}:${eventPart.ordinal}'
              : eventPart.id,
          role: user
              ? 'user'
              : presentation.cardTitle == 'lifecycle.failed'
              ? 'error'
              : presentation.cardType,
          text: presentation.text,
          createdAt: _iso(
            eventPart.createdAtUnixMs == 0
                ? event.createdAtUnixMs
                : eventPart.createdAtUnixMs,
          ),
          layer: AgentConversationSemanticLayer.execution,
          cardType: presentation.cardType,
          cardTitle: presentation.cardTitle,
          stableIdentity: stableIdentity,
          participantAgentId: user
              ? ''
              : author?.principal.agentId.trim() ?? '',
          participantLabel: user
              ? ''
              : author?.principal.displayName.trim() ?? '',
          participantRole: participantRole,
          runtimeModel: user ? '' : event.runtimeModel,
          runtimeReasoningEffort: user ? '' : event.runtimeReasoningEffort,
          runtimePermissionMode: user ? '' : event.runtimePermissionMode,
          executionReference: executionReference,
          deliveryState: user && failedSourceEventIds.contains(event.id)
              ? AgentConversationMessageDeliveryState.failed
              : AgentConversationMessageDeliveryState.ordinary,
        ),
        event.id,
      );
    }
    flushText();
    final recoveredReply = completedReplayText;
    if (!user && event.finalized && recoveredReply != null) {
      final normalized = recoveredReply.trim();
      final alreadyEmitted = emittedThreadTexts.any(
        (text) => text == normalized || text.contains(normalized),
      );
      if (!alreadyEmitted && normalized.isNotEmpty) {
        const identity = ':completed-reply';
        addMessage(
          AgentConversationMessage(
            id: '${event.id}$identity',
            role: 'assistant',
            text: recoveredReply,
            createdAt: _iso(completedReplayCreatedAt),
            layer: AgentConversationSemanticLayer.thread,
            stableIdentity: '${event.id}$identity',
            participantAgentId: author?.principal.agentId.trim() ?? '',
            participantLabel: author?.principal.displayName.trim() ?? '',
            participantRole: participantRole,
            runtimeModel: event.runtimeModel,
            runtimeReasoningEffort: event.runtimeReasoningEffort,
            runtimePermissionMode: event.runtimePermissionMode,
            executionReference: executionReference,
          ),
          event.id,
        );
        textFlush += 1;
      }
    }
    if (!user &&
        event.finalized &&
        textFlush == 0 &&
        pendingImages.isEmpty &&
        terminalState != null) {
      final identity = executionReference == null
          ? event.id
          : '$correlationId-assistant';
      addMessage(
        AgentConversationMessage(
          id: identity,
          role: 'assistant',
          text: '',
          createdAt: _iso(event.createdAtUnixMs),
          stableIdentity: identity,
          participantAgentId: author?.principal.agentId.trim() ?? '',
          participantLabel: author?.principal.displayName.trim() ?? '',
          participantRole: participantRole,
          runtimeModel: user ? '' : event.runtimeModel,
          runtimeReasoningEffort: user ? '' : event.runtimeReasoningEffort,
          runtimePermissionMode: user ? '' : event.runtimePermissionMode,
          executionReference: executionReference,
          replyTerminalState: terminalState,
        ),
        event.id,
      );
    }
    if (!user &&
        !event.finalized &&
        textFlush == 0 &&
        pendingImages.isEmpty &&
        (correlationId.isEmpty || !activeTurnHandles.contains(correlationId))) {
      final identity = executionReference == null
          ? '${event.id}:waiting'
          : '$correlationId-assistant';
      addMessage(
        AgentConversationMessage(
          id: identity,
          role: 'assistant',
          text: '',
          createdAt: _iso(event.createdAtUnixMs),
          layer: AgentConversationSemanticLayer.thread,
          stableIdentity: identity,
          participantAgentId: author?.principal.agentId.trim() ?? '',
          participantLabel: author?.principal.displayName.trim() ?? '',
          participantRole: participantRole,
          runtimeModel: event.runtimeModel,
          runtimeReasoningEffort: event.runtimeReasoningEffort,
          runtimePermissionMode: event.runtimePermissionMode,
          executionReference: executionReference,
          waitingForReply: true,
        ),
        event.id,
      );
    }
    if (pendingImages.isNotEmpty) {
      final identity = executionReference == null
          ? event.id
          : '$correlationId-assistant';
      addMessage(
        AgentConversationMessage(
          id: identity,
          role: user ? 'user' : 'assistant',
          text: '',
          createdAt: _iso(event.createdAtUnixMs),
          layer: AgentConversationSemanticLayer.thread,
          stableIdentity: identity,
          images: List<AgentConversationImageAttachment>.unmodifiable(
            pendingImages,
          ),
          participantAgentId: user
              ? ''
              : author?.principal.agentId.trim() ?? '',
          participantLabel: user
              ? ''
              : author?.principal.displayName.trim() ?? '',
          participantRole: participantRole,
          runtimeModel: user ? '' : event.runtimeModel,
          runtimeReasoningEffort: user ? '' : event.runtimeReasoningEffort,
          runtimePermissionMode: user ? '' : event.runtimePermissionMode,
          executionReference: executionReference,
        ),
        event.id,
      );
      pendingImages.clear();
    }
  }
  return AgentConversationSession(
    id: conversation.id,
    agentId: conversation.activeAgentMemberships.isEmpty
        ? ''
        : conversation.activeAgentMemberships.first.principal.agentId,
    title: conversation.title,
    createdAt: _iso(conversation.createdAtUnixMs),
    updatedAt: _iso(conversation.updatedAtUnixMs),
    messages: List<AgentConversationMessage>.unmodifiable(messages),
    nativeSessionId: conversation.id,
    adapterId: 'canonical-conversation',
    sourceKind: 'canonical-conversation',
    sourceClient: 'licoup',
    sourceClientLabel: 'Lico',
    native: false,
    readOnly: false,
    messageCount: conversation.eventCount,
    sourceMessageCount: conversation.eventCount,
    historyTruncated: conversation.eventCount > events.length,
  );
}

/// against the loaded [events] resolve; anything else returns unchanged so
/// the store layer fails closed instead of acting on a fabricated id.
String resolveCanonicalGroupSourceEventId(
  String messageId,
  List<ClientConversationEvent> events,
) {
  final trimmed = messageId.trim();
  if (trimmed.isEmpty) return messageId;
  for (final event in events) {
    if (event.id == trimmed) return event.id;
  }
  for (final suffix in const [':text:', ':completed-reply', ':waiting']) {
    final separator = trimmed.indexOf(suffix);
    if (separator > 0) {
      final base = trimmed.substring(0, separator);
      for (final event in events) {
        if (event.id == base) return event.id;
      }
    }
  }
  const assistantSuffix = '-assistant';
  if (trimmed.endsWith(assistantSuffix)) {
    final correlation = trimmed.substring(
      0,
      trimmed.length - assistantSuffix.length,
    );
    if (correlation.isNotEmpty) {
      for (final event in events) {
        if (event.correlationId.trim() == correlation) return event.id;
      }
    }
  }
  return messageId;
}

/// Lightweight reference to any canonical group message (top-level or Thread
/// reply) for Telegram-style quote-replies and quote previews.
final class CanonicalGroupMessageRef {
  const CanonicalGroupMessageRef({
    required this.eventId,
    this.threadRootEventId = '',
    this.replyToEventId = '',
    required this.authorIsUser,
    this.authorAgentId = '',
    required this.authorName,
    required this.excerpt,
    this.images = const <AgentConversationImageAttachment>[],
  });

  final String eventId;
  final String threadRootEventId;
  final String replyToEventId;
  final bool authorIsUser;
  final String authorAgentId;
  final String authorName;
  final String excerpt;
  final List<AgentConversationImageAttachment> images;

  /// The Thread root targeted when replying to this message.
  String get resolvedThreadRootId =>
      threadRootEventId.trim().isNotEmpty ? threadRootEventId.trim() : eventId;
}

/// Parsed payload for a top-level `dynamic-room.thread-notice` jump reminder.
final class CanonicalGroupThreadNotice {
  const CanonicalGroupThreadNotice({
    required this.eventId,
    required this.threadRootEventId,
    required this.targetEventId,
    required this.summary,
    required this.authorIsUser,
    required this.authorAgentId,
    required this.authorName,
  });

  final String eventId;
  final String threadRootEventId;
  final String targetEventId;
  final String summary;
  final bool authorIsUser;
  final String authorAgentId;
  final String authorName;

  static CanonicalGroupThreadNotice? fromMessage(
    AgentConversationMessage message,
  ) {
    if (message.cardType != 'dynamic-room.thread-notice') return null;
    try {
      final decoded = jsonDecode(message.text);
      if (decoded is! Map) return null;
      final rootId = (decoded['threadRootEventId'] ?? '').toString().trim();
      final targetId = (decoded['targetEventId'] ?? '').toString().trim();
      if (rootId.isEmpty && targetId.isEmpty) return null;
      return CanonicalGroupThreadNotice(
        eventId: message.id,
        threadRootEventId: rootId,
        targetEventId: targetId,
        summary: (decoded['summary'] ?? '').toString().trim(),
        authorIsUser: decoded['authorIsUser'] == true,
        authorAgentId: (decoded['agentId'] ?? message.participantAgentId)
            .toString()
            .trim(),
        authorName: (decoded['authorName'] ?? message.participantLabel)
            .toString()
            .trim(),
      );
    } on Object {
      return null;
    }
  }
}

/// One reply item inside a group conversation Thread.
final class CanonicalGroupThreadReply {
  const CanonicalGroupThreadReply({
    required this.eventId,
    required this.threadRootEventId,
    this.replyToEventId = '',
    required this.authorIsUser,
    this.authorAgentId = '',
    required this.authorName,
    this.authorRole = '',
    required this.text,
    required this.createdAtUnixMs,
    this.correlationId = '',
    this.explicitRunId = '',
    this.isWorkcard = false,
    this.cardTitle = '',
    this.cardSubtitle = '',
    this.waitingForReply = false,
    this.images = const <AgentConversationImageAttachment>[],
  });

  final String eventId;
  final String threadRootEventId;
  final String replyToEventId;
  final bool authorIsUser;
  final String authorAgentId;
  final String authorName;
  final String authorRole;
  final String text;
  final int createdAtUnixMs;
  final String correlationId;

  /// Explicit Prism run ID carried via workcard or metadata (`runId`).
  final String explicitRunId;

  /// Whether this entry is a workcard/summon/execution entry that hides when
  /// the user toggles `canonical-group-workcards-toggle`.
  final bool isWorkcard;
  final String cardTitle;
  final String cardSubtitle;
  final bool waitingForReply;
  final List<AgentConversationImageAttachment> images;

  CanonicalGroupMessageRef toMessageRef() => CanonicalGroupMessageRef(
    eventId: eventId,
    threadRootEventId: threadRootEventId,
    replyToEventId: replyToEventId,
    authorIsUser: authorIsUser,
    authorAgentId: authorAgentId,
    authorName: authorName,
    excerpt: _singleLineExcerpt(text.isNotEmpty ? text : cardSubtitle),
    images: images,
  );
}

typedef CanonicalGroupThreadReplier = ({
  bool isUser,
  String agentId,
  String displayName,
});

/// All replies belonging to one top-level Thread root event.
final class CanonicalGroupThreadProjection {
  const CanonicalGroupThreadProjection({
    required this.rootEventId,
    required this.replies,
  });

  final String rootEventId;
  final List<CanonicalGroupThreadReply> replies;

  List<CanonicalGroupThreadReply> visibleReplies({
    required bool hideWorkcards,
  }) => hideWorkcards
      ? [
          for (final reply in replies)
            if (!reply.isWorkcard) reply,
        ]
      : replies;

  List<CanonicalGroupThreadReplier> replierIdentities({
    required bool hideWorkcards,
  }) {
    final seen = <String>{};
    final result = <CanonicalGroupThreadReplier>[];
    for (final reply in visibleReplies(hideWorkcards: hideWorkcards)) {
      final key = reply.authorIsUser
          ? 'user'
          : (reply.authorAgentId.isNotEmpty
                ? 'agent:${reply.authorAgentId}'
                : 'name:${reply.authorName}');
      if (seen.add(key)) {
        result.add((
          isUser: reply.authorIsUser,
          agentId: reply.authorAgentId,
          displayName: reply.authorName,
        ));
      }
    }
    return result;
  }

  int latestReplyUnixMs({required bool hideWorkcards}) {
    var latest = 0;
    for (final reply in visibleReplies(hideWorkcards: hideWorkcards)) {
      if (reply.createdAtUnixMs > latest) latest = reply.createdAtUnixMs;
    }
    return latest;
  }
}

/// Complete Thread & quote-reference index derived from a canonical room's
/// loaded events.
final class CanonicalGroupThreadsProjection {
  const CanonicalGroupThreadsProjection({
    this.threadsByRootId = const {},
    this.refsByEventId = const {},
    this.signature = 0,
  });

  final Map<String, CanonicalGroupThreadProjection> threadsByRootId;
  final Map<String, CanonicalGroupMessageRef> refsByEventId;
  final int signature;
}

CanonicalGroupThreadsProjection projectCanonicalGroupThreads(
  ClientConversation conversation,
  List<ClientConversationEvent> events,
  LicoStrings strings, {
  DynamicRoomHistory? dynamicRoomHistory,
}) {
  final history = dynamicRoomHistory ?? DynamicRoomHistory(events);
  final memberships = {
    for (final membership in conversation.memberships)
      membership.id: membership,
  };
  final refsByEventId = <String, CanonicalGroupMessageRef>{};
  final repliesByRoot = <String, List<CanonicalGroupThreadReply>>{};
  var sigHash = 0;

  for (final event in events) {
    if (_threadNoticeMetadata(event) != null) continue;
    if (event.kind == ConversationEventKind.message &&
        event.parts.any((part) => _decisionResponseMetadata(part) != null)) {
      continue;
    }
    final author = memberships[event.authorMembershipId];
    final isUser = author?.principal.kind == ConversationPrincipalKind.human;
    if (!isUser && isCanonicalHandoffPromptEvent(event)) continue;

    final metadata = history.metadataFor(event.id);
    final rootId = event.threadRootEventId.trim();
    final replyToId = event.replyToEventId.trim();
    final correlationId = event.correlationId.trim();

    if (metadata != null) {
      final projected = _dynamicRoomMessages(
        event,
        metadata,
        history,
        strings,
      ).toList(growable: false);
      if (projected.isEmpty) continue;
      final kind = metadata['kind'];
      final posture = metadata['posture'];
      final isSpeech = kind != DynamicRoomHistory.summon && posture == 'speech';
      final explicitRunId = history.prismRunIdFor(metadata) ?? '';
      final primary = projected.last;
      final agentId = primary.participantAgentId.trim().isNotEmpty
          ? primary.participantAgentId.trim()
          : (author?.principal.agentId.trim() ?? '');
      final displayName = primary.participantLabel.trim().isNotEmpty
          ? primary.participantLabel.trim()
          : (author?.principal.displayName.trim().isNotEmpty == true
                ? author!.principal.displayName.trim()
                : agentId);
      final bodyText = primary.text.trim();
      final excerpt = _singleLineExcerpt(
        bodyText.isNotEmpty
            ? bodyText
            : primary.cardSubtitle.trim().isNotEmpty
            ? primary.cardSubtitle.trim()
            : primary.cardTitle.trim(),
      );
      final images = _eventImageAttachments(event);
      refsByEventId[event.id] = CanonicalGroupMessageRef(
        eventId: event.id,
        threadRootEventId: rootId,
        replyToEventId: replyToId,
        authorIsUser: false,
        authorAgentId: agentId,
        authorName: displayName,
        excerpt: excerpt,
        images: images,
      );
      if (rootId.isNotEmpty) {
        final reply = CanonicalGroupThreadReply(
          eventId: event.id,
          threadRootEventId: rootId,
          replyToEventId: replyToId,
          authorIsUser: false,
          authorAgentId: agentId,
          authorName: displayName,
          authorRole: 'specialist',
          text: bodyText,
          createdAtUnixMs: event.createdAtUnixMs,
          correlationId: correlationId,
          explicitRunId: explicitRunId,
          isWorkcard: !isSpeech,
          cardTitle: primary.cardTitle,
          cardSubtitle: primary.cardSubtitle,
          images: images,
        );
        (repliesByRoot[rootId] ??= <CanonicalGroupThreadReply>[]).add(reply);
        sigHash = Object.hash(
          sigHash,
          event.id,
          rootId,
          replyToId,
          bodyText.length,
          explicitRunId,
          reply.isWorkcard,
          images.length,
        );
      }
      continue;
    }

    if (event.kind != ConversationEventKind.message) continue;

    final agentId = isUser ? '' : (author?.principal.agentId.trim() ?? '');
    final displayName = isUser
        ? strings.you
        : (author?.principal.displayName.trim().isNotEmpty == true
              ? author!.principal.displayName.trim()
              : (agentProductDisplayName(agentId) ?? agentId));
    final authorRole = isUser
        ? ''
        : (author != null && author.id == conversation.assistantMembershipId
              ? 'assistant'
              : 'member');
    final plainText = _plainEventText(event);
    final images = _eventImageAttachments(event);
    final explicitRunId = _explicitRunIdFromEvent(event);
    final excerpt = _singleLineExcerpt(plainText);
    refsByEventId[event.id] = CanonicalGroupMessageRef(
      eventId: event.id,
      threadRootEventId: rootId,
      replyToEventId: replyToId,
      authorIsUser: isUser,
      authorAgentId: agentId,
      authorName: displayName,
      excerpt: excerpt,
      images: images,
    );

    if (rootId.isEmpty) continue;
    final waiting =
        !isUser && !event.finalized && plainText.isEmpty && images.isEmpty;
    if (plainText.isEmpty && images.isEmpty && !waiting) continue;
    final reply = CanonicalGroupThreadReply(
      eventId: event.id,
      threadRootEventId: rootId,
      replyToEventId: replyToId,
      authorIsUser: isUser,
      authorAgentId: agentId,
      authorName: displayName,
      authorRole: authorRole,
      text: plainText,
      createdAtUnixMs: event.createdAtUnixMs,
      correlationId: correlationId,
      explicitRunId: explicitRunId,
      isWorkcard: false,
      waitingForReply: waiting,
      images: images,
    );
    (repliesByRoot[rootId] ??= <CanonicalGroupThreadReply>[]).add(reply);
    sigHash = Object.hash(
      sigHash,
      event.id,
      rootId,
      replyToId,
      plainText.length,
      event.finalized,
      explicitRunId,
      images.length,
    );
  }

  final threadsByRootId = <String, CanonicalGroupThreadProjection>{
    for (final entry in repliesByRoot.entries)
      entry.key: CanonicalGroupThreadProjection(
        rootEventId: entry.key,
        replies: List<CanonicalGroupThreadReply>.unmodifiable(entry.value),
      ),
  };
  return CanonicalGroupThreadsProjection(
    threadsByRootId: Map<String, CanonicalGroupThreadProjection>.unmodifiable(
      threadsByRootId,
    ),
    refsByEventId: Map<String, CanonicalGroupMessageRef>.unmodifiable(
      refsByEventId,
    ),
    signature: sigHash,
  );
}

/// Resolves the 1:1 `PrismLiveRun.runId` associated with a Thread reply, or
/// null when the reply does not correspond to a Prism Room card.
String? resolveThreadReplyPrismRunId(
  CanonicalGroupThreadReply reply,
  Iterable<PrismLiveRun> liveRuns, {
  String assistantMembershipId = '',
}) {
  if (reply.authorIsUser) return null;
  final explicit = reply.explicitRunId.trim();
  if (explicit.isNotEmpty) {
    for (final run in liveRuns) {
      if (run.runId == explicit) return run.runId;
    }
    return explicit;
  }
  final correlation = reply.correlationId.trim();
  if (correlation.isNotEmpty) {
    for (final run in liveRuns) {
      if (run.runId == correlation) return run.runId;
    }
  }
  final agentId = reply.authorAgentId.trim();
  final rootId = reply.threadRootEventId.trim();
  if (agentId.isEmpty || rootId.isEmpty) return null;
  final brand = canonicalAgentBrandKey(agentId);
  PrismLiveRun? fallback;
  for (final run in liveRuns) {
    if (run.threadRootEventId.trim() != rootId) continue;
    if (run.posture == 'seat' &&
        assistantMembershipId.isNotEmpty &&
        run.seatId == assistantMembershipId) {
      continue;
    }
    final runAgent = run.agentId.trim();
    final agentMatches =
        runAgent == agentId ||
        (brand != null && canonicalAgentBrandKey(runAgent) == brand);
    if (!agentMatches) continue;
    if (run.isActive) return run.runId;
    fallback ??= run;
  }
  return fallback?.runId;
}

({
  String threadRootEventId,
  String targetEventId,
  String summary,
  String agentId,
  String authorName,
})?
_threadNoticeMetadata(ClientConversationEvent event) {
  for (final part in event.parts) {
    if (part.kind != ConversationEventPartKind.metadata) continue;
    try {
      final decoded = jsonDecode(part.content);
      if (decoded is! Map || decoded['kind'] != 'dynamic-room.thread-notice') {
        continue;
      }
      final rootId = (decoded['threadRootEventId'] ?? '').toString().trim();
      final targetId = (decoded['targetEventId'] ?? '').toString().trim();
      if (rootId.isEmpty && targetId.isEmpty) continue;
      return (
        threadRootEventId: rootId,
        targetEventId: targetId,
        summary: (decoded['summary'] ?? '').toString().trim(),
        agentId: (decoded['agentId'] ?? '').toString().trim(),
        authorName: (decoded['displayName'] ?? decoded['authorName'] ?? '')
            .toString()
            .trim(),
      );
    } on Object {
      // Ignore non-JSON metadata.
    }
  }
  return null;
}

String _explicitRunIdFromEvent(ClientConversationEvent event) {
  for (final part in event.parts) {
    if (part.kind != ConversationEventPartKind.metadata) continue;
    try {
      final decoded = jsonDecode(part.content);
      if (decoded is! Map) continue;
      final candidate = (decoded['runId'] ?? decoded['prismRunId'] ?? '')
          .toString()
          .trim();
      if (candidate.isNotEmpty) return candidate;
    } on Object {
      // Ignore non-JSON metadata.
    }
  }
  return '';
}

String _plainEventText(ClientConversationEvent event) {
  final buffer = StringBuffer();
  String? completedReplayText;
  for (final part in event.parts) {
    if (part.kind == ConversationEventPartKind.text) {
      buffer.write(part.content);
      continue;
    }
    if (part.kind == ConversationEventPartKind.metadata) {
      try {
        final decoded = jsonDecode(part.content);
        if (decoded is Map &&
            decoded['event'] == 'agent.message.completed' &&
            decoded['payload'] is Map) {
          final rawText = (decoded['payload'] as Map)['text'];
          if (rawText is String && rawText.trim().isNotEmpty) {
            var resolved = rawText;
            if (rawText.trimLeft().startsWith('{')) {
              try {
                final inner = jsonDecode(rawText);
                if (inner is Map) {
                  final nested = inner['replyText'] ?? inner['reply_text'];
                  resolved = nested is String ? nested : '';
                }
              } on Object {
                resolved = '';
              }
            }
            if (resolved.trim().isNotEmpty) {
              completedReplayText = resolved.trim();
            }
          }
        }
      } on Object {
        // Ignore non-JSON metadata.
      }
    }
  }
  final direct = buffer.toString().trim();
  if (direct.isNotEmpty) return direct;
  return completedReplayText ?? '';
}

String _singleLineExcerpt(String raw) {
  final normalized = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  return normalized;
}

/// Live PersistentTurn frames may still carry the submitted-user-message
/// delta. Canonical Events already own human speech, so group live turns
/// keep only agent content. When the live list has no user rows, the same
/// instance is returned so the pane's identity cache still holds.
List<AgentConversationMessage> canonicalGroupLiveTurnMessages(
  List<AgentConversationMessage> live,
) {
  final hasUser = live.any(
    (message) => message.role.trim().toLowerCase() == 'user',
  );
  if (!hasUser) return live;
  return [
    for (final message in live)
      if (message.role.trim().toLowerCase() != 'user') message,
  ];
}

/// Legacy mixed-turn Events stored the submitted-user-message observer
/// delta as a metadata Part on the agent Event. It is not a visible Part.
bool _isCanonicalRuntimeReplayPart(ClientConversationEventPart part) {
  if (part.kind != ConversationEventPartKind.metadata) return false;
  try {
    final decoded = jsonDecode(part.content);
    if (decoded is! Map) return false;
    if (decoded['kind'] == 'dynamic-room.user-mentions') return true;
    return (decoded['event'] ?? '').toString().trim() ==
        'conversation.user.message';
  } catch (_) {
    return false;
  }
}

bool _isFailureDiagnosticPart(ClientConversationEventPart part) {
  if (part.kind != ConversationEventPartKind.diagnostic) return false;
  try {
    final decoded = jsonDecode(part.content);
    return decoded is Map &&
        (decoded['code'] ?? '').toString().trim().isNotEmpty;
  } catch (_) {
    return false;
  }
}

/// True when [event] is an Assistant-authored Prism `handoff` prompt dispatch.
bool isCanonicalHandoffPromptEvent(ClientConversationEvent event) {
  if (event.kind != ConversationEventKind.message) return false;
  for (final part in event.parts) {
    if (part.kind != ConversationEventPartKind.metadata) continue;
    try {
      final decoded = jsonDecode(part.content);
      if (decoded is Map && decoded['kind'] == 'handoff') {
        return true;
      }
    } on Object {
      // Ignore non-JSON metadata.
    }
  }
  return false;
}

/// Indexes delegated Prism `handoff` prompt text by canonical Event ID so
/// historical runs whose `contract_json` predates `delegatedPrompt` still
/// expose their prompt inside the Subagent sidebar card.
Map<String, String> extractCanonicalHandoffPromptsByEventId(
  ClientConversation conversation,
  List<ClientConversationEvent> events,
) {
  final memberships = {
    for (final membership in conversation.memberships)
      membership.id: membership,
  };
  final prompts = <String, String>{};
  for (final event in events) {
    final author = memberships[event.authorMembershipId];
    if (author?.principal.kind == ConversationPrincipalKind.human) continue;
    if (!isCanonicalHandoffPromptEvent(event)) continue;
    final text = event.parts
        .where((part) => part.kind == ConversationEventPartKind.text)
        .map((part) => part.content)
        .join()
        .trim();
    if (text.isNotEmpty) {
      prompts[event.id] = text;
    }
  }
  return prompts;
}

Map<String, dynamic>? _decisionRequestMetadata(ClientConversationEvent event) {
  for (final part in event.parts) {
    if (part.kind != ConversationEventPartKind.metadata) continue;
    try {
      final decoded = jsonDecode(part.content);
      if (decoded is Map &&
          decoded['kind'] == 'decision_request' &&
          (decoded['taskId'] ?? '').toString().trim().isNotEmpty &&
          (decoded['question'] ?? '').toString().trim().isNotEmpty &&
          decoded['options'] is List) {
        return Map<String, dynamic>.from(decoded);
      }
    } on Object {
      // Ignore non-JSON metadata.
    }
  }
  return null;
}

({String taskId, String choiceId, String note})? _decisionResponseMetadata(
  ClientConversationEventPart part,
) {
  if (part.kind != ConversationEventPartKind.metadata) return null;
  try {
    final decoded = jsonDecode(part.content);
    if (decoded is! Map || decoded['kind'] != 'decision_response') return null;
    final taskId = (decoded['taskId'] ?? '').toString().trim();
    final choiceId = (decoded['chosenOptionId'] ?? '').toString().trim();
    if (taskId.isEmpty || choiceId.isEmpty) return null;
    final note = (decoded['note'] ?? '').toString().trim();
    return (taskId: taskId, choiceId: choiceId, note: note);
  } on Object {
    return null;
  }
}

String? _canonicalMessageUnit(ClientConversationEventPart part) {
  if (part.kind != ConversationEventPartKind.metadata) return null;
  try {
    final decoded = jsonDecode(part.content);
    if (decoded is! Map) return null;
    final value = (decoded['messageUnit'] ?? '').toString().trim();
    return value.isEmpty ? null : value;
  } catch (_) {
    return null;
  }
}

/// Resolves the 1:1 `PrismLiveRun.runId` bound to a top-level Agent bubble, or
/// null when the bubble is not linked to a Prism Room card.
String? resolveTopLevelMessagePrismRunId(
  AgentConversationMessage message,
  String sourceEventId,
  Iterable<PrismLiveRun> liveRuns, {
  String assistantMembershipId = '',
}) {
  if (message.role.trim().toLowerCase() == 'user') return null;
  final explicit = message.prismRunId?.trim() ?? '';
  if (explicit.isNotEmpty) return explicit;
  final handle = message.executionReference?.turnHandle.trim() ?? '';
  if (handle.isNotEmpty) {
    for (final run in liveRuns) {
      if (run.runId == handle) return run.runId;
    }
  }
  final eventId = sourceEventId.trim();
  if (eventId.isNotEmpty) {
    for (final run in liveRuns) {
      if (run.posture == 'seat' &&
          assistantMembershipId.isNotEmpty &&
          run.seatId == assistantMembershipId) {
        continue;
      }
      if (run.sourceEventIds.contains(eventId)) return run.runId;
    }
  }
  return null;
}

List<AgentConversationImageAttachment> _eventImageAttachments(
  ClientConversationEvent event,
) {
  final attachments = <AgentConversationImageAttachment>[];
  for (final part in event.parts) {
    if (part.kind != ConversationEventPartKind.image) continue;
    final parsed = _canonicalGroupImageAttachment(part);
    if (parsed != null) attachments.add(parsed);
  }
  return List<AgentConversationImageAttachment>.unmodifiable(attachments);
}

/// Decode one image Event Part's content into the typed message attachment.
/// Supports inline `dataUrl` (`data:image/...;base64,...`), raw `dataBase64`/
/// `data`, and local file `path`/`filePath`. Returns null for malformed
/// content so the caller keeps the generic card fallback.
AgentConversationImageAttachment? _canonicalGroupImageAttachment(
  ClientConversationEventPart part,
) {
  try {
    final decoded = jsonDecode(part.content);
    if (decoded is! Map) return null;
    final path = (decoded['path'] ?? decoded['filePath'] ?? '')
        .toString()
        .trim();
    var mediaType = (decoded['mediaType'] ?? decoded['mimeType'] ?? '')
        .toString()
        .trim();
    var dataBase64 = (decoded['dataBase64'] ?? decoded['data'] ?? '')
        .toString()
        .trim();
    final dataUrl = (decoded['dataUrl'] ?? decoded['url'] ?? '')
        .toString()
        .trim();
    final rawInline = dataBase64.startsWith('data:')
        ? dataBase64
        : dataUrl.startsWith('data:')
        ? dataUrl
        : '';
    if (rawInline.isNotEmpty) {
      final comma = rawInline.indexOf(',');
      if (comma > 0) {
        final header = rawInline.substring(5, comma);
        final semi = header.indexOf(';');
        final parsedMime = (semi > 0 ? header.substring(0, semi) : header)
            .trim();
        if (mediaType.isEmpty && parsedMime.isNotEmpty) {
          mediaType = parsedMime;
        }
        dataBase64 = rawInline.substring(comma + 1).trim();
      }
    }
    if (path.isEmpty && dataBase64.isEmpty) return null;
    return AgentConversationImageAttachment(
      mediaType: mediaType.isEmpty ? 'image/png' : mediaType,
      dataBase64: dataBase64,
      filePath: path,
      name: (decoded['name'] ?? '').toString().trim(),
    );
  } catch (_) {
    return null;
  }
}

({String cardType, String cardTitle, String text})
_canonicalGroupPartPresentation(ClientConversationEventPart eventPart) {
  final lifecycleStage = CanonicalGroupEventMetadataParser.lifecycleStage(
    eventPart,
  );
  if (lifecycleStage != null) {
    return (
      cardType: 'lifecycle',
      cardTitle: 'lifecycle.$lifecycleStage',
      text: lifecycleStage,
    );
  }
  if (_isFailureDiagnosticPart(eventPart)) {
    final decoded = jsonDecode(eventPart.content) as Map;
    final stage = (decoded['stage'] ?? '').toString();
    final code = (decoded['code'] ?? '').toString();
    final reason =
        (decoded['message'] ?? decoded['reason'] ?? decoded['turnStatus'] ?? '')
            .toString();
    return (
      cardType: 'error',
      cardTitle: code,
      text: [stage, code, reason].where((value) => value.isNotEmpty).join(': '),
    );
  }
  if (eventPart.kind == ConversationEventPartKind.metadata) {
    try {
      final decoded = jsonDecode(eventPart.content);
      if (decoded is Map) {
        final goalId = (decoded['goalId'] ?? '').toString().trim();
        final childId = (decoded['childConversationId'] ?? '')
            .toString()
            .trim();
        if (goalId.isNotEmpty && childId.isNotEmpty) {
          return (
            cardType: 'continuity-task-card',
            cardTitle: goalId,
            text: eventPart.content,
          );
        }
      }
    } on Object {
      // Keep the generic metadata card when the part is not a task card.
    }
  }
  final cardType = switch (eventPart.kind) {
    ConversationEventPartKind.text => '',
    ConversationEventPartKind.reasoning => 'reasoning',
    ConversationEventPartKind.toolCall => 'tool-call',
    ConversationEventPartKind.toolResult => 'tool-result',
    ConversationEventPartKind.artifact => 'artifact',
    ConversationEventPartKind.diagnostic => 'diagnostic',
    ConversationEventPartKind.metadata => 'metadata',
    // Well-formed image parts never reach this switch: the parts loop
    // collects them onto the message's typed attachments first.
    ConversationEventPartKind.image => 'event',
    ConversationEventPartKind.unknown => 'event',
  };
  return (cardType: cardType, cardTitle: '', text: eventPart.content);
}

({String title, String detail}) _canonicalGroupEventPresentation(
  ClientConversationEvent event, {
  required Map<String, ClientConversationMembership> memberships,
  required Map<String, ClientConversationMembership> membershipsByPrincipal,
  required LicoStrings strings,
}) {
  final membershipEvent = event.kind == ConversationEventKind.membershipChanged;
  if (event.kind == ConversationEventKind.conversationReset) {
    return (title: '', detail: strings.conversationResetNotice);
  }
  final title = membershipEvent
      ? strings.groupConversationMembershipChangeTitle
      : strings.groupConversationAvailabilityChangeTitle;
  final metadata = _canonicalGroupEventMetadata(event);
  if (metadata == null) {
    return (
      title: title,
      detail: strings.groupConversationEventDetailsUnavailable,
    );
  }
  final membershipId = (metadata['membershipId'] ?? '').toString().trim();
  final principalId = (metadata['principalId'] ?? '').toString().trim();
  final membership =
      memberships[membershipId] ?? membershipsByPrincipal[principalId];
  final memberLabel = _canonicalGroupEventMemberLabel(
    metadata,
    membership: membership,
    strings: strings,
  );

  if (membershipEvent) {
    final change = (metadata['change'] ?? '').toString().trim();
    final detail = switch (change) {
      'joined' => strings.groupConversationMemberJoined(memberLabel),
      'left' => strings.groupConversationMemberLeft(memberLabel),
      'access-set' => strings.groupConversationMemberAccessSet(
        memberLabel,
        strings.groupConversationAccessLabel(
          (metadata['access'] ?? '').toString(),
        ),
      ),
      _ => strings.groupConversationMemberChangeUnknown(memberLabel),
    };
    return (title: title, detail: detail);
  }

  final availability = strings.groupConversationAvailabilityLabel(
    (metadata['availability'] ?? '').toString(),
  );
  return (
    title: title,
    detail: strings.groupConversationMemberAvailabilitySet(
      memberLabel,
      availability,
    ),
  );
}

Map<String, dynamic>? _canonicalGroupEventMetadata(
  ClientConversationEvent event,
) {
  return CanonicalGroupEventMetadataParser.eventMetadata(event);
}

String _canonicalGroupEventMemberLabel(
  Map<String, dynamic> metadata, {
  required ClientConversationMembership? membership,
  required LicoStrings strings,
}) {
  final embedded = (metadata['displayName'] ?? '').toString().trim();
  if (embedded.isNotEmpty) return embedded;
  final principal = membership?.principal;
  final displayName = principal?.displayName.trim() ?? '';
  if (displayName.isNotEmpty) return displayName;
  final agentId = principal?.agentId.trim() ?? '';
  if (agentId.isNotEmpty) return agentId;
  final principalId = (metadata['principalId'] ?? '').toString().trim();
  if (principalId.isNotEmpty) return principalId;
  final membershipId = (metadata['membershipId'] ?? '').toString().trim();
  if (membershipId.isNotEmpty) return membershipId;
  return strings.groupConversationUnknownMember;
}
