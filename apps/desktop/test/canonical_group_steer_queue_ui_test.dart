import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/application/features/conversations/client_conversation_controller.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/prism_tree.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_composer.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/layout/layout_agents_strategy.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';
import 'package:licoup/src/presentation/conversation/prism_tree_providers.dart';
import 'package:licoup/src/presentation/presentation_semantics.dart';

import 'layout/fixtures/layout_destination_presentation_fixture.dart';
import 'support/canonical_group/canonical_group_binding_fixture.dart';

final class _FakeQueueNativePort implements ClientConversationNativePort {
  final List<ClientConversationCommand> commands =
      <ClientConversationCommand>[];
  final Map<String, Map<String, dynamic>> queuedById =
      <String, Map<String, dynamic>>{};

  @override
  Future<Map<String, dynamic>> executeClientConversation(
    ClientConversationCommand command,
  ) async {
    commands.add(command);
    if (command.action == 'conversation.list') {
      return {
        'ok': true,
        'result': {
          'conversations': [
            {
              'id': 'lico-group-default',
              'title': 'Prism',
              'archived': false,
              'pinned': true,
              'isGroup': true,
              'revision': 1,
              'updatedAtUnixMs': 1735785600000,
              'membershipCount': 4,
              'eventCount': 2,
              'memberAgentIds': const ['antigravity', 'codex', 'opencode'],
              'hasLocalOwner': true,
            },
          ],
        },
      };
    }
    if (command.action == 'conversation.get') {
      return {
        'ok': true,
        'result': {
          'id': 'lico-group-default',
          'title': 'Prism',
          'archived': false,
          'pinned': true,
          'isGroup': true,
          'revision': 1,
          'createdAtUnixMs': 1735785600000,
          'updatedAtUnixMs': 1735785600000,
          'eventCount': 2,
          'assistantMembershipId': 'membership:antigravity',
          'memberships': const [
            {
              'id': 'membership:owner',
              'conversationId': 'lico-group-default',
              'status': 'active',
              'access': 'owner',
              'joinedAtUnixMs': 1735785600000,
              'principal': {
                'id': 'human:local',
                'kind': 'human',
                'displayName': 'Owner',
                'createdAtUnixMs': 1735785600000,
              },
            },
            {
              'id': 'membership:antigravity',
              'conversationId': 'lico-group-default',
              'status': 'active',
              'access': 'member',
              'joinedAtUnixMs': 1735785600000,
              'principal': {
                'id': 'agent:antigravity',
                'kind': 'agent',
                'displayName': 'Antigravity',
                'agentId': 'antigravity',
                'createdAtUnixMs': 1735785600000,
              },
            },
            {
              'id': 'membership:codex',
              'conversationId': 'lico-group-default',
              'status': 'active',
              'access': 'member',
              'joinedAtUnixMs': 1735785600000,
              'principal': {
                'id': 'agent:codex',
                'kind': 'agent',
                'displayName': 'Codex',
                'agentId': 'codex',
                'createdAtUnixMs': 1735785600000,
              },
            },
            {
              'id': 'membership:opencode',
              'conversationId': 'lico-group-default',
              'status': 'active',
              'access': 'member',
              'joinedAtUnixMs': 1735785600000,
              'principal': {
                'id': 'agent:opencode',
                'kind': 'agent',
                'displayName': 'OpenCode',
                'agentId': 'opencode',
                'createdAtUnixMs': 1735785600000,
              },
            },
          ],
          'queuedMessages': queuedById.values.toList(growable: false),
        },
      };
    }
    if (command.action == 'conversation.events.list') {
      return const {
        'ok': true,
        'result': {
          'events': <Object>[],
          'nextCursor': '',
          'totalCount': 0,
          'hasEarlier': false,
        },
      };
    }
    if (command.action == 'conversation.queue.cancel') {
      final eventId =
          (command.payload['eventId'] ?? command.payload['queueId'] ?? '')
              .toString();
      final removed = queuedById.remove(eventId);
      return {
        'ok': true,
        'result': {
          'ok': true,
          'cancelled': true,
          'eventId': eventId,
          'text': removed?['text'] ?? '',
          if ((removed?['threadRootEventId'] ?? '').toString().isNotEmpty)
            'threadRootEventId': removed!['threadRootEventId'],
          if ((removed?['replyToEventId'] ?? '').toString().isNotEmpty)
            'replyToEventId': removed!['replyToEventId'],
          'queuedMessages': queuedById.values.toList(growable: false),
        },
      };
    }
    if (command.action == 'conversation.queue.steer') {
      final eventId =
          (command.payload['eventId'] ?? command.payload['queueId'] ?? '')
              .toString();
      queuedById.remove(eventId);
      return {
        'ok': true,
        'result': {
          'ok': true,
          'disposition': 'steered',
          'queuedMessages': queuedById.values.toList(growable: false),
        },
      };
    }
    if (command.action == 'conversation.queue.list') {
      return {
        'ok': true,
        'result': {'queuedMessages': queuedById.values.toList(growable: false)},
      };
    }
    return const {'ok': true, 'result': <String, dynamic>{}};
  }
}

