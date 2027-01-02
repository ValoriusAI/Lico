import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/contracts/appearance/appearance_preset_config.dart';
import 'package:licoup/src/contracts/presentation/built_in_layout_spec.dart';
import 'package:licoup/src/contracts/presentation/layout_environment.dart';
import 'package:licoup/src/contracts/presentation/layout_selection.dart';
import 'package:licoup/src/contracts/presentation/layout_selection_status.dart';
import 'package:licoup/src/contracts/presentation/semantic_destination.dart';
import 'package:licoup/src/frontend/appearance/appearance_preset_config.dart';
import 'package:licoup/src/frontend/appearance/design_styles.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/appearance/layout_glass.dart';
import 'package:licoup/src/frontend/appearance/layout_glass.g.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_conversation_overlay_glass.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_glass_option_card.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_hover_popover.dart';
import 'package:licoup/src/frontend/layout/layout_focus_coordinator.dart';
import 'package:licoup/src/frontend/layout/layout_host.dart';
import 'package:licoup/src/frontend/layout/layout_state_store.dart';
import 'package:licoup/src/frontend/shared/ui/apple_popup_select.dart';
import 'package:licoup/src/frontend/shared/ui/lico_approval_card.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass_dialog.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass_region.dart';
import 'package:licoup/src/frontend/shared/ui/lico_prompt_bubble.dart';
import 'package:licoup/src/frontend/shared/ui/lico_toast.dart';
import 'package:licoup/src/frontend/shared/ui/lico_window_ground_scope.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

import 'layout/fixtures/layout_chrome_fixture.dart';
import 'layout/layout_host_test_fixtures.dart';

const _overrides = <String, Map<String, Object>>{
  'card': {
    'prompt.blur': 13.0,
    'prompt.ambientFill': Color(0x71264488),
    'prompt.radius': 19.0,
    'prompt.fill': Color(0x7F213447),
    'prompt.glassEdgeRimWidth': 1.25,
    'dialog.blur': 21.0,
    'applePopup.backdropBlurSigmaX': 3.0,
    'appleSelect.blur': 11.0,
    'conversationStandard.blur': 9.0,
    'conversationStandard.conversationListCardShadowBlur': 17.0,
    'conversationVeiled.blur': 10.0,
    'conversationVeiled.veil': Color(0x6F770012),
    'smallFallback.blur': 0.0,
    'largeFallback.blur': 7.0,
  },
  'plain': {
    'prompt.blur': 14.0,
    'dialog.blur': 22.0,
    'applePopup.backdropBlurSigmaY': 5.0,
    'conversationStandard.blur': 16.0,
    'conversationVeiled.blur': 15.0,
  },
};
const _card = LayoutGlass(GlassLayout.card, overrides: _overrides);
const _plain = LayoutGlass(GlassLayout.plain, overrides: _overrides);

DesignStyles _styles(Map<String, String> tokens) {
  final base = resolveAppearancePresetConfig(
    AppearancePresetIds.starlitGold,
    builtInAppearancePresetConfigs,
    Brightness.dark,
  );
  return DesignStyles.resolve(
    ResolvedAppearancePreset(
      selectedId: base.selectedId,
      resolvedId: base.resolvedId,
      preset: base.preset,
      mode: base.mode,
      tokens: {...base.tokens, ...tokens},
    ),
  );
}

Widget _app(Widget child) => _plain.wrap(
  MaterialApp(
    theme: buildLicoTheme(),
    home: Scaffold(body: Center(child: child)),
  ),
);

LicoGlass _slab(WidgetTester tester, Finder owner) => tester.widget<LicoGlass>(
  find.descendant(of: owner, matching: find.byType(LicoGlass)),
);

