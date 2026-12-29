import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/application/features/conversations/client_conversation_controller.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';
import 'package:licoup/src/contracts/meshrix/meshrix_plugin_models.dart';
import 'package:licoup/src/frontend/features/plugin_management/ui/meshrix_plugin_panel.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/platform/native_client/native_blind_room_actions.dart';
import 'package:licoup/src/platform/native_client/native_cli_ports.dart';
import 'package:licoup/src/platform/native_client/native_meshrix_plugin_actions.dart';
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

void main() {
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
    'NativeOrditelaActions streams live events and NativeBlindRoomActions / NativeMeshrixPluginActions wire A1/A2/A4',
    () async {
      final transport = _FakeStreamTransport();
      final orditela = NativeOrditelaActions(stdioRpcTransport: transport);
      final blind = NativeBlindRoomActions(stdioRpcTransport: transport);
      final meshrix = NativeMeshrixPluginActions(stdioRpcTransport: transport);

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

      transport.onCall = (method, params) {
        if (method == 'plugin.meshrix.status') {
          return {
            'ok': true,
            'bound': true,
            'origin': 'https://gateway.meshrix.io',
            'accountLabel': 'work',
            'credentialStored': true,
            'trustedSignerCount': 1,
          };
        }
        return {'ok': true};
      };
      final st = await meshrix.status(conversationId: 'lico-group-default');
      expect(st.bound, isTrue);
      expect(st.origin, 'https://gateway.meshrix.io');

      // bind sends discoverSigners=true by default when trustedSigners is empty
      transport.calls.clear();
      await meshrix.bind(
        origin: 'https://gateway.meshrix.io',
        bearerToken: 'scoped-tok',
      );
      expect(transport.calls.last.$1, 'plugin.meshrix.bind');
      expect(transport.calls.last.$2['discoverSigners'], isTrue);

      await meshrix.upsertPlan(
        planId: 'plan-1',
        title: 'Long Term',
        tasks: const <Object>['t1=Task One'],
      );
      expect(transport.calls.last.$1, 'plugin.meshrix.plan_upsert');
      expect(transport.calls.last.$2['tasks'], const <Object>['t1=Task One']);

      await meshrix.patchPlan(
        planId: 'plan-1',
        addTasks: const <Object>['t2=Task Two'],
      );
      expect(transport.calls.last.$1, 'plugin.meshrix.plan_patch');
      expect(transport.calls.last.$2['addTasks'], const <Object>[
        't2=Task Two',
      ]);

      await meshrix.setTaskStatus(
        planId: 'plan-1',
        taskId: 't1',
        status: 'completed',
      );
      expect(transport.calls.last.$1, 'plugin.meshrix.task_set');
      expect(transport.calls.last.$2['taskId'], 't1');
      expect(transport.calls.last.$2['status'], 'completed');
    },
  );

  testWidgets('MeshrixPluginPanel renders authoritative Pactium plan links', (
    tester,
  ) async {
    var synced = false;
    const status = MeshrixPluginStatus(
      bound: true,
      credentialStored: true,
      trustedSignerCount: 1,
      origin: 'https://gateway.meshrix.io',
      accountLabel: 'owner',
      attachedPlans: [
        MeshrixRoomPlanLink(
          conversationId: 'lico-group-default',
          planId: 'plan-track2',
          meshrixOrigin: 'https://gateway.meshrix.io',
          planTitle: 'Track 2 Roadmap',
          lastVerifiedHeadRoot: 'sha256:abcd',
          lastVerifiedSeq: 9,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLicoTheme(platformBrightness: Brightness.light),
        home: Scaffold(
          body: MeshrixPluginPanel(
            status: status,
            onSyncRoom: () => synced = true,
          ),
        ),
      ),
    );
    expect(find.text('Meshrix Account Plugin'), findsOneWidget);
    expect(find.textContaining('Track 2 Roadmap'), findsOneWidget);
    expect(find.textContaining('Pactium seq=9'), findsOneWidget);
    await tester.tap(find.byKey(const Key('meshrix-plugin-sync')));
    expect(synced, isTrue);
  });

  testWidgets(
    'MeshrixPluginPanel unbound form defaults to gateway.meshrix.io and bound checklist toggles/adds tasks',
    (tester) async {
      String? boundOrigin;
      String? boundToken;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.light),
          home: Scaffold(
            body: MeshrixPluginPanel(
              status: const MeshrixPluginStatus(
                bound: false,
                credentialStored: false,
                trustedSignerCount: 0,
              ),
              onBind: (origin, token, label) {
                boundOrigin = origin;
                boundToken = token;
              },
            ),
          ),
        ),
      );
      expect(
        find.byKey(const Key('meshrix-bind-origin-input')),
        findsOneWidget,
      );
      final originField = tester.widget<TextField>(
        find.byKey(const Key('meshrix-bind-origin-input')),
      );
      expect(originField.controller?.text, 'https://gateway.meshrix.io');
      await tester.enterText(
        find.byKey(const Key('meshrix-bind-token-input')),
        'tok-123',
      );
      await tester.tap(find.byKey(const Key('meshrix-bind-submit')));
      await tester.pump();
      expect(boundOrigin, 'https://gateway.meshrix.io');
      expect(boundToken, 'tok-123');

      (String, String, String)? toggled;
      (String, String)? added;
      const plan = MeshrixPlanDetail(
        planId: 'plan-track2',
        origin: 'https://gateway.meshrix.io',
        title: 'Track 2 Roadmap',
        tasks: <Map<String, dynamic>>[
          {'id': 't1', 'title': 'Audit ACL', 'status': 'open'},
          {'id': 't2', 'title': 'Sign Manifest', 'status': 'completed'},
        ],
        verification: MeshrixPactiumVerification(
          singleAuthoritativeLedger: 'meshrix',
          headSeq: 12,
          verified: true,
          receiptVerified: false,
          envelopeVerified: true,
          merkleVerified: true,
          trustedSignerCount: 1,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.light),
          home: Scaffold(
            body: MeshrixPluginPanel(
              status: const MeshrixPluginStatus(
                bound: true,
                credentialStored: true,
                trustedSignerCount: 1,
                origin: 'https://gateway.meshrix.io',
              ),
              activePlan: plan,
              onToggleTask: (planId, taskId, next) =>
                  toggled = (planId, taskId, next),
              onAddTask: (planId, title) => added = (planId, title),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('meshrix-task-checkbox-t1')));
      await tester.pump();
      expect(toggled, ('plan-track2', 't1', 'completed'));

      await tester.tap(find.byKey(const Key('meshrix-task-checkbox-t2')));
      await tester.pump();
      expect(toggled, ('plan-track2', 't2', 'open'));

      await tester.enterText(
        find.byKey(const Key('meshrix-add-task-input')),
        'Ship Release',
      );
      await tester.tap(find.byKey(const Key('meshrix-add-task-submit')));
      await tester.pump();
      expect(added, ('plan-track2', 'Ship Release'));
    },
  );

  testWidgets(
    'MeshrixAccountPlanSection hydrates non-blocking and keeps errors localized',
    (tester) async {
      final transport = _FakeStreamTransport()
        ..onCall = (method, params) {
          if (method == 'plugin.meshrix.status') {
            throw StateError('offline');
          }
          return const <String, dynamic>{'ok': true};
        };
      final actions = NativeMeshrixPluginActions(stdioRpcTransport: transport);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.light),
          home: Scaffold(body: MeshrixAccountPlanSection(actions: actions)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('meshrix-plugin-error')), findsOneWidget);
      expect(find.text('meshrix_operation_failed'), findsOneWidget);
    },
  );
}
