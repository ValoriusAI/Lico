import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/application/features/conversations/client_conversation_controller.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/prism_tree.dart';
import 'package:licoup/src/presentation/conversation/prism_tree_providers.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/layout/layout_agents_strategy.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';
import 'package:licoup/src/presentation/presentation_semantics.dart';

import 'layout/fixtures/layout_destination_presentation_fixture.dart';
import 'support/canonical_group/canonical_group_binding_fixture.dart';

final class _FakeNativePort implements ClientConversationNativePort {
  final undoCalls = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> executeClientConversation(
    ClientConversationCommand command,
  ) async {
    if (command.action == 'conversation.workspace.undo') {
      undoCalls.add(command.payload);
      return const {
        'ok': true,
        'result': {'undone': true},
      };
    }
    return const {'ok': true, 'result': <String, dynamic>{}};
  }
}

final class _ControllableSeatRunsPort
    implements PrismRoomRunsPort, PrismRoomWakeSource {
  final cancelled = <(String, String)>[];
  final answers = <(String, bool)>[];
  final treeReads = <String>[];
  final native = _FakeNativePort();
  final _wakeController = StreamController<void>.broadcast();
  PrismRoomRunsSnapshot snapshot = PrismRoomRunsSnapshot.empty;

  @override
  bool get isLive => true;

  @override
  Stream<void> watchRoomWake(String conversationId) => _wakeController.stream;

  void emitSnapshot(PrismRoomRunsSnapshot next) {
    snapshot = next;
    _wakeController.add(null);
  }

  @override
  Future<PrismRoomRunsSnapshot> listRuns(String conversationId) async =>
      snapshot;

  @override
  Future<PrismRoomWaitResult> waitRoom(
    String conversationId, {
    int? sinceEventSeq,
    int? sinceProgressSeq,
    int timeoutMs = 2500,
  }) async {
    await _wakeController.stream.first;
    return PrismRoomWaitResult(
      wakeReason: snapshot.activeCount == 0 ? 'settled' : 'progress',
      latestEventSeq: snapshot.latestEventSeq,
      latestProgressSeq: snapshot.latestProgressSeq,
      activeCount: snapshot.activeCount,
      stalledRunIds: const [],
      runs: snapshot.runs,
      progressEvents: const [],
    );
  }

  @override
  Future<bool> cancelRun(
    String conversationId,
    String runId, {
    String? reason,
  }) async {
    cancelled.add((conversationId, runId));
    return true;
  }

  @override
  Future<String> resolveApproval(
    PrismApprovalRequest request, {
    required bool allow,
  }) async {
    answers.add((request.id, allow));
    return '';
  }

  @override
  Future<void> notifyDurableEventAdvanced(String conversationId) async {}

  Future<void> dispose() => _wakeController.close();
}