final class _StaticRunsPort implements PrismRoomRunsPort, PrismRoomWakeSource {
  _StaticRunsPort(this.snapshot);

  final PrismRoomRunsSnapshot snapshot;
  final StreamController<void> _wake = StreamController<void>.broadcast();
  final Completer<void> _closed = Completer<void>();

  @override
  bool get isLive => true;

  @override
  Stream<void> watchRoomWake(String conversationId) => _wake.stream;

  @override
  Future<PrismRoomRunsSnapshot> listRuns(String conversationId) async =>
      snapshot;

  @override
  Future<PrismRoomWaitResult> waitRoom(
    String conversationId, {
    int? sinceEventSeq,
    int? sinceProgressSeq,
    int timeoutMs = 2500,
  }) async {
    await _closed.future;
    return PrismRoomWaitResult(
      wakeReason: 'settled',
      latestEventSeq: snapshot.latestEventSeq,
      latestProgressSeq: snapshot.latestProgressSeq,
      activeCount: 0,
      stalledRunIds: const [],
      runs: snapshot.runs,
      progressEvents: const [],
    );
  }

  @override
  Future<bool> cancelRun(
    String conversationId,
    String runId, {
    String? reason,
  }) async => true;

  @override
  Future<String> resolveApproval(
    PrismApprovalRequest request, {
    required bool allow,
  }) async => '';

  @override
  Future<void> notifyDurableEventAdvanced(String conversationId) async {}

  Future<void> dispose() async {
    if (!_closed.isCompleted) _closed.complete();
    await _wake.close();
  }
}

ClientConversation _roomConversation() => ClientConversation.fromJson(const {
  'id': 'lico-group-default',
  'title': 'Prism',
  'isGroup': true,
  'eventCount': 5,
  'assistantMembershipId': 'membership:antigravity',
  'memberships': [
    {
      'id': 'membership:owner',
      'status': 'active',
      'access': 'owner',
      'principal': {
        'id': 'human:local',
        'kind': 'human',
        'displayName': 'Owner',
      },
    },
    {
      'id': 'membership:antigravity',
      'status': 'active',
      'access': 'member',
      'principal': {
        'id': 'agent:antigravity',
        'kind': 'agent',
        'displayName': 'Antigravity',
        'agentId': 'antigravity',
      },
    },
    {
      'id': 'membership:codex',
      'status': 'active',
      'access': 'member',
      'principal': {
        'id': 'agent:codex',
        'kind': 'agent',
        'displayName': 'Codex',
        'agentId': 'codex',
      },
    },
    {
      'id': 'membership:opencode',
      'status': 'active',
      'access': 'member',
      'principal': {
        'id': 'agent:opencode',
        'kind': 'agent',
        'displayName': 'OpenCode',
        'agentId': 'opencode',
      },
    },
  ],
});

