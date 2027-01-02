import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/contracts/agent_conversation_models.dart';
import 'package:licoup/src/contracts/client_conversation_models.dart';
import 'package:licoup/src/contracts/generated/conversation.g.dart';
import 'package:licoup/src/frontend/features/agents/ui/agent_conversation_composer.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_glass_option_card.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_media_actions.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

import '../tool/design_fixture/fixture_data.dart';
import '../tool/design_fixture/fixture_preview_png.dart';

void main() {
  group('Telegram-style MessagingGlassMenuAction', () {
    testWidgets('renders shortcut hint, dividerBefore, and destructive tint', (
      tester,
    ) async {
      String? picked;
      final theme = buildLicoTheme(platformBrightness: Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const Key('open-menu'),
                  onPressed: () async {
                    picked = await showMessagingGlassMenu<String>(
                      context: context,
                      globalPosition: const Offset(120, 120),
                      actions: const [
                        MessagingGlassMenuAction(
                          value: 'reply',
                          label: '回复',
                          leading: Icon(Icons.reply_rounded),
                          shortcut: '⌘R',
                        ),
                        MessagingGlassMenuAction(
                          value: 'copy',
                          label: '复制文本',
                          leading: Icon(Icons.copy_rounded),
                          shortcut: '⌘C',
                        ),
                        MessagingGlassMenuAction(
                          value: 'delete',
                          label: '删除',
                          leading: Icon(Icons.delete_outline_rounded),
                          destructive: true,
                          dividerBefore: true,
                        ),
                      ],
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open-menu')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('messaging-glass-context-menu')),
        findsOneWidget,
      );
      expect(find.text('⌘R'), findsOneWidget);
      expect(find.text('⌘C'), findsOneWidget);
      expect(
        find.byKey(const Key('messaging-glass-menu-divider-2')),
        findsOneWidget,
      );

      // Destructive row label uses theme error color.
      final deleteFinder = find.text('删除');
      final deleteLabel = tester.widget<Text>(deleteFinder);
      final expectedError = tester.element(deleteFinder).licoColors.error;
      expect(deleteLabel.style?.color, expectedError);

      await tester.tap(find.byKey(const Key('messaging-glass-menu-delete')));
      await tester.pumpAndSettle();
      expect(picked, 'delete');
    });
  });

  group('messaging_media_actions', () {
    testWidgets('copies inline image bytes and saves single or batch images', (
      tester,
    ) async {
      final preview = fixturePreviewPng(FixturePreviewVariant.dashboardRail);
      final attachmentA = AgentConversationImageAttachment(
        mediaType: 'image/png',
        dataBase64: preview.dataUrl,
        name: preview.name,
      );
      final attachmentB = AgentConversationImageAttachment(
        mediaType: 'image/png',
        dataBase64: fixturePreviewPng(FixturePreviewVariant.approvalCardDark)
            .base64,
        name: 'approval-card-dark-preview.png',
      );

      late BuildContext capturedContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.dark),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                capturedContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      // 1. Copy image to clipboard via injected writer.
      Uint8List? clipboardBytes;
      String? clipboardMime;
      final copied = await copyConversationImageToClipboard(
        capturedContext,
        attachmentA,
        writeClipboardImage: (bytes, mediaType) async {
          clipboardBytes = bytes;
          clipboardMime = mediaType;
          return true;
        },
      );
      await tester.pump();
      expect(copied, isTrue);
      expect(clipboardBytes, preview.bytes);
      expect(clipboardMime, 'image/png');

      // 2. Save single image via injected picker/writer.
      final written = <String, Uint8List>{};
      final savedSingle = await saveConversationImagesAs(
        capturedContext,
        [attachmentA],
        pickSaveFile: (suggestedName, extension) async {
          expect(suggestedName, 'dashboard-rail-preview.png');
          expect(extension, 'png');
          return '/virtual/save/$suggestedName';
        },
        writeFile: (path, bytes) async {
          written[path] = bytes;
        },
      );
      await tester.pump();
      expect(savedSingle, isTrue);
      expect(
        written['/virtual/save/dashboard-rail-preview.png'],
        preview.bytes,
      );

      // 3. Cancel returns false cleanly.
      final cancelled = await saveConversationImagesAs(
        capturedContext,
        [attachmentA],
        pickSaveFile: (_, _) async => null,
        writeFile: (_, _) async => fail('should not write when cancelled'),
      );
      expect(cancelled, isFalse);

      // 4. Batch save (>1 images) uses directory picker and deduplicates names.
      written.clear();
      final savedBatch = await saveConversationImagesAs(
        capturedContext,
        [attachmentA, attachmentB, attachmentA],
        pickDirectory: () async => '/virtual/dir',
        writeFile: (path, bytes) async {
          written[path] = bytes;
        },
      );
      await tester.pump();
      expect(savedBatch, isTrue);
      expect(written.keys.toSet(), {
        '/virtual/dir/dashboard-rail-preview.png',
        '/virtual/dir/approval-card-dark-preview.png',
        '/virtual/dir/dashboard-rail-preview-2.png',
      });
    });
  });

  group('RuntimeMessageComposer embedded replyHeader slot', () {
    Widget buildComposer({required bool floating}) => MaterialApp(
      theme: buildLicoTheme(platformBrightness: Brightness.dark),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: RuntimeMessageComposer(
            targetLabel: 'Design review crew',
            initialDraft: '',
            busy: false,
            enabled: true,
            floatingMatteCapsule: floating,
            modelOptions: const [],
            selectedModel: '',
            reasoningEffortOptions: const [],
            selectedReasoningEffort: '',
            onModelChanged: (_) {},
            onReasoningEffortChanged: (_) {},
            onDraftChanged: (_) {},
            onSend: (_) async => true,
            replyHeader: const SizedBox(
              key: Key('embedded-reply-header'),
              height: 36,
              child: Text('回复 Codex'),
            ),
          ),
        ),
      ),
    );

    testWidgets('renders replyHeader inside floating capsule directly above '
        'textInput', (tester) async {
      await tester.pumpWidget(buildComposer(floating: true));
      await tester.pump();

      final fieldFinder = find.byKey(
        const Key('agent-conversation-composer-field'),
      );
      final replyFinder = find.byKey(const Key('embedded-reply-header'));
      final inputFinder = find.byKey(
        const Key('agent-conversation-composer-input'),
      );

      expect(
        find.descendant(of: fieldFinder, matching: replyFinder),
        findsOneWidget,
      );
      final fieldRect = tester.getRect(fieldFinder);
      final replyRect = tester.getRect(replyFinder);
      final inputRect = tester.getRect(inputFinder);
      expect(replyRect.top, greaterThanOrEqualTo(fieldRect.top));
      expect(replyRect.bottom, lessThanOrEqualTo(inputRect.top));
    });

    testWidgets('renders replyHeader inside compact capsule directly above '
        'textInput', (tester) async {
      await tester.pumpWidget(buildComposer(floating: false));
      await tester.pump();

      final fieldFinder = find.byKey(
        const Key('agent-conversation-composer-field'),
      );
      final replyFinder = find.byKey(const Key('embedded-reply-header'));
      final inputFinder = find.byKey(
        const Key('agent-conversation-composer-input'),
      );

      expect(
        find.descendant(of: fieldFinder, matching: replyFinder),
        findsOneWidget,
      );
      expect(
        tester.getRect(replyFinder).bottom,
        lessThanOrEqualTo(tester.getRect(inputFinder).top),
      );
    });
  });

  group('M2 photo fixture preview PNGs', () {
    setUp(resetFixtureGroupEvents);
    tearDown(resetFixtureGroupEvents);

    test('seeds valid 240x140 PNG on both top-level photo bubble and Thread '
        'reply', () {
      final page = ClientConversationEventPage.fromJson(fixtureEventPage());
      final byId = {for (final event in page.events) event.id: event};

      void expectValidPreviewImagePart(
        ClientConversationEventPart part,
        String expectedName,
      ) {
        expect(part.kind, ConversationEventPartKind.image);
        final decoded = jsonDecode(part.content) as Map<String, dynamic>;
        expect(decoded['mediaType'], 'image/png');
        expect(decoded['name'], expectedName);
        final base64Str = decoded['data'] as String;
        expect(decoded['dataUrl'], 'data:image/png;base64,$base64Str');
        final bytes = base64Decode(base64Str);
        // PNG magic signature + IHDR width/height (240x140).
        expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
        final header = ByteData.sublistView(bytes);
        expect(header.getUint32(16), fixturePreviewPngWidth);
        expect(header.getUint32(20), fixturePreviewPngHeight);
      }

      // Top-level photo-only message (ev-11).
      final topPhoto = byId[fixtureTopLevelPhotoEventId]!;
      expect(topPhoto.threadRootEventId, isEmpty);
      expect(topPhoto.parts, hasLength(1));
      expectValidPreviewImagePart(
        topPhoto.parts.single,
        'dashboard-rail-preview.png',
      );

      // Thread reply (ev-5) carries both text and dark approval preview PNG.
      final threadReply = byId[fixtureThreadPhotoReplyEventId]!;
      expect(threadReply.threadRootEventId, fixtureThreadRootEventId);
      expect(
        threadReply.parts.where(
          (p) => p.kind == ConversationEventPartKind.text,
        ),
        hasLength(1),
      );
      final threadImagePart = threadReply.parts.singleWhere(
        (p) => p.kind == ConversationEventPartKind.image,
      );
      expectValidPreviewImagePart(
        threadImagePart,
        'approval-card-dark-preview.png',
      );
    });
  });
}
