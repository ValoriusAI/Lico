import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/application/features/agents/conversation/conversation_state_holder.dart';
import 'package:licoup/src/contracts/agent_product_identity.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/contracts/generated/conversation_protocol.g.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/frontend/features/agents/ui/acativa_renderer_models.dart';

void main() {
  group('prettyPrintPersistedModelAndEffort model slug pretty-printing', () {
    String fmt(String slug) => prettyPrintPersistedModelAndEffort(
      rawModel: slug,
      rawEffort: '',
      formatEffort: (_, fallback) => fallback,
    ).modelLabel;

    test('coalesces dashed numeric version pairs with decimal dots', () {
      expect(fmt('claude-opus-4-6'), 'Claude Opus 4.6');
      expect(fmt('claude-sonnet-4-6'), 'Claude Sonnet 4.6');
      expect(fmt('claude-haiku-4-5'), 'Claude Haiku 4.5');
      expect(fmt('claude-3-5-sonnet-20241022'), 'Claude 3.5 Sonnet');
      expect(fmt('claude-3-7-sonnet-20250219'), 'Claude 3.7 Sonnet');
      expect(fmt('gpt-5-4'), 'GPT-5.4');
      expect(fmt('gpt-5-4-codex'), 'GPT-5.4 Codex');
      expect(fmt('gpt-5.3-codex'), 'GPT-5.3 Codex');
      expect(fmt('swe-1-5'), 'SWE-1.5');
      expect(fmt('gemini-2-5-pro'), 'Gemini 2.5 Pro');
    });
  });

  group('retired Lico Agent purge & Pi naming', () {
    test('retired lico-agent resolves to null and Pi resolves to Pi', () {
      expect(isRetiredAgentProduct('lico-agent'), isTrue);
      expect(agentProductDisplayName('lico-agent'), isNull);
      expect(agentProductDisplayName('lico'), isNull);
      expect(canonicalAgentBrandKey('lico-agent'), isNull);
      expect(canonicalAgentBrandKey('lico'), isNull);
      expect(agentProductDisplayName('pi'), 'Pi');
      expect(agentProductDisplayName('pi-agent'), 'Pi');
      expect(agentProductDisplayName('pi-coding-agent'), 'Pi');
    });

    test('ClientConversation excludes retired agents from activeAgentMemberships and assistantMembership', () {
      final room = ClientConversation.fromJson({
        'id': 'room-legacy',
        'title': 'Legacy Room',
        'archived': false,
        'isGroup': true,
        'assistantMembershipId': 'm-lico-agent',
        'revision': 1,
        'createdAtUnixMs': 1,
        'updatedAtUnixMs': 1,
        'eventCount': 0,
        'memberships': [
          {
            'id': 'm-owner',
            'conversationId': 'room-legacy',
            'access': 'owner',
            'status': 'active',
            'joinedAtUnixMs': 1,
            'principal': {
              'id': 'human:local',
              'kind': 'human',
              'displayName': 'You',
              'createdAtUnixMs': 1,
            },
          },
          {
            'id': 'm-lico-agent',
            'conversationId': 'room-legacy',
            'access': 'member',
            'status': 'active',
            'joinedAtUnixMs': 1,
            'principal': {
              'id': 'agent:lico-agent',
              'kind': 'agent',
              'agentId': 'lico-agent',
              'displayName': 'Lico Agent',
              'createdAtUnixMs': 1,
            },
          },
          {
            'id': 'm-pi',
            'conversationId': 'room-legacy',
            'access': 'member',
            'status': 'active',
            'joinedAtUnixMs': 1,
            'principal': {
              'id': 'agent:pi',
              'kind': 'agent',
              'agentId': 'pi',
              'displayName': 'Pi',
              'createdAtUnixMs': 1,
            },
          },
        ],
      });
      expect(room.assistantMembership, isNull);
      expect(
        room.activeAgentMemberships.map((m) => m.principal.agentId),
        equals(['pi']),
      );
    });
  });

  group('dual approval reliability', () {
    test('PrismLiveRun.withoutApprovals clears stale waiting-approval when answeredRunIds contains runId', () {
      const staleRun = PrismLiveRun(
        runId: 'run-codex',
        agentId: 'codex',
        state: 'waiting-approval',
        pendingApprovals: [],
      );
      expect(
        staleRun.withoutApprovals(const {'tok-1'}).state,
        'waiting-approval',
      );
      expect(
        staleRun
            .withoutApprovals(
              const {'tok-1'},
              answeredRunIds: const {'run-codex'},
            )
            .state,
        'running',
      );
    });

    test('ConversationStateHolder.resumeWaitingTurn optimistically transitions waitingForHuman to running', () {
      final holder = ConversationStateHolder();
      addTearDown(holder.dispose);
      holder.applyDelta(
        const ConversationDeltaEvent({
          'event': 'agent.approval.needed',
          'turnHandle': 'turn-pi-decision',
          'sessionId': 'fixture-session-pi',
          'turnId': 'turn-pi-decision',
          'payload': {
            'turnState': {
              'state': 'waiting-for-human',
              'inputEnabled': true,
              'cancelEnabled': true,
            },
            'agentId': 'pi',
          },
        }),
        scopeKey: 'group:room-1:m-pi',
        participantAgentId: 'pi',
        participantLabel: 'Pi',
      );
      expect(
        holder.turnStateFor('group:room-1:m-pi').phase,
        ConversationTurnState.waitingForHuman,
      );
      expect(
        holder.resumeWaitingTurn(turnId: 'turn-pi-decision', agentId: 'pi'),
        isTrue,
      );
      expect(
        holder.turnStateFor('group:room-1:m-pi').phase,
        ConversationTurnState.running,
      );
    });
  });
}
