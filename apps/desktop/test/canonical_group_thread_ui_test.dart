import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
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
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_agent_bubble.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_message_decorations.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/layout/layout_agents_strategy.dart';
import 'package:licoup/src/frontend/shared/ui/lico_motion.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';
import 'package:licoup/src/presentation/conversation/prism_tree_providers.dart';
import 'package:licoup/src/presentation/presentation_semantics.dart';

import 'layout/fixtures/layout_destination_presentation_fixture.dart';
import 'support/canonical_group/canonical_group_binding_fixture.dart';

// 1x1 valid PNG payload for fast deterministic photo-attachment tests.
const String _samplePngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

final class _FakeThreadNativePort implements ClientConversationNativePort {
  final List<Map<String, dynamic>> postedMessages = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> executeClientConversation(
    ClientConversationCommand command,
  ) async {
    if (command.action == 'conversation.message.post') {
      postedMessages.add(Map<String, dynamic>.from(command.payload));
      return {
        'ok': true,
        'result': {
          'event': {
            'id': 'ev-posted-${postedMessages.length}',
            'conversationId': command.payload['conversationId'],
            'sequence': 100 + postedMessages.length,
            'authorMembershipId': 'membership:owner',
            'kind': 'message',
            'threadRootEventId': command.payload['threadRootEventId'] ?? '',
            'replyToEventId': command.payload['replyToEventId'] ?? '',
            'createdAtUnixMs': 1735790000000 + postedMessages.length * 1000,
            'finalized': true,
            'parts': [
              {
                'id': 'part-posted-${postedMessages.length}',
                'eventId': 'ev-posted-${postedMessages.length}',
                'ordinal': 0,
                'kind': 'text',
                'content': command.payload['content'] ?? '',
                'createdAtUnixMs': 1735790000000 + postedMessages.length * 1000,
              },
            ],
          },
        },
      };
    }
    return const {'ok': true, 'result': <String, dynamic>{}};
  }
}

