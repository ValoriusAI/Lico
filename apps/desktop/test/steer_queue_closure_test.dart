import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/application/features/agents/conversation/conversation_turn_queue.dart';
import 'package:licoup/src/application/features/conversations/client_conversation_controller.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';

import '../tool/design_fixture/fixture_data.dart';
import '../tool/design_fixture/fixture_services.dart';

TargetCandidate _target(String id, {String label = '', bool? interruptSteer}) =>
    TargetCandidate(
      id: id,
      target: id,
      label: label.isEmpty ? id : label,
      kind: 'cli',
      status: 'detected',
      configured: true,
      confidence: 1,
      binaryPath: '/bin/$id',
      adapterStatus: 'implemented',
      adapterCapabilities: {
        if (interruptSteer != null)
          'conversationCapabilityMatrix': {'interruptSteer': interruptSteer},
      },
    );

ConversationQueuedTurn _turn(
  int id,
  String text, {
  String scopeKey = 'session:codex:s1',
  TargetCandidate? agent,
}) => ConversationQueuedTurn(
  submissionId: id,
  agent: agent ?? _target('codex', label: 'Codex', interruptSteer: true),
  text: text,
  session: null,
  nativeSessionId: 's1',
  workingDirectory: '/workspace',
  model: 'gpt-5.4',
  reasoningEffort: 'high',
  scopeKey: scopeKey,
);

