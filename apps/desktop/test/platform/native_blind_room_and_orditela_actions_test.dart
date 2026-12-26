import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/contracts/orditela/orditela_models.dart';
import 'package:licoup/src/platform/native_client/native_blind_room_actions.dart';
import 'package:licoup/src/platform/native_client/native_cli_ports.dart';
import 'package:licoup/src/platform/native_client/native_orditela_actions.dart';

final class _FakeStdioRpcTransport implements NativeStdioRpcTransport {
  final List<(String, Map<String, dynamic>)> calls = [];
  late Map<String, dynamic> Function(String method, Map<String, dynamic> params)
  responder;

  @override
  Future<Map<String, dynamic>> execute(List<String> arguments) async =>
      const <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> executeStructured(
    String method,
    Map<String, dynamic> params,
  ) async {
    calls.add((method, params));
    return responder(method, params);
  }

  @override
  Stream<Map<String, dynamic>> streamConversation(
    Map<String, dynamic> request,
  ) => const Stream<Map<String, dynamic>>.empty();

  @override
  Future<void> dispose() async {}
}

void main() {
  test(
    'NativeBlindRoomActions parses identity, status, snapshot, and quorum',
    () async {
      final transport = _FakeStdioRpcTransport()
        ..responder = (method, params) => switch (method) {
          'blind_room.identity' => <String, dynamic>{
            'ok': true,
            'endpointIdHex': 'a' * 64,
            'x25519PublicHex': 'b' * 64,
            'mlKem768PublicB64': 'a2Vt',
            'mlDsa87PublicB64': 'ZHNh',
          },
          'blind_room.status' => <String, dynamic>{
            'ok': true,
            'endpointIdHex': 'a' * 64,
            'rooms': <Map<String, dynamic>>[
              <String, dynamic>{
                'roomId': 'c' * 64,
                'conversationId': 'lico-group-default',
                'epoch': 1,
                'quorumThreshold': 2,
                'memberCount': 3,
                'stateRootHex': 'd' * 64,
                'headHashes': <String>['e' * 64],
                'lastSequence': 4,
                'eventCount': 4,
                'pendingDeltaCount': 1,
                'snapshotCount': 1,
                'members': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'endpointIdHex': 'a' * 64,
                    'role': 'state_authority',
                    'memberKind': 'human',
                    'keyId': 'alice',
                  },
                ],
              },
            ],
          },
          'blind_room.compact' => <String, dynamic>{
            'ok': true,
            'roomId': 'c' * 64,
            'epoch': 1,
            'snapshotIdHex': '1' * 32,
            'prevStateRootHex': '0' * 64,
            'deltaMerkleRootHex': '2' * 64,
            'nextStateRootHex': '3' * 64,
            'snapshotCidHex': '4' * 64,
            'foldedEventCount': 4,
            'syncedToStation': true,
          },
          'blind_room.quorum.verify' => <String, dynamic>{
            'ok': true,
            'verified': true,
            'verifiedSigners': <String>['alice', 'bob'],
            'satisfiedRoles': <String>['state_authority', 'member'],
          },
          _ => throw StateError('unexpected method: $method'),
        };

      final actions = NativeBlindRoomActions(stdioRpcTransport: transport);
      final identity = await actions.identity();
      expect(identity.endpointIdHex, 'a' * 64);

      final status = await actions.status();
      expect(status.rooms, hasLength(1));
      expect(status.rooms.first.quorumThreshold, 2);
      expect(status.rooms.first.members.first.memberKind, 'human');

      final snapshot = await actions.compactSnapshot(<String, dynamic>{
        'roomId': 'c' * 64,
      });
      expect(snapshot.foldedEventCount, 4);
      expect(snapshot.syncedToStation, isTrue);

      final quorum = await actions.verifyQuorum(const <String, dynamic>{});
      expect(quorum.verified, isTrue);
      expect(quorum.verifiedSigners, <String>['alice', 'bob']);
    },
  );

  test(
    'NativeOrditelaActions parses status, dispatch, room dispatch, and policy',
    () async {
      final transport = _FakeStdioRpcTransport()
        ..responder = (method, params) => switch (method) {
          'orditela.status' => <String, dynamic>{
            'ok': true,
            'connected': true,
            'transport': 'shim_ipc',
            'home': '/tmp/orditela-test',
            'tasksCount': 2,
            'shimBinaryAvailable': true,
            'shim': <String, dynamic>{
              'pid': 4242,
              'generation': 3,
              'protocol_version': 1,
              'home': '/tmp/orditela-test',
              'active_tasks': 1,
              'idle_timeout_ms': 300000,
            },
          },
          'client.conversation.execute' => <String, dynamic>{
            'ok': true,
            'result': <String, dynamic>{
              'ok': true,
              'transport': 'shim_ipc',
              'home': '/tmp/orditela-test',
              'nextCursor': 5,
              'stdout': 'HELLO_ORDITELA',
              'stderr': '',
              'recordedEventId': 'event_123',
              'task': <String, dynamic>{
                'task_id': 'task-1',
                'domain': 'prism-local',
                'state': 'completed',
                'pid': 9001,
                'exit_code': 0,
                'cancel_requested': false,
                'last_seq': 5,
              },
            },
          },
          'orditela.policy.evaluate' => <String, dynamic>{
            'ok': true,
            'kind': 'graph',
            'channel': 'fast-lane',
            'digest': 'f' * 64,
            'stepsOrFuel': 12,
          },
          _ => throw StateError('unexpected method: $method'),
        };

      final actions = NativeOrditelaActions(stdioRpcTransport: transport);
      final status = await actions.status();
      expect(status.transport, OrditelaTransportKind.shimIpc);
      expect(status.shim?.pid, 4242);

      final dispatched = await actions.dispatchInConversationRoom(
        conversationId: 'lico-group-default',
        taskParams: <String, dynamic>{
          'program': '/bin/sh',
          'args': <String>['-c', 'echo HELLO_ORDITELA'],
          'awaitCompletion': true,
        },
      );
      expect(dispatched.stdout, 'HELLO_ORDITELA');
      expect(dispatched.recordedEventId, 'event_123');
      expect(dispatched.task.state, 'completed');
      expect(
        transport.calls[1].$2['action'],
        'conversation.room.orditela.dispatch',
      );

      final policy = await actions.evaluatePolicy(const <String, dynamic>{});
      expect(policy.channel, 'fast-lane');
      expect(policy.stepsOrFuel, 12);
    },
  );
}
