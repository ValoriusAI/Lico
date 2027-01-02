import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/contracts/presentation/work_control_models.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_composer.dart';
import 'package:licoup/src/presentation/conversation/conversation_intent.dart';
import 'package:licoup/src/presentation/conversation/conversation_projection.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_runtime_settings.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_conversation_overlay_glass.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/messaging_desktop_tokens.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

void main() {
  testWidgets(
    'floating toolbar fits below real text layout at larger text scales',
    (tester) async {
      for (final scale in [1.0, 1.5]) {
        await tester.pumpWidget(
          _ComposerTestApp(
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: SizedBox(
                width: 360,
                child: RuntimeMessageComposer(
                  targetLabel: 'Fixture Agent',
                  initialDraft: '',
                  busy: false,
                  enabled: true,
                  modelOptions: const [],
                  selectedModel: '',
                  reasoningEffortOptions: const [],
                  selectedReasoningEffort: '',
                  onModelChanged: (_) {},
                  onReasoningEffortChanged: (_) {},
                  onDraftChanged: (_) {},
                  onSend: (_) async => true,
                  floatingMatteCapsule: true,
                  onAttach: () {},
                  fieldTrailing: const SizedBox.square(
                    dimension: 32,
                    child: Icon(Icons.auto_awesome_outlined),
                  ),
                ),
              ),
            ),
          ),
        );
        for (final text in ['', 'first\nsecond\nthird\nfourth']) {
          await tester.enterText(find.byType(TextField), text);
          await tester.pumpAndSettle();
          final field = tester.getRect(
            find.byKey(const Key('agent-conversation-composer-field')),
          );
          final toolbar = tester.getRect(
            find.byKey(const Key('agent-conversation-composer-toolbar')),
          );
          final input = tester.getRect(find.byType(TextField));
          expect(input.bottom, lessThan(toolbar.top));
          expect(toolbar.bottom, closeTo(field.bottom - 12, 0.5));
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets('image paste consumes the native text paste action', (
    tester,
  ) async {
    var imagePasteCount = 0;
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
          onPasteImage: () async {
            imagePasteCount += 1;
            return true;
          },
        ),
      ),
    );

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    expect(imagePasteCount, 1);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    expect(
      find.byKey(const Key('agent-conversation-composer-input')),
      findsOneWidget,
    );
  });

  testWidgets('non-image paste delegates to Flutter text paste', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': 'pasted text'};
      }
      if (call.method == 'Clipboard.hasStrings') {
        return <String, dynamic>{'value': true};
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
          onPasteImage: () async => false,
        ),
      ),
    );

    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.pump();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'pasted text',
    );
  });

  testWidgets('composer owns draft lifecycle and emits trimmed submissions', (
    tester,
  ) async {
    final drafts = <String>[];
    final submissions = <String>[];

    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: drafts.add,
          onSend: (text) async {
            submissions.add(text);
            return true;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '  fixture request  ');
    await tester.pump();
    // The draft-store echo is trailing-debounced; let the flush land.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('agent-conversation-composer-send')));
    await tester.pump();

    expect(drafts, contains('  fixture request  '));
    expect(submissions, ['fixture request']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      '',
    );
  });

  testWidgets('disabled composer closes input and submit ports', (
    tester,
  ) async {
    final submissions = <String>[];
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: 'queued fixture',
          busy: false,
          enabled: false,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (text) async {
            submissions.add(text);
            return true;
          },
        ),
      ),
    );

    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    await tester.tap(find.byKey(const Key('agent-conversation-composer-send')));
    await tester.pump();
    expect(submissions, isEmpty);
  });

  testWidgets('attachments open the empty-text submission port', (
    tester,
  ) async {
    final submissions = <String>[];
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          hasAttachments: true,
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (text) async {
            submissions.add(text);
            return true;
          },
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('agent-conversation-composer-send')));
    await tester.pump();
    expect(submissions, ['']);
  });

  testWidgets('busy composer keeps the follow-up queue submission port open', (
    tester,
  ) async {
    final submissions = <String>[];
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: 'queued follow-up',
          busy: true,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (text) async {
            submissions.add(text);
            return true;
          },
        ),
      ),
    );

    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    // The running pulse lives on the header divider, never on the composer.
    expect(
      find.byKey(const Key('agent-conversation-composer-running-edge')),
      findsNothing,
    );
    expect(find.byKey(const Key('lico-top-edge-pulse-paint')), findsNothing);
    expect(find.byKey(const Key('lico-perimeter-pulse-paint')), findsNothing);
    await tester.tap(find.byKey(const Key('agent-conversation-composer-send')));
    await tester.pump();
    expect(submissions, ['queued follow-up']);
  });

  testWidgets('idle composer shows no running pulse on the top edge', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
        ),
      ),
    );

    expect(find.byKey(const Key('lico-top-edge-pulse-paint')), findsNothing);
    expect(find.byKey(const Key('lico-perimeter-pulse-paint')), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion composer renders no execution edge line', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ComposerTestApp(
        reducedMotion: true,
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: true,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
        ),
      ),
    );

    expect(find.byKey(const Key('lico-top-edge-pulse-paint')), findsNothing);
    expect(find.byKey(const Key('lico-perimeter-pulse-paint')), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('composer restores a submission rejected before execution', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: 'retry this request',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => false,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('agent-conversation-composer-send')));
    await tester.pump();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'retry this request',
    );
  });

  testWidgets('slash-new command with a handler runs it and never sends', (
    tester,
  ) async {
    var handlerCount = 0;
    var sendCount = 0;
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (text) async {
            sendCount += 1;
            return true;
          },
          onSlashNewConversation: () => handlerCount += 1,
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '/new');
    await tester.pump();
    await tester.tap(find.byKey(const Key('agent-conversation-composer-send')));
    await tester.pump();

    expect(handlerCount, 1);
    expect(sendCount, 0);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      '',
    );
  });

  testWidgets('slash-new command intercepts the keyboard submit too', (
    tester,
  ) async {
    var handlerCount = 0;
    var sendCount = 0;
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (text) async {
            sendCount += 1;
            return true;
          },
          onSlashNewConversation: () => handlerCount += 1,
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '/new');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();

    expect(handlerCount, 1);
    expect(sendCount, 0);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      '',
    );
  });

  testWidgets('slash-new with a trailing argument posts verbatim', (
    tester,
  ) async {
    var handlerCount = 0;
    final submissions = <String>[];
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (text) async {
            submissions.add(text);
            return true;
          },
          onSlashNewConversation: () => handlerCount += 1,
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '/new continue');
    await tester.pump();
    await tester.tap(find.byKey(const Key('agent-conversation-composer-send')));
    await tester.pump();

    expect(handlerCount, 0);
    expect(submissions, ['/new continue']);
  });

  testWidgets('slash-new uppercase variant posts verbatim', (tester) async {
    var handlerCount = 0;
    final submissions = <String>[];
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (text) async {
            submissions.add(text);
            return true;
          },
          onSlashNewConversation: () => handlerCount += 1,
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '/NEW');
    await tester.pump();
    await tester.tap(find.byKey(const Key('agent-conversation-composer-send')));
    await tester.pump();

    expect(handlerCount, 0);
    expect(submissions, ['/NEW']);
  });

  testWidgets('slash-new without a handler posts verbatim', (tester) async {
    final submissions = <String>[];
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (text) async {
            submissions.add(text);
            return true;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '/new');
    await tester.pump();
    await tester.tap(find.byKey(const Key('agent-conversation-composer-send')));
    await tester.pump();

    expect(submissions, ['/new']);
  });

  testWidgets(
    'disabled composer holding the slash-new command ignores submit',
    (tester) async {
      var handlerCount = 0;
      var sendCount = 0;
      await tester.pumpWidget(
        _ComposerTestApp(
          child: RuntimeMessageComposer(
            targetLabel: 'Fixture Agent',
            initialDraft: '/new',
            busy: false,
            enabled: false,
            modelOptions: const [],
            selectedModel: '',
            reasoningEffortOptions: const [],
            selectedReasoningEffort: '',
            onModelChanged: (_) {},
            onReasoningEffortChanged: (_) {},
            onDraftChanged: (_) {},
            onSend: (text) async {
              sendCount += 1;
              return true;
            },
            onSlashNewConversation: () => handlerCount += 1,
          ),
        ),
      );

      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-send')),
      );
      await tester.pump();

      expect(handlerCount, 0);
      expect(sendCount, 0);
    },
  );

  testWidgets('composer embeds the runtime settings bar by default', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const ['fixture-model'],
          selectedModel: 'fixture-model',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
        ),
      ),
    );

    expect(find.byType(ConversationRuntimeSettingsBar), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('showRuntimeSettings false hides the runtime settings bar', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const ['fixture-model'],
          selectedModel: 'fixture-model',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
          showRuntimeSettings: false,
        ),
      ),
    );

    expect(find.byType(ConversationRuntimeSettingsBar), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('floating composer keeps attachments in its bottom toolbar', (
    tester,
  ) async {
    var attachTapped = false;
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
          floatingMatteCapsule: true,
          onAttach: () => attachTapped = true,
        ),
      ),
    );

    expect(
      find.byKey(const Key('agent-conversation-composer-attach')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const Key('agent-conversation-composer-attach')),
    );
    await tester.pump();
    expect(attachTapped, isTrue);
  });

  testWidgets('non-floating composer hides external attach capsule', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
          onAttach: () {},
        ),
      ),
    );

    expect(
      find.byKey(const Key('agent-conversation-composer-attach')),
      findsNothing,
    );
  });

  for (final cached in [false, true]) {
    testWidgets(
      'open inline effort menu follows a gated scan (cached: $cached)',
      (tester) async {
        final scan = Completer<TargetCandidate>();
        final target = _target('codex', 'Codex');
        String? selected;
        await tester.pumpWidget(
          _ComposerTestApp(
            child: FutureBuilder<TargetCandidate>(
              future: scan.future,
              initialData: target.withModelCatalog({
                'models': [
                  {
                    'name': 'selected',
                    'reasoningEfforts': [if (cached) 'stale'],
                  },
                ],
              }),
              builder: (context, snapshot) => RuntimeMessageComposer(
                targetLabel: 'Room',
                initialDraft: '',
                busy: false,
                enabled: true,
                modelOptions: const [],
                selectedModel: '',
                reasoningEffortOptions: const [],
                selectedReasoningEffort: '',
                onModelChanged: _noopModel,
                onReasoningEffortChanged: _noopModel,
                onDraftChanged: (_) {},
                onSend: _sendTrue,
                mentionTargets: [snapshot.requireData],
                onMentionSelected: (_, mention) =>
                    selected = mention.reasoningEffort,
                refreshingMentions: scan.isCompleted
                    ? const {}
                    : const {'codex'},
              ),
            ),
          ),
        );
        await tester.enterText(find.byType(TextField), '@co');
        await tester.pump();
        Future<void> tap(String key) async {
          await tester.tap(find.byKey(Key(key)));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
        }

        await tap('room-mention-model-codex');
        await tap('room-mention-choice-model-codex-selected');
        await tap('room-mention-effort-codex');
        final popup = find.byType(CheckedPopupMenuItem<String>).first;
        final original = tester.element(popup);
        expect(find.text('stale'), cached ? findsOneWidget : findsNothing);
        expect(find.text('high'), findsNothing);
        scan.complete(
          target.withModelCatalog(const {
            'models': [
              {
                'name': 'selected',
                'reasoningEfforts': ['high'],
              },
              {
                'name': 'another',
                'reasoningEfforts': ['off'],
              },
            ],
          }),
        );
        await tester.pumpAndSettle();
        expect(tester.element(popup), same(original));
        expect(find.text('high'), findsOneWidget);
        expect(find.text('off'), findsNothing);
        expect(find.text('stale'), findsNothing);
        await tap('room-mention-choice-codex-high');
        await tap('agent-conversation-mention-codex');
        expect(selected, 'high');
      },
    );

    testWidgets(
      'open inline model menu follows a gated scan (cached: $cached)',
      (tester) async {
        final scan = Completer<TargetCandidate>();
        final target = _target('codex', 'Codex');
        String? selected;
        await tester.pumpWidget(
          _ComposerTestApp(
            child: FutureBuilder<TargetCandidate>(
              future: scan.future,
              initialData: target.withModelCatalog({
                'models': [if (cached) 'cached-model'],
              }),
              builder: (context, snapshot) => RuntimeMessageComposer(
                targetLabel: 'Room',
                initialDraft: '',
                busy: false,
                enabled: true,
                modelOptions: const [],
                selectedModel: '',
                reasoningEffortOptions: const [],
                selectedReasoningEffort: '',
                onModelChanged: _noopModel,
                onReasoningEffortChanged: _noopModel,
                onDraftChanged: (_) {},
                onSend: _sendTrue,
                mentionTargets: [snapshot.requireData],
                onMentionSelected: (_, mention) => selected = mention.model,
                refreshingMentions: scan.isCompleted
                    ? const {}
                    : const {'codex'},
              ),
            ),
          ),
        );
        await tester.enterText(find.byType(TextField), '@co');
        await tester.pump();
        await tester.tap(find.byKey(const Key('room-mention-model-codex')));
        await tester.pump(const Duration(milliseconds: 400));
        final field = find.byKey(const Key('room-mention-custom-codex'));
        final original = tester.element(field);
        expect(
          find.text('cached-model'),
          cached ? findsOneWidget : findsNothing,
        );
        expect(find.text('fresh-model'), findsNothing);
        scan.complete(
          target.withModelCatalog(const {
            'models': ['fresh-model'],
          }),
        );
        await tester.pumpAndSettle();
        expect(tester.element(field), same(original));
        expect(find.text('fresh-model'), findsOneWidget);
        expect(find.text('cached-model'), findsNothing);
        await tester.tap(find.text('fresh-model'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('agent-conversation-mention-codex')),
        );
        await tester.pumpAndSettle();
        expect(selected, 'fresh-model');
      },
    );
  }

  testWidgets('group composer opens and filters the @ mention member list', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Group',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
          floatingMatteCapsule: true,
          mentionTargets: [
            _target('codex', 'Codex'),
            _target('kimi-code', 'Kimi Code'),
          ],
          mentionLabels: const {'codex': 'Codex', 'kimi-code': 'Kimi Code'},
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '@');
    await tester.pump();
    expect(
      find.byKey(const Key('agent-conversation-mention-suggestions')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('agent-conversation-mention-codex')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('agent-conversation-mention-kimi-code')),
      findsOneWidget,
    );
    final selectedRow = tester.widget<Material>(
      find.byKey(const Key('agent-conversation-mention-surface-codex')),
    );
    expect(selectedRow.color, Colors.white.withAlpha(24));
    expect(selectedRow.color, isNot(contextPrimaryColor(tester)));

    await tester.enterText(find.byType(TextField), '@ki');
    await tester.pump();
    expect(
      find.byKey(const Key('agent-conversation-mention-codex')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('agent-conversation-mention-kimi-code')),
      findsOneWidget,
    );
  });

  testWidgets('mention click inserts the exact structured dispatch alias', (
    tester,
  ) async {
    String draft = '';
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Group',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (value) => draft = value,
          onSend: (_) async => true,
          mentionTargets: [_target('claude-code', 'Claude Code')],
          mentionLabels: const {'claude-code': 'Claude Code'},
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'ask @cla');
    await tester.pump();
    await tester.tap(
      find.byKey(const Key('agent-conversation-mention-claude-code')),
    );
    await tester.pump();
    // The draft-store echo is trailing-debounced; let the flush land.
    await tester.pump(const Duration(milliseconds: 300));

    expect(draft, 'ask @Claude Code ');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'ask @Claude Code ',
    );
    expect(
      find.byKey(const Key('agent-conversation-mention-suggestions')),
      findsNothing,
    );
  });

  testWidgets('mention keyboard selection inserts the highlighted member', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Group',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
          mentionTargets: [
            _target('codex', 'Codex'),
            _target('kimi-code', 'Kimi Code'),
          ],
          mentionLabels: const {'codex': 'Codex', 'kimi-code': 'Kimi Code'},
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '@');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '@Kimi Code ',
    );
  });

  testWidgets('mention keyboard navigation keeps selection visible', (
    tester,
  ) async {
    final targets = [
      for (var index = 0; index < 7; index += 1)
        _target('agent-$index', 'Agent $index'),
    ];
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Group',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
          mentionTargets: targets,
          mentionLabels: {
            for (var index = 0; index < 7; index += 1)
              'agent-$index': 'Agent $index',
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '@');
    await tester.pump();
    for (var index = 0; index < 6; index += 1) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }

    final listRect = tester.getRect(
      find.byKey(const Key('agent-conversation-mention-list')),
    );
    final selectedRect = tester.getRect(
      find.byKey(const Key('agent-conversation-mention-agent-6')),
    );
    expect(selectedRect.top, greaterThanOrEqualTo(listRect.top));
    expect(selectedRect.bottom, lessThanOrEqualTo(listRect.bottom));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    final firstRect = tester.getRect(
      find.byKey(const Key('agent-conversation-mention-agent-0')),
    );
    expect(firstRect.top, greaterThanOrEqualTo(listRect.top));
    expect(firstRect.bottom, lessThanOrEqualTo(listRect.bottom));
  });

  testWidgets('single composer without members never opens mention list', (
    tester,
  ) async {
    await tester.pumpWidget(
      _ComposerTestApp(
        child: RuntimeMessageComposer(
          targetLabel: 'Fixture Agent',
          initialDraft: '',
          busy: false,
          enabled: true,
          modelOptions: const [],
          selectedModel: '',
          reasoningEffortOptions: const [],
          selectedReasoningEffort: '',
          onModelChanged: (_) {},
          onReasoningEffortChanged: (_) {},
          onDraftChanged: (_) {},
          onSend: (_) async => true,
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '@');
    await tester.pump();
    expect(
      find.byKey(const Key('agent-conversation-mention-suggestions')),
      findsNothing,
    );
  });

  testWidgets(
    'floating composer keeps its rectangle and bottom controls as text wraps',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(700, 400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      BorderRadius fieldRadius(WidgetTester tester) {
        return tester
            .widget<MessagingConversationOverlayGlass>(
              find.descendant(
                of: find.byKey(const Key('agent-conversation-composer-field')),
                matching: find.byType(MessagingConversationOverlayGlass),
              ),
            )
            .borderRadius;
      }

      await tester.pumpWidget(
        _ComposerTestApp(
          child: RuntimeMessageComposer(
            targetLabel: 'Fixture Agent',
            initialDraft: '',
            busy: false,
            enabled: true,
            modelOptions: const [],
            selectedModel: '',
            reasoningEffortOptions: const [],
            selectedReasoningEffort: '',
            onModelChanged: (_) {},
            onReasoningEffortChanged: (_) {},
            onDraftChanged: (_) {},
            onSend: (_) async => true,
            floatingMatteCapsule: true,
            fieldTrailing: const SizedBox.square(
              key: Key('test-field-trailing'),
              dimension: 32,
            ),
          ),
        ),
      );
      await tester.pump();

      // The empty composer already uses the final rounded rectangle.
      expect(
        fieldRadius(tester),
        BorderRadius.circular(
          MessagingDesktopMetrics.conversationComposerCapsuleCornerRadius,
        ),
      );
      final leadingSingle = tester.getRect(
        find.byKey(const Key('test-field-trailing')),
      );
      final fieldSingle = tester.getRect(
        find.byKey(const Key('agent-conversation-composer-field')),
      );
      expect(leadingSingle.bottom, closeTo(fieldSingle.bottom - 12, 0.5));

      // Wrapping grows the editing area above the stable bottom action row.
      await tester.enterText(
        find.byType(TextField),
        'lico up composer wrap check ' * 12,
      );
      await tester.pumpAndSettle();
      expect(
        fieldRadius(tester),
        BorderRadius.circular(
          MessagingDesktopMetrics.conversationComposerCapsuleCornerRadius,
        ),
      );
      final leadingMulti = tester.getRect(
        find.byKey(const Key('test-field-trailing')),
      );
      final fieldMulti = tester.getRect(
        find.byKey(const Key('agent-conversation-composer-field')),
      );
      expect(fieldMulti.height, greaterThan(fieldSingle.height));
      expect(leadingMulti.bottom, closeTo(fieldMulti.bottom - 12, 0.5));
      expect(leadingMulti.bottom, lessThan(fieldMulti.bottom));

      // Explicit newlines and clearing retain the same corner geometry.
      await tester.enterText(find.byType(TextField), 'first\nsecond');
      await tester.pumpAndSettle();
      expect(
        fieldRadius(tester),
        BorderRadius.circular(
          MessagingDesktopMetrics.conversationComposerCapsuleCornerRadius,
        ),
      );
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(
        fieldRadius(tester),
        BorderRadius.circular(
          MessagingDesktopMetrics.conversationComposerCapsuleCornerRadius,
        ),
      );
    },
  );

  testWidgets('fixedHeight pins the compact capsule and centers its content', (
    tester,
  ) async {
    await tester.pumpWidget(
      const _ComposerTestApp(
        child: SizedBox(
          width: 420,
          child: RuntimeMessageComposer(
            targetLabel: 'Fixture Agent',
            initialDraft: '',
            busy: false,
            enabled: true,
            modelOptions: [],
            selectedModel: '',
            reasoningEffortOptions: [],
            selectedReasoningEffort: '',
            onModelChanged: _noopModel,
            onReasoningEffortChanged: _noopModel,
            onDraftChanged: _noopModel,
            onSend: _sendTrue,
            outerPadding: EdgeInsets.zero,
            fixedHeight: 64,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final field = tester.getRect(
      find.byKey(const Key('agent-conversation-composer-field')),
    );
    expect(field.height, 64);
    final input = tester.getRect(find.byType(TextField));
    expect((input.top + input.bottom) / 2, closeTo(field.center.dy, 4));
    final send = tester.getRect(
      find.byKey(const Key('agent-conversation-composer-send')),
    );
    expect((send.top + send.bottom) / 2, closeTo(field.center.dy, 2));

    // Long drafts scroll inside the pinned capsule instead of growing it.
    await tester.enterText(find.byType(TextField), 'first\nsecond\nthird');
    await tester.pumpAndSettle();
    expect(
      tester
          .getRect(find.byKey(const Key('agent-conversation-composer-field')))
          .height,
      64,
    );
  });
  testWidgets('the composer hides the stop stage while a turn is idle', (
    tester,
  ) async {
    await tester.pumpWidget(
      const _ComposerTestApp(
        child: SizedBox(
          width: 420,
          child: RuntimeMessageComposer(
            targetLabel: 'Fixture Agent',
            initialDraft: '',
            busy: false,
            enabled: true,
            modelOptions: [],
            selectedModel: '',
            reasoningEffortOptions: [],
            selectedReasoningEffort: '',
            onModelChanged: _noopModel,
            onReasoningEffortChanged: _noopModel,
            onDraftChanged: _noopModel,
            onSend: _sendTrue,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('work-stop-indicator')), findsNothing);
    expect(find.byKey(const Key('work-stop-force')), findsNothing);
  });

  testWidgets('the composer projects a stopping stage with its reference', (
    tester,
  ) async {
    await tester.pumpWidget(
      const _ComposerTestApp(
        child: SizedBox(
          width: 420,
          child: RuntimeMessageComposer(
            targetLabel: 'Fixture Agent',
            initialDraft: '',
            busy: true,
            enabled: true,
            cancelEnabled: true,
            modelOptions: [],
            selectedModel: '',
            reasoningEffortOptions: [],
            selectedReasoningEffort: '',
            onModelChanged: _noopModel,
            onReasoningEffortChanged: _noopModel,
            onDraftChanged: _noopModel,
            onSend: _sendTrue,
            workStopStage: WorkStopStage.stopping,
            workStopDiagnosticReference: 'stop:corr-1',
          ),
        ),
      ),
    );
    // The busy composer keeps a spinner running; settle by frames instead.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Stopping…'), findsOneWidget);
    expect(find.text('stop:corr-1'), findsOneWidget);
    // A request that was accepted is never escalated automatically.
    expect(find.byKey(const Key('work-stop-force')), findsNothing);
  });

  testWidgets('an unconfirmed stop offers the explicit force-stop route', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      _ComposerTestApp(
        child: SizedBox(
          width: 420,
          child: RuntimeMessageComposer(
            targetLabel: 'Fixture Agent',
            initialDraft: '',
            busy: true,
            enabled: true,
            cancelEnabled: true,
            modelOptions: const [],
            selectedModel: '',
            reasoningEffortOptions: const [],
            selectedReasoningEffort: '',
            onModelChanged: _noopModel,
            onReasoningEffortChanged: _noopModel,
            onDraftChanged: _noopModel,
            onSend: _sendTrue,
            workStopStage: WorkStopStage.unconfirmed,
            workStopDiagnosticReference: 'stop:corr-9',
            onForceStop: () => opened += 1,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Stop unconfirmed'), findsOneWidget);
    expect(find.text('stop:corr-9'), findsOneWidget);
    await tester.tap(find.byKey(const Key('work-stop-force')));
    expect(opened, 1);
  });

  testWidgets(
    'macOS licoup/clipboard pasteImage channel triggers composer onPasteImage',
    (tester) async {
      var pasteCount = 0;
      await tester.pumpWidget(
        _ComposerTestApp(
          child: RuntimeMessageComposer(
            targetLabel: 'Prism',
            initialDraft: '',
            busy: false,
            enabled: true,
            modelOptions: const [],
            selectedModel: '',
            reasoningEffortOptions: const [],
            selectedReasoningEffort: '',
            onModelChanged: _noopModel,
            onReasoningEffortChanged: _noopModel,
            onDraftChanged: _noopModel,
            onSend: _sendTrue,
            onPasteImage: () async {
              pasteCount += 1;
              return true;
            },
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();

      final codec = const StandardMethodCodec();
      final bytes = codec.encodeMethodCall(const MethodCall('pasteImage'));
      final completer = Completer<ByteData?>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage('licoup/clipboard', bytes, completer.complete);
      final reply = await completer.future;
      await tester.pump();

      expect(pasteCount, 1);
      expect(codec.decodeEnvelope(reply!), isTrue);
    },
  );

  testWidgets(
    'busy composer surfaces Steer and Queue controls, keyboard shortcuts, and expandable queue indicator',
    (tester) async {
      final calls = <(String, ConversationDeliveryMode)>[];
      var cancelled = 0;

      await tester.pumpWidget(
        _ComposerTestApp(
          child: RuntimeMessageComposer(
            targetLabel: 'Prism',
            initialDraft: '',
            busy: true,
            enabled: true,
            cancelEnabled: true,
            queuedMessages: const ['First queued task', 'Second queued task'],
            modelOptions: const [],
            selectedModel: '',
            reasoningEffortOptions: const [],
            selectedReasoningEffort: '',
            onModelChanged: _noopModel,
            onReasoningEffortChanged: _noopModel,
            onDraftChanged: _noopModel,
            onSend: _sendTrue,
            onSendWithMode: (text, mode) async {
              calls.add((text, mode));
              return true;
            },
            onCancel: () async => cancelled += 1,
          ),
        ),
      );
      await tester.pump();

      // Empty draft while busy keeps Steer/Queue hidden to reduce visual noise.
      expect(
        find.byKey(const Key('agent-conversation-composer-steer')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('agent-conversation-composer-queue')),
        findsNothing,
      );

      // Calm 1-line queue bar renders above the composer and expands on demand.
      expect(
        find.byKey(const Key('agent-conversation-composer-queue-bar')),
        findsOneWidget,
      );
      expect(find.text('1. First queued task'), findsNothing);
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-queue-toggle')),
      );
      await tester.pump();
      expect(find.text('1. First queued task'), findsOneWidget);
      expect(find.text('2. Second queued task'), findsOneWidget);

      // Typing text while busy reveals Steer and Queue pills beside Stop.
      await tester.enterText(find.byType(TextField), 'adjust approach');
      await tester.pump();
      expect(
        find.byKey(const Key('agent-conversation-composer-steer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('agent-conversation-composer-queue')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-steer')),
      );
      await tester.pump();
      expect(calls, [('adjust approach', ConversationDeliveryMode.steer)]);

      await tester.enterText(find.byType(TextField), 'run next step');
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-queue')),
      );
      await tester.pump();
      expect(calls.last, ('run next step', ConversationDeliveryMode.queue));

      // Stop button remains active independently.
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-send')),
      );
      await tester.pump();
      expect(cancelled, 1);
    },
  );

  testWidgets(
    'embedded interactive queue section exposes specialist target chip, steer, edit (with focus), and cancel actions inside the unified capsule',
    (tester) async {
      final steered = <String>[];
      final edited = <String>[];
      final cancelled = <String>[];

      await tester.pumpWidget(
        _ComposerTestApp(
          child: RuntimeMessageComposer(
            targetLabel: 'Prism',
            initialDraft: '',
            busy: true,
            enabled: true,
            floatingMatteCapsule: true,
            queuedItems: const [
              ComposerQueuedItem(
                id: 'q-codex',
                preview: '补一个回归测试',
                text: '补一个回归测试',
                targetAgentId: 'codex',
                targetLabel: 'Codex',
                canSteerNow: true,
              ),
              ComposerQueuedItem(
                id: 'q-opencode',
                preview: '带图片附件的排队项',
                text: '带图片附件的排队项',
                targetAgentId: 'opencode',
                targetLabel: 'OpenCode',
                canSteerNow: true,
                hasAttachments: true,
              ),
            ],
            modelOptions: const [],
            selectedModel: '',
            reasoningEffortOptions: const [],
            selectedReasoningEffort: '',
            onModelChanged: _noopModel,
            onReasoningEffortChanged: _noopModel,
            onDraftChanged: _noopModel,
            onSend: _sendTrue,
            onSteerQueuedItem: steered.add,
            onEditQueuedItem: edited.add,
            onCancelQueuedItem: cancelled.add,
          ),
        ),
      );
      await tester.pump();

      final queueBar = find.byKey(
        const Key('agent-conversation-composer-queue-bar'),
      );
      expect(queueBar, findsOneWidget);
      // Embedded inside the unified composer field container, not detached above.
      expect(
        find.descendant(
          of: find.byKey(const Key('agent-conversation-composer-field')),
          matching: queueBar,
        ),
        findsOneWidget,
      );
      // Collapsed header shows next item's specialist badge and preview.
      expect(find.text('→ Codex'), findsOneWidget);
      expect(find.text('补一个回归测试'), findsOneWidget);

      // Expand interactive rows.
      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-queue-toggle')),
      );
      await tester.pump();

      expect(
        find.byKey(const Key('agent-conversation-composer-queue-item-q-codex')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const Key('agent-conversation-composer-queue-item-q-opencode'),
        ),
        findsOneWidget,
      );
      expect(find.text('1. 补一个回归测试'), findsOneWidget);
      expect(find.text('2. 带图片附件的排队项'), findsOneWidget);

      // Steer-now button appears for text item with canSteerNow == true,
      // and is hidden when item.hasAttachments == true.
      expect(
        find.byKey(
          const Key('agent-conversation-composer-queue-steer-q-codex'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const Key('agent-conversation-composer-queue-steer-q-opencode'),
        ),
        findsNothing,
      );

      await tester.tap(
        find.byKey(
          const Key('agent-conversation-composer-queue-steer-q-codex'),
        ),
      );
      await tester.pump();
      expect(steered, ['q-codex']);

      await tester.tap(
        find.byKey(const Key('agent-conversation-composer-queue-edit-q-codex')),
      );
      await tester.pump();
      expect(edited, ['q-codex']);
      // Recalling an item to edit focuses the composer input.
      final inputField = tester.widget<TextField>(find.byType(TextField));
      expect(inputField.focusNode?.hasFocus, isTrue);

      await tester.tap(
        find.byKey(
          const Key('agent-conversation-composer-queue-cancel-q-opencode'),
        ),
      );
      await tester.pump();
      expect(cancelled, ['q-opencode']);
    },
  );
}

void _noopModel(String _) {}

Future<bool> _sendTrue(String _) async => true;

Color contextPrimaryColor(WidgetTester tester) => Theme.of(
  tester.element(find.byKey(const Key('agent-conversation-mention-codex'))),
).colorScheme.primary;

TargetCandidate _target(String id, String label) => TargetCandidate(
  id: id,
  target: id,
  label: label,
  kind: 'cli',
  status: 'detected',
  configured: true,
  confidence: 1,
  binaryPath: '/synthetic/bin/$id',
  adapterStatus: 'implemented',
  adapterCapabilities: const {'conversationDriver': 'implemented'},
);

class _ComposerTestApp extends StatelessWidget {
  const _ComposerTestApp({required this.child, this.reducedMotion = false});

  final Widget child;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      supportedLocales: LicoStrings.supportedLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: buildLicoTheme(platformBrightness: Brightness.dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducedMotion),
        child: child!,
      ),
      home: Scaffold(body: child),
    );
  }
}
