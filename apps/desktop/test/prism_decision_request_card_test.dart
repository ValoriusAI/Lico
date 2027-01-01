import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/agent_conversation_tab_activity.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/presentation/prism_decision_cooling_off_preference.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_timeline.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_render_adapter.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/dynamic_room_workcard.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/projection.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_contact_list.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_participant_flow.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/prism_decision_request_card.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/layout/layout_palette.dart';
import 'package:licoup/src/frontend/shared/layout_palette_projection.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/platform/presentation/file_prism_decision_cooling_off_store.dart';
import 'package:licoup/src/platform/storage/portable_data_root.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';

final class _FakeDecisionPort implements PrismDecisionPort {
  _FakeDecisionPort({this.pendingResult});

  final Completer<String?>? pendingResult;
  final List<({String room, String taskId, String choiceId, String? note})>
  calls = [];

  @override
  bool get isLive => true;

  @override
  Future<String?> resolveDecision(
    String conversationId, {
    required String taskId,
    required String choiceId,
    String? note,
    bool suppressAssistant = false,
  }) async {
    calls.add((
      room: conversationId,
      taskId: taskId,
      choiceId: choiceId,
      note: note,
    ));
    if (pendingResult != null) {
      return pendingResult!.future;
    }
    return null;
  }
}

ClientConversation _fixtureConversation() => ClientConversation.fromJson({
  'id': 'lico-group-default',
  'title': 'Prism',
  'isGroup': true,
  'archived': false,
  'revision': 4,
  'eventCount': 1,
  'createdAtUnixMs': 1798425700000,
  'updatedAtUnixMs': 1798425734893,
  'assistantMembershipId': 'm-assistant',
  'memberships': [
    {
      'id': 'm-assistant',
      'conversationId': 'lico-group-default',
      'principal': {
        'id': 'agent:antigravity',
        'kind': 'agent',
        'displayName': 'Antigravity',
        'agentId': 'antigravity',
        'createdAtUnixMs': 1,
      },
      'access': 'member',
      'status': 'active',
      'joinedAtUnixMs': 1,
    },
  ],
});

ClientConversationEvent _fixtureDecisionEvent() =>
    ClientConversationEvent.fromJson({
      'id': 'evt-1',
      'conversationId': 'lico-group-default',
      'sequence': 8,
      'kind': 'message',
      'authorMembershipId': 'm-assistant',
      'finalized': true,
      'createdAtUnixMs': 1798425734893,
      'parts': [
        {
          'id': 'p-text',
          'eventId': 'evt-1',
          'ordinal': 0,
          'kind': 'text',
          'content': '[Decision Required] Pick tier\n1. Surgical [Recommended]',
          'createdAtUnixMs': 1798425734893,
        },
        {
          'id': 'p-meta',
          'eventId': 'evt-1',
          'ordinal': 1,
          'kind': 'metadata',
          'content': jsonEncode({
            'kind': 'decision_request',
            'taskId': 'batch1-gateway',
            'question': '流式连接改动如何提取？',
            'impactScope': 'example/stream-client',
            'options': [
              {
                'id': 'surgical',
                'label': '只提纯流式断连与空 delta 修复',
                'rationale': '避免不必要样板膨胀',
                'recommended': true,
              },
              {'id': 'skip', 'label': '跳过本仓', 'recommended': false},
            ],
          }),
          'createdAtUnixMs': 1798425734893,
        },
      ],
    });

