import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/application/features/conversations/client_conversation_controller.dart';
import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/contracts/prism_tree.dart';
import 'package:licoup/src/presentation/conversation/prism_tree_providers.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/dynamic_room_stage_bar.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/dynamic_room_workcard.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/prism_parallel_overview_pane.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/strategy.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/layout/layout_agents_strategy.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass_dialog.dart';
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
      theme: buildLicoTheme(platformBrightness: Brightness.dark)
          .copyWith(platform: TargetPlatform.macOS),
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
      expect(find.byKey(const Key('prism-parallel-count')), findsNothing);
      expect(find.text('7 并行'), findsNothing);
      final codexRing = find.byKey(const Key('dynamic-room-active-seat-codex'));
      expect(codexRing, findsOneWidget);
      expect(
        find.descendant(of: codexRing, matching: find.text('×7')),
        findsOneWidget,
      );
      await tester.tap(codexRing);
      await pump();
      expect(overview, findsOneWidget);
      expect(
        find.descendant(
          of: overview,
          matching: find.byKey(const Key('prism-assistant-headline-banner')),
        ),
        findsOneWidget,
      );
      for (final label in [
        '运行中 2',
        '排队 / 等待依赖 2',
        '校验 / 审校 2',
        '待审批 1',
        '已完成 1',
        'wave-A · 1',
        '直接派发 · 7',
        'task 0',
        'task 1',
        'cargo · 42',
      ]) {
        expect(
          find.descendant(of: overview, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      final overviewScrollable = find.descendant(
        of: overview,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.descendant(of: overview, matching: find.text('task 2')),
        120,
        scrollable: overviewScrollable,
      );
      expect(
        find.descendant(of: overview, matching: find.text('task 2')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.descendant(of: overview, matching: find.text('task 0')),
        -120,
        scrollable: overviewScrollable,
      );
      await pump();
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
      Future<void> selectAction(String action) async {
        await tap('prism-actions-r0');
        await tester.pump(const Duration(milliseconds: 300));
        final item = find.byKey(ValueKey('prism-$action-r0'));
        expect(item.hitTestable(), findsOneWidget);
        final trigger = find.byKey(const ValueKey('prism-actions-r0'));
        expect(
          tester.getRect(item).right,
          lessThanOrEqualTo(tester.getRect(trigger).right + 1),
        );
        await tester.tap(item);
        await pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      final menu = find.byKey(const ValueKey('prism-actions-r0'));
      expect(
        tester.getRect(first).right - tester.getRect(menu).right,
        closeTo(13, 0.5), // 12 points of padding inside the 1-point border.
      );
      expect(find.byKey(const ValueKey('prism-undo-r0')), findsNothing);
      await selectAction('undo');
      expect(port.native.undoCalls, isEmpty);
      expect(find.byKey(const Key('prism-undo-dialog-r0')), findsOneWidget);
      await tester.tap(find.byKey(const Key('prism-undo-dismiss-r0')));
      await pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(port.native.undoCalls, isEmpty);
      await selectAction('undo');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('prism-undo-dialog-r0')), findsNothing);
      expect(port.native.undoCalls, isEmpty);
      await selectAction('undo');
      expect(port.native.undoCalls, isEmpty);
      await tester.tap(find.byKey(const Key('prism-undo-confirm-r0')));
      await pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(port.native.undoCalls.single, {
        'action': 'conversation.workspace.undo',
        'conversationId': roomId,
        'opId': 'edit-1',
      });
      expect(find.text('已撤销'), findsOneWidget);
      await selectAction('cancel');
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
      await selectAction('cancel');
      await tester.tap(find.byKey(const ValueKey('prism-cancel-confirm-r0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(port.cancelled, [(roomId, 'r0')]);
      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await pump();
      expect(overview, findsNothing);
      await tester.tap(codexRing);
      await pump();
      expect(overview, findsOneWidget);
      await tester.tap(find.byKey(const Key('canonical-group-members-toggle')));
      await pump();
      expect(overview, findsNothing);
      expect(port.treeReads, ['r0']);
    },
  );

  testWidgets(
    'Prism room echoes live Assistant seat working behavior in shared panel headline banner, header, stage bar, and capsule without floating above composer, then clears when idle',
    (tester) async {
      final port = _ControllableSeatRunsPort();
      // 1. Quiet idle baseline: no floating activity above composer, ready status.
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

      // Open the third-column shared panel: Assistant Headline Banner starts calm & online.
      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await tester.pumpAndSettle();
      final banner = find.byKey(const Key('prism-assistant-headline-banner'));
      expect(banner, findsOneWidget);
      expect(
        find.descendant(of: banner, matching: find.text('助手')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: banner, matching: find.text('在线')),
        findsOneWidget,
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

      // Working status no longer floats above the composer; it updates the pinned banner.
      expect(find.byKey(const Key('prism-room-live-activity')), findsNothing);
      expect(
        find.descendant(of: banner, matching: find.text('工作中')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: banner,
          matching: find.textContaining('执行命令 · Run workspace unit tests'),
        ),
        findsOneWidget,
      );
      // Assistant seat run is owned by the headline banner, not duplicated in the card list.
      expect(
        find.byKey(
          const ValueKey('prism-run-seat-live:membership:antigravity'),
        ),
        findsNothing,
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

      // 3. Host settles back to idle: banner returns to online & stage pill clears cleanly.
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
        find.descendant(of: banner, matching: find.text('在线')),
        findsOneWidget,
      );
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

  testWidgets(
    'Prism room renders pinned Assistant headline banner, 3rd-column overview, unified capsules, humanized progress, and tucks handoff prompts into subagent card',
    (tester) async {
      final port = _ControllableSeatRunsPort();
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
        TargetCandidate(
          target: 'codex',
          label: 'Codex',
          kind: 'cli',
          status: 'detected',
          configured: true,
          confidence: 1,
          binaryPath: '/fixture/codex',
          adapterStatus: 'implemented',
          modelCatalog: const {
            'models': [
              {
                'id': 'gpt-6.3-astra',
                'displayName': 'GPT-6.3 Astra',
                'reasoningEfforts': ['high'],
              },
            ],
          },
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
        'eventCount': 2,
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

      final handoffEvent = ClientConversationEvent.fromJson(const {
        'id': 'ev-handoff-1',
        'conversationId': 'lico-group-default',
        'sequence': 1,
        'authorMembershipId': 'membership:antigravity',
        'kind': 'message',
        'correlationId': 'handoff-1',
        'finalized': true,
        'createdAtUnixMs': 1000,
        'parts': [
          {
            'id': 'p1',
            'ordinal': 0,
            'kind': 'text',
            'content': 'You are running Wave3-A verification across Lico-CLI.',
            'createdAtUnixMs': 1000,
          },
          {
            'id': 'p2',
            'ordinal': 1,
            'kind': 'metadata',
            'content': '{"kind":"handoff","targetAgentId":"codex"}',
            'createdAtUnixMs': 1000,
          },
        ],
      });

      port.snapshot = const PrismRoomRunsSnapshot(
        conversationId: 'lico-group-default',
        latestEventSeq: 2,
        latestProgressSeq: 3,
        activeCount: 2,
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
            lastProgressSummary: '派发 Prism 并行专员',
            commentaryLog: ['读取历史会话上下文', '派发 Prism 并行专员'],
          ),
          PrismLiveRun(
            runId: 'summon-codex-1',
            agentId: 'codex',
            posture: 'workcard',
            state: 'running',
            model: 'gpt-6.3-astra',
            reasoningEffort: 'high',
            createdAtUnixMs: 1200,
            lastProgressKind: 'agent.turn.processing',
            lastProgressSummary: 'agent.turn.processing',
            sourceEventIds: ['ev-handoff-1'],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismRoomRunsPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark)
                .copyWith(platform: TargetPlatform.macOS),
            locale: const Locale('zh'),
            supportedLocales: LicoStrings.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: FixtureLayoutPresentationScope(
                  agents: const FixtureLayoutAgentsPresentation.docked(),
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
                          canonicalEvents: [handoffEvent],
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
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 1. Raw delegated handoff prompt does NOT clutter the main chat timeline.
      expect(
        find.textContaining('You are running Wave3-A verification'),
        findsNothing,
      );

      // 2. Floating working-status cards do NOT dock above the composer.
      expect(find.byKey(const Key('prism-room-live-activity')), findsNothing);

      // 3. Opening Prism Parallel Overview renders it as a non-overlapping 3rd
      //    column with the pinned Assistant Headline Banner at the top (showing
      //    current and prior step without duplicating a seat run card), hides
      //    zero-count phases & empty usage, groups capsules above humanized
      //    summary (never raw `agent.turn.processing`), and discloses the
      //    delegated prompt on demand.
      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final mainPaneRect = tester.getRect(
        find.byKey(const Key('canonical-group-conversation-pane')),
      );
      final overviewFinder = find.byKey(const Key('prism-parallel-overview'));
      final overviewRect = tester.getRect(overviewFinder);
      expect(overviewRect.left, greaterThanOrEqualTo(mainPaneRect.right - 1.0));

      final headlineBanner = find.byKey(
        const Key('prism-assistant-headline-banner'),
      );
      expect(headlineBanner, findsOneWidget);
      expect(
        find.descendant(of: headlineBanner, matching: find.text('助手')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: headlineBanner, matching: find.text('工作中')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: headlineBanner,
          matching: find.text('派发 Prism 并行专员'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: headlineBanner, matching: find.text('读取历史会话上下文')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('prism-run-seat-live:membership:antigravity'),
        ),
        findsNothing,
      );

      expect(find.text('运行中 1'), findsOneWidget);
      expect(find.text('排队 / 等待依赖 0'), findsNothing);
      expect(find.text('校验 / 审校 0'), findsNothing);
      expect(find.text('待审批 0'), findsNothing);
      expect(find.text('已完成 0'), findsNothing);
      expect(find.byKey(const Key('prism-loaded-usage')), findsNothing);
      expect(find.text('agent.turn.processing'), findsNothing);

      final codexCard = find.byKey(const ValueKey('prism-run-summon-codex-1'));
      expect(
        tester.getRect(headlineBanner).bottom,
        lessThanOrEqualTo(tester.getRect(codexCard).top),
      );
      final capsules = find.byKey(
        const ValueKey('prism-capsules-summon-codex-1'),
      );
      expect(
        find.descendant(of: capsules, matching: find.text('受邀专员')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: capsules, matching: find.text('GPT-6.3 Astra')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: capsules, matching: find.text('High')),
        findsOneWidget,
      );
      final summaryFinder = find.descendant(
        of: codexCard,
        matching: find.text('正在思考与分析…'),
      );
      expect(summaryFinder, findsOneWidget);
      expect(
        tester.getRect(capsules).bottom,
        lessThanOrEqualTo(tester.getRect(summaryFinder).top),
      );

      // Expand "传入提示词" disclosure inside the Subagent card.
      final promptToggle = find.byKey(
        const Key('prism-prompt-disclosure-summon-codex-1'),
      );
      await tester.ensureVisible(promptToggle);
      await tester.pump();
      final activity = find.descendant(
        of: codexCard,
        matching: find.byKey(const Key('prism-activity-disclosure')),
      );
      Finder within(Finder row, Finder target) =>
          find.descendant(of: row, matching: target);
      final notes = within(promptToggle, find.byIcon(Icons.notes_rounded));
      final tree = within(activity, find.byIcon(Icons.account_tree_outlined));
      final promptText = within(promptToggle, find.text('传入提示词'));
      final activityText = within(activity, find.text('原生活动'));
      expect(
        tester.getCenter(notes).dx,
        closeTo(tester.getCenter(tree).dx, 0.5),
      );
      expect(
        tester.getTopLeft(promptText).dx,
        closeTo(tester.getTopLeft(activityText).dx, 0.5),
      );
      for (final (row, icon, text) in [
        (promptToggle, notes, promptText),
        (activity, tree, activityText),
      ]) {
        final chevron = within(row, find.byIcon(Icons.chevron_right_rounded));
        expect(
          tester.getCenter(icon).dy,
          closeTo(tester.getCenter(text).dy, 0.5),
        );
        expect(
          tester.getCenter(icon).dy,
          closeTo(tester.getCenter(chevron).dy, 0.5),
        );
        expect(tester.getSize(row).height, greaterThanOrEqualTo(36));
      }
      expect(
        tester.getSize(promptToggle).height,
        tester.getSize(activity).height,
      );
      await tester.tap(promptToggle);
      await tester.pump();
      expect(
        find.text('You are running Wave3-A verification across Lico-CLI.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Prism projection collapses persisted duplicate completed messageUnit snapshot into one bubble while keeping distinct commentary separate',
    (tester) async {
      final port = _ControllableSeatRunsPort();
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
        'eventCount': 2,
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

      final duplicateCompletedEvent = ClientConversationEvent.fromJson(const {
        'id': 'event:2d9629ed-duplicate',
        'conversationId': 'lico-group-default',
        'sequence': 1,
        'authorMembershipId': 'membership:antigravity',
        'kind': 'message',
        'correlationId': 'prism-dup-1',
        'finalized': true,
        'createdAtUnixMs': 1000,
        'parts': [
          {
            'id': 'p1',
            'ordinal': 14,
            'kind': 'text',
            'content': '已确认收到完成回执，无需重复处理。',
            'createdAtUnixMs': 1000,
          },
          {
            'id': 'p2',
            'ordinal': 32,
            'kind': 'text',
            'content': '\n',
            'createdAtUnixMs': 1001,
          },
          {
            'id': 'p3',
            'ordinal': 34,
            'kind': 'metadata',
            'content': '{"lifecycle":"completed"}',
            'createdAtUnixMs': 1002,
          },
          {
            'id': 'p4',
            'ordinal': 35,
            'kind': 'metadata',
            'content': '{"messageUnit":"completed:35"}',
            'createdAtUnixMs': 1002,
          },
          {
            'id': 'p5',
            'ordinal': 36,
            'kind': 'text',
            'content': '已确认收到完成回执，无需重复处理。',
            'createdAtUnixMs': 1002,
          },
        ],
      });

      final distinctCommentaryEvent = ClientConversationEvent.fromJson(const {
        'id': 'event:distinct-commentary',
        'conversationId': 'lico-group-default',
        'sequence': 2,
        'authorMembershipId': 'membership:antigravity',
        'kind': 'message',
        'correlationId': 'prism-distinct-2',
        'finalized': true,
        'createdAtUnixMs': 2000,
        'parts': [
          {
            'id': 'd1',
            'ordinal': 1,
            'kind': 'text',
            'content': '我先读取两个仓库的提交记录。',
            'createdAtUnixMs': 2000,
          },
          {
            'id': 'd2',
            'ordinal': 2,
            'kind': 'metadata',
            'content': '{"messageUnit":"completed:2"}',
            'createdAtUnixMs': 2005,
          },
          {
            'id': 'd3',
            'ordinal': 3,
            'kind': 'text',
            'content': '核对完毕，两个 PR 均已合并。',
            'createdAtUnixMs': 2005,
          },
        ],
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismRoomRunsPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark)
                .copyWith(platform: TargetPlatform.macOS),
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
                          canonicalEvents: [
                            duplicateCompletedEvent,
                            distinctCommentaryEvent,
                          ],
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
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('已确认收到完成回执，无需重复处理。'), findsOneWidget);
      expect(find.textContaining('我先读取两个仓库的提交记录。'), findsOneWidget);
      expect(find.textContaining('核对完毕，两个 PR 均已合并。'), findsOneWidget);
    },
  );

  testWidgets(
    'floating working status never docks above composer while human approval requests remain docked',
    (tester) async {
      final port = _ControllableSeatRunsPort();
      port.snapshot = const PrismRoomRunsSnapshot(
        conversationId: 'lico-group-default',
        latestEventSeq: 1,
        latestProgressSeq: 1,
        activeCount: 2,
        runs: [
          PrismLiveRun(
            runId: 'seat-live:membership:antigravity',
            seatId: 'membership:antigravity',
            agentId: 'antigravity',
            posture: 'seat',
            mode: 'live',
            state: 'running',
            createdAtUnixMs: 1000,
            lastProgressSummary: '正在协调专员任务',
          ),
          PrismLiveRun(
            runId: 'summon-codex-approval',
            agentId: 'codex',
            posture: 'workcard',
            state: 'waiting-approval',
            createdAtUnixMs: 1100,
            pendingApprovals: [
              PrismApprovalRequest(
                runId: 'summon-codex-approval',
                agentId: 'codex',
                approvalId: 'req-1',
                sessionId: 'session',
                turnId: 'turn',
                callbackToken: 'tok-1',
                summary: 'Allow running git status',
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(_room(tester, port));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('prism-room-live-activity')), findsNothing);
      expect(
        find.byKey(
          const Key('prism-approval-allow-summon-codex-approval:req-1'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const Key('prism-approval-deny-summon-codex-approval:req-1'),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Allow running git status', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'canonical-group-workcards-toggle hides and restores Agent workcards and execution noise while preserving human bubbles, replies, and decision-request-cards',
    (tester) async {
      final port = _ControllableSeatRunsPort();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1040, 960);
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
        TargetCandidate(
          target: 'codex',
          label: 'Codex',
          kind: 'cli',
          status: 'detected',
          configured: true,
          confidence: 1,
          binaryPath: '/fixture/codex',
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
        'eventCount': 6,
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
          {
            'id': 'membership:codex',
            'status': 'active',
            'access': 'member',
            'principal': {
              'id': 'agent:codex',
              'kind': 'agent',
              'displayName': 'Codex',
              'agentId': 'codex',
            },
          },
        ],
      });

      final events = [
        ClientConversationEvent.fromJson(const {
          'id': 'ev-human-1',
          'conversationId': 'lico-group-default',
          'sequence': 1,
          'authorMembershipId': 'membership:owner',
          'kind': 'message',
          'finalized': true,
          'createdAtUnixMs': 1000,
          'parts': [
            {
              'id': 'h1',
              'ordinal': 0,
              'kind': 'text',
              'content': '请核查发布清单',
              'createdAtUnixMs': 1000,
            },
          ],
        }),
        ClientConversationEvent.fromJson(const {
          'id': 'ev-assistant-1',
          'conversationId': 'lico-group-default',
          'sequence': 2,
          'authorMembershipId': 'membership:antigravity',
          'kind': 'message',
          'correlationId': 'turn-1',
          'finalized': true,
          'createdAtUnixMs': 1100,
          'parts': [
            {
              'id': 'a-tool',
              'ordinal': 0,
              'kind': 'tool-call',
              'content': 'read_release_manifest',
              'createdAtUnixMs': 1100,
            },
            {
              'id': 'a-text',
              'ordinal': 1,
              'kind': 'text',
              'content': '收到，我已安排专员核查。',
              'createdAtUnixMs': 1110,
            },
          ],
        }),
        ClientConversationEvent.fromJson({
          'id': 'ev-summon-speech',
          'conversationId': 'lico-group-default',
          'sequence': 3,
          'authorMembershipId': 'membership:antigravity',
          'kind': 'availability',
          'correlationId': 'summon-1',
          'finalized': true,
          'createdAtUnixMs': 1200,
          'parts': [
            {
              'id': 's1',
              'ordinal': 0,
              'kind': 'metadata',
              'content': jsonEncode(const {
                'kind': 'dynamic-room.summon',
                'agentId': 'codex',
                'membershipId': 'membership:codex',
                'displayName': 'Builder',
                'posture': 'speech',
                'summonId': 'summon-1',
              }),
              'createdAtUnixMs': 1200,
            },
          ],
        }),
        ClientConversationEvent.fromJson({
          'id': 'ev-speech-reply',
          'conversationId': 'lico-group-default',
          'sequence': 4,
          'authorMembershipId': 'membership:codex',
          'kind': 'message',
          'correlationId': 'summon-1',
          'finalized': true,
          'createdAtUnixMs': 1250,
          'parts': [
            {
              'id': 'sr1',
              'ordinal': 0,
              'kind': 'metadata',
              'content': jsonEncode(const {
                'kind': 'dynamic-room.specialist-turn',
                'agentId': 'codex',
                'membershipId': 'membership:codex',
                'displayName': 'Builder',
                'posture': 'speech',
                'summonId': 'summon-1',
                'ok': true,
              }),
              'createdAtUnixMs': 1250,
            },
            {
              'id': 'sr2',
              'ordinal': 1,
              'kind': 'text',
              'content': 'Builder 发言回复：清单结构无误。',
              'createdAtUnixMs': 1250,
            },
          ],
        }),
        ClientConversationEvent.fromJson({
          'id': 'ev-workcard-1',
          'conversationId': 'lico-group-default',
          'sequence': 5,
          'authorMembershipId': 'membership:codex',
          'kind': 'message',
          'correlationId': 'summon-workcard-1',
          'finalized': true,
          'createdAtUnixMs': 1300,
          'parts': [
            {
              'id': 'w1',
              'ordinal': 0,
              'kind': 'metadata',
              'content': jsonEncode(const {
                'kind': 'dynamic-room.specialist-turn',
                'agentId': 'codex',
                'membershipId': 'membership:codex',
                'displayName': 'Builder',
                'posture': 'workcard',
                'summonId': 'summon-workcard-1',
                'ok': true,
              }),
              'createdAtUnixMs': 1300,
            },
            {
              'id': 'w2',
              'ordinal': 1,
              'kind': 'text',
              'content': 'Workcard audit completed cleanly',
              'createdAtUnixMs': 1300,
            },
          ],
        }),
        ClientConversationEvent.fromJson({
          'id': 'ev-decision-1',
          'conversationId': 'lico-group-default',
          'sequence': 6,
          'authorMembershipId': 'membership:antigravity',
          'kind': 'message',
          'finalized': true,
          'createdAtUnixMs': 1400,
          'parts': [
            {
              'id': 'd1',
              'ordinal': 0,
              'kind': 'metadata',
              'content': jsonEncode(const {
                'kind': 'decision_request',
                'taskId': 'decision-ship-1',
                'question': '是否立即切入下一阶段发布？',
                'options': [
                  {'id': 'ship', 'label': '立即发布'},
                  {'id': 'hold', 'label': '暂缓发布'},
                ],
              }),
              'createdAtUnixMs': 1400,
            },
          ],
        }),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismRoomRunsPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark)
                .copyWith(platform: TargetPlatform.macOS),
            locale: const Locale('zh'),
            supportedLocales: LicoStrings.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: FixtureLayoutPresentationScope(
                  agents: const FixtureLayoutAgentsPresentation.docked(),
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
                          canonicalEvents: events,
                          assistantModel: 'gemini-4-carbon-high',
                          hasEarlier: false,
                          phase: PresentationPhase.ready,
                        ),
                        turns: PersistentTurnProjection(
                          conversationId: 'lico-group-default',
                          memberships: [
                            MembershipTurnProjection(
                              membershipId: 'membership:codex',
                              participantAgentId: 'codex',
                              agentLabel: 'Codex',
                              phase: PersistentTurnPhase.running,
                              inputEnabled: false,
                              liveParts: const [],
                              messages: const [
                                AgentConversationMessage(
                                  id: 'live-tool-1',
                                  role: 'tool-call',
                                  cardType: 'tool-call',
                                  cardTitle: 'live_tool_step',
                                  text: 'live_tool_step',
                                  createdAt: '',
                                  layer:
                                      AgentConversationSemanticLayer.execution,
                                ),
                              ],
                            ),
                          ],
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
        ),
      );
      await tester.pumpAndSettle();

      final toggleButton = find.byKey(
        const Key('canonical-group-workcards-toggle'),
      );
      expect(toggleButton, findsOneWidget);
      // Eye toggle sits in the composer toolbar, keeping the top header clean.
      expect(
        find.descendant(
          of: find.byType(CanonicalGroupConversationHeader),
          matching: toggleButton,
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('agent-conversation-composer-toolbar')),
          matching: toggleButton,
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: toggleButton,
          matching: find.byIcon(Icons.visibility_outlined),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('隐藏工作卡片'), findsOneWidget);
      expect(find.byTooltip('棱镜房间'), findsOneWidget);
      expect(find.byType(DynamicRoomWorkcard), findsOneWidget);
      expect(find.text('主理人传唤了 Builder 入席发言'), findsOneWidget);
      expect(find.textContaining('请核查发布清单', findRichText: true), findsWidgets);
      expect(
        find.textContaining('收到，我已安排专员核查。', findRichText: true),
        findsWidgets,
      );
      expect(
        find.textContaining('Builder 发言回复：清单结构无误。', findRichText: true),
        findsWidgets,
      );
      expect(find.textContaining('是否立即切入下一阶段发布？'), findsWidgets);

      // Hide workcards & execution/availability noise in one click.
      await tester.tap(toggleButton);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: toggleButton,
          matching: find.byIcon(Icons.visibility_off_outlined),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('显示工作卡片'), findsOneWidget);
      expect(find.byType(DynamicRoomWorkcard), findsNothing);
      expect(find.text('主理人传唤了 Builder 入席发言'), findsNothing);
      expect(find.textContaining('live_tool_step'), findsNothing);
      expect(find.textContaining('请核查发布清单', findRichText: true), findsWidgets);
      expect(
        find.textContaining('收到，我已安排专员核查。', findRichText: true),
        findsWidgets,
      );
      expect(
        find.textContaining('Builder 发言回复：清单结构无误。', findRichText: true),
        findsWidgets,
      );
      expect(find.textContaining('是否立即切入下一阶段发布？'), findsWidgets);

      // Toggle back immediately restores workcards and notices.
      await tester.tap(toggleButton);
      await tester.pumpAndSettle();

      expect(find.byTooltip('隐藏工作卡片'), findsOneWidget);
      expect(find.byType(DynamicRoomWorkcard), findsOneWidget);
      expect(find.text('主理人传唤了 Builder 入席发言'), findsOneWidget);
    },
  );

  testWidgets(
    'PrismParallelOverviewPane pins Assistant headline banner and renders unified cards for both Prism runs and active non-Assistant member turns',
    (tester) async {
      final port = _ControllableSeatRunsPort();
      addTearDown(port.dispose);
      final assistantTarget = TargetCandidate(
        target: 'antigravity',
        label: 'Antigravity',
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
        modelCatalog: const {
          'models': [
            {
              'id': 'gemini-4-carbon',
              'displayName': 'Gemini 4 Carbon',
              'reasoningEfforts': ['high'],
            },
          ],
        },
      );
      final codexTarget = TargetCandidate(
        target: 'codex',
        label: 'Codex',
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
      );
      final claudeTarget = TargetCandidate(
        target: 'claude-code',
        label: 'Claude Code',
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
      );
      final conversation = ClientConversation.fromJson(const {
        'id': 'room-unified',
        'title': 'Unified Room',
        'isGroup': true,
        'assistantMembershipId': 'membership:antigravity',
        'memberships': [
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
          {
            'id': 'membership:codex',
            'status': 'active',
            'access': 'member',
            'principal': {
              'id': 'agent:codex',
              'kind': 'agent',
              'displayName': 'Codex',
              'agentId': 'codex',
            },
          },
          {
            'id': 'membership:claude-code',
            'status': 'active',
            'access': 'member',
            'principal': {
              'id': 'agent:claude-code',
              'kind': 'agent',
              'displayName': 'Claude Code',
              'agentId': 'claude-code',
            },
          },
        ],
      });

      port.snapshot = const PrismRoomRunsSnapshot(
        conversationId: 'room-unified',
        latestEventSeq: 1,
        latestProgressSeq: 1,
        activeCount: 2,
        runs: [
          PrismLiveRun(
            runId: 'seat-live:membership:antigravity',
            seatId: 'membership:antigravity',
            agentId: 'antigravity',
            posture: 'seat',
            state: 'running',
            model: 'gemini-4-carbon',
            reasoningEffort: 'high',
            createdAtUnixMs: 1000,
            lastProgressSummary: '汇总专员结论中',
          ),
          PrismLiveRun(
            runId: 'summon-codex-1',
            agentId: 'codex',
            posture: 'workcard',
            state: 'running',
            createdAtUnixMs: 1100,
            latestCommentary: '审计路由权限中',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismRoomRunsPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark)
                .copyWith(platform: TargetPlatform.macOS),
            locale: const Locale('zh'),
            supportedLocales: LicoStrings.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: Scaffold(
                  body: SizedBox(
                    width: 340,
                    height: 680,
                    child: PrismParallelOverviewPane(
                      conversationId: 'room-unified',
                      targets: [assistantTarget, codexTarget, claudeTarget],
                      assistantMembershipId: 'membership:antigravity',
                      assistantTarget: assistantTarget,
                      assistantDisplayName: 'Antigravity',
                      assistantActive: true,
                      assistantStatus: GroupAssistantStatusLight.working,
                      assistantModel: 'gemini-4-carbon',
                      assistantReasoningEffort: 'high',
                      turns: PersistentTurnProjection(
                        conversationId: 'room-unified',
                        memberships: [
                          MembershipTurnProjection(
                            membershipId: 'membership:claude-code',
                            participantAgentId: 'claude-code',
                            agentLabel: 'Claude Code',
                            phase: PersistentTurnPhase.running,
                            inputEnabled: false,
                            liveParts: const [],
                            messages: const [
                              AgentConversationMessage(
                                id: 'claude-step-1',
                                role: 'assistant',
                                text: '正在复核前端渲染管线',
                                createdAt: '',
                              ),
                            ],
                          ),
                        ],
                      ),
                      canonical: CanonicalConversationProjection(
                        conversationId: 'room-unified',
                        conversation: conversation,
                        events: const [],
                        canonicalEvents: const [],
                        hasEarlier: false,
                        phase: PresentationPhase.ready,
                      ),
                      onClose: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final banner = find.byKey(const Key('prism-assistant-headline-banner'));
      expect(banner, findsOneWidget);
      expect(
        find.descendant(of: banner, matching: find.text('助手')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: banner, matching: find.text('Gemini 4 Carbon')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: banner, matching: find.text('High')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: banner, matching: find.text('工作中')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: banner, matching: find.text('汇总专员结论中')),
        findsOneWidget,
      );

      // Duplicate Assistant seat run is excluded from scrollable cards.
      expect(
        find.byKey(
          const ValueKey('prism-run-seat-live:membership:antigravity'),
        ),
        findsNothing,
      );

      // Both the delegated Prism run AND the active non-Assistant member turn
      // render below the banner in the unified _RunCard format.
      final codexCard = find.byKey(const ValueKey('prism-run-summon-codex-1'));
      final claudeCard = find.byKey(
        const ValueKey('prism-run-member-turn:membership:claude-code'),
      );
      expect(codexCard, findsOneWidget);
      expect(claudeCard, findsOneWidget);
      expect(
        find.descendant(of: codexCard, matching: find.text('审计路由权限中')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: claudeCard, matching: find.text('正在复核前端渲染管线')),
        findsOneWidget,
      );
      expect(find.text('运行中 2'), findsOneWidget);
      expect(
        tester.getRect(banner).bottom,
        lessThanOrEqualTo(tester.getRect(codexCard).top),
      );

      // Verify paused & waiting-approval states on the pinned Assistant banner.
      Widget buildBannerVariant({
        required bool active,
        required GroupAssistantStatusLight status,
        List<ClientConversationEvent> unfinalizedEvents = const [],
      }) => ProviderScope(
        overrides: [prismRoomRunsPortProvider.overrideWithValue(port)],
        child: MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.dark)
              .copyWith(platform: TargetPlatform.macOS),
          locale: const Locale('zh'),
          supportedLocales: LicoStrings.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: Scaffold(
                body: SizedBox(
                  width: 340,
                  height: 680,
                  child: PrismParallelOverviewPane(
                    conversationId: 'room-unified',
                    targets: [assistantTarget, codexTarget, claudeTarget],
                    assistantMembershipId: 'membership:antigravity',
                    assistantTarget: assistantTarget,
                    assistantDisplayName: 'Antigravity',
                    assistantActive: active,
                    assistantStatus: status,
                    assistantModel: 'gemini-4-carbon',
                    assistantReasoningEffort: 'high',
                    canonical: CanonicalConversationProjection(
                      conversationId: 'room-unified',
                      conversation: conversation,
                      events: const [],
                      canonicalEvents: unfinalizedEvents,
                      hasEarlier: false,
                      phase: PresentationPhase.ready,
                    ),
                    onClose: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      port.emitSnapshot(
        const PrismRoomRunsSnapshot(
          conversationId: 'room-unified',
          latestEventSeq: 2,
          latestProgressSeq: 2,
          activeCount: 0,
          runs: [],
        ),
      );
      await tester.pumpWidget(
        buildBannerVariant(
          active: true,
          status: GroupAssistantStatusLight.waiting,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: banner, matching: find.text('待审批')),
        findsWidgets,
      );

      await tester.pumpWidget(
        buildBannerVariant(
          active: false,
          status: GroupAssistantStatusLight.paused,
          unfinalizedEvents: [
            ClientConversationEvent.fromJson(const {
              'id': 'ev-unfinalized-claude',
              'conversationId': 'room-unified',
              'sequence': 1,
              'authorMembershipId': 'membership:claude-code',
              'kind': 'message',
              'finalized': false,
              'createdAtUnixMs': 1500,
              'parts': [
                {
                  'id': 'uc1',
                  'ordinal': 0,
                  'kind': 'text',
                  'content': '正在检查未落盘事件流',
                  'createdAtUnixMs': 1500,
                },
              ],
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: banner, matching: find.text('已暂停')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: banner, matching: find.text('你的助手已暂停')),
        findsOneWidget,
      );
      final unfinalizedCard = find.byKey(
        const ValueKey('prism-run-member-event:membership:claude-code'),
      );
      expect(unfinalizedCard, findsOneWidget);
      expect(
        find.descendant(of: unfinalizedCard, matching: find.text('正在检查未落盘事件流')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'CanonicalGroupConversationHeader and DynamicRoomStageBar keep multi-agent pills compact without clipping at 708pt width while preserving full tooltips',
    (tester) async {
      final antigravity = TargetCandidate(
        target: 'antigravity',
        label: 'Antigravity',
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
      );
      final opencode = TargetCandidate(
        target: 'opencode',
        label: 'OpenCode',
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
      );
      final conversation = ClientConversation.fromJson(const {
        'id': 'room-header-clip',
        'title': 'Prism 动态房间',
        'isGroup': true,
        'assistantMembershipId': 'membership:antigravity',
      });

      Widget wrapHeader(DynamicRoomStageProjection stage) => MaterialApp(
        theme: buildLicoTheme(platformBrightness: Brightness.dark)
            .copyWith(platform: TargetPlatform.macOS),
        locale: const Locale('zh'),
        supportedLocales: LicoStrings.supportedLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: FixtureLayoutPresentationScope(
              agents: const FixtureLayoutAgentsPresentation.docked(),
              child: Scaffold(
                body: SizedBox(
                  width: 708,
                  child: CanonicalGroupConversationHeader(
                    conversation: conversation,
                    rosterVisible: false,
                    onToggleRoster: () {},
                    onToggleOverview: () {},
                    onOpenBoard: () {},
                    stage: stage,
                    rosterTargets: [antigravity, opencode],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // Two active single-instance seats at default 708pt header width:
      // compact mode renders icon + pulsing status dot (no `Antigravity ×1` or
      // `OpenCode ×1` overflow) while retaining full `$name · $status` tooltip.
      await tester.pumpWidget(
        wrapHeader(
          DynamicRoomStageProjection(
            activeTargets: [antigravity, opencode],
            parallelByAgent: const {
              'antigravity': (count: 1, waiting: 0),
              'opencode': (count: 1, waiting: 0),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('棱镜房间'), findsOneWidget);
      expect(
        find.byKey(const Key('canonical-group-workcards-toggle')),
        findsNothing,
      );
      final stageBar = find.byKey(const Key('dynamic-room-stage-bar'));
      final pillA = find.byKey(
        const Key('dynamic-room-active-seat-antigravity'),
      );
      final pillB = find.byKey(const Key('dynamic-room-active-seat-opencode'));
      expect(stageBar, findsOneWidget);
      expect(pillA, findsOneWidget);
      expect(pillB, findsOneWidget);
      expect(find.text('Antigravity ×1'), findsNothing);
      expect(find.text('OpenCode ×1'), findsNothing);
      // Circular rings stay compact (~28x28) instead of wide stadium capsules.
      expect(tester.getSize(pillA).width, lessThanOrEqualTo(32));
      expect(tester.getSize(pillA).height, lessThanOrEqualTo(32));
      expect(tester.getSize(pillB).width, lessThanOrEqualTo(32));
      expect(
        tester.getRect(pillB).right,
        lessThanOrEqualTo(
          tester.getRect(find.byType(DynamicRoomStageBar)).right + 0.5,
        ),
      );
      final tooltipA = tester.widget<Tooltip>(
        find.descendant(of: pillA, matching: find.byType(Tooltip)),
      );
      final tooltipB = tester.widget<Tooltip>(
        find.descendant(of: pillB, matching: find.byType(Tooltip)),
      );
      expect(tooltipA.message, contains('Antigravity'));
      expect(tooltipB.message, contains('OpenCode'));

      // Compact mode displays `×2` only when a seat has count > 1.
      await tester.pumpWidget(
        wrapHeader(
          DynamicRoomStageProjection(
            activeTargets: [antigravity, opencode],
            parallelByAgent: const {
              'antigravity': (count: 2, waiting: 0),
              'opencode': (count: 1, waiting: 0),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.descendant(of: pillA, matching: find.text('×2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: pillB, matching: find.text('×1')),
        findsNothing,
      );

      // Verify English overview tooltip ('Prism Room') in floating-capsule header mode.
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.dark)
              .copyWith(platform: TargetPlatform.macOS),
          locale: const Locale('en'),
          supportedLocales: LicoStrings.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: FixtureLayoutPresentationScope(
                agents: const FixtureLayoutAgentsPresentation(),
                child: Scaffold(
                  body: SizedBox(
                    width: 708,
                    child: CanonicalGroupConversationHeader(
                      conversation: conversation,
                      rosterVisible: false,
                      onToggleRoster: () {},
                      onToggleOverview: () {},
                      onOpenBoard: () {},
                      stage: DynamicRoomStageProjection(
                        activeTargets: [antigravity, opencode],
                        parallelByAgent: const {
                          'antigravity': (count: 1, waiting: 0),
                          'opencode': (count: 1, waiting: 0),
                        },
                      ),
                      rosterTargets: [antigravity, opencode],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Prism Room'), findsOneWidget);
      expect(
        find.byKey(const Key('canonical-group-workcards-toggle')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Prism Room cards default to latest 3 bullet points, expand into scrollable selectable text, and collapse back via explicit collapse button',
    (tester) async {
      final port = _ControllableSeatRunsPort();
      addTearDown(port.dispose);
      final assistantTarget = TargetCandidate(
        target: 'antigravity',
        label: 'Antigravity',
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
      );
      final codexTarget = TargetCandidate(
        target: 'codex',
        label: 'Codex',
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
      );
      port.snapshot = const PrismRoomRunsSnapshot(
        conversationId: 'room-bullets',
        latestEventSeq: 1,
        latestProgressSeq: 1,
        activeCount: 2,
        runs: [
          PrismLiveRun(
            runId: 'seat-live:membership:antigravity',
            seatId: 'membership:antigravity',
            agentId: 'antigravity',
            posture: 'seat',
            state: 'running',
            createdAtUnixMs: 1000,
            commentaryLog: [
              '主理人步骤 1：收集房间上下文',
              '主理人步骤 2：拆分子任务',
              '主理人步骤 3：派发专员执行',
              '主理人步骤 4：校验中间结果',
              '主理人步骤 5：整理最终回复',
            ],
          ),
          PrismLiveRun(
            runId: 'run-bullets',
            agentId: 'codex',
            posture: 'workcard',
            state: 'running',
            createdAtUnixMs: 1100,
            commentaryLog: [
              '步骤 1：扫描仓库结构',
              '步骤 2：检查路由配置',
              '步骤 3：比对依赖版本',
              '步骤 4：执行静态分析',
              '步骤 5：运行核心回归测试',
              '步骤 6：汇总最终结论',
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismRoomRunsPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark)
                .copyWith(platform: TargetPlatform.macOS),
            locale: const Locale('zh'),
            supportedLocales: LicoStrings.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: Scaffold(
                  body: SizedBox(
                    width: 340,
                    height: 700,
                    child: PrismParallelOverviewPane(
                      conversationId: 'room-bullets',
                      targets: [assistantTarget, codexTarget],
                      assistantMembershipId: 'membership:antigravity',
                      assistantTarget: assistantTarget,
                      assistantDisplayName: 'Antigravity',
                      assistantActive: true,
                      assistantStatus: GroupAssistantStatusLight.working,
                      onClose: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('棱镜房间'), findsOneWidget);

      // Subagent workcard defaults to latest 3 bullet points (steps 4..6).
      final card = find.byKey(const ValueKey('prism-run-run-bullets'));
      expect(
        find.descendant(of: card, matching: find.text('步骤 1：扫描仓库结构')),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.text('步骤 2：检查路由配置')),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.text('步骤 3：比对依赖版本')),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.text('步骤 4：执行静态分析')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('步骤 5：运行核心回归测试')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('步骤 6：汇总最终结论')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('•')),
        findsNWidgets(3),
      );

      final expandBtn = find.byKey(
        const Key('prism-bullets-expand-run-bullets'),
      );
      expect(expandBtn, findsOneWidget);
      expect(
        find.descendant(of: expandBtn, matching: find.text('展开全部 6 条')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: expandBtn,
          matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
        ),
        findsOneWidget,
      );

      // Expand into scrollable + selectable bullet container with explicit collapse button.
      await tester.tap(expandBtn);
      await tester.pumpAndSettle();

      final expandedBox = find.byKey(
        const Key('prism-bullets-expanded-box-run-bullets'),
      );
      expect(expandedBox, findsOneWidget);
      // Expanded bullet list renders directly on the card surface (no nested box).
      expect(
        find.descendant(of: expandedBox, matching: find.byType(DecoratedBox)),
        findsNothing,
      );
      expect(
        find.descendant(of: expandedBox, matching: find.byType(SelectionArea)),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('prism-bullets-scroll-run-bullets')),
        findsOneWidget,
      );
      for (final step in [
        '步骤 1：扫描仓库结构',
        '步骤 2：检查路由配置',
        '步骤 3：比对依赖版本',
        '步骤 4：执行静态分析',
        '步骤 5：运行核心回归测试',
        '步骤 6：汇总最终结论',
      ]) {
        expect(
          find.descendant(of: expandedBox, matching: find.text(step)),
          findsOneWidget,
          reason: step,
        );
      }
      final collapseBtn = find.byKey(
        const Key('prism-bullets-collapse-run-bullets'),
      );
      expect(collapseBtn, findsOneWidget);
      expect(
        find.descendant(of: collapseBtn, matching: find.text('收起')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: collapseBtn,
          matching: find.byIcon(Icons.keyboard_arrow_up_rounded),
        ),
        findsOneWidget,
      );

      // Collapse back to latest 3 bullets.
      await tester.tap(collapseBtn);
      await tester.pumpAndSettle();

      expect(expandedBox, findsNothing);
      expect(
        find.descendant(of: card, matching: find.text('步骤 1：扫描仓库结构')),
        findsNothing,
      );
      expect(
        find.descendant(of: card, matching: find.text('步骤 6：汇总最终结论')),
        findsOneWidget,
      );
      expect(expandBtn, findsOneWidget);

      // Assistant headline banner also defaults to latest 3 bullets & expands/collapses.
      final banner = find.byKey(const Key('prism-assistant-headline-banner'));
      expect(
        find.descendant(of: banner, matching: find.text('主理人步骤 1：收集房间上下文')),
        findsNothing,
      );
      expect(
        find.descendant(of: banner, matching: find.text('主理人步骤 5：整理最终回复')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('prism-bullets-expand-assistant')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: banner, matching: find.text('主理人步骤 1：收集房间上下文')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('prism-bullets-collapse-assistant')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: banner, matching: find.text('主理人步骤 1：收集房间上下文')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'clicking a workcard jump affordance auto-opens Prism Room and scrolls to and highlights the matching run card',
    (tester) async {
      final port = _ControllableSeatRunsPort();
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
        TargetCandidate(
          target: 'codex',
          label: 'Codex',
          kind: 'cli',
          status: 'detected',
          configured: true,
          confidence: 1,
          binaryPath: '/fixture/codex',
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
          {
            'id': 'membership:codex',
            'status': 'active',
            'access': 'member',
            'principal': {
              'id': 'agent:codex',
              'kind': 'agent',
              'displayName': 'Codex',
              'agentId': 'codex',
            },
          },
        ],
      });

      final workcardEvent = ClientConversationEvent.fromJson({
        'id': 'ev-workcard-r7',
        'conversationId': 'lico-group-default',
        'sequence': 1,
        'authorMembershipId': 'membership:codex',
        'kind': 'message',
        'correlationId': 'summon-r7',
        'finalized': true,
        'createdAtUnixMs': 1300,
        'parts': [
          {
            'id': 'w1',
            'ordinal': 0,
            'kind': 'metadata',
            'content': jsonEncode(const {
              'kind': 'dynamic-room.specialist-turn',
              'agentId': 'codex',
              'membershipId': 'membership:codex',
              'displayName': 'Codex',
              'posture': 'workcard',
              'summonId': 'summon-r7',
              'runId': 'r7',
              'ok': true,
            }),
            'createdAtUnixMs': 1300,
          },
          {
            'id': 'w2',
            'ordinal': 1,
            'kind': 'text',
            'content': 'Final wave verification finished.',
            'createdAtUnixMs': 1300,
          },
        ],
      });

      port.snapshot = PrismRoomRunsSnapshot(
        conversationId: 'lico-group-default',
        latestEventSeq: 1,
        latestProgressSeq: 1,
        activeCount: 1,
        runs: [
          for (var i = 0; i < 8; i++)
            PrismLiveRun(
              runId: 'r$i',
              agentId: 'codex',
              posture: 'workcard',
              state: i == 7 ? 'completed' : 'running',
              createdAtUnixMs: 1000 + i * 100,
              latestCommentary: '专员任务 $i',
            ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismRoomRunsPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark)
                .copyWith(platform: TargetPlatform.macOS),
            locale: const Locale('zh'),
            supportedLocales: LicoStrings.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: FixtureLayoutPresentationScope(
                  agents: const FixtureLayoutAgentsPresentation.docked(),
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
                          canonicalEvents: [workcardEvent],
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
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final overview = find.byKey(const Key('prism-parallel-overview'));
      expect(overview, findsNothing);

      final jumpButton = find.byKey(
        const Key('dynamic-room-workcard-focus-r7'),
      );
      expect(jumpButton, findsOneWidget);
      await tester.tap(jumpButton);
      await tester.pump();
      await tester.pumpAndSettle();

      // Clicking jump auto-opens 棱镜房间 and scrolls r7 into the visible viewport.
      expect(overview, findsOneWidget);
      expect(
        find.descendant(of: overview, matching: find.text('棱镜房间')),
        findsOneWidget,
      );
      final targetCard = find.byKey(const ValueKey('prism-run-r7'));
      expect(targetCard, findsOneWidget);
      final overviewRect = tester.getRect(overview);
      final cardRect = tester.getRect(targetCard);
      expect(cardRect.top, greaterThanOrEqualTo(overviewRect.top));
      expect(cardRect.bottom, lessThanOrEqualTo(overviewRect.bottom + 1.0));
    },
  );

  testWidgets(
    'under sidePanel docked header, clicking an active agent ring opens Prism Room focused on that agent and header toggles work reliably',
    (tester) async {
      final port = _ControllableSeatRunsPort();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1040, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(port.dispose);

      final controller = ClientConversationController(native: port.native);
      addTearDown(controller.dispose);
      TargetCandidate candidate(String id, String label) => TargetCandidate(
        target: id,
        label: label,
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        binaryPath: '/fixture/$id',
        adapterStatus: 'implemented',
        adapterCapabilities: const {
          'conversationDriver': 'implemented',
          'conversationProtocol': 'fixture',
          'conversationReadiness': 'ready',
        },
      );
      final targets = [
        candidate('antigravity', 'Antigravity'),
        candidate('claude-code', 'Claude Code'),
        candidate('kimi-code', 'Kimi Code'),
        candidate('kilo-code', 'Kilo Code'),
        candidate('codex', 'Codex'),
        candidate('opencode', 'OpenCode'),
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
          {
            'id': 'membership:claude-code',
            'status': 'active',
            'access': 'member',
            'principal': {
              'id': 'agent:claude-code',
              'kind': 'agent',
              'displayName': 'Claude Code',
              'agentId': 'claude-code',
            },
          },
          {
            'id': 'membership:kimi-code',
            'status': 'active',
            'access': 'member',
            'principal': {
              'id': 'agent:kimi-code',
              'kind': 'agent',
              'displayName': 'Kimi Code',
              'agentId': 'kimi-code',
            },
          },
          {
            'id': 'membership:kilo-code',
            'status': 'active',
            'access': 'member',
            'principal': {
              'id': 'agent:kilo-code',
              'kind': 'agent',
              'displayName': 'Kilo Code',
              'agentId': 'kilo-code',
            },
          },
          {
            'id': 'membership:codex',
            'status': 'active',
            'access': 'member',
            'principal': {
              'id': 'agent:codex',
              'kind': 'agent',
              'displayName': 'Codex',
              'agentId': 'codex',
            },
          },
          {
            'id': 'membership:opencode',
            'status': 'active',
            'access': 'member',
            'principal': {
              'id': 'agent:opencode',
              'kind': 'agent',
              'displayName': 'OpenCode',
              'agentId': 'opencode',
            },
          },
        ],
      });

      port.snapshot = const PrismRoomRunsSnapshot(
        conversationId: 'lico-group-default',
        latestEventSeq: 1,
        latestProgressSeq: 1,
        activeCount: 6,
        runs: [
          PrismLiveRun(
            runId: 'seat-live:membership:antigravity',
            seatId: 'membership:antigravity',
            agentId: 'antigravity',
            posture: 'seat',
            state: 'running',
            createdAtUnixMs: 1000,
            latestCommentary: '协调多专员并行执行',
          ),
          PrismLiveRun(
            runId: 'run-claude',
            agentId: 'claude-code',
            posture: 'workcard',
            state: 'running',
            createdAtUnixMs: 1100,
            latestCommentary: '梳理交互边界与文案',
          ),
          PrismLiveRun(
            runId: 'run-kimi',
            agentId: 'kimi-code',
            posture: 'workcard',
            state: 'running',
            createdAtUnixMs: 1200,
            latestCommentary: '核查协议字段兼容性',
          ),
          PrismLiveRun(
            runId: 'run-kilo',
            agentId: 'kilo-code',
            posture: 'workcard',
            state: 'running',
            createdAtUnixMs: 1300,
            latestCommentary: '检查渲染性能基线',
          ),
          PrismLiveRun(
            runId: 'run-codex',
            agentId: 'codex',
            posture: 'workcard',
            state: 'waiting-approval',
            createdAtUnixMs: 1400,
            latestCommentary: '等待确认写入权限',
          ),
          PrismLiveRun(
            runId: 'run-opencode',
            agentId: 'opencode',
            posture: 'workcard',
            state: 'running',
            createdAtUnixMs: 1500,
            latestCommentary: '补齐端到端冒烟用例',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismRoomRunsPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark)
                .copyWith(platform: TargetPlatform.macOS),
            locale: const Locale('zh'),
            supportedLocales: LicoStrings.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: FixtureLayoutPresentationScope(
                  agents: const FixtureLayoutAgentsPresentation.docked(),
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
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final overview = find.byKey(const Key('prism-parallel-overview'));
      expect(overview, findsNothing);

      // All 6 compact rings fit cleanly in the docked header stage bar.
      final opencodeRing = find.byKey(
        const Key('dynamic-room-active-seat-opencode'),
      );
      expect(opencodeRing, findsOneWidget);
      expect(tester.getSize(opencodeRing).width, lessThanOrEqualTo(32));

      // Tapping OpenCode's ring opens 棱镜房间 and scrolls OpenCode's card into view.
      await tester.tap(opencodeRing);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(overview, findsOneWidget);
      final opencodeCard = find.byKey(const ValueKey('prism-run-run-opencode'));
      expect(opencodeCard, findsOneWidget);
      final overviewRect = tester.getRect(overview);
      final cardRect = tester.getRect(opencodeCard);
      expect(cardRect.top, greaterThanOrEqualTo(overviewRect.top));
      expect(cardRect.bottom, lessThanOrEqualTo(overviewRect.bottom + 1.0));

      // Header 棱镜房间 toggle closes and reopens it; parallel count text button is absent.
      expect(find.byKey(const Key('prism-parallel-count')), findsNothing);
      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await tester.pumpAndSettle();
      expect(overview, findsNothing);

      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await tester.pumpAndSettle();
      expect(overview, findsOneWidget);

      // Shared blackboard dialog uses LicoGlassDialog (no opaque M3 AlertDialog).
      await tester.tap(find.byKey(const Key('canonical-group-blackboard')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('room-blackboard')), findsOneWidget);
      expect(find.byType(LicoGlassDialog), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Prism Room filters retired agent runs and renders borderless status with single role chip',
    (tester) async {
      final port = _ControllableSeatRunsPort();
      addTearDown(port.dispose);
      final assistantTarget = TargetCandidate(
        target: 'antigravity',
        label: 'Antigravity',
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
      );
      final claudeTarget = TargetCandidate(
        target: 'claude-code',
        label: 'Claude Code',
        kind: 'cli',
        status: 'detected',
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
      );
      port.snapshot = const PrismRoomRunsSnapshot(
        conversationId: 'room-retired-filter',
        latestEventSeq: 1,
        latestProgressSeq: 1,
        activeCount: 2,
        runs: [
          PrismLiveRun(
            runId: 'run-retired-lico',
            agentId: 'lico-agent',
            posture: 'workcard',
            state: 'running',
            latestCommentary: 'should never appear',
          ),
          PrismLiveRun(
            runId: 'run-claude-1',
            agentId: 'claude-code',
            posture: 'workcard',
            state: 'running',
            model: 'claude-opus-4-6',
            reasoningEffort: 'medium',
            latestCommentary: '核查完成',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismRoomRunsPortProvider.overrideWithValue(port)],
          child: MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark)
                .copyWith(platform: TargetPlatform.macOS),
            locale: const Locale('zh'),
            supportedLocales: LicoStrings.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: Scaffold(
                  body: SizedBox(
                    width: 340,
                    height: 680,
                    child: PrismParallelOverviewPane(
                      conversationId: 'room-retired-filter',
                      targets: [assistantTarget, claudeTarget],
                      assistantMembershipId: 'membership:antigravity',
                      assistantTarget: assistantTarget,
                      assistantDisplayName: 'Antigravity',
                      assistantActive: true,
                      assistantStatus: GroupAssistantStatusLight.ready,
                      onClose: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Retired agent run is filtered out of 棱镜房间.
      expect(
        find.byKey(const ValueKey('prism-run-run-retired-lico')),
        findsNothing,
      );
      expect(find.text('should never appear'), findsNothing);

      // Active Claude card renders only 1 boxed role tag inside metadata row.
      final claudeCard = find.byKey(const ValueKey('prism-run-run-claude-1'));
      expect(claudeCard, findsOneWidget);
      final metaRow = find.byKey(const ValueKey('prism-capsules-run-claude-1'));
      expect(
        find.descendant(of: metaRow, matching: find.byType(DecoratedBox)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: metaRow, matching: find.text('受邀专员')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: metaRow, matching: find.text('Claude Opus 4.6')),
        findsOneWidget,
      );
    },
  );
}