List<TargetCandidate> _targets() => [
  TargetCandidate(
    target: 'antigravity',
    label: 'Antigravity',
    kind: 'cli',
    status: 'detected',
    configured: true,
    confidence: 1,
    binaryPath: '/fixture/antigravity',
    adapterStatus: 'implemented',
    adapterCapabilities: const {
      'conversationDriver': 'implemented',
      'conversationProtocol': 'fixture',
      'conversationReadiness': 'ready',
      'conversationCapabilityMatrix': {'interruptSteer': true},
    },
  ),
  TargetCandidate(
    target: 'codex',
    label: 'Codex',
    kind: 'cli',
    status: 'detected',
    configured: true,
    confidence: 1,
    binaryPath: '/fixture/codex',
    adapterStatus: 'implemented',
    adapterCapabilities: const {
      'conversationDriver': 'implemented',
      'conversationProtocol': 'fixture',
      'conversationReadiness': 'ready',
      'conversationCapabilityMatrix': {'interruptSteer': true},
    },
  ),
  TargetCandidate(
    target: 'opencode',
    label: 'OpenCode',
    kind: 'cli',
    status: 'detected',
    configured: true,
    confidence: 1,
    binaryPath: '/fixture/opencode',
    adapterStatus: 'implemented',
    adapterCapabilities: const {
      'conversationDriver': 'implemented',
      'conversationProtocol': 'fixture',
      'conversationReadiness': 'ready',
      'conversationCapabilityMatrix': {'interruptSteer': false},
    },
  ),
];

ClientConversationEvent _textEvent({
  required String id,
  required int sequence,
  required String authorMembershipId,
  required String text,
  String threadRootEventId = '',
  String replyToEventId = '',
  String correlationId = '',
}) => ClientConversationEvent(
  id: id,
  conversationId: 'lico-group-default',
  sequence: sequence,
  authorMembershipId: authorMembershipId,
  kind: ConversationEventKind.message,
  correlationId: correlationId,
  threadRootEventId: threadRootEventId,
  replyToEventId: replyToEventId,
  createdAtUnixMs: 1735785600000 + sequence * 1000,
  finalized: true,
  parts: [
    ClientConversationEventPart(
      id: '$id:text',
      eventId: id,
      ordinal: 0,
      kind: ConversationEventPartKind.text,
      content: text,
      createdAtUnixMs: 1735785600000 + sequence * 1000,
    ),
  ],
);