void main() {
  testWidgets(
    'PrismDecisionRequestCard enforces 2.5s cooling-off hold ring and folds unselected options on resolve',
    (tester) async {
      final port = _FakeDecisionPort();
      final conversation = _fixtureConversation();
      final requestEvent = _fixtureDecisionEvent();

      late AgentConversationSession session;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismDecisionPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark),
            home: Builder(
              builder: (context) {
                session = canonicalGroupConversationSession(conversation, [
                  requestEvent,
                ], LicoStrings.of(context));
                return Scaffold(
                  body: PrismDecisionRequestCard(
                    message: session.messages.single,
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const Key('prism-decision-hold-ring-batch1-gateway-surgical'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const Key('prism-decision-cooling-off-badge-batch1-gateway'),
        ),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('prism-decision-note-batch1-gateway')),
        '顺带跑完单测',
      );

      // Quick tap or releasing at 1.2s (< 2.5s cooling-off) must NOT submit,
      // and the hold ring renders a pure sweep without numeric countdown text.
      final optionFinder = find.byKey(
        const Key('prism-decision-option-batch1-gateway-surgical'),
      );
      final ringFinder = find.byKey(
        const Key('prism-decision-hold-ring-batch1-gateway-surgical'),
      );
      expect(find.textContaining('2.5'), findsNothing);
      final shortHold = await tester.startGesture(
        tester.getCenter(optionFinder),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      expect(
        find.descendant(of: ringFinder, matching: find.byType(Text)),
        findsNothing,
      );
      expect(port.calls, isEmpty);
      await shortHold.up();
      await tester.pumpAndSettle();
      expect(port.calls, isEmpty);

      // Holding for the full 2.5s cooling-off duration confirms and submits.
      final fullHold = await tester.startGesture(
        tester.getCenter(optionFinder),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2500));
      await fullHold.up();
      await tester.pumpAndSettle();

      expect(port.calls, hasLength(1));
      expect(port.calls.single.room, 'lico-group-default');
      expect(port.calls.single.taskId, 'batch1-gateway');
      expect(port.calls.single.choiceId, 'surgical');
      expect(port.calls.single.note, '顺带跑完单测');

      // Resolved card folds rejected options by default to keep long threads fast.
      expect(find.text('跳过本仓'), findsNothing);
      final toggleFinder = find.byKey(
        const Key('prism-decision-toggle-options-batch1-gateway'),
      );
      expect(toggleFinder, findsOneWidget);
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(find.text('跳过本仓'), findsOneWidget);
    },
  );

  testWidgets(
    'PrismDecisionRequestCard supports custom cooling-off duration and instant tap when disabled',
    (tester) async {
      final port = _FakeDecisionPort();
      final conversation = _fixtureConversation();
      final requestEvent = _fixtureDecisionEvent();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prismDecisionPortProvider.overrideWithValue(port),
            prismDecisionCoolingOffProvider.overrideWithValue(
              const PrismDecisionCoolingOffPreference(
                enabled: false,
                durationMs: 2500,
              ),
            ),
          ],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark),
            home: Builder(
              builder: (context) {
                final session = canonicalGroupConversationSession(
                  conversation,
                  [requestEvent],
                  LicoStrings.of(context),
                );
                return Scaffold(
                  body: PrismDecisionRequestCard(
                    message: session.messages.single,
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('prism-decision-option-batch1-gateway-surgical')),
      );
      await tester.pumpAndSettle();
      expect(port.calls, hasLength(1));
    },
  );

  testWidgets(
    'PrismDecisionRequestCard morphs ring to checkmark on exact 2.5s completion frame without waiting for backend IPC',
    (tester) async {
      final pendingIpc = Completer<String?>();
      final port = _FakeDecisionPort(pendingResult: pendingIpc);
      final conversation = _fixtureConversation();
      final requestEvent = _fixtureDecisionEvent();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismDecisionPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark),
            home: Builder(
              builder: (context) {
                final session = canonicalGroupConversationSession(
                  conversation,
                  [requestEvent],
                  LicoStrings.of(context),
                );
                return Scaffold(
                  body: PrismDecisionRequestCard(
                    message: session.messages.single,
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final optionFinder = find.byKey(
        const Key('prism-decision-option-batch1-gateway-surgical'),
      );
      final hold = await tester.startGesture(tester.getCenter(optionFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2500));

      // Before backend IPC resolves, the ring has ALREADY entered confirmed
      // checkmark morph with zero CircularProgressIndicator stall.
      await tester.pump();
      expect(port.calls, hasLength(1));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Decision recorded'), findsOneWidget);
      expect(find.text('跳过本仓'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('confirmed-ring-2500')),
        findsOneWidget,
      );

      await hold.up();
      pendingIpc.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('Decision recorded'), findsOneWidget);
    },
  );

  test(
    'FilePrismDecisionCoolingOffStore round-trips custom settings',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'lico-cooling-off-',
      );
      addTearDown(() => tempDir.delete(recursive: true));
      final root = PortableDataRoot(dataDirectoryOverride: tempDir);
      const store = FilePrismDecisionCoolingOffStore();

      expect(
        await store.load(root),
        PrismDecisionCoolingOffPreference.defaults,
      );

      const custom = PrismDecisionCoolingOffPreference(
        enabled: true,
        durationMs: 4000,
      );
      await store.save(root, custom);
      expect(await store.load(root), custom);
      expect(custom.formattedSeconds, '4');
      expect(
        PrismDecisionCoolingOffPreference.tryParseSecondsToMs('2.5秒'),
        2500,
      );
    },
  );

  testWidgets(
    'PrismDecisionRequestCard and DynamicRoomWorkcard share identical column width',
    (tester) async {
      final decisionMessage = AgentConversationMessage(
        id: 'msg-decision',
        role: 'assistant',
        createdAt: '',
        cardType: 'decision-request-card',
        text: jsonEncode({
          'taskId': 'width-check',
          'question': '对齐卡片宽度？',
          'conversationId': 'lico-group-default',
          'options': [
            {
              'id': 'align',
              'label': '等宽对齐',
              'rationale': '驻场卡与审批卡共用同一列宽',
              'recommended': true,
            },
          ],
        }),
      );
      const workcardMessage = AgentConversationMessage(
        id: 'msg-workcard',
        role: 'event',
        text: '',
        createdAt: '',
        cardType: 'dynamic-room.workcard',
        cardTitle: '执勤中',
        cardSubtitle: '正在思考与分析...',
        participantLabel: 'Codex',
        participantAgentId: 'codex',
        workcard: (model: 'gpt-6.3-astra', status: RoomWorkStatus.running),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prismDecisionPortProvider.overrideWithValue(_FakeDecisionPort()),
          ],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 760,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PrismDecisionRequestCard(message: decisionMessage),
                      DynamicRoomWorkcard(
                        message: workcardMessage,
                        conversationId: 'lico-group-default',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final decisionRect = tester.getRect(
        find.byKey(const Key('prism-decision-card-width-check')),
      );
      final workcardRect = tester.getRect(
        find.byKey(const Key('dynamic-room-workcard-surface-msg-workcard')),
      );
      expect(workcardRect.left, decisionRect.left);
      expect(workcardRect.right, decisionRect.right);
      expect(workcardRect.width, 760);
    },
  );

  testWidgets(
    'MessagingParticipantFlow auto-folds older transcript entries and older settled workcards',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      final messages = <AgentConversationMessage>[
        for (var i = 0; i < 30; i++)
          AgentConversationMessage(
            id: 'm-$i',
            stableIdentity: 'm-$i',
            role: i.isEven ? 'user' : 'assistant',
            text: 'msg-body-$i',
            createdAt: DateTime.utc(2026, 12, 29, 0, i).toIso8601String(),
          ),
      ];
      final items = buildConversationTimelineItems(
        messages,
        'fold-test',
      ).reversed.toList(growable: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.dark),
          home: Scaffold(
            body: MessagingParticipantFlow(
              items: items,
              adapter: AgentRenderAdapter.fallback(),
              target: TargetCandidate(
                target: 'codex',
                label: 'Codex',
                kind: 'cli',
                status: TargetCandidateStatus.detected,
                configured: true,
                confidence: 1,
                adapterStatus: 'implemented',
              ),
              scrollController: controller,
              autoFoldOlderEntries: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll to top of the currently visible window: older entries are folded.
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('messaging-folded-older-history')),
        findsOneWidget,
      );
      expect(find.text('msg-body-0', findRichText: true), findsNothing);

      // Unfolding reveals the older entries.
      await tester.tap(find.byKey(const Key('messaging-unfold-older-batch')));
      await tester.pumpAndSettle();
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.text('msg-body-0', findRichText: true), findsOneWidget);
    },
  );

  testWidgets(
    'MessagingContactList folds conversations unused for over 14 days when foldInactiveItems is enabled',
    (tester) async {
      final nowMs = DateTime.utc(2026, 12, 29, 8).millisecondsSinceEpoch;
      final oldMs = DateTime.utc(2026, 11, 20, 8).millisecondsSinceEpoch;
      final groups = <ClientConversationSummary>[
        for (var i = 0; i < 3; i++)
          ClientConversationSummary(
            id: 'recent-$i',
            title: 'Recent Room $i',
            archived: false,
            group: true,
            revision: 1,
            updatedAtUnixMs: nowMs - i * 60000,
            membershipCount: 2,
            eventCount: 4,
          ),
        for (var i = 0; i < 2; i++)
          ClientConversationSummary(
            id: 'stale-$i',
            title: 'Stale Room $i',
            archived: false,
            group: true,
            revision: 1,
            updatedAtUnixMs: oldMs - i * 60000,
            membershipCount: 2,
            eventCount: 2,
          ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.dark),
          home: Builder(
            builder: (context) => LayoutPaletteScope(
              palette: layoutPaletteFromColors(context.licoColors),
              child: Scaffold(
                body: SizedBox(
                  width: 320,
                  height: 640,
                  child: MessagingContactList(
                    targets: const [],
                    sessionsByAgent: const {},
                    selectedAgentId: '',
                    groupConversations: groups,
                    selectedGroupConversationId: 'recent-0',
                    activityFor: (_) => AgentConversationTabActivity.none,
                    onSelectAgent: (_) {},
                    onNewConversation: () {},
                    foldInactiveItems: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Recent Room 0'), findsOneWidget);
      expect(find.text('Stale Room 0'), findsNothing);
      final toggle = find.byKey(
        const Key('messaging-inactive-conversations-toggle'),
      );
      expect(toggle, findsOneWidget);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('Stale Room 0'), findsOneWidget);
      expect(find.text('Stale Room 1'), findsOneWidget);
    },
  );
}