final class _ThreadTestRunsPort
    implements PrismRoomRunsPort, PrismRoomWakeSource {
  _ThreadTestRunsPort(this.snapshot);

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

ClientConversation _buildConversation({
  String id = 'lico-group-default',
  String title = 'Prism',
}) => ClientConversation.fromJson({
  'id': id,
  'title': title,
  'isGroup': true,
  'eventCount': 10,
  'assistantMembershipId': 'membership:antigravity',
  'memberships': const [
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
      'id': 'membership:claude',
      'status': 'active',
      'access': 'member',
      'principal': {
        'id': 'agent:claude-code',
        'kind': 'agent',
        'displayName': 'Claude Code',
        'agentId': 'claude-code',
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
    },
  ),
  TargetCandidate(
    target: 'claude-code',
    label: 'Claude Code',
    kind: 'cli',
    status: 'detected',
    configured: true,
    confidence: 1,
    binaryPath: '/fixture/claude',
    adapterStatus: 'implemented',
    adapterCapabilities: const {
      'conversationDriver': 'implemented',
      'conversationProtocol': 'fixture',
      'conversationReadiness': 'ready',
    },
  ),
];

ClientConversationEvent _textEvent({
  required String id,
  required int sequence,
  required String authorMembershipId,
  required String text,
  String conversationId = 'lico-group-default',
  String threadRootEventId = '',
  String replyToEventId = '',
  String correlationId = '',
  int createdAtUnixMs = 1735785600000,
  List<ClientConversationEventPart> extraParts = const [],
}) => ClientConversationEvent(
  id: id,
  conversationId: conversationId,
  sequence: sequence,
  authorMembershipId: authorMembershipId,
  kind: ConversationEventKind.message,
  correlationId: correlationId,
  threadRootEventId: threadRootEventId,
  replyToEventId: replyToEventId,
  createdAtUnixMs: createdAtUnixMs,
  finalized: true,
  parts: [
    if (text.isNotEmpty)
      ClientConversationEventPart(
        id: '$id:text',
        eventId: id,
        ordinal: 0,
        kind: ConversationEventPartKind.text,
        content: text,
        createdAtUnixMs: createdAtUnixMs,
      ),
    ...extraParts,
  ],
);

ClientConversationEventPart _photoPart({
  required String eventId,
  int ordinal = 1,
  String name = 'preview.png',
  int createdAtUnixMs = 1735785600000,
}) => ClientConversationEventPart(
  id: '$eventId:image:$ordinal',
  eventId: eventId,
  ordinal: ordinal,
  kind: ConversationEventPartKind.image,
  content: jsonEncode({
    'mediaType': 'image/png',
    'name': name,
    'dataUrl': 'data:image/png;base64,$_samplePngBase64',
  }),
  createdAtUnixMs: createdAtUnixMs,
);

ClientConversationEvent _threadWorkcardEvent({
  required String id,
  required int sequence,
  required String threadRootEventId,
  required String runId,
  required String text,
  String conversationId = 'lico-group-default',
  int createdAtUnixMs = 1735785660000,
}) => ClientConversationEvent(
  id: id,
  conversationId: conversationId,
  sequence: sequence,
  authorMembershipId: 'membership:codex',
  kind: ConversationEventKind.message,
  correlationId: runId,
  threadRootEventId: threadRootEventId,
  createdAtUnixMs: createdAtUnixMs,
  finalized: true,
  parts: [
    ClientConversationEventPart(
      id: '$id:meta',
      eventId: id,
      ordinal: 0,
      kind: ConversationEventPartKind.metadata,
      content: jsonEncode({
        'kind': 'dynamic-room.specialist-turn',
        'posture': 'workcard',
        'agentId': 'codex',
        'displayName': 'Codex',
        'runId': runId,
        'ok': true,
      }),
      createdAtUnixMs: createdAtUnixMs,
    ),
    ClientConversationEventPart(
      id: '$id:text',
      eventId: id,
      ordinal: 1,
      kind: ConversationEventPartKind.text,
      content: text,
      createdAtUnixMs: createdAtUnixMs,
    ),
  ],
);

ClientConversationEvent _threadNoticeEvent({
  required String id,
  required int sequence,
  required String authorMembershipId,
  required String threadRootEventId,
  required String targetEventId,
  required String summary,
  String conversationId = 'lico-group-default',
  int createdAtUnixMs = 1735785720000,
}) => ClientConversationEvent(
  id: id,
  conversationId: conversationId,
  sequence: sequence,
  authorMembershipId: authorMembershipId,
  kind: ConversationEventKind.message,
  createdAtUnixMs: createdAtUnixMs,
  finalized: true,
  parts: [
    ClientConversationEventPart(
      id: '$id:meta',
      eventId: id,
      ordinal: 0,
      kind: ConversationEventPartKind.metadata,
      content: jsonEncode({
        'kind': 'dynamic-room.thread-notice',
        'threadRootEventId': threadRootEventId,
        'targetEventId': targetEventId,
        'summary': summary,
      }),
      createdAtUnixMs: createdAtUnixMs,
    ),
  ],
);

final class _ThreadHarness {
  _ThreadHarness(
    this.tester, {
    required List<ClientConversationEvent> initialEvents,
    List<PrismLiveRun> runs = const [],
  }) : native = _FakeThreadNativePort(),
       port = _ThreadTestRunsPort(
         PrismRoomRunsSnapshot(
           conversationId: 'lico-group-default',
           runs: runs,
           latestEventSeq: 1,
           latestProgressSeq: 1,
           activeCount: runs.where((r) => r.isActive).length,
         ),
       ),
       conversation = ValueNotifier<ClientConversation>(_buildConversation()),
       events = ValueNotifier<List<ClientConversationEvent>>(initialEvents) {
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
    addTearDown(conversation.dispose);
    addTearDown(events.dispose);
  }

  final WidgetTester tester;
  final _FakeThreadNativePort native;
  final _ThreadTestRunsPort port;
  late final ClientConversationController controller;
  late final CanonicalGroupBindingFixture fixture;
  final ValueNotifier<ClientConversation> conversation;
  final ValueNotifier<List<ClientConversationEvent>> events;

  Future<void> mount() async {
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
                    body: ValueListenableBuilder<ClientConversation>(
                      valueListenable: conversation,
                      builder: (context, currentConversation, _) =>
                          ValueListenableBuilder<List<ClientConversationEvent>>(
                            valueListenable: events,
                            builder: (context, currentEvents, _) =>
                                StreamBuilder<bool>(
                                  stream: fixture.changes,
                                  builder: (context, _) =>
                                      CanonicalGroupConversationPane(
                                        framed: false,
                                        conversation: fixture.conversation,
                                        agents: fixture.agents,
                                        canonical:
                                            CanonicalConversationProjection(
                                              conversationId:
                                                  currentConversation.id,
                                              conversation: currentConversation,
                                              events: const [],
                                              canonicalEvents: currentEvents,
                                              assistantModel:
                                                  'gemini-4-carbon-high',
                                              hasEarlier: false,
                                              phase: PresentationPhase.ready,
                                            ),
                                        turns: PersistentTurnProjection(
                                          conversationId:
                                              currentConversation.id,
                                          memberships: const [],
                                        ),
                                        composer: fixture.composer,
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
      ),
    );
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'Telegram in-bubble Thread footer lives inside root bubble, expands Discord curved spine flush below, persists across rebuilds, resets on room switch, and respects workcards toggle',
    (tester) async {
      final initialEvents = <ClientConversationEvent>[
        _textEvent(
          id: 'ev-human-root',
          sequence: 1,
          authorMembershipId: 'membership:owner',
          text: '请帮我排查并发锁冲突问题',
          createdAtUnixMs: 1735785600000,
        ),
        _textEvent(
          id: 'ev-assistant-root',
          sequence: 2,
          authorMembershipId: 'membership:antigravity',
          correlationId: 'turn-assistant-1',
          text: '已分派 Codex 和 Claude Code 在讨论串中并行调查。',
          createdAtUnixMs: 1735785610000,
        ),
        _textEvent(
          id: 'ev-reply-codex',
          sequence: 3,
          authorMembershipId: 'membership:codex',
          correlationId: 'run-codex-1',
          threadRootEventId: 'ev-assistant-root',
          text: '我已定位到互斥锁重入位置。',
          createdAtUnixMs: 1735785630000,
        ),
        _textEvent(
          id: 'ev-reply-owner',
          sequence: 4,
          authorMembershipId: 'membership:owner',
          threadRootEventId: 'ev-assistant-root',
          replyToEventId: 'ev-reply-codex',
          text: '收到，请顺便补一个回归测试。',
          createdAtUnixMs: 1735785645000,
        ),
        _threadWorkcardEvent(
          id: 'ev-reply-workcard',
          sequence: 5,
          threadRootEventId: 'ev-assistant-root',
          runId: 'run-codex-1',
          text: '工作卡片详细 diff 摘要',
          createdAtUnixMs: 1735785660000,
        ),
      ];

      final harness = _ThreadHarness(tester, initialEvents: initialEvents);
      await harness.mount();

      // Main timeline shows top-level human & assistant bubbles only.
      expect(find.text('请帮我排查并发锁冲突问题'), findsOneWidget);
      expect(find.text('已分派 Codex 和 Claude Code 在讨论串中并行调查。'), findsOneWidget);
      // Floating old `...` execution menu is gone from Agent bubbles.
      expect(
        find.byKey(const Key('conversation-execution-menu')),
        findsNothing,
      );
      // Thread replies never appear as top-level bubbles when collapsed.
      expect(find.text('我已定位到互斥锁重入位置。'), findsNothing);
      expect(find.text('收到，请顺便补一个回归测试。'), findsNothing);
      expect(find.text('工作卡片详细 diff 摘要'), findsNothing);

      // Telegram in-bubble Thread footer lives INSIDE the Assistant root bubble
      // with reply count and Discord-style latest-reply micro-preview.
      final threadBar = find.byKey(
        const Key('group-thread-bar-ev-assistant-root'),
      );
      expect(threadBar, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MessagingAgentBubble),
          matching: threadBar,
        ),
        findsOneWidget,
      );
      expect(find.text('3 条回复'), findsOneWidget);
      expect(
        find.byKey(const Key('group-thread-preview-ev-assistant-root')),
        findsOneWidget,
      );

      // Expand inline Thread: Discord curved spine attaches flush beneath root.
      await tester.tap(threadBar);
      await tester.pumpAndSettle();

      final repliesSection = find.byKey(
        const Key('group-thread-replies-ev-assistant-root'),
      );
      expect(repliesSection, findsOneWidget);
      // Flush vertical connection (no 25px dead zone between root bubble & spine).
      final rootBubbleRect = tester.getRect(find.byType(MessagingAgentBubble));
      final repliesRect = tester.getRect(repliesSection);
      expect(repliesRect.top - rootBubbleRect.bottom, lessThanOrEqualTo(3.0));
      // Curved spine painters render for replies + final collapse pill.
      expect(
        find.descendant(of: repliesSection, matching: find.byType(CustomPaint)),
        findsAtLeastNWidgets(4),
      );
      // Redundant top-right Prism/Reply text buttons are removed from replies.
      expect(
        find.byKey(const Key('group-thread-reply-prism-ev-reply-codex')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('group-thread-reply-action-ev-reply-codex')),
        findsNothing,
      );

      expect(find.text('我已定位到互斥锁重入位置。'), findsNWidgets(2));
      expect(find.text('收到，请顺便补一个回归测试。'), findsOneWidget);
      expect(find.text('工作卡片详细 diff 摘要'), findsOneWidget);
      // Quoted reply renders Telegram quote callout; tapping it highlights target.
      final quoteCallout = find.byKey(
        const Key('group-thread-reply-quote-ev-reply-owner'),
      );
      expect(quoteCallout, findsOneWidget);
      await tester.tap(quoteCallout);
      await tester.pump();
      await tester.pump();
      final jumpedTarget = tester.widget<AnimatedContainer>(
        find.byKey(const Key('group-thread-reply-ev-reply-codex')),
      );
      expect(jumpedTarget.decoration, isNot(const BoxDecoration()));

      // Expansion persists across rebuilds of the same conversation.
      harness.events.value = [...initialEvents];
      await tester.pumpAndSettle();
      expect(repliesSection, findsOneWidget);

      // Eye toggle hides workcard-type entries inside expanded Threads while
      // preserving human & Subagent text replies.
      await tester.tap(
        find.byKey(const Key('canonical-group-workcards-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('工作卡片详细 diff 摘要'), findsNothing);
      expect(find.text('我已定位到互斥锁重入位置。'), findsNWidgets(2));
      expect(find.text('收到，请顺便补一个回归测试。'), findsOneWidget);
      expect(find.text('2 条回复'), findsOneWidget);

      // Toggling eye back restores the workcard entry.
      await tester.tap(
        find.byKey(const Key('canonical-group-workcards-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('工作卡片详细 diff 摘要'), findsOneWidget);
      expect(find.text('3 条回复'), findsOneWidget);

      // Collapse via 收起 pill connected to the bottom ╰─ elbow.
      await tester.tap(
        find.byKey(const Key('group-thread-collapse-ev-assistant-root')),
      );
      await tester.pumpAndSettle();
      expect(repliesSection, findsNothing);

      // Re-expand then switch conversation: expansion resets cleanly.
      await tester.tap(threadBar);
      await tester.pumpAndSettle();
      expect(repliesSection, findsOneWidget);
      harness.conversation.value = _buildConversation(
        id: 'lico-group-other',
        title: 'Other Room',
      );
      harness.events.value = const [];
      await tester.pumpAndSettle();
      harness.conversation.value = _buildConversation();
      harness.events.value = initialEvents;
      await tester.pumpAndSettle();
      expect(repliesSection, findsNothing);
    },
  );

  testWidgets(
    'long-press triggers embedded Telegram composer reply header (text and photo thumbnail) while drag does not misfire, and send flattens threadRootEventId',
    (tester) async {
      final initialEvents = <ClientConversationEvent>[
        _textEvent(
          id: 'ev-human-root',
          sequence: 1,
          authorMembershipId: 'membership:owner',
          text: '主聊根消息',
          createdAtUnixMs: 1735785600000,
        ),
        _textEvent(
          id: 'ev-photo-top',
          sequence: 2,
          authorMembershipId: 'membership:codex',
          text: '',
          createdAtUnixMs: 1735785605000,
          extraParts: [_photoPart(eventId: 'ev-photo-top', ordinal: 0)],
        ),
        _textEvent(
          id: 'ev-assistant-root',
          sequence: 3,
          authorMembershipId: 'membership:antigravity',
          correlationId: 'turn-assistant-2',
          text: '助手回复根消息',
          createdAtUnixMs: 1735785610000,
        ),
        _textEvent(
          id: 'ev-reply-codex',
          sequence: 4,
          authorMembershipId: 'membership:codex',
          threadRootEventId: 'ev-assistant-root',
          text: 'Codex 讨论串结论',
          createdAtUnixMs: 1735785620000,
        ),
      ];

      final harness = _ThreadHarness(tester, initialEvents: initialEvents);
      await harness.mount();

      // 1. Dragging > 6px on a bubble cancels long-press so selection doesn't
      // misfire quote-reply.
      final humanTextCenter = tester.getCenter(find.text('主聊根消息'));
      final drag = await tester.startGesture(humanTextCenter);
      await tester.pump(const Duration(milliseconds: 100));
      await drag.moveBy(const Offset(24, 0));
      await tester.pump(MessageInteractionListener.longPressDelay);
      await drag.up();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-composer-reply-chip')), findsNothing);

      // 2. Stationary long-press on photo bubble embeds Telegram reply header
      // WITH 32x32 photo thumbnail and '图片' label INSIDE RuntimeMessageComposer.
      final photoBubble = find.byKey(
        const ValueKey<String>('conversation-image-attachment-0'),
      );
      expect(photoBubble, findsOneWidget);
      final holdPhoto = await tester.startGesture(
        tester.getCenter(photoBubble),
      );
      await tester.pump(
        MessageInteractionListener.longPressDelay +
            const Duration(milliseconds: 20),
      );
      await holdPhoto.up();
      await tester.pumpAndSettle();

      final replyChip = find.byKey(const Key('group-composer-reply-chip'));
      expect(replyChip, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(RuntimeMessageComposer),
          matching: replyChip,
        ),
        findsOneWidget,
      );
      expect(find.text('回复 Codex'), findsOneWidget);
      expect(find.text('图片'), findsOneWidget);
      expect(
        find.byKey(const Key('group-composer-reply-thumbnail')),
        findsOneWidget,
      );

      // Cancel via × button.
      await tester.tap(find.byKey(const Key('group-composer-reply-cancel')));
      await tester.pumpAndSettle();
      expect(replyChip, findsNothing);

      // 3. Expand Thread and stationary long-press on a Thread reply ->
      // sends flat threadRootEventId + exact replyToEventId.
      await tester.tap(
        find.byKey(const Key('group-thread-bar-ev-assistant-root')),
      );
      await tester.pumpAndSettle();
      final holdReply = await tester.startGesture(
        tester.getCenter(find.text('Codex 讨论串结论')),
      );
      await tester.pump(
        MessageInteractionListener.longPressDelay +
            const Duration(milliseconds: 20),
      );
      await holdReply.up();
      await tester.pumpAndSettle();

      expect(replyChip, findsOneWidget);
      expect(find.text('回复 Codex'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '请补充边界用例');
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-send')),
      );
      await tester.pumpAndSettle();

      expect(replyChip, findsNothing);
      final post = harness.fixture.lastPost!;
      expect(post.content, '请补充边界用例');
      expect(post.replyToEventId, 'ev-reply-codex');
      expect(post.threadRootEventId, 'ev-assistant-root');

      // 4. Side-edge reply pill on a top-level bubble starts a new Thread on
      // that bubble and auto-expands when replies arrive.
      await tester.tap(
        find.byKey(const Key('messaging-message-reply-action-ev-human-root')),
      );
      await tester.pumpAndSettle();
      expect(replyChip, findsOneWidget);
      await tester.enterText(find.byType(TextField), '跟进这条主聊消息');
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-send')),
      );
      await tester.pumpAndSettle();
      final rootPost = harness.fixture.lastPost!;
      expect(rootPost.replyToEventId, 'ev-human-root');
      expect(rootPost.threadRootEventId, 'ev-human-root');

      harness.events.value = [
        ...initialEvents,
        _textEvent(
          id: 'ev-human-followup',
          sequence: 5,
          authorMembershipId: 'membership:owner',
          threadRootEventId: 'ev-human-root',
          replyToEventId: 'ev-human-root',
          text: '跟进这条主聊消息',
          createdAtUnixMs: 1735785700000,
        ),
      ];
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('group-thread-replies-ev-human-root')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'right-click context menus differentiate Text vs Photo messages, expose 执行过程 and 在棱镜房间查看, and double-click opens Prism Room while single-click does not',
    (tester) async {
      final runs = <PrismLiveRun>[
        PrismLiveRun.fromJson(const {
          'runId': 'run-codex-1',
          'agentId': 'codex',
          'displayName': 'Codex',
          'posture': 'workcard',
          'state': 'completed',
          'threadRootEventId': 'ev-assistant-root',
          'commentaryLog': ['读取 projection.dart', '校验 1:1 绑定'],
        }),
        PrismLiveRun.fromJson(const {
          'runId': 'run-claude-2',
          'agentId': 'claude-code',
          'displayName': 'Claude Code',
          'posture': 'workcard',
          'state': 'completed',
          'threadRootEventId': 'ev-assistant-root',
          'commentaryLog': ['核查线程索引'],
        }),
      ];
      final initialEvents = <ClientConversationEvent>[
        _textEvent(
          id: 'ev-human-text',
          sequence: 1,
          authorMembershipId: 'membership:owner',
          text: '纯文本人类气泡',
          createdAtUnixMs: 1735785600000,
        ),
        _textEvent(
          id: 'ev-photo-only',
          sequence: 2,
          authorMembershipId: 'membership:codex',
          text: '',
          createdAtUnixMs: 1735785605000,
          extraParts: [_photoPart(eventId: 'ev-photo-only', ordinal: 0)],
        ),
        _textEvent(
          id: 'ev-assistant-root',
          sequence: 3,
          authorMembershipId: 'membership:antigravity',
          text: '并行排查结果汇总在下方讨论串。',
          createdAtUnixMs: 1735785610000,
        ),
        _textEvent(
          id: 'ev-reply-codex',
          sequence: 4,
          authorMembershipId: 'membership:codex',
          correlationId: 'run-codex-1',
          threadRootEventId: 'ev-assistant-root',
          text: 'Codex 已完成代码检查。',
          createdAtUnixMs: 1735785620000,
          extraParts: [_photoPart(eventId: 'ev-reply-codex', ordinal: 1)],
        ),
        _textEvent(
          id: 'ev-reply-claude',
          sequence: 5,
          authorMembershipId: 'membership:claude',
          threadRootEventId: 'ev-assistant-root',
          text: 'Claude Code 已完成测试核对。',
          createdAtUnixMs: 1735785630000,
        ),
        _textEvent(
          id: 'ev-reply-owner',
          sequence: 6,
          authorMembershipId: 'membership:owner',
          threadRootEventId: 'ev-assistant-root',
          text: '看起来很清晰。',
          createdAtUnixMs: 1735785640000,
        ),
      ];

      final harness = _ThreadHarness(
        tester,
        initialEvents: initialEvents,
        runs: runs,
      );
      await harness.mount();

      // 1. Right-click Human TEXT bubble: 回复 ⌘R, 复制文本 ⌘C, destructive 删除;
      // NO 复制图片 / 图片另存为 / 执行过程.
      await tester.tap(find.text('纯文本人类气泡'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('messaging-message-context-menu')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-reply')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-copy-text')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-delete')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-copy-image')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-execution')),
        findsNothing,
      );
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      // 2. Right-click Agent PHOTO-ONLY bubble: 回复 ⌘R, 复制图片 ⌘C, 图片另存为… ⌘S,
      // 执行过程; NO 复制文本 / 删除.
      await tester.tap(
        find.byKey(const ValueKey<String>('conversation-image-attachment-0')),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('messaging-glass-menu-reply')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-copy-image')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-save-images')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-execution')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-copy-text')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-delete')),
        findsNothing,
      );
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      // 3. Expand Thread: single-click does NOT open Prism Room; double-click
      // opens Prism Room focused on the linked run card!
      await tester.tap(
        find.byKey(const Key('group-thread-bar-ev-assistant-root')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('prism-parallel-overview')), findsNothing);

      final claudeText = find.text('Claude Code 已完成测试核对。');
      await tester.tap(claudeText);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('prism-parallel-overview')), findsNothing);

      // Double-click opens Prism Room.
      final claudeCenter = tester.getCenter(claudeText);
      await tester.tapAt(claudeCenter);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(claudeCenter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('prism-parallel-overview')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('prism-run-run-claude-2')),
        findsOneWidget,
      );

      // Close Prism Room, then right-click Codex Thread reply (has both photo
      // AND text AND linked run) -> exposes 复制图片, 图片另存为…, 复制文本,
      // and 在棱镜房间查看 -> clicking 在棱镜房间查看 opens Prism Room!
      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('prism-parallel-overview')), findsNothing);

      await tester.tap(
        find.text('Codex 已完成代码检查。'),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('messaging-glass-menu-copy-image')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-save-images')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-copy-text')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messaging-glass-menu-prism-room')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('messaging-glass-menu-prism-room')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('prism-parallel-overview')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('prism-run-run-codex-1')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'thread-notice chip stays visible with workcards hidden and clicking expands and highlights target thread reply',
    (tester) async {
      final initialEvents = <ClientConversationEvent>[
        _textEvent(
          id: 'ev-assistant-root',
          sequence: 1,
          authorMembershipId: 'membership:antigravity',
          text: '正在跟踪数据库迁移问题。',
          createdAtUnixMs: 1735785600000,
        ),
        _textEvent(
          id: 'ev-reply-target',
          sequence: 2,
          authorMembershipId: 'membership:codex',
          threadRootEventId: 'ev-assistant-root',
          text: '迁移脚本缺少幂等索引判断，已给出补丁。',
          createdAtUnixMs: 1735785620000,
        ),
        _threadNoticeEvent(
          id: 'ev-notice-1',
          sequence: 3,
          authorMembershipId: 'membership:codex',
          threadRootEventId: 'ev-assistant-root',
          targetEventId: 'ev-reply-target',
          summary: '已给出幂等索引补丁',
          createdAtUnixMs: 1735785630000,
        ),
      ];

      final harness = _ThreadHarness(tester, initialEvents: initialEvents);
      await harness.mount();

      final noticeChip = find.byKey(
        const Key('group-thread-notice-ev-notice-1'),
      );
      expect(noticeChip, findsOneWidget);
      expect(find.textContaining('在讨论串中回复了：已给出幂等索引补丁'), findsOneWidget);
      expect(
        find.byKey(const Key('group-thread-notice-view-ev-notice-1')),
        findsOneWidget,
      );

      // Hide workcards toggle keeps thread-notice jump chip visible.
      await tester.tap(
        find.byKey(const Key('canonical-group-workcards-toggle')),
      );
      await tester.pumpAndSettle();
      expect(noticeChip, findsOneWidget);

      // Clicking the jump reminder expands the target Thread and highlights
      // the target reply.
      await tester.tap(noticeChip);
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const Key('group-thread-replies-ev-assistant-root')),
        findsOneWidget,
      );
      final highlightedDecoration = tester
          .widget<AnimatedContainer>(
            find.byKey(const Key('group-thread-reply-ev-reply-target')),
          )
          .decoration;

      // Highlight clears to resting surface after toastDwell.
      await tester.pump(LicoMotion.toastDwell);
      await tester.pump();
      final restingDecoration = tester
          .widget<AnimatedContainer>(
            find.byKey(const Key('group-thread-reply-ev-reply-target')),
          )
          .decoration;
      expect(highlightedDecoration, isNot(equals(restingDecoration)));
    },
  );
}
