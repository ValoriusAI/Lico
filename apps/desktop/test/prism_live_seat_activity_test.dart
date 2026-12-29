import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/application/features/conversations/client_conversation_controller.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/conversation_native_port.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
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
  @override
  Future<Map<String, dynamic>> executeClientConversation(
    ClientConversationCommand command,
  ) async => const {'ok': true, 'result': <String, dynamic>{}};
}

final class _ControllableSeatRunsPort
    implements PrismRoomRunsPort, PrismRoomWakeSource {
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
  }) async => false;

  @override
  Future<String> resolveApproval(
    PrismApprovalRequest request, {
    required bool allow,
  }) async => '';

  @override
  Future<void> notifyDurableEventAdvanced(String conversationId) async {}

  Future<void> dispose() => _wakeController.close();
}

void main() {
  testWidgets(
    'Prism room echoes live Assistant seat working behavior across banner, header, stage bar, and capsule, then clears when idle',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1040, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final port = _ControllableSeatRunsPort();
      addTearDown(port.dispose);

      final controller = ClientConversationController(
        native: _FakeNativePort(),
      );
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

      Widget buildApp({List<ClientConversationEvent> events = const []}) {
        return ProviderScope(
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
                          canonicalEvents: events,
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

      // 1. Quiet idle baseline: no live banner, no active stage pill, ready status.
      await tester.pumpWidget(buildApp());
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
