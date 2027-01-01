import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  testWidgets(
    'Prism room renders rolling subtitles, 3rd-column overview, unified capsules, humanized progress, and tucks handoff prompts into subagent card',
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

      // 2. Bottom active seat card renders rolling subtitles (prior + current)
      //    and supports on-demand step trail expansion.
      expect(find.text('读取历史会话上下文'), findsOneWidget);
      expect(find.textContaining('派发 Prism 并行专员'), findsWidgets);
      expect(find.text('2 步'), findsOneWidget);

      // 3. Opening Prism Parallel Overview renders it as a non-overlapping 3rd
      //    column, hides zero-count phases & empty usage, groups capsules above
      //    humanized summary (never raw `agent.turn.processing`), and discloses
      //    the delegated prompt on demand.
      await tester.tap(find.byKey(const Key('prism-overview-toggle')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final mainPaneRect = tester.getRect(
        find.byKey(const Key('canonical-group-conversation-pane')),
      );
      final overviewFinder = find.byKey(const Key('prism-parallel-overview'));
      final overviewRect = tester.getRect(overviewFinder);
      expect(overviewRect.left, greaterThanOrEqualTo(mainPaneRect.right - 1.0));

      expect(find.text('运行中 2'), findsOneWidget);
      expect(find.text('排队 / 等待依赖 0'), findsNothing);
      expect(find.text('校验 / 审校 0'), findsNothing);
      expect(find.text('待批 0'), findsNothing);
      expect(find.text('已完成 0'), findsNothing);
      expect(find.byKey(const Key('prism-loaded-usage')), findsNothing);
      expect(find.text('agent.turn.processing'), findsNothing);

      final codexCard = find.byKey(const ValueKey('prism-run-summon-codex-1'));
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
}
