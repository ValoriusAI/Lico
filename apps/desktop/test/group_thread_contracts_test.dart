import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/application/features/conversations/client_conversation_controller.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/contracts/generated/conversation_protocol.g.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';

import '../tool/design_fixture/fixture_data.dart';
import '../tool/design_fixture/fixture_prism.dart';
import '../tool/design_fixture/fixture_services.dart';

void main() {
  group('ClientConversationEvent thread contracts', () {
    test('parses threadRootEventId and replyToEventId independently of '
        'causationId', () {
      final threaded = ClientConversationEvent.fromJson({
        'id': 'ev-reply',
        'conversationId': 'conv-1',
        'sequence': 5,
        'authorMembershipId': 'm-owner',
        'kind': 'message',
        'causationId': 'ev-dispatch-cause',
        'correlationId': 'run-codex-1',
        'threadRootEventId': '  ev-root  ',
        'replyToEventId': ' ev-target ',
        'createdAtUnixMs': 1700000000000,
        'finalized': true,
        'parts': const <Object>[],
      });
      expect(threaded.causationId, 'ev-dispatch-cause');
      expect(threaded.threadRootEventId, 'ev-root');
      expect(threaded.replyToEventId, 'ev-target');

      final topLevel = ClientConversationEvent.fromJson({
        'id': 'ev-top',
        'conversationId': 'conv-1',
        'sequence': 1,
        'authorMembershipId': 'm-owner',
        'kind': 'message',
        'causationId': 'ev-cause-only',
        'createdAtUnixMs': 1700000000000,
        'finalized': true,
        'parts': const <Object>[],
      });
      expect(topLevel.causationId, 'ev-cause-only');
      expect(topLevel.threadRootEventId, isEmpty);
      expect(topLevel.replyToEventId, isEmpty);
    });

    test('CanonicalConversationEventProjection carries thread fields in '
        'equality and hashCode', () {
      final base = CanonicalConversationEventProjection(
        id: 'ev-1',
        sequence: 2,
        authorLabel: 'You',
        authorMembershipId: 'm-owner',
        sendStateLabel: '',
        causationId: 'cause-1',
        correlationId: 'run-1',
        threadRootEventId: 'ev-root',
        replyToEventId: 'ev-quoted',
        createdAtUnixMs: 1700000000000,
        finalized: true,
        parts: const [],
      );
      final same = CanonicalConversationEventProjection(
        id: 'ev-1',
        sequence: 2,
        authorLabel: 'You',
        authorMembershipId: 'm-owner',
        sendStateLabel: '',
        causationId: 'cause-1',
        correlationId: 'run-1',
        threadRootEventId: 'ev-root',
        replyToEventId: 'ev-quoted',
        createdAtUnixMs: 1700000000000,
        finalized: true,
        parts: const [],
      );
      final diffRoot = CanonicalConversationEventProjection(
        id: 'ev-1',
        sequence: 2,
        authorLabel: 'You',
        authorMembershipId: 'm-owner',
        sendStateLabel: '',
        causationId: 'cause-1',
        correlationId: 'run-1',
        threadRootEventId: 'ev-other-root',
        replyToEventId: 'ev-quoted',
        createdAtUnixMs: 1700000000000,
        finalized: true,
        parts: const [],
      );
      final diffReply = CanonicalConversationEventProjection(
        id: 'ev-1',
        sequence: 2,
        authorLabel: 'You',
        authorMembershipId: 'm-owner',
        sendStateLabel: '',
        causationId: 'cause-1',
        correlationId: 'run-1',
        threadRootEventId: 'ev-root',
        replyToEventId: 'ev-other-quoted',
        createdAtUnixMs: 1700000000000,
        finalized: true,
        parts: const [],
      );

      expect(base, equals(same));
      expect(base.hashCode, equals(same.hashCode));
      expect(base, isNot(equals(diffRoot)));
      expect(base, isNot(equals(diffReply)));
    });
  });

  group('PrismLiveRun threadRootEventId contract', () {
    test('parses threadRootEventId and defaults to empty string', () {
      final withRoot = PrismLiveRun.fromJson({
        'runId': 'run-1',
        'agentId': 'codex',
        'state': 'running',
        'threadRootEventId': '  ev-root-4  ',
      });
      expect(withRoot.threadRootEventId, 'ev-root-4');

      final withoutRoot = PrismLiveRun.fromJson({
        'runId': 'run-2',
        'agentId': 'codex',
        'state': 'running',
      });
      expect(withoutRoot.threadRootEventId, isEmpty);
    });

    test('preserves threadRootEventId through every state transition and '
        'participates in equality', () {
      final run = PrismLiveRun.fromJson({
        'runId': 'run-codex',
        'seatId': 'm-codex',
        'agentId': 'codex',
        'state': 'waiting-approval',
        'threadRootEventId': 'ev-4',
        'pendingApprovals': [
          {
            'event': 'agent.approval.needed',
            'sessionId': 'sess-1',
            'turnId': 'turn-1',
            'payload': {
              'agentId': 'codex',
              'approvalId': 'ap-1',
              'adapterCallbackTokenRef': 'tok-1',
              'displaySummary': 'Run tests',
              'requestedTools': ['run_command'],
            },
          },
        ],
      });

      final afterProgress = run.applyProgress(
        const PrismProgressEvent(
          progressSeq: 2,
          conversationId: 'conv-1',
          runId: 'run-codex',
          agentId: 'codex',
          kind: 'agent.message.completed',
          state: 'running',
          summary: 'Checked tokens',
          timestampUnixMs: 1700000001000,
        ),
      );
      expect(afterProgress.threadRootEventId, 'ev-4');

      final afterStatus = run.withRunStatus(
        agentId: 'codex',
        state: 'running',
        pendingApprovals: const [],
        approvalDecisions: const [],
      );
      expect(afterStatus.threadRootEventId, 'ev-4');

      final afterCancel = run.withCancelRequested(true);
      expect(afterCancel.threadRootEventId, 'ev-4');

      final afterApproval = run.withoutApprovals({'tok-1'});
      expect(afterApproval.threadRootEventId, 'ev-4');
      expect(afterApproval.pendingApprovals, isEmpty);
      expect(afterApproval.state, 'running');

      const decision = PrismApprovalDecision(
        outcome: PrismApprovalOutcome.allowed,
        authority: PrismApprovalAuthority.assistant,
        summary: 'Read config',
        decidedAtUnixMs: 1700000002000,
      );
      final afterDecisions = run.withDecisions([decision]);
      expect(afterDecisions.threadRootEventId, 'ev-4');

      final otherThread = PrismLiveRun.fromJson({
        'runId': 'run-codex',
        'seatId': 'm-codex',
        'agentId': 'codex',
        'state': 'waiting-approval',
        'threadRootEventId': 'ev-99',
        'pendingApprovals': [
          {
            'event': 'agent.approval.needed',
            'sessionId': 'sess-1',
            'turnId': 'turn-1',
            'payload': {
              'agentId': 'codex',
              'approvalId': 'ap-1',
              'adapterCallbackTokenRef': 'tok-1',
              'displaySummary': 'Run tests',
              'requestedTools': ['run_command'],
            },
          },
        ],
      });
      expect(run, isNot(equals(otherThread)));
    });

    test('applyProgress appends programmatic tool/plan/completed steps to '
        'commentaryLog, filters heartbeats/chunks, deduplicates, and caps at '
        '12', () {
      var run = PrismLiveRun.fromJson({
        'runId': 'run-prog',
        'agentId': 'codex',
        'state': 'running',
        'threadRootEventId': 'ev-4',
      });

      PrismProgressEvent progress(
        int seq,
        String kind,
        String summary, {
        String state = 'running',
      }) => PrismProgressEvent(
        progressSeq: seq,
        conversationId: 'conv-1',
        runId: 'run-prog',
        agentId: 'codex',
        kind: kind,
        state: state,
        summary: summary,
        timestampUnixMs: 1700000000000 + seq * 1000,
      );

      // Generic heartbeats, chunk deltas, empty strings, and (+ counters) are skipped.
      for (final (seq, kind, summary) in [
        (1, 'agent.turn.processing', '正在思考与处理...'),
        (2, 'agent.turn.processing', '正在思考与分析...'),
        (3, 'agent.message.chunk', '正在生成回复...'),
        (4, 'agent.turn.accepted', '正在准备执行环境...'),
        (5, 'tool', '   '),
        (6, 'agent.message.completed', '正在输出 (+42 chars)'),
        (7, 'conversation.state.delta', 'delta-ignored'),
      ]) {
        run = run.applyProgress(progress(seq, kind, summary));
      }
      expect(run.commentaryLog, isEmpty);
      expect(run.latestCommentary, isEmpty);

      // Structured programmatic frames append in order and deduplicate back.
      run = run.applyProgress(
        progress(8, 'tool: read', '读取 prism_live_run.dart'),
      );
      run = run.applyProgress(
        progress(9, 'tool: read', '读取 prism_live_run.dart'),
      );
      run = run.applyProgress(progress(10, 'file_change', '修改 schema.rs'));
      run = run.applyProgress(progress(11, 'update_plan', '规划：校验讨论串两层扁平归属'));
      run = run.applyProgress(
        progress(12, 'command_execution', '执行 cargo test -p lico-conversation'),
      );
      run = run.applyProgress(
        progress(13, 'agent.message.completed', '已完成后端字段校验与回归测试'),
      );

      expect(run.commentaryLog, [
        '读取 prism_live_run.dart',
        '修改 schema.rs',
        '规划：校验讨论串两层扁平归属',
        '执行 cargo test -p lico-conversation',
        '已完成后端字段校验与回归测试',
      ]);
      expect(run.latestCommentary, '已完成后端字段校验与回归测试');
      expect(run.threadRootEventId, 'ev-4');

      // Capped at 12 entries, retaining the latest 12.
      for (var i = 1; i <= 10; i++) {
        run = run.applyProgress(progress(20 + i, 'tool', '执行步骤 $i'));
      }
      expect(run.commentaryLog, hasLength(12));
      expect(run.commentaryLog.first, '执行 cargo test -p lico-conversation');
      expect(run.commentaryLog.last, '执行步骤 10');
    });

    test('snapshot and wait responses preserve threadRootEventId on runs', () {
      final snapshot = PrismRoomRunsSnapshot.fromResponse('conv-1', {
        'conversationId': 'conv-1',
        'latestEventSeq': 10,
        'latestProgressSeq': 4,
        'activeCount': 1,
        'runs': [
          {
            'runId': 'run-1',
            'agentId': 'codex',
            'state': 'running',
            'threadRootEventId': 'ev-4',
          },
        ],
      });
      expect(snapshot.runs.single.threadRootEventId, 'ev-4');

      final waited = PrismRoomWaitResult.fromResponse({
        'wakeReason': 'progress',
        'latestEventSeq': 10,
        'latestProgressSeq': 5,
        'activeCount': 1,
        'stalledRunIds': const <String>[],
        'runs': [
          {
            'runId': 'run-1',
            'agentId': 'codex',
            'state': 'running',
            'threadRootEventId': 'ev-4',
          },
        ],
        'progressEvents': const <Object>[],
      });
      expect(waited.runs.single.threadRootEventId, 'ev-4');
    });
  });

  group('ClientConversationController thread RPCs', () {
    test('postMessage omits empty thread keys and sends trimmed keys when '
        'provided', () async {
      final runner = _ThreadContractRunner();
      final controller = ClientConversationController(native: runner);
      addTearDown(controller.dispose);

      await controller.initialize();
      await controller.selectConversation('conv-thread');

      expect(
        await controller.postMessage(
          'Top-level question',
          threadRootEventId: '   ',
          replyToEventId: '',
        ),
        isTrue,
      );
      final topLevelPost = runner.requests.lastWhere(
        (request) => request['action'] == 'conversation.message.post',
      );
      expect(topLevelPost.containsKey('threadRootEventId'), isFalse);
      expect(topLevelPost.containsKey('replyToEventId'), isFalse);

      expect(
        await controller.postMessage(
          'Follow-up inside thread',
          threadRootEventId: '  ev-4 ',
          replyToEventId: ' ev-7  ',
        ),
        isTrue,
      );
      final threadedPost = runner.requests.lastWhere(
        (request) => request['action'] == 'conversation.message.post',
      );
      expect(threadedPost['threadRootEventId'], 'ev-4');
      expect(threadedPost['replyToEventId'], 'ev-7');
    });

    test('postThreadNotice omits empty optional keys, sends trimmed payload, '
        'and reloads conversation', () async {
      final runner = _ThreadContractRunner();
      final controller = ClientConversationController(native: runner);
      addTearDown(controller.dispose);

      await controller.initialize();
      await controller.selectConversation('conv-thread');
      runner.requests.clear();

      // Blank targetEventId is rejected locally with no RPC.
      expect(await controller.postThreadNotice(targetEventId: '   '), isFalse);
      expect(
        runner.requests.where(
          (request) => request['action'] == 'conversation.thread.notice',
        ),
        isEmpty,
      );

      // Minimal notice omits threadRootEventId and summary.
      expect(
        await controller.postThreadNotice(
          targetEventId: ' ev-7 ',
          threadRootEventId: '  ',
          summary: '',
        ),
        isTrue,
      );
      final minimalNotice = runner.requests.lastWhere(
        (request) => request['action'] == 'conversation.thread.notice',
      );
      expect(minimalNotice['conversationId'], 'conv-thread');
      expect(minimalNotice['authorMembershipId'], 'm-owner');
      expect(minimalNotice['targetEventId'], 'ev-7');
      expect(minimalNotice.containsKey('threadRootEventId'), isFalse);
      expect(minimalNotice.containsKey('summary'), isFalse);
      expect(
        runner.requests.any(
          (request) => request['action'] == 'conversation.events.page',
        ),
        isTrue,
      );

      runner.requests.clear();
      // Full notice includes trimmed threadRootEventId and summary.
      expect(
        await controller.postThreadNotice(
          targetEventId: ' ev-7 ',
          threadRootEventId: ' ev-4 ',
          summary: '  Codex posted test results  ',
        ),
        isTrue,
      );
      final fullNotice = runner.requests.lastWhere(
        (request) => request['action'] == 'conversation.thread.notice',
      );
      expect(fullNotice['targetEventId'], 'ev-7');
      expect(fullNotice['threadRootEventId'], 'ev-4');
      expect(fullNotice['summary'], 'Codex posted test results');
    });
  });

  group('M2 design fixture thread model and live in-memory RPCs', () {
    setUp(resetFixtureGroupEvents);
    tearDown(resetFixtureGroupEvents);

    test('seeds clean roster, M2 Thread events, 1:1 Prism runs, and top-level '
        'thread notice', () {
      expect(
        fixtureAgents.map((agent) => agent.id),
        isNot(contains('lico-agent')),
      );
      expect(
        fixtureAgents.map((agent) => agent.label),
        isNot(contains('Pi Agent')),
      );
      expect(fixtureAgents.map((agent) => agent.label), contains('Pi'));

      final page = ClientConversationEventPage.fromJson(fixtureEventPage());
      final byId = {for (final event in page.events) event.id: event};

      // 1-2: direct Q&A top-level (no Thread).
      expect(byId['ev-1']?.threadRootEventId, isEmpty);
      expect(byId['ev-2']?.threadRootEventId, isEmpty);
      expect(
        byId['ev-2']?.authorMembershipId,
        agentMembershipId('antigravity'),
      );

      // 4: Assistant kickoff bubble = Thread root.
      expect(byId[fixtureThreadRootEventId]?.threadRootEventId, isEmpty);
      expect(
        byId[fixtureThreadRootEventId]?.authorMembershipId,
        agentMembershipId('antigravity'),
      );

      // 5, 6, 7, 9: Subagent replies live inside the Thread and map 1:1 to runs.
      final snapshot = PrismRoomRunsSnapshot.fromResponse(
        fixtureGroupId,
        fixturePrismRoom.list(),
      );
      final runIds = {for (final run in snapshot.runs) run.runId: run};
      for (final run in snapshot.runs) {
        expect(run.threadRootEventId, fixtureThreadRootEventId);
        expect(run.model, isNotEmpty);
        expect(run.reasoningEffort, isNotEmpty);
        expect(run.commentaryLog.length, greaterThanOrEqualTo(4));
      }
      for (final (eventId, expectedRunId) in [
        ('ev-5', FixturePrismRoom.claudeRunId),
        ('ev-6', FixturePrismRoom.kimiRunId),
        ('ev-7', FixturePrismRoom.codexRunId),
        ('ev-9', FixturePrismRoom.opencodeRunId),
      ]) {
        final event = byId[eventId]!;
        expect(event.threadRootEventId, fixtureThreadRootEventId);
        expect(event.correlationId, expectedRunId);
        expect(runIds.containsKey(expectedRunId), isTrue);
      }

      // 8: Human quote-reply inside the Thread targeting Codex's reply.
      expect(byId['ev-8']?.authorMembershipId, ownerMembershipId);
      expect(byId['ev-8']?.threadRootEventId, fixtureThreadRootEventId);
      expect(byId['ev-8']?.replyToEventId, fixtureCodexThreadReplyEventId);

      // 10: Top-level dynamic-room.thread-notice pointing to Codex's reply.
      final notice = byId['ev-10']!;
      expect(notice.threadRootEventId, isEmpty);
      expect(notice.authorMembershipId, agentMembershipId('codex'));
      expect(notice.parts.single.kind, ConversationEventPartKind.metadata);
      final meta =
          jsonDecode(notice.parts.single.content) as Map<String, dynamic>;
      expect(meta['kind'], 'dynamic-room.thread-notice');
      expect(meta['threadRootEventId'], fixtureThreadRootEventId);
      expect(meta['targetEventId'], fixtureCodexThreadReplyEventId);
      expect((meta['summary'] as String).trim(), isNotEmpty);
    });

    test('in-memory conversation.message.post and conversation.thread.notice '
        'round-trip cleanly', () async {
      final beforeCount = fixtureGroupEvents.length;

      // Posting a quote-reply targeting ev-7 without explicit threadRootEventId
      // resolves threadRootEventId to ev-4 via flattening.
      final posted = await fixtureConversationTransport.native
          .executeClientConversation(
            ClientConversationCommand(const {
              'action': 'conversation.message.post',
              'conversationId': fixtureGroupId,
              'authorMembershipId': ownerMembershipId,
              'content': '补充验证一下浅色主题',
              'replyToEventId': fixtureCodexThreadReplyEventId,
            }),
          );
      expect(posted['ok'], isTrue);
      final createdEvent = ClientConversationEvent.fromJson(
        Map<String, dynamic>.from(
          (posted['result'] as Map)['event'] as Map<dynamic, dynamic>,
        ),
      );
      expect(createdEvent.threadRootEventId, fixtureThreadRootEventId);
      expect(createdEvent.replyToEventId, fixtureCodexThreadReplyEventId);
      expect(fixtureGroupEvents.length, beforeCount + 1);

      // Posting a thread notice appends a top-level metadata reminder event.
      final noticed = await fixtureConversationTransport.native
          .executeClientConversation(
            ClientConversationCommand({
              'action': 'conversation.thread.notice',
              'conversationId': fixtureGroupId,
              'authorMembershipId': ownerMembershipId,
              'targetEventId': createdEvent.id,
              'summary': '请查看补充的浅色主题验证说明',
            }),
          );
      expect(noticed['ok'], isTrue);
      final noticeEvent = ClientConversationEvent.fromJson(
        Map<String, dynamic>.from(
          (noticed['result'] as Map)['event'] as Map<dynamic, dynamic>,
        ),
      );
      expect(noticeEvent.threadRootEventId, isEmpty);
      final meta =
          jsonDecode(noticeEvent.parts.single.content) as Map<String, dynamic>;
      expect(meta['kind'], 'dynamic-room.thread-notice');
      expect(meta['threadRootEventId'], fixtureThreadRootEventId);
      expect(meta['targetEventId'], createdEvent.id);
      expect(meta['summary'], '请查看补充的浅色主题验证说明');
      expect(fixtureGroupEvents.length, beforeCount + 2);
      expect(
        fixtureConversationTransport.requests.last.method,
        ConversationProtocolMethod.clientConversationExecute,
      );
    });
  });
}