Widget _room(WidgetTester tester, _ControllableSeatRunsPort port) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1040, 720);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  addTearDown(port.dispose);

  final controller = ClientConversationController(native: port.native);
  addTearDown(controller.dispose);
  final targets = [
    TargetCandidate(
      target: 'antigravity',
      label: 'Antigravity',
      kind: 'cli',
      status: 'detected',
      configured: true,
      confidence: 1,
      binaryPath: '/fixture/antigravity',
      adapterStatus: 'implemented',
      adapterCapabilities: const {
        'conversationDriver': 'implemented',
        'conversationProtocol': 'fixture',
        'conversationReadiness': 'ready',
      },
    ),
  ];
  final fixture = CanonicalGroupBindingFixture(
    controller: controller,
    targets: targets,
  );
  addTearDown(fixture.close);

  final conversation = ClientConversation.fromJson(const {
    'id': 'lico-group-default',
    'title': 'Prism',
    'isGroup': true,
    'eventCount': 1,
    'assistantMembershipId': 'membership:antigravity',
    'memberships': [
      {
        'id': 'membership:owner',
        'status': 'active',
        'access': 'owner',
        'principal': {
          'id': 'human:local',
          'kind': 'human',
          'displayName': 'Owner',
        },
      },
      {
        'id': 'membership:antigravity',
        'status': 'active',
        'access': 'member',
        'principal': {
          'id': 'agent:antigravity',
          'kind': 'agent',
          'displayName': 'Antigravity',
          'agentId': 'antigravity',
        },
      },
    ],
  });

  return ProviderScope(
    overrides: [
      prismRoomRunsPortProvider.overrideWithValue(port),
      prismWorkspaceUndoProvider.overrideWithValue(
        controller.undoWorkspaceOperation,
      ),
      prismTreeReaderProvider.overrideWithValue((room, run, {cursor}) async {
        port.treeReads.add(run);
        return parsePrismTreeResponse(run, {
          'runId': run,
          'approvalDecisions': [
            {'approvalId': 'past', 'outcome': 'allowed', 'by': 'owner'},
          ],
          'nativeTree': {
            'coverage': 'observed',
            'revision': '1',
            'nodes': [
              {
                'id': 'tool',
                'label': 'inspect workspace',
                'state': 'completed',
              },
            ],
            'rollup': {'input': 120, 'output': 30, 'cacheRead': 48},
          },
        });
      }),
    ],
    child: MaterialApp(
      theme: buildLicoTheme(
        platformBrightness: Brightness.dark,
      ).copyWith(platform: TargetPlatform.macOS),
      locale: const Locale('zh'),
      supportedLocales: LicoStrings.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: FixtureLayoutPresentationScope(
            agents: const FixtureLayoutAgentsPresentation(),
            child: LayoutAgentsStrategyScope(
              strategy: const AgentsPresentationStrategy.messaging(),
              child: Scaffold(
                body: CanonicalGroupConversationPane(
                  framed: false,
                  conversation: fixture.conversation,
                  agents: fixture.agents,
                  canonical: CanonicalConversationProjection(
                    conversationId: 'lico-group-default',
                    conversation: conversation,
                    events: const [],
                    canonicalEvents: const [],
                    assistantModel: 'gemini-4-carbon-high',
                    hasEarlier: false,
                    phase: PresentationPhase.ready,
                  ),
                  turns: PersistentTurnProjection(
                    conversationId: 'lico-group-default',
                    memberships: const [],
                  ),
                  composer: fixture.composer,
                  attachments: fixture.attachments,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'parallel overview counts each run and dispatches actions to its own run',
    (tester) async {
      final port = _ControllableSeatRunsPort();
      const roomId = 'lico-group-default';
      const states = [
        'waiting-approval',
        'running',
        'queued',
        'deferred',
        'verifying',
        'reviewing',
        'running',
        'completed',
      ];
      PrismRoomRunsSnapshot snapshot(int seq) => PrismRoomRunsSnapshot(
        conversationId: roomId,
        latestEventSeq: 0,
        latestProgressSeq: seq,
        activeCount: 7,
        runs: [
          for (final (i, state) in states.indexed)
            PrismLiveRun(
              runId: 'r$i',
              agentId: 'codex',
              state: state,
              posture: ['backstage', 'speech', 'workcard'][i % 3],
              groupId: i == 0 ? 'wave-A' : '',
              model: 'test-model',
              reasoningEffort: 'high',
              latestCommentary: 'task $i',
              createdAtUnixMs: 1000,
              activeSubprocess: i == 0
                  ? {'name': seq == 1 ? 'cargo' : 'dart', 'pid': 42}
                  : const {},
              opId: i == 0 ? 'edit-1' : '',
              pendingApprovals: [
                if (i == 0)
                  for (final id in ['a', 'b'])
                    PrismApprovalRequest(
                      runId: 'r0',
                      agentId: 'codex',
                      approvalId: id,
                      sessionId: 'session',
                      turnId: 'turn',
                      callbackToken: 'fixture-$id',
                      summary: 'Inspect files',
                    ),
              ],
            ),
        ],
      );
      port.snapshot = snapshot(1);
      await tester.pumpWidget(_room(tester, port));
      Future<void> pump() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }

      await pump();
      final overview = find.byKey(const Key('prism-parallel-overview'));
      expect(overview, findsNothing);
      expect(find.text('7 并行'), findsOneWidget);
      await tester.tap(find.text('Codex ×7'));
      await pump();
      expect(overview, findsOneWidget);
      for (final label in [
        '运行中 2',
        '排队 / 等待依赖 2',
        '校验 / 审校 2',
        '待批 1',
        '已完成 1',
        'wave-A · 1',
        '直接派发 · 7',
        'task 0',
        'task 1',
        'task 2',
        'cargo · 42',
      ]) {
        expect(
          find.descendant(of: overview, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      expect(port.treeReads, isEmpty);
      port.emitSnapshot(snapshot(2));
      await pump();
      expect(find.text('dart · 42'), findsOneWidget);
      final first = find.byKey(const Key('prism-run-r0'));
      Future<void> tap(String key) async {
        final button = find.descendant(
          of: first,
          matching: find.byKey(Key(key)),
        );
        if (button.hitTestable().evaluate().isEmpty) {
          await tester.ensureVisible(button);
          await pump();
        }
        await tester.tap(button);
        await pump();
      }

      await tap('prism-activity-disclosure');
      expect(port.treeReads, ['r0']);
      expect(find.text('inspect workspace'), findsOneWidget);
      expect(
        find.textContaining('Token 入 120 / 出 30 · KV 缓存读取 48'),
        findsOneWidget,
      );
      final live = ProviderScope.containerOf(
        tester.element(overview),
        listen: false,
      ).read(prismRoomRunsProvider(roomId)).runFor('r0')!;
      expect(live.groupId, 'wave-A');
      expect(live.opId, 'edit-1');
      expect(find.text('dart · 42'), findsOneWidget);
      await tap('prism-activity-disclosure');
      expect(find.text('inspect workspace'), findsNothing);
      await tap('prism-run-approval-allow-r0:a');
      await tap('prism-run-approval-deny-r0:b');
      expect(port.answers, [('r0:a', true), ('r0:b', false)]);
      await tap('prism-undo-r0');
      expect(port.native.undoCalls.single, {
        'action': 'conversation.workspace.undo',
        'conversationId': roomId,
        'opId': 'edit-1',
      });
      expect(find.text('已撤销'), findsOneWidget);
      await tap('prism-cancel-r0');
      expect(
        find.byKey(const ValueKey('prism-cancel-dialog-r0')),
        findsOneWidget,
      );
      expect(port.cancelled, isEmpty);
      await tester.tap(find.byKey(const ValueKey('prism-cancel-dismiss-r0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.byKey(const ValueKey('prism-cancel-dialog-r0')),
        findsNothing,
      );
      expect(port.cancelled, isEmpty);
      await tap('prism-cancel-r0');
      await tester.tap(find.byKey(const ValueKey('prism-cancel-confirm-r0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(port.cancelled, [(roomId, 'r0')]);
      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await pump();
      expect(overview, findsNothing);
      await tester.tap(find.text('7 并行'));
      await pump();
      expect(overview, findsOneWidget);
      await tester.tap(find.byKey(const Key('canonical-group-members-toggle')));
      await pump();
      expect(overview, findsNothing);
      expect(port.treeReads, ['r0']);
    },
  );

  testWidgets(
    'Prism room echoes live Assistant seat working behavior across banner, header, stage bar, and capsule, then clears when idle',
    (tester) async {
      final port = _ControllableSeatRunsPort();
      // 1. Quiet idle baseline: no live banner, no active stage pill, ready status.
      await tester.pumpWidget(_room(tester, port));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('prism-room-live-activity')), findsNothing);
      expect(
        find.byKey(const Key('dynamic-room-active-seat-antigravity')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('canonical-group-assistant-status-ready')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('canonical-group-assistant-working-dot')),
        findsNothing,
      );

      // 2. Host reports live bound seat activity (e.g. background/reactive turn).
      port.emitSnapshot(
        const PrismRoomRunsSnapshot(
          conversationId: 'lico-group-default',
          latestEventSeq: 1,
          latestProgressSeq: 1,
          activeCount: 1,
          runs: [
            PrismLiveRun(
              runId: 'seat-live:membership:antigravity',
              seatId: 'membership:antigravity',
              agentId: 'antigravity',
              posture: 'seat',
              mode: 'live',
              state: 'running',
              model: 'gemini-4-carbon-high',
              createdAtUnixMs: 1000,
              lastProgressKind: 'tool',
              lastProgressSummary: '执行命令 · Run workspace unit tests',
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.byKey(const Key('prism-room-live-activity')), findsOneWidget);
      expect(
        find.textContaining('执行命令 · Run workspace unit tests'),
        findsWidgets,
      );
      expect(
        find.byKey(const Key('dynamic-room-active-seat-antigravity')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('canonical-group-assistant-status-working')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('canonical-group-assistant-working-dot')),
        findsOneWidget,
      );

      // 3. Host settles back to idle: live working banner & stage pill clear cleanly.
      port.emitSnapshot(
        const PrismRoomRunsSnapshot(
          conversationId: 'lico-group-default',
          latestEventSeq: 2,
          latestProgressSeq: 2,
          activeCount: 0,
          runs: [],
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('prism-room-live-activity')), findsNothing);
      expect(
        find.byKey(const Key('dynamic-room-active-seat-antigravity')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('canonical-group-assistant-status-ready')),
        findsOneWidget,
      );
    },
  );
}
