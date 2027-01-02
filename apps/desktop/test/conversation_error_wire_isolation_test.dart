import 'package:licoup/src/application/features/navigation/controller/client_current_view_tracker.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';
import 'package:licoup/src/contracts/presentation/client_current_view.dart';
import 'package:licoup/src/projections/conversation/conversation_projection_producer.dart';

import 'fixtures/client_controller/support/client_controller_scenario_dependencies.dart';
import 'fixtures/client_controller/support/fake_agent_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late PortableDataRoot portableData;
  final controllers = <ClientController>[];

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'lico-error-wire-isolation-',
    );
    portableData = PortableDataRoot(dataDirectoryOverride: directory);
  });

  tearDown(() async {
    for (final controller in controllers) {
      await controller.close();
    }
    controllers.clear();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test(
    'fresh launch with empty/welcome currentViewTracker opens Prism Room',
    () async {
      final service = _ErrorWireAgentService(includePrismRoom: true);
      final tracker = ClientCurrentViewTracker();
      final controller = ClientController(
        portableData: portableData,
        agentService: service,
        conversationNativePort: service,
        currentViewTracker: tracker,
      );
      controllers.add(controller);

      await controller.initialize();

      expect(controller.currentSection, ClientSection.agents);
      expect(
        controller.clientConversationController.selectedConversationId,
        ClientConversation.defaultLocalAgentGroupId,
      );
      expect(
        controller.clientConversationController.selectedConversation?.title,
        'Prism',
      );
      expect(controller.selectedConversationAgentId, isEmpty);

      // Explicit welcome saved view also defaults to Prism Room when available.
      final welcomeTracker = ClientCurrentViewTracker();
      final second = ClientController(
        portableData: portableData,
        agentService: _ErrorWireAgentService(includePrismRoom: true),
        conversationNativePort: service,
        currentViewTracker: welcomeTracker,
      );
      controllers.add(second);
      welcomeTracker.record(
        ClientCurrentView.welcome(section: ClientSection.agents),
      );
      await second.initialize();
      expect(
        second.clientConversationController.selectedConversationId,
        ClientConversation.defaultLocalAgentGroupId,
      );
    },
  );

  test('background client update failure never sets NativeConversationCatalogProjection.notice', () async {
    final service = _ErrorWireAgentService(
      includePrismRoom: false,
      failUpdateCheck: true,
    );
    final controller = ClientController(
      portableData: portableData,
      agentService: service,
      conversationNativePort: service,
    );
    controllers.add(controller);
    final producer = ConversationProjectionProducer(controller);
    addTearDown(producer.close);

    await controller.initialize();
    // Silent startup check leaves global lastError clean.
    await controller.checkClientUpdateSilently();
    expect(controller.lastError, isEmpty);
    expect(producer.nativeCatalog.current.notice, isNull);

    // Even an explicit Settings update check writing client_update_check_failed
    // into global lastError must NEVER bleed into nativeCatalog.notice!
    await controller.checkClientUpdateFromGithub();
    expect(controller.lastError, 'client_update_check_failed');
    expect(producer.nativeCatalog.current.notice, isNull);

    // Per-session page drift codes also never bleed into nativeCatalog.notice.
    controller.lastError = 'native_history_message_page_overlap';
    controller.notifyClientStateChanged();
    expect(producer.nativeCatalog.current.notice, isNull);
  });

  test(
    'live transcript overlap during history paging auto-reconciles with fresh '
    'window and leaves zero page error or lastError',
    () async {
      final service = _ErrorWireAgentService(
        includePrismRoom: false,
        simulateLivePageOverlap: true,
      );
      final controller = ClientController(
        portableData: portableData,
        agentService: service,
        conversationNativePort: service,
      );
      controllers.add(controller);

      await controller.initialize();
      final initialSession = AgentConversationSession.fromJson({
        'id': 'live-antigravity-session',
        'nativeSessionId': 'live-antigravity-session',
        'agentId': 'antigravity',
        'title': 'Active Antigravity Session',
        'createdAt': '2027-01-02T00:00:00.000Z',
        'updatedAt': '2027-01-02T00:01:00.000Z',
        'sourceMessageCount': 4,
        'messages': [
          {
            'id': 'msg-2',
            'role': 'user',
            'text': 'Turn 2 question',
            'createdAt': '2027-01-02T00:00:20.000Z',
          },
          {
            'id': 'msg-3',
            'role': 'assistant',
            'text': 'Turn 2 answer',
            'createdAt': '2027-01-02T00:00:30.000Z',
          },
        ],
        'messagePage': {
          'start': 2,
          'endExclusive': 4,
          'returned': 2,
          'total': 4,
          'hasEarlier': true,
          'nextBefore': 'msg-2',
        },
      });
      controller.scannedTargets = [
        TargetCandidate(
          id: 'antigravity',
          target: 'antigravity',
          label: 'Antigravity',
          kind: 'cli',
          status: 'detected',
          configured: true,
          confidence: 1,
          binaryPath: '/bin/antigravity',
          adapterStatus: 'implemented',
        ),
      ];
      controller.conversationSessionsByAgent = {
        'antigravity': [initialSession],
      };
      controller.selectedConversationAgentId = 'antigravity';
      controller.selectedConversationSessionId = 'live-antigravity-session';
      expect(controller.selectedConversationSession, isNotNull);
      expect(
        controller.selectedConversationSession!.messagePage.hasEarlier,
        isTrue,
      );

      // Paging earlier receives a drifted overlapping page (which throws
      // native_history_message_page_overlap in mergeExactMessagePage);
      // ConversationSessionController must automatically recover by fetching
      // a fresh latest window without surfacing any error!
      await controller.loadEarlierConversationMessages();

      expect(service.freshRecoveryFetches, greaterThanOrEqualTo(1));
      expect(controller.selectedConversationMessagePageError, isEmpty);
      expect(controller.lastError, isEmpty);
      expect(
        controller.selectedConversationSession!.messages.last.text,
        'Fresh reconciled response',
      );
    },
  );
}

final class _ErrorWireAgentService extends FakeAgentService
    implements ClientConversationNativePort {
  _ErrorWireAgentService({
    required this.includePrismRoom,
    this.failUpdateCheck = false,
    this.simulateLivePageOverlap = false,
  });

  final bool includePrismRoom;
  final bool failUpdateCheck;
  final bool simulateLivePageOverlap;
  int freshRecoveryFetches = 0;

  @override
  Future<Map<String, dynamic>> runCli(List<String> args) async {
    if (failUpdateCheck && args.isNotEmpty && args.first == 'client-update') {
      throw StateError('simulated_network_error');
    }
    return super.runCli(args);
  }

  List<Map<String, dynamic>> _simulatedAntigravityPage({
    required String messageBefore,
  }) {
    // 1. Earlier page read returns drifted indices that overlap with msg-2
    //    so merged.length != end - start -> native_history_message_page_overlap.
    if (messageBefore.isNotEmpty) {
      return [
        {
          'id': 'live-antigravity-session',
          'nativeSessionId': 'live-antigravity-session',
          'agentId': 'antigravity',
          'title': 'Active Antigravity Session',
          'createdAt': '2027-01-02T00:00:00.000Z',
          'updatedAt': '2027-01-02T00:01:30.000Z',
          'sourceMessageCount': 5,
          'messages': [
            {
              'id': 'msg-2',
              'role': 'user',
              'text': 'Turn 2 question',
              'createdAt': '2027-01-02T00:00:20.000Z',
            },
          ],
          'messagePage': {
            'start': 1,
            'endExclusive': 2,
            'returned': 1,
            'total': 5,
            'hasEarlier': true,
            'nextBefore': 'msg-1',
          },
        },
      ];
    }
    // 3. Recovery fresh latest window fetch (messageBefore == '').
    freshRecoveryFetches += 1;
    return [
      {
        'id': 'live-antigravity-session',
        'nativeSessionId': 'live-antigravity-session',
        'agentId': 'antigravity',
        'title': 'Active Antigravity Session',
        'createdAt': '2027-01-02T00:00:00.000Z',
        'updatedAt': '2027-01-02T00:02:00.000Z',
        'sourceMessageCount': 5,
        'messages': [
          {
            'id': 'msg-3',
            'role': 'assistant',
            'text': 'Turn 2 answer',
            'createdAt': '2027-01-02T00:00:30.000Z',
          },
          {
            'id': 'msg-4',
            'role': 'assistant',
            'text': 'Fresh reconciled response',
            'createdAt': '2027-01-02T00:02:00.000Z',
          },
        ],
        'messagePage': {
          'start': 3,
          'endExclusive': 5,
          'returned': 2,
          'total': 5,
          'hasEarlier': true,
          'nextBefore': 'msg-3',
        },
      },
    ];
  }

  @override
  List<Map<String, dynamic>> fakeConversationSessionRequestPage(
    Map<String, dynamic> request,
  ) {
    final agent = (request['agent'] ?? '').toString();
    if (simulateLivePageOverlap && agent == 'antigravity') {
      final before = (request['messageBefore'] ?? '').toString().trim();
      return _simulatedAntigravityPage(messageBefore: before);
    }
    return super.fakeConversationSessionRequestPage(request);
  }

  @override
  List<Map<String, dynamic>> fakeConversationSessionPage(List<String> args) {
    final agent = fakeAgentArgValue(args, '--agent');
    if (simulateLivePageOverlap && agent == 'antigravity') {
      final before = fakeAgentArgValue(args, '--message-before').trim();
      return _simulatedAntigravityPage(messageBefore: before);
    }
    return super.fakeConversationSessionPage(args);
  }

  @override
  Future<Map<String, dynamic>> executeClientConversation(
    ClientConversationCommand command,
  ) async {
    if (!includePrismRoom) {
      return {
        'ok': true,
        'result': switch (command.action) {
          'conversation.list' => const <Object>[],
          'list-pending-completion-notices' => const {
            'pendingCompletionNotices': <Object>[],
          },
          _ => const <String, dynamic>{},
        },
      };
    }
    return {
      'ok': true,
      'result': switch (command.action) {
        'conversation.list' => [
          const {
            'id': ClientConversation.defaultLocalAgentGroupId,
            'title': 'Prism',
            'archived': false,
            'pinned': true,
            'isGroup': true,
            'revision': 1,
            'updatedAtUnixMs': 10,
            'membershipCount': 2,
            'eventCount': 0,
          },
        ],
        'conversation.get' => const {
          'id': ClientConversation.defaultLocalAgentGroupId,
          'title': 'Prism',
          'archived': false,
          'pinned': true,
          'isGroup': true,
          'revision': 1,
          'createdAtUnixMs': 1,
          'updatedAtUnixMs': 10,
          'eventCount': 0,
          'memberships': [
            {
              'id': 'membership:owner',
              'conversationId': ClientConversation.defaultLocalAgentGroupId,
              'principal': {
                'id': 'human:local',
                'kind': 'human',
                'displayName': 'You',
                'createdAtUnixMs': 1,
              },
              'access': 'owner',
              'status': 'active',
              'joinedAtUnixMs': 1,
            },
          ],
        },
        'conversation.events.page' => const {
          'events': <Object>[],
          'nextCursor': '',
          'totalCount': 0,
        },
        'list-pending-completion-notices' => const {
          'pendingCompletionNotices': <Object>[],
        },
        _ => const <String, dynamic>{},
      },
    };
  }
}
