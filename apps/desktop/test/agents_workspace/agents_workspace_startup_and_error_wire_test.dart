import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:presentation_contract/presentation_contract.dart';

import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_message_view.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_workspace.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/layout/layout_agents_strategy.dart';
import 'package:licoup/src/frontend/shared/ui/lico_loading_indicator.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/presentation/agents/agents_binding.dart';
import 'package:licoup/src/presentation/agents/agents_effect.dart';
import 'package:licoup/src/presentation/agents/agents_intent.dart';
import 'package:licoup/src/presentation/agents/agents_projection.dart';
import 'package:licoup/src/presentation/conversation/conversation_binding.dart';
import 'package:licoup/src/presentation/conversation/conversation_effect.dart';
import 'package:licoup/src/presentation/conversation/conversation_intent.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/presentation/presentation_semantics.dart';

import '../layout/fixtures/layout_destination_presentation_fixture.dart';

void main() {
  testWidgets(
    'Dashboard layout hydrates quietly and auto-selects Prism without flashing empty placeholder',
    (tester) async {
      final canonicalSource =
          _MutableProjection<CanonicalConversationProjection>(
            CanonicalConversationProjection(
              conversationId: '',
              events: const [],
              hasEarlier: false,
              phase: PresentationPhase.loading,
            ),
          );
      addTearDown(canonicalSource.close);
      final rootSource = _MutableProjection<ConversationProjection>(
        const ConversationProjection(
          authority: ConversationAuthority.nativeCatalog,
          conversationId: '',
          membershipId: '',
        ),
      );
      addTearDown(rootSource.close);
      final intents = _RecordingIntentSink<ConversationIntent>();
      final workspace = _buildWorkspace(
        agents: AgentsProjection(
          targets: const [],
          targetDetails: const [],
          selectedAgentId: '',
          workingDirectoryLabel: '',
          phase: PresentationPhase.ready,
        ),
        rootSource: rootSource,
        canonicalSource: canonicalSource,
        native: NativeConversationCatalogProjection(
          sessions: const [],
          hasMore: false,
          phase: PresentationPhase.ready,
        ),
        turns: PersistentTurnProjection(
          conversationId: '',
          memberships: const [],
        ),
        composer: ComposerProjection(
          conversationId: '',
          draft: '',
          inputEnabled: true,
          sendLabel: '发送',
        ),
        intents: intents,
      );

      // No LayoutAgentsDirectiveScope installed (Dashboard default on macOS).
      await tester.pumpWidget(_host(workspace));
      await tester.pump();

      // While canonical catalog is loading: quiet loading indicator, never the
      // empty conversation guide.
      final detailPane = find.byKey(const Key('agents-workspace-detail-pane'));
      expect(
        find.descendant(
          of: detailPane,
          matching: find.byKey(
            const Key('agents-workspace-hydrating-indicator'),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('agents-workspace-hydrating-indicator')),
          matching: find.byType(LicoLoadingIndicator),
        ),
        findsOneWidget,
      );
      expect(find.text('选择一个对话，或开始一个新对话'), findsNothing);
      expect(
        find.descendant(of: detailPane, matching: find.text('添加目标')),
        findsNothing,
      );

      // Catalog finishes with Prism room present, still no selection yet:
      // Dashboard auto-dispatches SelectCanonicalConversation(Prism) and keeps
      // showing the quiet hydrating indicator (never flashing empty copy).
      canonicalSource.publish(
        CanonicalConversationProjection(
          conversationId: '',
          events: const [],
          groupConversations: const [
            ClientConversationSummary(
              id: ClientConversation.defaultLocalAgentGroupId,
              title: 'Prism',
              archived: false,
              pinned: true,
              group: true,
              revision: 1,
              updatedAtUnixMs: 1735785600000,
              membershipCount: 2,
              eventCount: 0,
              hasLocalOwner: true,
            ),
          ],
          hasEarlier: false,
          phase: PresentationPhase.ready,
        ),
      );
      await tester.pump();
      await tester.pump();

      final selectPrism = intents.values
          .whereType<SelectCanonicalConversation>()
          .toList();
      expect(selectPrism, hasLength(1));
      expect(
        selectPrism.single.conversationId,
        ClientConversation.defaultLocalAgentGroupId,
      );
      expect(
        find.byKey(const Key('agents-workspace-hydrating-indicator')),
        findsOneWidget,
      );
      expect(find.text('选择一个对话，或开始一个新对话'), findsNothing);
    },
  );

  testWidgets(
    'genuinely empty ready workspace with zero rooms preserves fallback guide',
    (tester) async {
      final canonicalSource =
          _MutableProjection<CanonicalConversationProjection>(
            CanonicalConversationProjection(
              conversationId: '',
              events: const [],
              groupConversations: const [],
              hasEarlier: false,
              phase: PresentationPhase.ready,
            ),
          );
      addTearDown(canonicalSource.close);
      final rootSource = _MutableProjection<ConversationProjection>(
        const ConversationProjection(
          authority: ConversationAuthority.nativeCatalog,
          conversationId: '',
          membershipId: '',
        ),
      );
      addTearDown(rootSource.close);
      final intents = _RecordingIntentSink<ConversationIntent>();

      await tester.pumpWidget(
        _host(
          _buildWorkspace(
            agents: AgentsProjection(
              targets: const [],
              targetDetails: const [],
              selectedAgentId: '',
              workingDirectoryLabel: '',
              phase: PresentationPhase.ready,
            ),
            rootSource: rootSource,
            canonicalSource: canonicalSource,
            native: NativeConversationCatalogProjection(
              sessions: const [],
              hasMore: false,
              phase: PresentationPhase.ready,
            ),
            turns: PersistentTurnProjection(
              conversationId: '',
              memberships: const [],
            ),
            composer: ComposerProjection(
              conversationId: '',
              draft: '',
              inputEnabled: true,
              sendLabel: '发送',
            ),
            intents: intents,
          ),
        ),
      );
      await tester.pump();

      final detailPane = find.byKey(const Key('agents-workspace-detail-pane'));
      expect(
        find.byKey(const Key('agents-workspace-hydrating-indicator')),
        findsNothing,
      );
      expect(find.text('选择一个智能体查看历史并对话'), findsOneWidget);
      expect(
        find.descendant(of: detailPane, matching: find.text('添加目标')),
        findsOneWidget,
      );
      expect(intents.values.whereType<SelectCanonicalConversation>(), isEmpty);
    },
  );

  for (final noticeCode in const [
    'client_update_check_failed',
    'native_history_message_page_overlap',
  ]) {
    testWidgets(
      'opening a 1:1 agent conversation never renders native.notice ($noticeCode) as a send failure banner',
      (tester) async {
        final target = TargetCandidate(
          target: 'factory',
          label: 'Factory',
          kind: 'cli',
          status: TargetCandidateStatus.detected,
          configured: true,
          confidence: 1,
          binaryPath: '/usr/local/bin/factory',
          adapterStatus: 'implemented',
        );
        final session = AgentConversationSession(
          id: 'session-1',
          agentId: 'factory',
          title: 'Factory session',
          createdAt: '2026-07-23T00:00:00Z',
          updatedAt: '2026-07-23T00:00:00Z',
          messages: const [
            AgentConversationMessage(
              id: 'm-1',
              role: 'assistant',
              text: 'Ready to inspect.',
              createdAt: '2026-07-23T00:00:00Z',
            ),
          ],
        );
        final canonicalSource =
            _MutableProjection<CanonicalConversationProjection>(
              CanonicalConversationProjection(
                conversationId: '',
                events: const [],
                hasEarlier: false,
                phase: PresentationPhase.ready,
              ),
            );
        addTearDown(canonicalSource.close);
        final rootSource = _MutableProjection<ConversationProjection>(
          const ConversationProjection(
            authority: ConversationAuthority.nativeCatalog,
            conversationId: 'session-1',
            membershipId: '',
          ),
        );
        addTearDown(rootSource.close);

        await tester.pumpWidget(
          _host(
            _buildWorkspace(
              agents: AgentsProjection(
                targets: const [
                  AgentTargetProjection(
                    id: 'factory',
                    displayName: 'Factory',
                    available: true,
                    pinned: false,
                    capabilityLabel: 'ready',
                  ),
                ],
                targetDetails: [target],
                selectedAgentId: 'factory',
                workingDirectoryLabel: '',
                phase: PresentationPhase.ready,
              ),
              rootSource: rootSource,
              canonicalSource: canonicalSource,
              native: NativeConversationCatalogProjection(
                sessions: const [
                  NativeConversationSessionProjection(
                    id: 'session-1',
                    title: 'Factory session',
                    updatedLabel: 'now',
                    selected: true,
                  ),
                ],
                nativeSessions: [session],
                hasMore: false,
                phase: PresentationPhase.ready,
                notice: PresentationNotice(
                  id: 'native-catalog',
                  title: 'Catalog',
                  message: noticeCode,
                  severity: PresentationNoticeSeverity.error,
                  reasonCode: noticeCode,
                ),
              ),
              turns: PersistentTurnProjection(
                conversationId: 'session-1',
                memberships: const [],
              ),
              composer: ComposerProjection(
                conversationId: 'session-1',
                draft: '',
                inputEnabled: true,
                sendLabel: '发送',
              ),
              intents: _RecordingIntentSink<ConversationIntent>(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('conversation-send-failed')), findsNothing);
        expect(find.textContaining('发送失败'), findsNothing);
        expect(find.textContaining(noticeCode), findsNothing);
      },
    );
  }

  testWidgets(
    'genuine turn failure still surfaces send failure banner while provisional runtime gate during scan resolves quietly',
    (tester) async {
      final target = TargetCandidate(
        target: 'factory',
        label: 'Factory',
        kind: 'cli',
        status: TargetCandidateStatus.detected,
        configured: false,
        confidence: 1,
        location: 'vm',
        adapterStatus: 'implemented',
      );
      final canonicalSource =
          _MutableProjection<CanonicalConversationProjection>(
            CanonicalConversationProjection(
              conversationId: '',
              events: const [],
              hasEarlier: false,
              phase: PresentationPhase.ready,
            ),
          );
      addTearDown(canonicalSource.close);
      final rootSource = _MutableProjection<ConversationProjection>(
        const ConversationProjection(
          authority: ConversationAuthority.nativeCatalog,
          conversationId: '',
          membershipId: '',
        ),
      );
      addTearDown(rootSource.close);

      // 1) Provisional gate (virtual_machine_connection_invalid) while scanning
      // renders resolving indicator, never unavailable error row.
      await tester.pumpWidget(
        _host(
          _buildWorkspace(
            agents: AgentsProjection(
              targets: const [
                AgentTargetProjection(
                  id: 'factory',
                  displayName: 'Factory',
                  available: true,
                  pinned: false,
                  capabilityLabel: 'virtual_machine_connection_invalid',
                ),
              ],
              targetDetails: [target],
              selectedAgentId: 'factory',
              workingDirectoryLabel: '',
              phase: PresentationPhase.loading,
              scanning: true,
            ),
            rootSource: rootSource,
            canonicalSource: canonicalSource,
            native: NativeConversationCatalogProjection(
              sessions: const [],
              hasMore: false,
              phase: PresentationPhase.loading,
            ),
            turns: PersistentTurnProjection(
              conversationId: '',
              memberships: const [],
            ),
            composer: ComposerProjection(
              conversationId: '',
              draft: '',
              inputEnabled: false,
              sendLabel: '发送',
            ),
            intents: _RecordingIntentSink<ConversationIntent>(),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const Key('conversation-send-resolving')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('conversation-send-unavailable')),
        findsNothing,
      );

      // 2) Genuine turn.failureReasonCode when composer is enabled DOES render
      // conversation-send-failed.
      final readyTarget = TargetCandidate(
        target: 'factory',
        label: 'Factory',
        kind: 'cli',
        status: TargetCandidateStatus.detected,
        configured: true,
        confidence: 1,
        binaryPath: '/usr/local/bin/factory',
        adapterStatus: 'implemented',
      );
      await tester.pumpWidget(
        _host(
          _buildWorkspace(
            agents: AgentsProjection(
              targets: const [
                AgentTargetProjection(
                  id: 'factory',
                  displayName: 'Factory',
                  available: true,
                  pinned: false,
                  capabilityLabel: 'ready',
                ),
              ],
              targetDetails: [readyTarget],
              selectedAgentId: 'factory',
              workingDirectoryLabel: '',
              phase: PresentationPhase.ready,
            ),
            rootSource: rootSource,
            canonicalSource: canonicalSource,
            native: NativeConversationCatalogProjection(
              sessions: const [],
              hasMore: false,
              phase: PresentationPhase.ready,
            ),
            turns: PersistentTurnProjection(
              conversationId: 'session-1',
              memberships: [
                MembershipTurnProjection(
                  membershipId: 'factory',
                  agentLabel: 'Factory',
                  phase: PersistentTurnPhase.failed,
                  inputEnabled: true,
                  liveParts: const [],
                  messages: const [],
                  failureReasonCode: 'native_agent_transport_failed',
                ),
              ],
            ),
            composer: ComposerProjection(
              conversationId: 'session-1',
              draft: '',
              inputEnabled: true,
              sendLabel: '发送',
            ),
            intents: _RecordingIntentSink<ConversationIntent>(),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('conversation-send-failed')), findsOneWidget);
      expect(
        find.textContaining('native_agent_transport_failed'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'message list suppresses stale messagePageError while loading or messagePageLoading is true',
    (tester) async {
      final session = AgentConversationSession(
        id: 's-1',
        agentId: 'antigravity',
        title: 'Antigravity',
        createdAt: '2026-07-23T00:00:00Z',
        updatedAt: '2026-07-23T00:00:00Z',
        messages: const [
          AgentConversationMessage(
            id: 'm-1',
            role: 'assistant',
            text: 'Latest live response.',
            createdAt: '2026-07-23T00:00:00Z',
          ),
        ],
      );
      final target = TargetCandidate(
        target: 'antigravity',
        label: 'Antigravity',
        kind: 'cli',
        status: TargetCandidateStatus.detected,
        configured: true,
        confidence: 1,
        adapterStatus: 'implemented',
      );

      for (final style in AgentsMessageStyle.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark),
            home: Scaffold(
              body: AgentConversationMessageList(
                loading: true,
                messagePageLoading: false,
                messagePageError: 'native_history_message_page_overlap',
                session: session,
                target: target,
                messageStyle: style,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          find.textContaining('native_history_message_page_overlap'),
          findsNothing,
        );
        expect(
          find.byKey(const Key('conversation-message-page-retry')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('messaging-message-page-retry')),
          findsNothing,
        );
      }
    },
  );
}

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  supportedLocales: LicoStrings.supportedLocales,
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  theme: buildLicoTheme(platformBrightness: Brightness.dark)
      .copyWith(platform: TargetPlatform.macOS),
  home: Scaffold(
    body: FixtureLayoutPresentationScope(
      child: SizedBox(width: 1100, height: 740, child: child),
    ),
  ),
);

Widget _buildWorkspace({
  required AgentsProjection agents,
  required _MutableProjection<ConversationProjection> rootSource,
  required _MutableProjection<CanonicalConversationProjection> canonicalSource,
  required NativeConversationCatalogProjection native,
  required PersistentTurnProjection turns,
  required ComposerProjection composer,
  required _RecordingIntentSink<ConversationIntent> intents,
}) {
  return AgentConversationWorkspace(
    agents: AgentsBinding(
      projection: _FixedProjection(agents),
      intents: _RecordingIntentSink<AgentsIntent>(),
      effects: const _EmptyEffects<AgentsEffect>(),
    ),
    conversation: ConversationBinding(
      projection: rootSource,
      nativeCatalog: _FixedProjection(native),
      canonicalEvents: canonicalSource,
      persistentTurns: _FixedProjection(turns),
      composer: _FixedProjection(composer),
      attachments: _FixedProjection(
        ConversationAttachmentsProjection(
          conversationId: composer.conversationId,
          attachments: const [],
          acceptsImages: false,
        ),
      ),
      tabActivity: _FixedProjection(
        ConversationTabActivityProjection(
          conversationId: composer.conversationId,
          active: composer.conversationId.isNotEmpty,
          unreadCount: 0,
          requiresAttention: false,
        ),
      ),
      notifications: _FixedProjection(
        ConversationNotificationsProjection(notices: const []),
      ),
      archive: _FixedProjection(
        ConversationArchiveProjection(
          conversations: const [],
          phase: PresentationPhase.ready,
        ),
      ),
      intents: intents,
      effects: const _EmptyEffects<ConversationEffect>(),
    ),
    onAddTarget: () {},
  );
}

final class _FixedProjection<T> implements ProjectionSource<T> {
  const _FixedProjection(this.current);

  @override
  final T current;

  @override
  Stream<ProjectionUpdate<T>> get changes => const Stream.empty();
}

final class _MutableProjection<T> implements ProjectionSource<T> {
  _MutableProjection(this._current);

  T _current;
  final StreamController<ProjectionUpdate<T>> _controller =
      StreamController<ProjectionUpdate<T>>.broadcast();

  @override
  T get current => _current;

  @override
  Stream<ProjectionUpdate<T>> get changes => _controller.stream;

  void publish(T next) {
    _current = next;
    _controller.add(ProjectionUpdate<T>(next));
  }

  Future<void> close() => _controller.close();
}

final class _RecordingIntentSink<T> implements IntentSink<T> {
  final List<T> values = <T>[];

  @override
  void send(T intent) => values.add(intent);
}

final class _EmptyEffects<T> implements EffectSource<T> {
  const _EmptyEffects();

  @override
  Stream<T> get effects => const Stream.empty();
}