final class _M3GroupHarness {
  _M3GroupHarness(
    this.tester, {
    required this.events,
    List<PrismLiveRun> runs = const [],
    List<ComposerQueuedItem> initialQueuedItems = const [],
  }) : native = _FakeQueueNativePort(),
       port = _StaticRunsPort(
         PrismRoomRunsSnapshot(
           conversationId: 'lico-group-default',
           runs: runs,
           latestEventSeq: 1,
           latestProgressSeq: 1,
           activeCount: runs.where((r) => r.isActive).length,
         ),
       ),
       queuedItems = ValueNotifier<List<ComposerQueuedItem>>(
         initialQueuedItems,
       ) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 820);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(port.dispose);
    controller = ClientConversationController(native: native);
    addTearDown(controller.dispose);
    fixture = CanonicalGroupBindingFixture(
      controller: controller,
      targets: _targets(),
    );
    addTearDown(fixture.close);
    addTearDown(queuedItems.dispose);
    for (final item in initialQueuedItems) {
      native.queuedById[item.id] = {
        'queueId': item.id,
        'eventId': item.id,
        'preview': item.preview,
        'text': item.text,
        if (item.targetAgentId.isNotEmpty) 'agentIds': [item.targetAgentId],
        'hasImages': item.hasAttachments,
        if (item.threadRootEventId.isNotEmpty)
          'threadRootEventId': item.threadRootEventId,
        if (item.replyToEventId.isNotEmpty)
          'replyToEventId': item.replyToEventId,
      };
    }
  }

  final WidgetTester tester;
  final List<ClientConversationEvent> events;
  final _FakeQueueNativePort native;
  final _StaticRunsPort port;
  late final ClientConversationController controller;
  late final CanonicalGroupBindingFixture fixture;
  final ValueNotifier<List<ComposerQueuedItem>> queuedItems;
  final ClientConversation conversation = _roomConversation();

  Future<void> mount() async {
    await controller.initialize();
    await controller.selectConversation(conversation.id);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prismRoomRunsPortProvider.overrideWithValue(port),
          prismTreeReaderProvider.overrideWithValue(
            (room, run, {cursor}) async =>
                parsePrismTreeResponse(run, {'runId': run}),
          ),
        ],
        child: MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.dark)
              .copyWith(platform: TargetPlatform.macOS),
          locale: const Locale('zh'),
          supportedLocales: LicoStrings.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: FixtureLayoutPresentationScope(
                agents: const FixtureLayoutAgentsPresentation(),
                child: LayoutAgentsStrategyScope(
                  strategy: const AgentsPresentationStrategy.messaging(),
                  child: Scaffold(
                    body: ValueListenableBuilder<List<ComposerQueuedItem>>(
                      valueListenable: queuedItems,
                      builder: (context, items, _) => StreamBuilder<bool>(
                        stream: fixture.changes,
                        builder: (context, _) => CanonicalGroupConversationPane(
                          framed: false,
                          conversation: fixture.conversation,
                          agents: fixture.agents,
                          canonical: CanonicalConversationProjection(
                            conversationId: conversation.id,
                            conversation: conversation,
                            events: const [],
                            canonicalEvents: events,
                            assistantModel: 'gemini-4-carbon-high',
                            hasEarlier: false,
                            phase: PresentationPhase.ready,
                          ),
                          turns: PersistentTurnProjection(
                            conversationId: conversation.id,
                            memberships: const [],
                          ),
                          composer: ComposerProjection(
                            conversationId: fixture.composer.conversationId,
                            draft: fixture.composer.draft,
                            mentions: fixture.composer.mentions,
                            inputEnabled: fixture.composer.inputEnabled,
                            sendLabel: fixture.composer.sendLabel,
                            canSteer: true,
                            queuedItems: items,
                          ),
                          attachments: fixture.attachments,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'group embedded queue drawer dispatches edit (restoring draft + quote target), steer, and cancel intents',
    (tester) async {
      final events = [
        _textEvent(
          id: 'ev-root',
          sequence: 1,
          authorMembershipId: 'membership:antigravity',
          text: '已分派专员并行处理。',
        ),
        _textEvent(
          id: 'ev-codex-reply',
          sequence: 2,
          authorMembershipId: 'membership:codex',
          correlationId: 'run-codex-active',
          threadRootEventId: 'ev-root',
          text: '正在排查边界条件。',
        ),
      ];
      final runs = [
        PrismLiveRun.fromJson(const {
          'runId': 'run-codex-active',
          'agentId': 'codex',
          'displayName': 'Codex',
          'posture': 'workcard',
          'state': 'running',
          'threadRootEventId': 'ev-root',
        }),
      ];
      final harness = _M3GroupHarness(
        tester,
        events: events,
        runs: runs,
        initialQueuedItems: const [
          ComposerQueuedItem(
            id: 'q-1',
            preview: '顺便验证空指针分支',
            text: '顺便验证空指针分支',
            targetAgentId: 'codex',
            targetLabel: 'Codex',
            canSteerNow: false,
            threadRootEventId: 'ev-root',
            replyToEventId: 'ev-codex-reply',
          ),
          ComposerQueuedItem(
            id: 'q-2',
            preview: '第二条排队消息',
            text: '第二条排队消息',
            targetAgentId: 'opencode',
            targetLabel: 'OpenCode',
            canSteerNow: false,
          ),
        ],
      );
      await harness.mount();

      // Queue drawer lives inside RuntimeMessageComposer.
      final queueBar = find.byKey(
        const Key('agent-conversation-composer-queue-bar'),
      );
      expect(
        find.descendant(
          of: find.byType(RuntimeMessageComposer),
          matching: queueBar,
        ),
        findsOneWidget,
      );

      // Expand queue drawer.
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-queue-toggle')),
      );
      await tester.pumpAndSettle();

      // q-1 targets running Steer-capable Codex -> dynamically upgrades
      // canSteerNow to true! q-2 targets non-steer OpenCode -> no steer button.
      expect(
        find.byKey(const Key('agent-conversation-composer-queue-steer-q-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('agent-conversation-composer-queue-steer-q-2')),
        findsNothing,
      );

      // Click 取回编辑 on q-1: restores _replyTarget (ev-codex-reply) into the
      // embedded Telegram reply header and sends conversation.queue.cancel via
      // EditQueuedConversationMessage (restoring draft text).
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-queue-edit-q-1')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('group-composer-reply-chip')),
        findsOneWidget,
      );
      expect(find.text('回复 Codex'), findsOneWidget);
      expect(
        harness.native.commands.any(
          (c) => c.action == 'conversation.queue.cancel',
        ),
        isTrue,
      );
      final composerField = tester.widget<TextField>(
        find.descendant(
          of: find.byType(RuntimeMessageComposer),
          matching: find.byType(TextField),
        ),
      );
      expect(composerField.controller?.text, '顺便验证空指针分支');

      // Click 立即插话 on q-1 -> sends conversation.queue.steer.
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-queue-steer-q-1')),
      );
      await tester.pumpAndSettle();
      expect(
        harness.native.commands.any(
          (c) => c.action == 'conversation.queue.steer',
        ),
        isTrue,
      );

      // Click 取消排队 on q-2 -> sends conversation.queue.cancel for q-2.
      final cancelCountBefore = harness.native.commands
          .where((c) => c.action == 'conversation.queue.cancel')
          .length;
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-queue-cancel-q-2')),
      );
      await tester.pumpAndSettle();
      expect(
        harness.native.commands
            .where((c) => c.action == 'conversation.queue.cancel')
            .length,
        cancelCountBefore + 1,
      );
    },
  );

  testWidgets(
    'targeted specialist Steer/Queue dynamically flips composerBusy and canSteer for Steer-capable vs Queue-only specialists and Prism Room follow-up button focuses composer',
    (tester) async {
      final events = [
        _textEvent(
          id: 'ev-root',
          sequence: 1,
          authorMembershipId: 'membership:antigravity',
          text: '并行任务已分派。',
        ),
        _textEvent(
          id: 'ev-codex-reply',
          sequence: 2,
          authorMembershipId: 'membership:codex',
          correlationId: 'run-codex-live',
          threadRootEventId: 'ev-root',
          text: 'Codex 正在跑测试。',
        ),
        _textEvent(
          id: 'ev-opencode-reply',
          sequence: 3,
          authorMembershipId: 'membership:opencode',
          correlationId: 'run-opencode-live',
          threadRootEventId: 'ev-root',
          text: 'OpenCode 正在核对主题。',
        ),
      ];
      final runs = [
        PrismLiveRun.fromJson(const {
          'runId': 'run-codex-live',
          'agentId': 'codex',
          'displayName': 'Codex',
          'posture': 'workcard',
          'state': 'running',
          'threadRootEventId': 'ev-root',
          'commentaryLog': ['执行 flutter test'],
        }),
        PrismLiveRun.fromJson(const {
          'runId': 'run-opencode-live',
          'agentId': 'opencode',
          'displayName': 'OpenCode',
          'posture': 'workcard',
          'state': 'running',
          'threadRootEventId': 'ev-root',
          'commentaryLog': ['检查设计预设'],
        }),
        PrismLiveRun.fromJson(const {
          'runId': 'run-codex-done',
          'agentId': 'codex',
          'displayName': 'Codex',
          'posture': 'workcard',
          'state': 'completed',
          'threadRootEventId': 'ev-root',
        }),
      ];

      final harness = _M3GroupHarness(tester, events: events, runs: runs);
      await harness.mount();

      // Room Assistant is idle, so typing without a targeted active specialist
      // keeps in-flight Steer/Queue pills hidden.
      await tester.enterText(find.byType(TextField), '普通消息');
      await tester.pump();
      expect(
        find.byKey(const Key('agent-conversation-composer-steer')),
        findsNothing,
      );

      // Open 棱镜房间: active runs expose the ↩ follow-up icon button; completed
      // runs do not.
      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('prism-followup-run-codex-live')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('prism-followup-run-opencode-live')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('prism-followup-run-codex-done')),
        findsNothing,
      );

      // 1. Click ↩ on active Codex card -> sets quote-reply to ev-codex-reply,
      // expands Thread, focuses composer, and enables BOTH Steer + Queue!
      await tester.tap(
        find.byKey(const ValueKey('prism-followup-run-codex-live')),
      );
      await tester.pumpAndSettle();
      expect(find.text('回复 Codex'), findsOneWidget);
      expect(
        find.byKey(const Key('group-thread-replies-ev-root')),
        findsOneWidget,
      );
      final composerForCodex = tester.widget<RuntimeMessageComposer>(
        find.byType(RuntimeMessageComposer),
      );
      expect(composerForCodex.busy, isTrue);
      expect(composerForCodex.canSteer, isTrue);
      expect(
        find.byKey(const Key('agent-conversation-composer-steer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('agent-conversation-composer-queue')),
        findsOneWidget,
      );

      // 2. Click ↩ on active Queue-only OpenCode card -> switches quote-reply
      // to OpenCode, keeps composerBusy == true, flips canSteer == false!
      await tester.tap(
        find.byKey(const ValueKey('prism-followup-run-opencode-live')),
      );
      await tester.pumpAndSettle();
      expect(find.text('回复 OpenCode'), findsOneWidget);
      final composerForOpenCode = tester.widget<RuntimeMessageComposer>(
        find.byType(RuntimeMessageComposer),
      );
      expect(composerForOpenCode.busy, isTrue);
      expect(composerForOpenCode.canSteer, isFalse);
      // Clicking Steer while canSteer == false does NOT dispatch; clicking
      // Queue dispatches with deliveryMode.queue targeting OpenCode's Thread.
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-queue')),
      );
      await tester.pumpAndSettle();
      final queuedPost = harness.fixture.lastPost!;
      expect(queuedPost.replyToEventId, 'ev-opencode-reply');
      expect(queuedPost.threadRootEventId, 'ev-root');
    },
  );

  testWidgets(
    'Prism Room follow-up button inserts @mention when active specialist has no Thread reply yet',
    (tester) async {
      final events = [
        _textEvent(
          id: 'ev-root',
          sequence: 1,
          authorMembershipId: 'membership:antigravity',
          text: '已唤醒 Codex 后台分析。',
        ),
      ];
      final runs = [
        PrismLiveRun.fromJson(const {
          'runId': 'run-codex-fresh',
          'agentId': 'codex',
          'displayName': 'Codex',
          'posture': 'workcard',
          'state': 'running',
          'threadRootEventId': 'ev-root',
        }),
      ];
      final harness = _M3GroupHarness(tester, events: events, runs: runs);
      await harness.mount();

      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('prism-followup-run-codex-fresh')),
      );
      await tester.pumpAndSettle();

      // Inserts @Codex mention and activates targeted Steer mode.
      expect(harness.fixture.composer.draft, contains('@Codex '));
      final composer = tester.widget<RuntimeMessageComposer>(
        find.byType(RuntimeMessageComposer),
      );
      expect(composer.busy, isTrue);
      expect(composer.canSteer, isTrue);
    },
  );
}
