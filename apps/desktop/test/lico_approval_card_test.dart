import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/frontend/shared/ui/lico_approval_card.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass_region.dart';
import 'package:licoup/src/frontend/shared/ui/lico_prompt_bubble.dart';
import 'package:licoup/src/frontend/shared/ui/lico_silicone_surface.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

import 'support/bundled_font_loader.dart';

const _question = 'Claude Code requests: read the commits of this week';

LicoApprovalCard _card({
  String message = _question,
  String detail = '',
  bool remember = false,
  bool busy = false,
}) => LicoApprovalCard(
  message: message,
  messageKey: const Key('message'),
  detail: detail,
  busy: busy,
  actions: [
    LicoPromptAction(
      key: const Key('deny'),
      kind: LicoPromptActionKind.deny,
      label: 'Deny',
      onPressed: busy ? null : () {},
    ),
    if (remember)
      LicoPromptAction(
        key: const Key('remember'),
        label: 'Allow and remember',
        onPressed: () {},
      ),
    LicoPromptAction(
      key: const Key('allow'),
      label: 'Allow once',
      kind: LicoPromptActionKind.primary,
      onPressed: busy ? null : () {},
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 600,
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildLicoTheme(
        presetId: 'default-system',
        platformBrightness: brightness,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: Center(child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(loadBundledVisualFonts);

  Rect rect(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(Key(key)));

  testWidgets('mixed sources share one bounded viewport and one announcement', (
    tester,
  ) async {
    await _pump(
      tester,
      LicoPromptStack(
        label: 'Requests',
        children: [
          LicoPromptStack(label: 'More requests', children: [_card()]),
          const LicoPromptBubble(child: Text('A live status')),
          for (var i = 0; i < 8; i++)
            LicoApprovalCard(message: 'Review request $i', actions: const []),
        ],
      ),
    );
    final root = find.byType(LicoPromptStack).first;
    final scroll = find.descendant(
      of: root,
      matching: find.byType(SingleChildScrollView),
    );
    expect(scroll, findsOneWidget);
    expect(tester.getSize(scroll).height, lessThanOrEqualTo(600 * .4));
    expect(find.bySemanticsLabel('Requests'), findsOneWidget);
    expect(find.bySemanticsLabel('More requests'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('busy bubbles disable callbacks supplied by callers', (
    tester,
  ) async {
    var calls = 0;
    await _pump(
      tester,
      LicoPromptBubble(
        busy: true,
        actions: [
          LicoPromptAction(label: 'Continue', onPressed: () => calls++),
        ],
        child: const Text('Working'),
      ),
    );
    await tester.tap(find.text('Continue'));
    expect(calls, 0);
  });

  testWidgets('two decisions sit beside the message', (tester) async {
    await _pump(tester, _card());
    expect(tester.getSize(find.byType(LicoApprovalCard)).width, 520);
    expect(
      rect(tester, 'deny').left,
      greaterThan(rect(tester, 'message').left),
    );
    expect(rect(tester, 'allow').center.dy, rect(tester, 'deny').center.dy);
    expect(
      rect(tester, 'message').center.dy,
      moreOrLessEquals(rect(tester, 'deny').center.dy, epsilon: 1),
    );
  });

  for (final (name, width, scale, remember) in [
    ('a narrow card', 320.0, 1.0, false),
    ('enlarged text', 520.0, 1.6, false),
    ('a third decision', 600.0, 1.0, true),
  ]) {
    testWidgets('$name moves the decisions under the message', (tester) async {
      await _pump(
        tester,
        _card(remember: remember),
        width: width,
        textScale: scale,
      );
      expect(
        rect(tester, 'allow').top,
        greaterThanOrEqualTo(rect(tester, 'message').bottom),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long request is shown in full', (tester) async {
    final command = List.filled(30, 'rm -r build/output-directory').join(' ');
    await _pump(tester, SingleChildScrollView(child: _card(message: command)));
    final text = tester.widget<Text>(find.byKey(const Key('message')));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('allowing is the one violet action and follows the layout', (
    tester,
  ) async {
    await _pump(tester, _card(remember: true));
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byKey(const Key('allow')), findsOneWidget);
    expect(find.byType(LicoSiliconeSurface), findsNothing);

    await _pump(tester, LicoRaisedControls(child: _card(remember: true)));
    await tester.pumpAndSettle();
    expect(find.byType(LicoSiliconeSurface), findsOneWidget);
  });

  testWidgets('decision labels keep the theme font family', (tester) async {
    await _pump(tester, _card(remember: true));
    for (final label in ['Deny', 'Allow and remember', 'Allow once']) {
      final element = tester.element(find.text(label));
      expect(
        DefaultTextStyle.of(element).style.fontFamily,
        Theme.of(element).textTheme.bodyMedium!.fontFamily,
      );
    }
  });

  testWidgets('a decision in flight cannot be taken twice', (tester) async {
    await _pump(tester, _card(busy: true));
    for (final key in ['deny', 'allow']) {
      expect(
        tester.widget<ButtonStyleButton>(find.byKey(Key(key))).enabled,
        isFalse,
      );
    }
    expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
  });

  testWidgets(
    'dark prompts transmit ambient light while light prompts retain paper',
    (tester) async {
      await _pump(tester, _card(), brightness: Brightness.dark);
      final card = find.byType(LicoApprovalCard);
      final region = tester.widget<LicoGlassRegion>(
        find.descendant(of: card, matching: find.byType(LicoGlassRegion)),
      );
      expect(region.softens, isFalse);
      final glass = tester.widget<LicoGlass>(
        find.descendant(of: card, matching: find.byType(LicoGlass)),
      );
      expect(glass.readBackdrop, isTrue);
      expect(glass.trackLight, isTrue);
      expect(glass.ambientFill!.a, inInclusiveRange(0.70, 0.85));
      expect(glass.shadows, isNull);
      await _pump(tester, _card());
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: card, matching: find.byType(LicoGlass)),
        findsNothing,
      );
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('approval card golden (${brightness.name})', (tester) async {
      tester.view.physicalSize = const Size(1160, 720);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await _pump(
        tester,
        RepaintBoundary(
          key: const Key('golden'),
          child: Builder(
            builder: (context) => ColoredBox(
              color: context.licoColors.background,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _card(),
                    const SizedBox(height: 16),
                    _card(detail: 'shell', remember: true),
                  ],
                ),
              ),
            ),
          ),
        ),
        width: 580,
        brightness: brightness,
      );
      await expectLater(
        find.byKey(const Key('golden')),
        matchesGoldenFile('goldens/approval_card_${brightness.name}.png'),
      );
    });
  }
}