void main() {
  group('ComposerQueuedItem & ComposerProjection contracts', () {
    test('derives queuedMessages from queuedItems and vice versa', () {
      final fromItems = ComposerProjection(
        conversationId: 'group:room-1',
        draft: '',
        inputEnabled: true,
        sendLabel: 'Steer',
        canSteer: true,
        targetTurnActive: true,
        queuedItems: const [
          ComposerQueuedItem(
            id: 'ev-11',
            preview: '优先修单测',
            text: '优先修单测\n再看构建',
            targetAgentId: 'codex',
            targetLabel: 'Codex',
            canSteerNow: true,
            threadRootEventId: 'ev-4',
            replyToEventId: 'ev-7',
          ),
        ],
      );
      expect(fromItems.queuedMessages, ['优先修单测']);
      expect(fromItems.queuedItems.single.targetAgentId, 'codex');
      expect(fromItems.targetTurnActive, isTrue);

      final fromLegacy = ComposerProjection(
        conversationId: 'session:codex:s1',
        draft: '',
        inputEnabled: true,
        sendLabel: 'Send',
        queuedMessages: const ['legacy follow-up'],
      );
      expect(fromLegacy.queuedItems, hasLength(1));
      expect(fromLegacy.queuedItems.single.preview, 'legacy follow-up');
      expect(fromLegacy.queuedItems.single.text, 'legacy follow-up');

      final diff = ComposerProjection(
        conversationId: 'group:room-1',
        draft: '',
        inputEnabled: true,
        sendLabel: 'Steer',
        canSteer: true,
        targetTurnActive: false,
        queuedItems: fromItems.queuedItems,
      );
      expect(fromItems, isNot(equals(diff)));
    });

    test('TargetCandidate.supportsInterruptSteerForAgent honors capability '
        'matrix with fallback', () {
      final targets = [
        _target('codex', interruptSteer: false),
        _target('opencode', interruptSteer: true),
        _target('claude-code'),
        _target('kimi-code'),
      ];
      // Explicit matrix overrides default fallback.
      expect(
        TargetCandidate.supportsInterruptSteerForAgent(targets, 'codex'),
        isFalse,
      );
      expect(
        TargetCandidate.supportsInterruptSteerForAgent(targets, 'opencode'),
        isTrue,
      );
      // Absent matrix falls back to defaultInterruptSteerAgentIds.
      expect(
        TargetCandidate.supportsInterruptSteerForAgent(targets, 'claude-code'),
        isTrue,
      );
      expect(
        TargetCandidate.supportsInterruptSteerForAgent(targets, 'kimi-code'),
        isFalse,
      );
      expect(
        TargetCandidate.supportsInterruptSteerForAgent(targets, 'antigravity'),
        isTrue,
      );
      expect(
        TargetCandidate.supportsInterruptSteerForAgent(targets, 'pi'),
        isTrue,
      );
      expect(
        TargetCandidate.supportsInterruptSteerForAgent(targets, ''),
        isFalse,
      );
    });
  });

  group('1:1 ConversationTurnQueue mutation', () {
    test(
      'supports pendingTurnsForScope, removeBySubmissionId, and addFront',
      () {
        final queue = ConversationTurnQueue();
        queue.add(_turn(1, 'first', scopeKey: 'scope-a'));
        queue.add(_turn(2, 'second', scopeKey: 'scope-b'));
        queue.add(_turn(3, 'third', scopeKey: 'scope-a'));

        expect(
          queue.pendingTurnsForScope('scope-a').map((t) => t.submissionId),
          [1, 3],
        );
        expect(
          queue.pendingTurnsForScope('scope-b').map((t) => t.submissionId),
          [2],
        );

        final removed = queue.removeBySubmissionId(3);
        expect(removed?.text, 'third');
        expect(queue.removeBySubmissionId(3), isNull);
        expect(
          queue.pendingTurnsForScope('scope-a').map((t) => t.submissionId),
          [1],
        );

        expect(queue.addFront(removed!), isTrue);
        expect(queue.removeFirst()?.submissionId, 3);
        expect(queue.removeFirst()?.submissionId, 1);
        expect(queue.removeFirst()?.submissionId, 2);
        expect(queue.isEmpty, isTrue);
      },
    );
  });

  group('ClientConversationController authoritative group queue RPCs', () {
    test('syncs queuedMessages from conversation.get, cancel, edit, and '
        'steer', () async {
      final runner = _QueueContractRunner();
      final controller = ClientConversationController(native: runner);
      addTearDown(controller.dispose);

      await controller.initialize();
      await controller.selectConversation('conv-queue');

      // Initial snapshot from conversation.get carries 2 authoritative items.
      expect(controller.queuedMessagesFor('conv-queue').map((i) => i.eventId), [
        'ev-q1',
        'ev-q2',
      ]);
      expect(controller.queuedMessagePreviewsFor('conv-queue'), [
        '先跑单测',
        '顺手核对主题色',
      ]);

      // Edit recalls ev-q1 via conversation.queue.cancel and returns text + thread ids.
      final recalled = await controller.editQueuedMessage('ev-q1');
      expect(recalled, isNotNull);
      expect(recalled!.text, '先跑单测\n并检查日志');
      expect(recalled.threadRootEventId, 'ev-4');
      expect(recalled.replyToEventId, 'ev-7');
      final cancelReq = runner.requests.lastWhere(
        (r) => r['action'] == 'conversation.queue.cancel',
      );
      expect(cancelReq['conversationId'], 'conv-queue');
      expect(cancelReq['ownerMembershipId'], 'm-owner');
      expect(cancelReq['eventId'], 'ev-q1');
      expect(controller.queuedMessagesFor('conv-queue').map((i) => i.eventId), [
        'ev-q2',
      ]);

      // Steer promotes ev-q2 via conversation.queue.steer.
      expect(await controller.steerQueuedMessage('ev-q2'), isTrue);
      final steerReq = runner.requests.lastWhere(
        (r) => r['action'] == 'conversation.queue.steer',
      );
      expect(steerReq['eventId'], 'ev-q2');
      expect(controller.queuedMessagesFor('conv-queue'), isEmpty);

      // Refresh calls conversation.queue.list and reconciles newly added server item.
      runner.queued.add({
        'queueId': 'ev-q3',
        'eventId': 'ev-q3',
        'turnIds': ['turn-q3'],
        'membershipIds': ['m-opencode'],
        'agentIds': ['opencode'],
        'preview': '再看一遍浅色主题',
        'text': '再看一遍浅色主题',
        'hasImages': false,
        'createdAtUnixMs': 1700000003000,
      });
      final refreshed = await controller.refreshQueuedMessages();
      expect(refreshed.map((i) => i.eventId), ['ev-q3']);

      // Steer failure (steer_unsupported) keeps item intact.
      runner.rejectSteerCode = 'steer_unsupported';
      expect(await controller.steerQueuedMessage('ev-q3'), isFalse);
      expect(controller.queuedMessagesFor('conv-queue').map((i) => i.eventId), [
        'ev-q3',
      ]);

      // Cancel removes ev-q3 cleanly.
      expect(await controller.cancelQueuedMessage('ev-q3'), isTrue);
      expect(controller.queuedMessagesFor('conv-queue'), isEmpty);
    });
  });

  group('Design fixture queue RPCs in memory', () {
    setUp(resetFixtureGroupEvents);
    tearDown(resetFixtureGroupEvents);

    test('supports queue dispatch, list, steer (Codex vs OpenCode), and '
        'cancel recall', () async {
      // 1. Quote-reply Codex (ev-7) with deliveryMode: queue -> steer succeeds.
      final postCodex = await fixtureConversationTransport.native
          .executeClientConversation(
            ClientConversationCommand(const {
              'action': 'conversation.message.post',
              'conversationId': fixtureGroupId,
              'authorMembershipId': ownerMembershipId,
              'content': '顺手测一下边界用例',
              'replyToEventId': fixtureCodexThreadReplyEventId,
            }),
          );
      final codexEventId = ((postCodex['result'] as Map)['event'] as Map)['id']
          .toString();
      final dispatchCodex = await fixtureConversationTransport.native
          .executeClientConversation(
            ClientConversationCommand({
              'action': 'conversation.dispatch.after-post',
              'conversationId': fixtureGroupId,
              'eventId': codexEventId,
              'deliveryMode': 'queue',
            }),
          );
      final queuedAfterCodex =
          (dispatchCodex['result'] as Map)['queuedMessages'] as List;
      expect(queuedAfterCodex, hasLength(1));
      expect((queuedAfterCodex.single as Map)['agentIds'], ['codex']);
      expect(
        (queuedAfterCodex.single as Map)['threadRootEventId'],
        fixtureThreadRootEventId,
      );

      final steerCodex = await fixtureConversationTransport.native
          .executeClientConversation(
            ClientConversationCommand({
              'action': 'conversation.queue.steer',
              'conversationId': fixtureGroupId,
              'ownerMembershipId': ownerMembershipId,
              'eventId': codexEventId,
            }),
          );
      expect((steerCodex['result'] as Map)['ok'], isTrue);
      expect((steerCodex['result'] as Map)['disposition'], 'steered');
      expect((steerCodex['result'] as Map)['queuedMessages'], isEmpty);

      // 2. Quote-reply OpenCode (ev-9, non-steer) -> steer rejected, cancel recalls text.
      final postOpenCode = await fixtureConversationTransport.native
          .executeClientConversation(
            ClientConversationCommand(const {
              'action': 'conversation.message.post',
              'conversationId': fixtureGroupId,
              'authorMembershipId': ownerMembershipId,
              'content': '也核对下浅色导航栏',
              'replyToEventId': 'ev-9',
            }),
          );
      final openCodeEventId =
          ((postOpenCode['result'] as Map)['event'] as Map)['id'].toString();
      await fixtureConversationTransport.native.executeClientConversation(
        ClientConversationCommand({
          'action': 'conversation.dispatch.after-post',
          'conversationId': fixtureGroupId,
          'eventId': openCodeEventId,
          'deliveryMode': 'queue',
        }),
      );

      final steerOpenCode = await fixtureConversationTransport.native
          .executeClientConversation(
            ClientConversationCommand({
              'action': 'conversation.queue.steer',
              'conversationId': fixtureGroupId,
              'ownerMembershipId': ownerMembershipId,
              'eventId': openCodeEventId,
            }),
          );
      expect((steerOpenCode['result'] as Map)['ok'], isFalse);
      expect((steerOpenCode['result'] as Map)['code'], 'steer_unsupported');
      expect((steerOpenCode['result'] as Map)['queuedMessages'], hasLength(1));

      final cancelOpenCode = await fixtureConversationTransport.native
          .executeClientConversation(
            ClientConversationCommand({
              'action': 'conversation.queue.cancel',
              'conversationId': fixtureGroupId,
              'ownerMembershipId': ownerMembershipId,
              'eventId': openCodeEventId,
            }),
          );
      final cancelResult = cancelOpenCode['result'] as Map;
      expect(cancelResult['ok'], isTrue);
      expect(cancelResult['cancelled'], isTrue);
      expect(cancelResult['text'], '也核对下浅色导航栏');
      expect(cancelResult['threadRootEventId'], fixtureThreadRootEventId);
      expect(cancelResult['replyToEventId'], 'ev-9');
      expect(cancelResult['queuedMessages'], isEmpty);
      expect(
        fixtureGroupEvents.any((e) => e['id'] == openCodeEventId),
        isFalse,
      );
    });
  });
}

