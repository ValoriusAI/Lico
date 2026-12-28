import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/dynamic_room_workcard.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/projection.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/prism_decision_request_card.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';

final class _FakeDecisionPort implements PrismDecisionPort {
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
    return null;
  }
}

void main() {
  testWidgets(
    'PrismDecisionRequestCard projects clickable options and submits choice',
    (tester) async {
      final port = _FakeDecisionPort();
      final conversation = ClientConversation.fromJson({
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
      final requestEvent = ClientConversationEvent.fromJson({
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
            'content':
                '[Decision Required] Pick tier\n1. Surgical [Recommended]',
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

      expect(session.messages, hasLength(1));
      expect(session.messages.single.cardType, 'decision-request-card');
      expect(
        session.messages.single.kind,
        AgentConversationMessageKind.assistant,
      );
      expect(find.text('流式连接改动如何提取？'), findsOneWidget);
      expect(find.text('只提纯流式断连与空 delta 修复'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('prism-decision-note-batch1-gateway')),
        '顺带跑完单测',
      );
      await tester.tap(
        find.byKey(const Key('prism-decision-option-batch1-gateway-surgical')),
      );
      await tester.pumpAndSettle();

      expect(port.calls, hasLength(1));
      expect(port.calls.single.room, 'lico-group-default');
      expect(port.calls.single.taskId, 'batch1-gateway');
      expect(port.calls.single.choiceId, 'surgical');
      expect(port.calls.single.note, '顺带跑完单测');
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Text && (w.data == '已确认决策' || w.data == 'Decision recorded'),
        ),
        findsOneWidget,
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
}