void main() {
  testWidgets(
    'LayoutHost uses the effective registered variant and separates mobile from style',
    (tester) async {
      final runtime = buildFixtureLayoutRuntime(
        profiles: BuiltInLayoutSpec.profiles,
      );
      final store = LayoutStateStore(runtime.catalog);
      final focus = LayoutFocusCoordinator();
      final dashboard = BuiltInLayoutSpec.dashboard.id;
      final desktop = BuiltInLayoutSpec.desktop.id;
      final card = BuiltInLayoutSpec.dashboardCardStyleId;
      final plain = BuiltInLayoutSpec.dashboardPlainStyleId;
      for (final (profile, surface, style, expected) in [
        (dashboard, LayoutRuntimeSurface.desktop, card, GlassLayout.card),
        (dashboard, LayoutRuntimeSurface.desktop, plain, GlassLayout.plain),
        (
          dashboard,
          LayoutRuntimeSurface.mobile,
          card,
          GlassLayout.dashboardMobile,
        ),
        (
          dashboard,
          LayoutRuntimeSurface.mobile,
          plain,
          GlassLayout.dashboardMobile,
        ),
        (desktop, LayoutRuntimeSurface.desktop, null, GlassLayout.desktop),
        (desktop, LayoutRuntimeSurface.mobile, null, GlassLayout.desktopMobile),
      ]) {
        final environment = LayoutEnvironment.fromConstraints(
          surface: surface,
          width: 800,
          height: 720,
          textScale: 1,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: LayoutHost(
              selection: LayoutSelectionState(
                committedId: dashboard,
                effectiveId: profile,
                status: LayoutSelectionStatus.committing,
                surface: surface,
                viewport: environment.viewport,
                operationEpoch: 1,
                effectiveStyleId: style,
              ),
              registry: runtime.registry,
              stateStore: store,
              environment: environment,
              destination: ClientSection.agents,
              availableDestinations: ClientSection.values,
              onSelectDestination: (_) {},
              destinationLabel: (d) => d.name,
              content: const FixtureDestinationContent(),
              focusCoordinator: focus,
              primaryFocusTarget: 'primary-landmark',
              palette: fixtureLayoutPalette,
              chrome: const FixtureLayoutChromePort(),
            ),
          ),
        );
        final ctx = tester.element(
          find.byKey(const Key('fixture-content-agents')),
        );
        expect(LayoutGlass.capture(ctx).layout, expected);
      }
    },
  );

  test('all eight external keys retain exactly the registered consumers', () {
    const standard = [
      'prompt',
      'largeFallback',
      'conversationStandard',
      'conversationVeiled',
      'headerCapsule',
      'headerBar',
      'workspaceSwitcher',
      'history',
      'menu',
      'memberProfile',
      'quota',
      'configuration',
      'execution',
      'roster',
      'scrollButton',
      'sticker',
    ];
    const frosted = ['runtimePopover', 'permissionPopover', 'floatingComposer'];
    final expected = <String, String>{
      'smallFallback.blur': 'glass-small-blur',
      'dialog.blur': 'glass-modal-blur',
      'prompt.fill': 'glass-prompt-fill',
      'prompt.ambientFill': 'glass-prompt-ambient',
      for (final r in standard) '$r.blur': 'glass-standard-blur',
      for (final r in standard)
        if (!{'prompt', 'largeFallback', 'headerBar'}.contains(r))
          '$r.fill': 'glass-standard-fill',
      for (final r in frosted) '$r.blur': 'glass-popover-blur',
      for (final r in frosted) '$r.fill': 'glass-popover-fill',
    };
    expect(layoutGlassTokens, expected);
    expect(expected.values.toSet(), designOverrideUnits.keys.toSet());
    for (final token in designOverrideUnits.keys) {
      final styles = _styles({
        token: token.endsWith('blur') ? '0' : '#BE133755',
      });
      for (final entry in expected.entries) {
        final parts = entry.key.split('.');
        final fallback = entry.key.endsWith('.blur')
            ? 32.0
            : const Color(0xffeeeeee);
        final observed = const LayoutGlass(
          GlassLayout.card,
          overrides: {},
        ).role(styles, parts.first).value<Object>(parts.last, fallback);
        expect(
          observed,
          entry.value == token
              ? (token.endsWith('blur') ? 0.0 : const Color(0xBE133755))
              : fallback,
          reason: '$token -> ${entry.key}',
        );
      }
      expect(
        _card.role(styles, 'applePopup').value('backdropBlurSigmaX', 18.0),
        3.0,
      );
      expect(
        _card
            .role(styles, 'agentBubble')
            .value('fillDarkColor', Colors.transparent),
        Colors.transparent,
      );
    }
  });

  test('only valid external values beat layout overrides, including zero and explicit old defaults', () {
    for (final (raw, a, b) in <(String?, double, double)>[
      (null, 13, 14),
      ('12', 12, 12),
      ('0', 0, 0),
      ('13', 13, 13),
      ('65', 13, 14),
      ('bad', 13, 14),
      (null, 13, 14),
    ]) {
      final styles = _styles({'glass-standard-blur': ?raw});
      for (final scope in [_plain, _card, _plain]) {
        expect(
          scope.role(styles, 'prompt').value('blur', styles.promptGlass.blur),
          scope == _card ? a : b,
        );
      }
      expect(
        _card.role(styles, 'dialog').value('blur', styles.modalBlur),
        21.0,
      );
      expect(
        const LayoutGlass(null)
            .role(styles, 'prompt')
            .value('blur', styles.promptGlass.blur),
        styles.promptGlass.blur,
      );
    }
  });

  testWidgets(
    'two layout owners share a theme without sharing prompt, rim, region or overlay slots',
    (tester) async {
      const label = Text('Rule');
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              _card.wrap(
                LicoApprovalCard(
                  key: const Key('approval'),
                  message: 'Rule',
                  actions: const [],
                ),
              ),
              const LicoPromptBubble(key: Key('other'), child: label),
              _card.wrap(
                const MessagingGlassOptionCard(
                  key: Key('standard'),
                  readabilityVeil: false,
                  child: label,
                ),
              ),
              _card.wrap(
                const MessagingGlassOptionCard(
                  key: Key('veiled'),
                  child: label,
                ),
              ),
              _card.wrap(
                const MessagingConversationOverlayGlass(
                  key: Key('frosted'),
                  borderRadius: BorderRadius.zero,
                  frostedPopover: true,
                  child: label,
                ),
              ),
            ],
          ),
        ),
      );
      LicoGlass slab(String name) => _slab(tester, find.byKey(Key(name)));
      final approval = slab('approval');
      expect(approval.blurSigma, 13);
      expect(approval.fill, const Color(0x7F213447));
      expect(approval.borderRadius, BorderRadius.circular(19));
      final region = tester.widget<LicoGlassRegion>(
        find.descendant(
          of: find.byKey(const Key('approval')),
          matching: find.byType(LicoGlassRegion),
        ),
      );
      expect(region.borderRadius, approval.borderRadius);
      final rim = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byKey(const Key('approval')),
          matching: find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.foregroundPainter is GlassSpecularRimPainter,
          ),
        ),
      );
      expect(
        (rim.foregroundPainter! as GlassSpecularRimPainter).rimWidth,
        1.25,
      );
      expect(slab('other').blurSigma, 14);
      expect(slab('standard').blurSigma, 9);
      expect(slab('standard').shadows!.single.blurRadius, 17);
      expect(slab('veiled').blurSigma, 10);
      expect(slab('veiled').fill, Colors.transparent);
      final veil = tester.widget<DecoratedBox>(
        find.byKey(
          const Key('messaging-conversation-overlay-readability-veil'),
        ),
      );
      expect((veil.decoration as BoxDecoration).color, const Color(0x6F770012));
      expect(slab('frosted').blurSigma, 18);
    },
  );
  testWidgets(
    'an embedded request owns no glass and high contrast keeps the bypass',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _card.wrap(
            const LicoPromptBubble(embedded: true, child: Text('inside')),
          ),
        ),
      );
      expect(find.byType(LicoGlass), findsNothing);
      await tester.pumpWidget(
        _app(
          _card.wrap(
            const MediaQuery(
              data: MediaQueryData(highContrast: true),
              child: LicoPromptBubble(child: Text('outside')),
            ),
          ),
        ),
      );
      expect(tester.widget<LicoGlass>(find.byType(LicoGlass)).blurSigma, 13);
      expect(
        tester.widget<BackdropFilter>(find.byType(BackdropFilter)).enabled,
        isFalse,
      );
    },
  );

  testWidgets(
    'fallback role controls only implicit sigma and respects readBackdrop',
    (tester) async {
      Widget sample(LicoGlassSize size, {double? blur, bool read = true}) =>
          SizedBox(
            width: 100,
            height: 50,
            child: LicoGlass(
              size: size,
              borderRadius: BorderRadius.zero,
              fill: const Color(0x55443322),
              readBackdrop: read,
              blurSigma: blur,
              child: const SizedBox.expand(),
            ),
          );
      await tester.pumpWidget(
        _app(
          _card.wrap(
            Column(
              children: [
                sample(LicoGlassSize.small),
                sample(LicoGlassSize.large),
                sample(LicoGlassSize.small, blur: 18),
                sample(LicoGlassSize.large, read: false),
              ],
            ),
          ),
        ),
      );
      expect(
        tester
            .widgetList<BackdropFilter>(find.byType(BackdropFilter))
            .map((filter) => filter.enabled),
        [false, true, true, false],
      );
      final filters = tester
          .widgetList<BackdropFilter>(find.byType(BackdropFilter))
          .toList();
      ui.ImageFilter composed(double sigma) => ui.ImageFilter.compose(
        inner: ui.ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.clamp,
        ),
        outer: const ColorFilter.matrix(DsGlass.luminosity),
      );
      expect(filters[1].filter, composed(7));
      expect(filters[2].filter, composed(18));
    },
  );

  testWidgets(
    'dialog and popup route retain the launching layout when the page changes',
    (tester) async {
      final owner = ValueNotifier(_card);
      addTearDown(owner.dispose);
      const launch = Key('launch');
      await tester.pumpWidget(
        _app(
          ValueListenableBuilder(
            valueListenable: owner,
            builder: (context, scope, _) =>
                scope.wrap(const SizedBox(key: launch)),
          ),
        ),
      );
      BuildContext source() => tester.element(find.byKey(launch));
      final dialog = showDialog<void>(
        context: source(),
        builder: (_) => const LicoGlassDialog(child: Text('Settings')),
      );
      await tester.pumpAndSettle();
      owner.value = _plain;
      await tester.pump();
      expect(LayoutGlass.capture(source()).layout, GlassLayout.plain);
      final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(filter.filter, ui.ImageFilter.blur(sigmaX: 21, sigmaY: 21));
      Navigator.pop(tester.element(find.byType(LicoGlassDialog)));
      await tester.pumpAndSettle();
      await dialog;
      owner.value = _card;
      await tester.pump();
      final menu = showMessagingGlassMenu<int>(
        context: source(),
        globalPosition: const Offset(120, 100),
        actions: const [MessagingGlassMenuAction(value: 1, label: 'Choose')],
      );
      await tester.pumpAndSettle();
      owner.value = _plain;
      await tester.pump();
      expect(tester.widget<LicoGlass>(find.byType(LicoGlass)).blurSigma, 10);
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      expect(await menu, 1);
    },
  );

  testWidgets(
    'Apple entry captures the original owner without coupling horizontal and vertical blur',
    (tester) async {
      final owner = ValueNotifier(_card);
      addTearDown(owner.dispose);
      await tester.pumpWidget(
        _app(
          ValueListenableBuilder(
            valueListenable: owner,
            builder: (context, scope, _) => scope.wrap(
              ApplePopupSelect<String>(
                value: 'open',
                options: const [
                  ApplePopupSelectOption(value: 'open', label: 'Open'),
                  ApplePopupSelectOption(value: 'second', label: 'Second'),
                ],
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(tester.widget<LicoGlass>(find.byType(LicoGlass)).blurSigma, 11);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      owner.value = _plain;
      await tester.pumpAndSettle();
      final popup = find.ancestor(
        of: find.text('Second'),
        matching: find.byType(BackdropFilter),
      );
      expect(
        tester.widget<BackdropFilter>(popup).filter,
        ui.ImageFilter.blur(sigmaX: 3, sigmaY: 18),
      );
      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<BackdropFilter>(popup).filter,
        ui.ImageFilter.blur(sigmaX: 18, sigmaY: 5),
      );
    },
  );

  testWidgets(
    'a pinned portal keeps its first owner and captures again on reopen',
    (tester) async {
      final owner = ValueNotifier(_card);
      addTearDown(owner.dispose);
      final pop = GlobalKey<MessagingHoverPopoverState>();
      await tester.pumpWidget(
        _app(
          ValueListenableBuilder(
            valueListenable: owner,
            builder: (context, scope, _) => scope.wrap(
              MessagingHoverPopover(
                key: pop,
                width: 160,
                triggerBuilder: (
                  context, {
                  required open,
                  required toggle,
                  required close,
                }) => const Text('Trigger'),
                cardBuilder: (context, close) => const Text('Detail'),
              ),
            ),
          ),
        ),
      );
      pop.currentState!.openPinned();
      await tester.pumpAndSettle();
      owner.value = _plain;
      await tester.pumpAndSettle();
      expect(tester.widget<LicoGlass>(find.byType(LicoGlass)).blurSigma, 10);
      pop.currentState!.close();
      await tester.pumpAndSettle();
      pop.currentState!.openPinned();
      await tester.pumpAndSettle();
      expect(tester.widget<LicoGlass>(find.byType(LicoGlass)).blurSigma, 15);
    },
  );

  testWidgets(
    'one root toast stack keeps independent origins for nested callers',
    (tester) async {
      await tester.pumpWidget(
        _app(
          LicoToastHost(
            child: Column(
              children: [
                _card.wrap(const SizedBox(key: Key('one'))),
                const SizedBox(key: Key('two')),
              ],
            ),
          ),
        ),
      );
      for (final id in ['one', 'two']) {
        showLicoToast(tester.element(find.byKey(Key(id))), message: id);
      }
      await tester.pumpAndSettle();
      expect(
        LayoutGlass.capture(tester.element(find.text('one'))).layout,
        GlassLayout.card,
      );
      expect(
        LayoutGlass.capture(tester.element(find.text('two'))).layout,
        GlassLayout.plain,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'an inherited external value wins until removal and never changes a different role',
    (tester) async {
      final parent = AppearancePresetConfig.fromJson(
        extendAppearancePresetDocument({
          'id': 'outside',
          'extends': AppearancePresetIds.starlitGold,
          'tokens': {
            'glass-standard-blur': '12',
            'glass-prompt-fill': '#AE274812',
          },
        }, bundledAppearancePresets),
      ).withSource('external');
      final child = AppearancePresetConfig.fromJson(
        extendAppearancePresetDocument(
          {
            'id': 'nested',
            'extends': 'outside',
            'tokens': {'glass-modal-blur': '0'},
          },
          [...bundledAppearancePresets, parent],
        ),
      );
      Future<void> render(bool external) async {
        final theme = external
            ? buildLicoTheme(
                presetId: 'nested',
                presets: [...bundledAppearancePresets, parent, child],
              )
            : buildLicoTheme();
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            themeAnimationDuration: Duration.zero,
            home: Scaffold(
              body: _card.wrap(
                const Column(
                  children: [
                    LicoPromptBubble(child: Text('Allow')),
                    MessagingGlassOptionCard(child: Text('Transfer')),
                    SizedBox(
                      height: 140,
                      child: LicoGlassDialog(child: Text('Details')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      LicoGlass slab(Type type) => _slab(tester, find.byType(type));
      BackdropFilter dialogBackdrop() => tester.widget<BackdropFilter>(
        find.descendant(
          of: find.byType(LicoGlassDialog),
          matching: find.byType(BackdropFilter),
        ),
      );
      ui.ImageFilter dialogFilter() => dialogBackdrop().filter!;
      await render(true);
      expect(slab(LicoPromptBubble).blurSigma, 12);
      expect(slab(LicoPromptBubble).fill, const Color(0xAE274812));
      expect(slab(MessagingGlassOptionCard).blurSigma, 12);
      expect(dialogBackdrop().enabled, isFalse);
      expect(dialogFilter(), ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0));
      await render(false);
      expect(slab(LicoPromptBubble).blurSigma, 13);
      expect(slab(LicoPromptBubble).fill, const Color(0x7F213447));
      expect(slab(MessagingGlassOptionCard).blurSigma, 10);
      expect(dialogBackdrop().enabled, isTrue);
      expect(dialogFilter(), ui.ImageFilter.blur(sigmaX: 21, sigmaY: 21));
    },
  );

  testWidgets(
    'dialog and Apple popup disable BackdropFilter when blur is zero or highContrast is set',
    (tester) async {
      const zeroBlur = LayoutGlass(
        GlassLayout.card,
        overrides: {
          'card': {
            'dialog.blur': 0.0,
            'applePopup.backdropBlurSigmaX': 0.0,
            'applePopup.backdropBlurSigmaY': 0.0,
          },
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(),
          home: Scaffold(
            body: zeroBlur.wrap(
              Column(
                children: [
                  const SizedBox(
                    height: 120,
                    child: LicoGlassDialog(child: Text('ZeroBlurDialog')),
                  ),
                  ApplePopupSelect<String>(
                    value: 'a',
                    options: const [
                      ApplePopupSelectOption(value: 'a', label: 'OptA'),
                      ApplePopupSelectOption(value: 'b', label: 'OptB'),
                    ],
                    onChanged: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OptA'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BackdropFilter>(
              find.descendant(
                of: find.byType(LicoGlassDialog),
                matching: find.byType(BackdropFilter),
              ),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<BackdropFilter>(
              find.ancestor(
                of: find.text('OptB'),
                matching: find.byType(BackdropFilter),
              ),
            )
            .enabled,
        isFalse,
      );
      await tester.tap(find.text('OptB'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(highContrast: true),
            child: child!,
          ),
          home: Scaffold(
            body: _card.wrap(
              Column(
                children: [
                  const SizedBox(
                    height: 120,
                    child: LicoGlassDialog(child: Text('ContrastDialog')),
                  ),
                  ApplePopupSelect<String>(
                    value: 'a',
                    options: const [
                      ApplePopupSelectOption(value: 'a', label: 'OptA'),
                      ApplePopupSelectOption(value: 'b', label: 'OptB'),
                    ],
                    onChanged: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OptA'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BackdropFilter>(
              find.descendant(
                of: find.byType(LicoGlassDialog),
                matching: find.byType(BackdropFilter),
              ),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<BackdropFilter>(
              find.ancestor(
                of: find.text('OptB'),
                matching: find.byType(BackdropFilter),
              ),
            )
            .enabled,
        isFalse,
      );
    },
  );

  testWidgets(
    'the moving-ground fill remains local and paper never gains a backdrop',
    (tester) async {
      final ground = _Ground();
      addTearDown(ground.glassRegions.dispose);
      Future<void> render(bool dark) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildLicoTheme(
              presetId: AppearancePresetIds.defaultSystem,
              platformBrightness: dark ? Brightness.dark : Brightness.light,
            ),
            themeAnimationDuration: Duration.zero,
            home: Scaffold(
              body: _card.wrap(
                LicoWindowGroundScope(
                  site: ground,
                  paintsGlassSmoke: false,
                  animatesAmbient: true,
                  child: const Center(
                    child: LicoPromptBubble(child: Text('Allow')),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      await render(true);
      final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(filter.enabled, isFalse);
      expect((filter.child! as ColoredBox).color, const Color(0x71264488));
      await render(false);
      expect(find.byType(LicoGlass), findsNothing);
      expect(find.byType(BackdropFilter), findsNothing);
    },
  );
}

final class _Ground extends Fake implements LicoWindowGroundSite {
  @override
  final glassRegions = LicoGlassRegionRegistry();
}