final class _ThreadContractRunner implements ClientConversationNativePort {
  final List<Map<String, dynamic>> requests = [];
  int _sequence = 1;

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
              'id': 'conv-thread',
              'title': 'Thread test room',
              'archived': false,
              'pinned': false,
              'isGroup': true,
              'revision': _sequence,
              'updatedAtUnixMs': 1700000000000,
              'membershipCount': 2,
              'eventCount': _sequence,
              'memberAgentIds': ['antigravity'],
              'hasLocalOwner': true,
            },
          ],
        };
      case 'conversation.get':
        return {
          'ok': true,
          'result': {
            'id': 'conv-thread',
            'title': 'Thread test room',
            'archived': false,
            'pinned': false,
            'isGroup': true,
            'assistantMembershipId': 'm-antigravity',
            'revision': _sequence,
            'createdAtUnixMs': 1700000000000,
            'updatedAtUnixMs': 1700000000000,
            'memberships': [
              {
                'id': 'm-owner',
                'conversationId': 'conv-thread',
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
                'conversationId': 'conv-thread',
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
            ],
            'eventCount': _sequence,
            'nativeSessionReferences': const <Object>[],
            'taskViews': const <Object>[],
          },
        };
      case 'conversation.events.page':
        return {
          'ok': true,
          'result': {
            'events': const <Object>[],
            'nextCursor': '',
            'totalCount': _sequence,
            'hasEarlier': false,
          },
        };
      case 'conversation.message.post':
        _sequence += 1;
        return {
          'ok': true,
          'result': {
            'event': {'id': 'ev-$_sequence'},
            'directTurns': const <Object>[],
            'turns': const <Object>[],
            'dispatchPending': false,
          },
        };
      case 'conversation.dispatch.after-post':
        return {
          'ok': true,
          'result': {
            'event': {'id': payload['eventId']},
            'directTurns': const <Object>[],
            'turns': const <Object>[],
            'dispatchPending': false,
          },
        };
      case 'conversation.thread.notice':
        _sequence += 1;
        return {
          'ok': true,
          'result': {
            'event': {'id': 'ev-$_sequence'},
          },
        };
      case 'list-pending-completion-notices':
        return {
          'ok': true,
          'result': {'pendingCompletionNotices': const <Object>[]},
        };
      default:
        return const {'ok': true, 'result': <String, dynamic>{}};
    }
  }
}