final class _QueueContractRunner implements ClientConversationNativePort {
  final List<Map<String, dynamic>> requests = [];
  String? rejectSteerCode;
  final List<Map<String, dynamic>> queued = [
    {
      'queueId': 'ev-q1',
      'eventId': 'ev-q1',
      'turnIds': ['turn-q1'],
      'membershipIds': ['m-codex'],
      'agentIds': ['codex'],
      'preview': '先跑单测',
      'text': '先跑单测\n并检查日志',
      'hasImages': false,
      'threadRootEventId': 'ev-4',
      'replyToEventId': 'ev-7',
      'createdAtUnixMs': 1700000001000,
    },
    {
      'queueId': 'ev-q2',
      'eventId': 'ev-q2',
      'turnIds': ['turn-q2'],
      'membershipIds': ['m-antigravity'],
      'agentIds': ['antigravity'],
      'preview': '顺手核对主题色',
      'text': '顺手核对主题色',
      'hasImages': false,
      'createdAtUnixMs': 1700000002000,
    },
  ];

  List<Map<String, dynamic>> _snapshot() => [
    for (final item in queued) Map<String, dynamic>.from(item),
  ];

  @override
  Future<Map<String, dynamic>> executeClientConversation(
    ClientConversationCommand command,
  ) async {
    final payload = Map<String, dynamic>.from(command.payload);
    requests.add(payload);
    switch (command.action) {
      case 'conversation.list':
        return {
          'ok': true,
          'result': [
            {
              'id': 'conv-queue',
              'title': 'Queue test room',
              'archived': false,
              'pinned': false,
              'isGroup': true,
              'revision': 2,
              'updatedAtUnixMs': 1700000000000,
              'membershipCount': 3,
              'eventCount': 2,
              'memberAgentIds': ['antigravity', 'codex'],
              'hasLocalOwner': true,
            },
          ],
        };
      case 'conversation.get':
        return {
          'ok': true,
          'result': {
            'id': 'conv-queue',
            'title': 'Queue test room',
            'archived': false,
            'pinned': false,
            'isGroup': true,
            'assistantMembershipId': 'm-antigravity',
            'revision': 2,
            'createdAtUnixMs': 1700000000000,
            'updatedAtUnixMs': 1700000000000,
            'memberships': [
              {
                'id': 'm-owner',
                'conversationId': 'conv-queue',
                'access': 'owner',
                'status': 'active',
                'joinedAtUnixMs': 1700000000000,
                'principal': {
                  'id': 'human:local',
                  'kind': 'human',
                  'displayName': 'You',
                  'createdAtUnixMs': 1700000000000,
                },
              },
              {
                'id': 'm-antigravity',
                'conversationId': 'conv-queue',
                'access': 'member',
                'status': 'active',
                'joinedAtUnixMs': 1700000000000,
                'principal': {
                  'id': 'agent:antigravity',
                  'kind': 'agent',
                  'displayName': 'Antigravity',
                  'agentId': 'antigravity',
                  'createdAtUnixMs': 1700000000000,
                },
              },
              {
                'id': 'm-codex',
                'conversationId': 'conv-queue',
                'access': 'member',
                'status': 'active',
                'joinedAtUnixMs': 1700000000000,
                'principal': {
                  'id': 'agent:codex',
                  'kind': 'agent',
                  'displayName': 'Codex',
                  'agentId': 'codex',
                  'createdAtUnixMs': 1700000000000,
                },
              },
            ],
            'eventCount': 2,
            'nativeSessionReferences': const <Object>[],
            'taskViews': const <Object>[],
            'queuedMessages': _snapshot(),
          },
        };
      case 'conversation.events.page':
        return const {
          'ok': true,
          'result': {
            'events': <Object>[],
            'nextCursor': '',
            'totalCount': 0,
            'hasEarlier': false,
          },
        };
      case 'conversation.queue.list':
        return {
          'ok': true,
          'result': {'ok': true, 'queuedMessages': _snapshot()},
        };
      case 'conversation.queue.cancel':
        final eventId = (payload['eventId'] ?? '').toString();
        final idx = queued.indexWhere((item) => item['eventId'] == eventId);
        if (idx < 0) {
          return {
            'ok': true,
            'result': {
              'ok': false,
              'code': 'queue_item_already_dispatched',
              'queuedMessages': _snapshot(),
            },
          };
        }
        final removed = queued.removeAt(idx);
        return {
          'ok': true,
          'result': {
            'ok': true,
            'cancelled': true,
            'eventId': eventId,
            'text': removed['text'],
            if (removed['threadRootEventId'] != null)
              'threadRootEventId': removed['threadRootEventId'],
            if (removed['replyToEventId'] != null)
              'replyToEventId': removed['replyToEventId'],
            'queuedMessages': _snapshot(),
          },
        };
      case 'conversation.queue.steer':
        final eventId = (payload['eventId'] ?? '').toString();
        if (rejectSteerCode != null) {
          return {
            'ok': true,
            'result': {
              'ok': false,
              'code': rejectSteerCode,
              'queuedMessages': _snapshot(),
            },
          };
        }
        queued.removeWhere((item) => item['eventId'] == eventId);
        return {
          'ok': true,
          'result': {
            'ok': true,
            'disposition': 'steered',
            'queuedMessages': _snapshot(),
          },
        };
      case 'list-pending-completion-notices':
        return const {
          'ok': true,
          'result': {'pendingCompletionNotices': <Object>[]},
        };
      default:
        return const {'ok': true, 'result': <String, dynamic>{}};
    }
  }
}
