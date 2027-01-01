import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:presentation_contract/presentation_contract.dart';

import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/prism_live_run.dart';
import 'package:licoup/src/frontend/appearance/design_inspector.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/prism_approvals.dart';
import 'package:licoup/src/frontend/features/agents/ui/conversation/canonical_group_conversation_pane/prism_live_seat_activity.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_conversation_overlay_glass.dart';
import 'package:licoup/src/frontend/features/agents/ui/native_approval_card.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/lico_approval_card.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass.dart';
import 'package:licoup/src/frontend/shared/ui/lico_window_ground_scope.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/conversation/conversation_intent.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/presentation/conversation/prism_room_runs_providers.dart';
import 'package:licoup/src/presentation/presentation_semantics.dart';

import 'support/bundled_font_loader.dart';

final class _Room extends Fake implements PrismRoomRunsPort {
  final snapshot = PrismRoomRunsSnapshot.fromResponse('room', {
    'conversationId': 'room',
    'activeCount': 2,
    'runs': [
      {
        'runId': 'review',
        'agentId': 'codex',
        'state': 'waiting-approval',
        'pendingApprovals': [
          {
            'event': 'agent.approval.needed',
            'sessionId': 'fixture',
            'turnId': 'turn',
            'payload': {
              'agentId': 'codex',
              'approvalId': 'request',
              'adapterCallbackTokenRef': 'fixture',
              'displaySummary': '运行桌面测试',
              'requestedTools': ['run_command'],
              'risk': 'elevated',
            },
          },
        ],
      },
      {
        'runId': 'live',
        'seatId': 'live',
        'posture': 'seat',
        'agentId': 'kimi-code',
        'state': 'running',
        'latestCommentary': '正在核对组件的显示效果',
      },
    ],
  });
  @override
  bool get isLive => true;
  @override
  Future<PrismRoomRunsSnapshot> listRuns(String conversationId) async =>
      snapshot;
  @override
  Future<PrismRoomWaitResult> waitRoom(
    String conversationId, {
    int? sinceEventSeq,
    int? sinceProgressSeq,
    int timeoutMs = 2500,
  }) => Completer<PrismRoomWaitResult>().future;
}

final class _Sink extends Fake implements IntentSink<ConversationIntent> {}

final class _Ground extends Fake implements LicoWindowGroundSite {
  @override
  final glassRegions = LicoGlassRegionRegistry();
}

Widget _sample(String name, _Room room) {
  switch (name) {
    case 'native':
    case 'light':
    case 'ambient':
    case 'contrast':
    case 'busy':
      return NativeApprovalCards(
        approvals: [
          NativeApprovalRequestProjection(
            pendingOperationId: 'review',
            agentId: 'pi',
            resolving: name == 'busy',
            summary: '检查标题栏布局',
            requestedTools: const ['read'],
          ),
        ],
        intents: _Sink(),
      );
    case 'prism':
      return const PrismRoomApprovals(conversationId: 'room');
    case 'activity':
      return PrismRoomLiveActivity(
        conversation: ClientConversation.fromJson({
          'id': 'room',
          'group': true,
        }),
        canonical: CanonicalConversationProjection(
          conversationId: 'room',
          events: const [],
          hasEarlier: false,
          phase: PresentationPhase.ready,
        ),
        turns: PersistentTurnProjection(
          conversationId: 'room',
          memberships: const [],
        ),
        participantTargets: const [],
        assistantActive: false,
      );
    case 'embedded':
      return SizedBox(
        width: 300,
        child: PrismRunApprovals(
          conversationId: 'room',
          run: room.snapshot.runs.first,
        ),
      );
    case 'overlay':
      return const MessagingConversationOverlayGlass(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        child: SizedBox(
          width: 472,
          height: 60,
          child: Center(child: Text('普通会话浮层')),
        ),
      );
    default:
      throw ArgumentError(name);
  }
}

// Identical font bundle, scene geometry, animation phase and device scale
// for all three capture runs. No golden files are created or overwritten.
Future<void> _capture(WidgetTester tester, String name) async {
  const folder = String.fromEnvironment('PROMPT_CAPTURE');
  if (folder.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('capture')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final dir = await Directory(folder).create(recursive: true);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '${dir.path}/$name.png',
      ).writeAsBytes(data!.buffer.asUint8List());
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      await File(
        '${dir.path}/$name.rgba',
      ).writeAsBytes(pixels!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  setUpAll(loadBundledVisualFonts);
  for (final name in [
    'native',
    'prism',
    'activity',
    'light',
    'embedded',
    'ambient',
    'contrast',
    'busy',
    'overlay',
  ]) {
    testWidgets('prompt surface · $name', (tester) async {
      tester.view.physicalSize = const Size(1200, 600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final room = _Room();
      final ground = _Ground();
      addTearDown(ground.glassRegions.dispose);
      final light = name == 'light';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [prismRoomRunsPortProvider.overrideWithValue(room)],
          child: MaterialApp(
            locale: const Locale('zh', 'CN'),
            supportedLocales: LicoStrings.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildLicoTheme(
              presetId: 'default-system',
              platformBrightness: light ? Brightness.light : Brightness.dark,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    highContrast: name == 'contrast',
                    disableAnimations: true,
                  ),
                  child: Center(
                    child: RepaintBoundary(
                      key: const Key('capture'),
                      child: ColoredBox(
                        color: context.licoColors.background,
                        child: SizedBox(
                          width: 560,
                          height: 132,
                          child: Center(
                            child: LicoWindowGroundScope(
                              site: ground,
                              paintsGlassSmoke: false,
                              animatesAmbient: name == 'ambient',
                              child: _sample(name, room),
                            ),
                          ),
                        ),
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
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      final bare = light || name == 'embedded';
      expect(find.byType(LicoGlass), bare ? findsNothing : findsOneWidget);
      if (name != 'overlay' && name != 'activity') {
        expect(find.byType(LicoApprovalCard), findsOneWidget);
      }
      if (!bare) {
        final filter = tester.widget<BackdropFilter>(
          find.byType(BackdropFilter),
        );
        expect(filter.enabled, !['ambient', 'contrast'].contains(name));
      }
      expect(tester.takeException(), isNull);
      final root = tester.binding.rootElement!;
      final linked =
          inspectDesign(root, 'promptBase.smoke')['surfaces'] as List;
      final ambient =
          inspectDesign(root, 'promptBase.ambientSmoke')['surfaces'] as List;
      const reacts = {'native', 'prism', 'activity', 'busy', 'contrast'};
      expect(linked, hasLength(reacts.contains(name) ? 1 : 0));
      expect(ambient, hasLength(name == 'ambient' ? 1 : 0));
      if (linked.isNotEmpty) {
        expect(
          linked.single['binding'],
          name == 'contrast' ? 'promptContrast.fill' : 'promptGlass.fill',
        );
        expect(linked.single['effectiveBlur'], name == 'contrast' ? 0 : 12);
      }
      if (name == 'ambient') expect(ambient.single['effectiveBlur'], 0);
      await _capture(tester, name);
      expect(tester.takeException(), isNull);
    });
  }
}
