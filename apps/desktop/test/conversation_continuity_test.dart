import 'package:licoup/src/composition/features/chrome/chrome_feature_composition.dart';
import 'package:licoup/src/contracts/generated/conversation_protocol.g.dart';
import 'package:licoup/src/platform/storage/client_memory_diagnostic_log.dart';
import 'package:licoup/src/presentation/chrome/chrome_intent.dart';
import 'package:path/path.dart' as p;

import 'fixtures/client_controller/support/client_controller_scenario_dependencies.dart';
import 'fixtures/client_controller/support/fake_agent_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Peer peer;
  late Directory root;
  late PortableDataRoot data;
  late ClientMemoryDiagnosticLog log;
  late ClientController client;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('standby-');
    addTearDown(() => root.delete(recursive: true));
    data = PortableDataRoot(dataDirectoryOverride: root);
    log = ClientMemoryDiagnosticLog(portableData: data);
    peer = _Peer();
    client = ClientController(agentService: peer, memoryDiagnosticSink: log)
      ..scannedTargets = [_target('codex'), _target('claude-code')]
      ..selectedConversationAgentId = 'codex';
    addTearDown(client.dispose);
  });

  Future<List<String>> diagnostics() async {
    await log.flush();
    final directory = await data.clientDirectory();
    final file = File(
      p.join(directory.path, 'diagnostics', ClientMemoryDiagnosticLog.fileName),
    );
    final lines = await file.readAsLines();
    expect(lines.join(), isNot(contains(root.path)));
    expect(lines.join(), isNot(contains('private-')));
    return lines.map((line) {
      final record = jsonDecode(line) as Map<String, dynamic>;
      expect(record['schemaVersion'], 'licoup.client-memory-diagnostic.v1');
      return record['event'] as String;
    }).toList();
  }

  test(
    'new chat warms once per local target and bound directory without waiting for open',
    () async {
      peer.open = Completer<void>();
      client.startNewConversationSession();
      client.startNewConversationSession();
      final project = await root.createTemp('private-project-');
      client.selectNewConversationWorkingDirectory(project.path);
      client.selectNewConversationWorkingDirectory(project.path);
      expect(client.selectedConversationWorkingDirectory, project.path);
      await peer.projectOpened.future;
      client.selectedConversationAgentId = 'claude-code';
      client.startNewConversationSession();
      client.updateConversationComposerDraft('private-draft');
      peer.open!.completeError(StateError('private-unsupported'));
      await Future<void>.delayed(Duration.zero);
      expect(peer.opens, [
        {'agent': 'codex', 'standby': true},
        {'agent': 'codex', 'standby': true, 'workingDirectory': project.path},
        {'agent': 'claude-code', 'standby': true},
      ]);
      expect(peer.runtimeMessageCalls, 0);
      expect(client.conversationComposerDraft, 'private-draft');
      expect(client.lastError, isEmpty);
      expect(
        (await diagnostics()).where((event) => event == 'standby_requested'),
        hasLength(3),
      );
    },
  );

  for (final (sessionId, expectedId) in const [
    ('', 'catalog-id'),
    ('  private-original  ', 'private-original'),
  ]) {
    test('Chrome notification focuses $expectedId without standby', () async {
      const target = AgentConversationSession(
        id: 'catalog-id',
        nativeSessionId: 'native-id',
        agentId: 'codex',
        title: 'Synthetic',
        createdAt: '',
        updatedAt: '',
        messages: [],
      );
      client.selectedConversationAgentId = 'claude-code';
      client.conversationSessionsByAgent = {
        'codex': [_session, target],
      };
      peer.conversationSessions = {
        'codex': [_session.toJson(), target.toJson()],
      };
      final chrome = ChromeFeatureComposition(client);
      addTearDown(chrome.close);

      chrome.binding.intents.send(
        OpenChromeAgentConversation(
          agentId: 'codex',
          sessionId: sessionId,
          nativeSessionId: '  native-id  ',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        peer.opens.where((request) => request['standby'] == true),
        isEmpty,
      );
      expect(client.selectedConversationAgentId, 'codex');
      expect(client.selectedConversationSession?.id, expectedId);
      expect(client.preparingNewConversation, isFalse);
    });
  }

  test(
    'history intent, selected sessions, mobile, remote and unsupported targets stay cold',
    () async {
      client.conversationSessionsByAgent = {
        'codex': [_session],
      };
      await client.selectConversationAgent('codex', prepareStandby: false);
      client.selectedConversationSessionId = _session.id;
      client.selectNewConversationWorkingDirectory(root.path);
      client.warmNewConversationStandby();
      for (final target in [
        _target('codex', connection: {'kind': 'ssh', 'host': 'private-host'}),
        _target('claude-code', location: 'virtual-machine'),
        _target('gemini'),
      ]) {
        client.scannedTargets = [target];
        client.selectedConversationAgentId = target.target;
        client.startNewConversationSession();
      }
      final mobile =
          ClientController(
              agentService: peer,
              mobileClientRuntimePlatformOverride: true,
            )
            ..scannedTargets = [_target('codex')]
            ..selectedConversationAgentId = 'codex';
      addTearDown(mobile.dispose);
      mobile.startNewConversationSession();
      await Future<void>.delayed(Duration.zero);
      expect(peer.opens, isEmpty);
    },
  );

  test(
    'confirmed rotation retains the transcript, composer scope and next-turn binding',
    () async {
      client.conversationSessionsByAgent = {
        'codex': [_session],
      };
      client.selectedConversationSessionId = _session.id;
      final scope = client.conversationComposerScopeKey;
      peer.runtimeMessageResultQueue = [
        {
          'nativeSessionId': 'private-replacement',
          'conversationId': 'private-room',
          'membershipId': 'private-member',
        },
      ];
      final sent = client.sendConversationMessage('private-prompt');
      client.updateConversationComposerDraft('private-next');
      expect(await sent, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(client.lastError, isEmpty);
      expect(client.conversationComposerScopeKey, scope);
      expect(client.conversationComposerDraft, 'private-next');
      expect(
        client.selectedConversationSession?.nativeSessionId,
        'private-replacement',
      );
      expect(
        client.selectedConversationSession!.messages.map((m) => m.text),
        containsAllInOrder([
          'private-history',
          'private-prompt',
          'Agent reply 1',
        ]),
      );
      expect(await client.sendConversationMessage('private-followup'), isTrue);
      expect(
        peer.lastRuntimeMessageRequest['sessionId'],
        'private-replacement',
      );
      expect(client.conversationComposerScopeKey, scope);
      expect(
        await diagnostics(),
        containsAll(['session_rotated', 'cache_hit', 'pre_compacted']),
      );
    },
  );

  test(
    'queued follow-ups use the rotated native ID without moving the composer',
    () async {
      client.conversationSessionsByAgent = {
        'codex': [_session],
      };
      client.selectedConversationSessionId = _session.id;
      final scope = client.conversationComposerScopeKey;
      peer.runtimeMessageResultQueue = [
        {
          'nativeSessionId': 'private-replacement',
          'conversationId': 'private-room',
          'membershipId': 'private-member',
        },
      ];
      final first = client.sendConversationMessage('private-first');
      expect(await client.sendConversationMessage('private-queued'), isTrue);
      expect(await first, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(peer.runtimeMessageRequests.map((r) => r['sessionId']), [
        'private-original',
        'private-replacement',
      ]);
      expect(client.conversationComposerScopeKey, scope);
      expect(
        client.selectedConversationSession!.messages.map((m) => m.text),
        containsAllInOrder([
          'private-history',
          'private-first',
          'private-queued',
        ]),
      );
    },
  );

  test(
    'an earlier page stays bound to the original transcript after rotation',
    () {
      const current = AgentConversationSession(
        id: 'logical',
        nativeSessionId: 'replacement',
        earlierNativeSessionId: 'original',
        agentId: 'codex',
        title: 'chat',
        createdAt: '',
        updatedAt: '',
        messages: [
          AgentConversationMessage(
            id: 'b',
            role: 'assistant',
            text: 'reply',
            createdAt: '',
          ),
        ],
        messagePage: AgentConversationMessagePage(
          start: 1,
          endExclusive: 2,
          returned: 1,
          total: 2,
          hasEarlier: true,
          nextBefore: 'b',
        ),
      );
      const earlier = AgentConversationSession(
        id: 'history',
        nativeSessionId: 'original',
        agentId: 'codex',
        title: 'history',
        createdAt: '',
        updatedAt: '',
        messages: [
          AgentConversationMessage(
            id: 'a',
            role: 'user',
            text: 'prompt',
            createdAt: '',
          ),
        ],
        messagePage: AgentConversationMessagePage(
          start: 0,
          endExclusive: 1,
          returned: 1,
          total: 1,
          hasEarlier: false,
          nextBefore: '',
        ),
      );
      final merged = current.mergeExactMessagePage(
        earlier,
        allowMessageRevisions: true,
      );
      expect(merged.messages.map((m) => m.text), ['prompt', 'reply']);
      expect(merged.id, 'logical');
      expect(merged.nativeSessionId, 'replacement');
    },
  );

  test('a stale receipt cannot authorize an unrelated native ID', () async {
    client.conversationSessionsByAgent = {
      'codex': [_session],
    };
    client.selectedConversationSessionId = _session.id;
    peer.stale = true;
    peer.runtimeMessageResultQueue = [
      {
        'nativeSessionId': 'private-other',
        'conversationId': 'private-room',
        'membershipId': 'private-member',
      },
    ];
    expect(await client.sendConversationMessage('private-prompt'), isFalse);
    expect(client.lastError, 'native_session_id_mismatch');
    expect(await diagnostics(), isNot(contains('session_rotated')));
  });
}

const _session = AgentConversationSession(
  id: 'private-original',
  nativeSessionId: 'private-original',
  agentId: 'codex',
  title: 'private-title',
  createdAt: '',
  updatedAt: '',
  messages: [
    AgentConversationMessage(
      id: 'private-message',
      role: 'user',
      text: 'private-history',
      createdAt: '',
    ),
  ],
);

TargetCandidate _target(
  String id, {
  String location = 'local',
  Map<String, dynamic>? connection,
}) => TargetCandidate(
  target: id,
  label: id,
  kind: 'cli',
  status: 'detected',
  configured: true,
  confidence: 1,
  binaryPath: '/synthetic/bin/$id',
  adapterStatus: 'implemented',
  location: location,
  runtimeConnection: connection,
  adapterCapabilities: const {
    'conversationDriver': 'implemented',
    'conversationProtocol': 'synthetic-native-protocol',
    'conversationReadiness': 'ready',
  },
);

class _Peer extends FakeAgentService {
  final opens = <Map<String, dynamic>>[];
  final projectOpened = Completer<void>();
  Completer<void>? open;
  bool stale = false;

  @override
  Future<Map<String, dynamic>> handleFakeConversationCommand(
    ConversationProtocolMethod method,
    Map<String, dynamic> request,
  ) async {
    if (method == ConversationProtocolMethod.agentConversationOpen) {
      opens.add(request);
      if (request.containsKey('workingDirectory') &&
          !projectOpened.isCompleted) {
        projectOpened.complete();
      }
      await open?.future;
      return {'ok': true, 'standby': true};
    }
    if (method == ConversationProtocolMethod.clientConversationExecute &&
        request['action'] == 'conversation.continuity.receipt') {
      return {
        'ok': true,
        'result': {
          'conversationId': 'private-room',
          'sessions': [
            {
              'membershipId': 'private-member',
              'rotation': 'ColdCliff',
              'cacheHit': true,
              'preCompacted': true,
              'settledAt': stale ? 1 : DateTime.now().millisecondsSinceEpoch,
            },
          ],
        },
      };
    }
    return super.handleFakeConversationCommand(method, request);
  }
}
