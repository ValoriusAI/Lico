import 'dart:async';
import 'package:licoup/src/platform/native_client/native_plugin_window_host_port.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/application/features/conversations/client_conversation_controller.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';
import 'package:licoup/src/platform/native_client/native_blind_room_actions.dart';
import 'package:licoup/src/platform/native_client/native_cli_ports.dart';
import 'package:licoup/src/platform/native_client/native_orditela_actions.dart';

final class _FakeStreamTransport
    implements NativeStdioRpcTransport, NativeOrditelaStreamTransport {
  final List<(String, Map<String, dynamic>)> calls = [];
  Map<String, dynamic> Function(String method, Map<String, dynamic> params)?
  onCall;

  @override
  Future<Map<String, dynamic>> execute(List<String> arguments) async =>
      const <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> executeStructured(
    String method,
    Map<String, dynamic> params,
  ) async {
    calls.add((method, params));
    return onCall?.call(method, params) ?? const <String, dynamic>{'ok': true};
  }

  @override
  Stream<Map<String, dynamic>> streamConversation(
    Map<String, dynamic> request,
  ) => const Stream.empty();

  @override
  Stream<Map<String, dynamic>> streamOrditela(
    String method,
    Map<String, dynamic> params,
  ) {
    calls.add((method, params));
    return Stream.fromIterable(<Map<String, dynamic>>[
      {'seq': 1, 'task_id': 'task-live-1', 'kind': 'stdout'},
      {
        'ok': true,
        'result': {
          'ok': true,
          'transport': 'shim_ipc',
          'home': '/tmp/ord',
          'task': {
            'task_id': 'task-live-1',
            'domain': 'prism-local',
            'state': 'completed',
            'exit_code': 0,
            'last_seq': 2,
          },
        },
      },
    ]);
  }

  @override
  Future<void> dispose() async {}
}

final class _FakeConversationPort implements ClientConversationNativePort {
  int revision = 1;
  int getCalls = 0;

  @override
  Future<Map<String, dynamic>> executeClientConversation(
    ClientConversationCommand command,
  ) async {
    switch (command.action) {
      case 'conversation.list':
        return {
          'ok': true,
          'result': [
            {
              'id': 'lico-group-default',
              'title': 'Prism',
              'isGroup': true,
              'archived': false,
              'pinned': false,
              'revision': revision,
              'eventCount': revision,
              'createdAtUnixMs': 1,
              'updatedAtUnixMs': revision,
              'membershipCount': 1,
            },
          ],
        };
      case 'conversation.get':
        getCalls += 1;
        return {
          'ok': true,
          'result': {
            'id': 'lico-group-default',
            'title': 'Prism',
            'isGroup': true,
            'archived': false,
            'pinned': false,
            'revision': revision,
            'eventCount': revision,
            'createdAtUnixMs': 1,
            'updatedAtUnixMs': revision,
            'memberships': const <Map<String, dynamic>>[],
          },
        };
      case 'conversation.events.page':
        return {
          'ok': true,
          'result': {
            'events': const <Map<String, dynamic>>[],
            'hasEarlier': false,
          },
        };
      case 'list-pending-completion-notices':
        return {
          'ok': true,
          'result': {
            'pendingCompletionNotices': const <Map<String, dynamic>>[],
          },
        };
      default:
        return {'ok': true, 'result': const <String, dynamic>{}};
    }
  }
}

final class _ActivityExecutor implements NativeCommandExecutor {
  final calls = <List<String>>[];
  @override
  Future<Map<String, dynamic>> execute(List<String> args) async {
    calls.add(args);
    if (args.contains('notices')) {
      return {
        'notices': [
          {'title': 'Ready', 'body': 'Review'},
        ],
      };
    }
    if (args.contains('list')) {
      return {
        'status': 'ok',
        'projects': [
          {
            'projectId': 'p1',
            'slices': [
              {
                'sourceKind': 'organizational-virtual-node',
                'workItems': [
                  {'workItemId': 'node-1', 'outcome': 'Review changes'},
                ],
              },
            ],
          },
        ],
      };
    }
    return {'status': 'ok'};
  }
}

void main() {
  test('Plugin notices and virtual tasks use scoped native commands', () async {
    final executor = _ActivityExecutor();
    final port = NativePluginWindowHostPort(
      executor: executor,
      dataRoot: () async => '/fixture',
    );
    expect((await port.notices('io.example.workflow')).single.title, 'Ready');
    final node = (await port.workItems('io.example.workflow')).single;
    expect(node.virtual, isTrue);
    await port.decompose(node, {
      'test': 'Check result',
      'review': 'Verify output',
    });
    expect(executor.calls, [
      ['extensions', 'ui', 'notices', '/fixture', 'io.example.workflow'],
      ['project', 'virtual-node', 'list', '--plugin-id', 'io.example.workflow'],
      [
        'project',
        'virtual-node',
        'decompose',
        '--project-id',
        'p1',
        '--virtual-node',
        'node-1',
        '--subtask',
        'test=Check result',
        '--subtask',
        'review=Verify output',
      ],
    ]);
  });

  test(
    'ClientConversationController reacts immediately to conversation.store_changed push without idle polling',
    () async {
      final port = _FakeConversationPort();
      final push = StreamController<Map<String, dynamic>>();
      final controller = ClientConversationController(
        native: port,
        observeStoreChanges: () => push.stream,
      );

      await controller.initialize();
      await controller.selectConversation('lico-group-default');
      expect(controller.selectedConversation?.revision, 1);
      final callsAfterInit = port.getCalls;

      // Baseline ready frame does not trigger redundant fetches.
      push.add({'ready': true, 'changedIds': const <String>[]});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(port.getCalls, callsAfterInit);

      // External CLI commit bumps revision -> immediate refresh!
      port.revision = 2;
      push.add({
        'conversationId': 'lico-group-default',
        'revision': 2,
        'changedIds': const ['lico-group-default'],
      });
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.selectedConversation?.revision, 2);

      controller.dispose();
      await push.close();
    },
  );

  test(
    'NativeOrditelaActions streams live events and NativeBlindRoomActions wires A1/A2',
    () async {
      final transport = _FakeStreamTransport();
      final orditela = NativeOrditelaActions(stdioRpcTransport: transport);
      final blind = NativeBlindRoomActions(stdioRpcTransport: transport);

      final frames = await orditela
          .streamDispatchInConversationRoom(
            conversationId: 'lico-group-default',
            taskParams: const {'program': '/bin/echo'},
          )
          .toList();
      expect(frames.length, 2);
      expect(frames.first['task_id'], 'task-live-1');

      await blind.promoteConversationRoom(
        conversationId: 'lico-group-default',
        stationUrl: 'wss://station.badtower.com/room',
        offline: true,
      );
      await blind.invitePeer(
        conversationId: 'lico-group-default',
        principal: 'agent:chatgpt-bot',
      );
      await blind.joinPeer(
        inviteToken: 'licoroom1.abc',
        principal: 'agent:chatgpt-bot',
        offline: true,
      );
      expect(transport.calls, isNotEmpty);
    },
  );
}
