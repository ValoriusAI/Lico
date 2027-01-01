import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/contracts/appearance/appearance_preset_config.dart';
import 'package:licoup/src/frontend/shared/ui/lico_ambient_clock.dart';
import 'package:licoup/src/frontend/shared/ui/lico_ambient_interaction.dart';
import 'package:licoup/src/frontend/shared/ui/lico_galaxy.dart';
import 'package:licoup/src/frontend/shared/ui/lico_window_ground.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

void main() {
  group('ambient-effect preset token', () {
    AppearancePresetConfig starlit() => builtInAppearancePresetConfigs
        .firstWhere((preset) => preset.id == AppearancePresetIds.starlitGold);

    test('explicit none token resolves to none', () {
      // A fixed preset that omits `ambient-effect` inherits the mode base
      // preset's token, so opting out is explicit.
      final custom = AppearancePresetConfig.fromJson({
        'schemaVersion': 2,
        'id': 'plain-mirror',
        'label': {'en': 'Plain mirror', 'zh-CN': '素镜'},
        'mode': 'dark',
        'tokens': {...starlit().tokens, 'ambient-effect': 'none'},
      });
      expect(
        licoColorsFor(
          custom.id,
          presets: [...builtInAppearancePresetConfigs, custom],
        ).ambientEffect,
        LicoAmbientEffect.none,
      );
    });

    test('starfield token resolves to starfield', () {
      expect(
        licoColorsFor(AppearancePresetIds.starlitGold).ambientEffect,
        LicoAmbientEffect.starfield,
      );
      final custom = AppearancePresetConfig.fromJson({
        'schemaVersion': 2,
        'id': 'starlit-mirror',
        'label': {'en': 'Starlit mirror', 'zh-CN': '星镜'},
        'mode': 'dark',
        'tokens': {...starlit().tokens},
      });
      expect(
        licoColorsFor(
          custom.id,
          presets: [...builtInAppearancePresetConfigs, custom],
        ).ambientEffect,
        LicoAmbientEffect.starfield,
      );
    });

    test('unknown token value fails preset validation', () {
      final result = validateAppearancePresetConfig({
        'schemaVersion': 2,
        'id': 'starlit-broken',
        'label': {'en': 'Broken', 'zh-CN': '损坏'},
        'mode': 'dark',
        'tokens': {...starlit().tokens, 'ambient-effect': 'meteor'},
      });
      expect(result.ok, isFalse);
      expect(result.errors.join('\n'), contains('tokens.ambient-effect'));
    });
  });

  group('LicoGalaxyUniforms', () {
    test('packs every shader input in declaration order', () {
      final values = LicoGalaxyUniforms.pack(
        size: const Size(1226, 872),
        dpr: 2,
        time: 42.5,
        glassRects: [
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(10, 10, 800, 800),
            const Radius.circular(14),
          ),
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(816, 10, 1216, 800),
            const Radius.circular(14),
          ),
        ],
        trail: [(x: 100.0, y: 200.0, amp: 0.5), (x: 90.0, y: 190.0, amp: 0.25)],
        parallax: const Offset(3, -2),
      );
      expect(values.length, LicoGalaxyUniforms.floatCount);
      expect(values.sublist(0, 5), [1226, 872, 2, 42.5, 2]);
      expect(values.sublist(5, 13), [10, 10, 800, 800, 816, 10, 1216, 800]);
      expect(values.sublist(13, 21), [0, 0, 0, 0, 0, 0, 0, 0]);
      expect(values.sublist(21, 25), [14, 14, 0, 0]);
      expect(values.sublist(25, 33), [100, 200, 0.5, 0, 90, 190, 0.25, 0]);
      expect(values.sublist(49, 53), [3, -2, 0, 0]);
    });
  });

  group('LicoGalaxyTrail', () {
    test('a still pointer raises the newest slot past 0.95 in 0.3 s', () {
      final trail = LicoGalaxyTrail();
      final t0 = Duration.zero;
      for (var ms = 0; ms <= 300; ms += 16) {
        trail.recordHover(
          const Offset(300, 300),
          t0 + Duration(milliseconds: ms),
        );
        trail.advance(0.016);
      }
      expect(trail.newestAmplitude, greaterThanOrEqualTo(0.95));
      expect(trail.points[1].amp, 0);
    });

    test('movement past 24 pt pushes a new slot and the old one eases out', () {
      final trail = LicoGalaxyTrail();
      final t0 = Duration.zero;
      for (var ms = 0; ms <= 200; ms += 16) {
        trail.recordHover(
          const Offset(300, 300),
          t0 + Duration(milliseconds: ms),
        );
        trail.advance(0.016);
      }
      trail.recordHover(
        const Offset(400, 300),
        const Duration(milliseconds: 216),
      );
      trail.advance(0.016);
      // The previous hotspot stays recorded as the second slot.
      expect(trail.points[0].x, 400);
      expect(trail.points[1].x, 300);
      // All slots settle under 2% within 1.5 s of the exit.
      trail.recordExit();
      for (var i = 0; i < (1500 / 16).round(); i++) {
        trail.advance(0.016);
      }
      for (final p in trail.points) {
        expect(p.amp.abs(), lessThan(0.02));
      }
    });

    test('amplitude never exceeds 1 and converges for any frame step', () {
      for (final dt in [0.5, 0.1, 1.0 / 30.0]) {
        final trail = LicoGalaxyTrail();
        trail.recordHover(const Offset(50, 50), Duration.zero);
        var steps = 0;
        while (steps < 40) {
          trail.recordHover(
            const Offset(50, 50),
            Duration(milliseconds: (dt * 1000 * steps).round()),
          );
          trail.advance(dt);
          expect(trail.newestAmplitude, inInclusiveRange(0, 1));
          steps++;
        }
        expect(trail.newestAmplitude, greaterThan(0.99));
      }
    });

    test('a random dt sequence keeps every slot amplitude within [0, 1]', () {
      final trail = LicoGalaxyTrail();
      final random = math.Random(7);
      var ms = 0;
      for (var i = 0; i < 200; i++) {
        ms += (random.nextDouble() * 500).round();
        trail.recordHover(
          Offset(50.0 + i * 3, 60.0 + i * 2),
          Duration(milliseconds: ms),
        );
        trail.advance(random.nextDouble() * 0.5);
        for (final p in trail.points) {
          expect(p.amp, inInclusiveRange(0, 1));
        }
      }
    });

    test('a single 1.5 s step settles the whole train after exit', () {
      final trail = LicoGalaxyTrail();
      trail.recordHover(const Offset(50, 50), Duration.zero);
      trail.advance(0.016);
      trail.recordExit();
      trail.advance(1.5);
      for (final p in trail.points) {
        expect(p.amp.abs(), lessThan(0.02));
      }
    });
  });

  group('licoDampedSpringStep', () {
    test('converges toward the target without overshoot at dt = 0.5', () {
      var error = -1.0;
      var velocity = 0.0;
      for (var i = 0; i < 60; i++) {
        final (e, v) = licoDampedSpringStep(
          error,
          velocity,
          omega: 6.0,
          dt: 0.5,
        );
        error = e;
        velocity = v;
        // Critically damped: the error stays on its own side of zero.
        expect(error, lessThanOrEqualTo(0));
      }
      expect(error.abs(), lessThan(0.01));
    });
  });
  group('LicoGalaxy', () {
    const paintKey = Key('lico-galaxy-paint');

    Widget scene({
      required String presetId,
      bool reduced = true,
      LicoWindowGroundSite? site,
    }) => MaterialApp(
      theme: buildLicoTheme(
        presetId: presetId,
        platformBrightness: Brightness.dark,
      ),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: SizedBox.expand(child: LicoGalaxy(site: site)),
      ),
    );

    Future<Uint8List> capture(WidgetTester tester) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.descendant(
          of: find.byType(LicoGalaxy),
          matching: find.byType(RepaintBoundary),
        ),
      );
      final image = boundary.toImageSync();
      final data = await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.png),
      );
      image.dispose();
      return data!.buffer.asUint8List();
    }

    Widget ground() => MaterialApp(
      theme: buildLicoTheme(
        presetId: AppearancePresetIds.starlitGold,
        platformBrightness: Brightness.dark,
      ),
      home: const Center(
        child: SizedBox(
          width: 120,
          height: 80,
          child: LicoWindowGround(
            color: Colors.black,
            child: SizedBox.expand(),
          ),
        ),
      ),
    );

    testWidgets('inactive startup paints the loaded sky without a tick', (
      tester,
    ) async {
      final lifecycle = tester.binding.handleAppLifecycleStateChanged;
      addTearDown(() => lifecycle(AppLifecycleState.resumed));
      lifecycle(AppLifecycleState.inactive);
      await tester.pumpWidget(ground());
      await tester.runAsync(LicoGalaxyProgram.ensureLoaded);
      await tester.pump();
      final painter =
          tester.widget<CustomPaint>(find.byKey(paintKey)).painter!
              as LicoGalaxyPainter;
      expect(painter.shader, isNotNull);
      expect(painter.clock.value, 0);
      expect(LicoAmbientClock.shared.subscriberCount, 0);
      final sky = await capture(tester);
      tester
          .renderObject<RenderCustomPaint>(find.byKey(paintKey))
          .markNeedsPaint();
      await tester.pump();
      expect(await capture(tester), orderedEquals(sky));
    });

    testWidgets(
      'inactive sky holds motion and glass while another subscriber ticks',
      (tester) async {
        final lifecycle = tester.binding.handleAppLifecycleStateChanged;
        final shared = LicoAmbientClock.shared;
        addTearDown(() => lifecycle(AppLifecycleState.resumed));
        await tester.pumpWidget(ground());
        await tester.runAsync(LicoGalaxyProgram.ensureLoaded);
        await tester.pump();
        final painter =
            tester.widget<CustomPaint>(find.byKey(paintKey)).painter!
                as LicoGalaxyPainter;
        final pointer = painter.site!.interaction.pointer;
        final interval = LicoGalaxyPainter.frameInterval;
        pointer.value = const Offset(10, 20);
        await tester.pump(interval * 3);
        final before = painter.clock.value;
        final phase = shared.value;
        final position = painter.parallax();
        final points = painter.trail.points;
        final image = await capture(tester);
        expect(before, greaterThan(0));
        expect(painter.site!.animatesAmbient, isTrue);
        expect(painter.site!.paintsGlassSmoke, isTrue);
        shared.acquire();
        try {
          lifecycle(AppLifecycleState.inactive);
          pointer.value = const Offset(90, 50);
          await tester.pump(const Duration(seconds: 10));
          expect(shared.value, greaterThan(phase));
          expect(shared.subscriberCount, 1);
        } finally {
          shared.release();
        }
        expect(painter.clock.value, before);
        expect(painter.parallax(), position);
        expect(painter.trail.points, points);
        expect(painter.site!.animatesAmbient, isTrue);
        expect(painter.site!.paintsGlassSmoke, isTrue);
        expect(await capture(tester), orderedEquals(image));
        lifecycle(AppLifecycleState.resumed);
        await tester.pump(interval);
        expect(
          painter.clock.value,
          closeTo(before + interval.inMicroseconds / 1e6, 1e-9),
        );
        expect(painter.trail.points.first.x, 90);
        expect(painter.trail.points.first.amp, inExclusiveRange(0, 0.5));
      },
    );

    testWidgets('only sustained inter-tick content retains a sky image', (
      tester,
    ) async {
      await tester.pumpWidget(ground());
      await tester.runAsync(LicoGalaxyProgram.ensureLoaded);
      final painter =
          tester.widget<CustomPaint>(find.byKey(paintKey)).painter!
              as LicoGalaxyPainter;
      final lifecycle = tester.binding.handleAppLifecycleStateChanged;
      addTearDown(() => lifecycle(AppLifecycleState.resumed));
      Future<void> tick({bool extra = false}) async {
        if (extra) {
          tester.binding.scheduleFrame();
          await tester.pump();
        }
        await tester.pump(LicoGalaxyPainter.frameInterval);
      }

      void check(bool retained) {
        final canvas = TestRecordingCanvas();
        painter.paint(canvas, const Size(120, 80));
        final images = canvas.invocations.where(
          (call) => call.invocation.memberName == #drawImage,
        );
        expect(images.length, retained ? 1 : 0);
        if (retained) {
          final image =
              images.single.invocation.positionalArguments.first as ui.Image;
          expect(image.width, (120 * painter.dpr).ceil());
          expect(image.debugDisposed, isTrue);
        } else {
          expect(canvas.invocations.single.invocation.memberName, #drawRect);
        }
      }

      for (var i = 0; i < 3; i++) {
        await tick();
      }
      check(false);
      await tick(extra: true);
      check(false);
      await tick(extra: true);
      check(true);
      await tick();
      check(true);
      await tick();
      check(false);
      await tick(extra: true);
      await tick(extra: true);
      check(true);
      lifecycle(AppLifecycleState.inactive);
      await tester.pump();
      check(false);
      lifecycle(AppLifecycleState.resumed);
      await tick();
      check(false);
    });

    testWidgets('a week-old sky advances on consecutive ambient ticks', (
      tester,
    ) async {
      await tester.pumpWidget(ground());
      await tester.runAsync(() async {
        LicoAmbientClock.shared.value += const Duration(days: 7);
        final loaded = await LicoGalaxyProgram.createExtendedShader();
        loaded!.dispose();
      });
      await tester.pump();
      final painter =
          tester.widget<CustomPaint>(find.byKey(paintKey)).painter!
              as LicoGalaxyPainter;
      expect(painter.extendedShader, isNotNull);
      var previous = await capture(tester);
      for (var i = 0; i < 4; i++) {
        await tester.pump(LicoGalaxyPainter.frameInterval);
        final next = await capture(tester);
        expect(listEquals(previous, next), isFalse);
        previous = next;
      }
    });

    testWidgets('none renders no galaxy paint', (tester) async {
      await tester.pumpWidget(scene(presetId: AppearancePresetIds.taroWaffle));
      expect(find.byType(LicoGalaxy), findsOneWidget);
      expect(find.byKey(paintKey), findsNothing);
    });

    testWidgets('the galaxy paints inside the shared wrappers', (tester) async {
      await tester.pumpWidget(scene(presetId: AppearancePresetIds.starlitGold));
      expect(find.byKey(paintKey), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byKey(paintKey),
          matching: find.byType(IgnorePointer),
        ),
        findsWidgets,
      );
      expect(
        find.ancestor(
          of: find.byKey(paintKey),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
      expect(
        find.ancestor(
          of: find.byKey(paintKey),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );
      // The galaxy owns the ambient layer outright.
      expect(find.byType(LicoGalaxy), findsWidgets);
    });

    testWidgets('reduced motion stops the ticker and paints a static sky', (
      tester,
    ) async {
      await tester.pumpWidget(scene(presetId: AppearancePresetIds.starlitGold));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final first = await capture(tester);
      await tester.pump(const Duration(seconds: 2));
      final second = await capture(tester);
      expect(tester.binding.transientCallbackCount, 0);
      expect(listEquals(first, second), isTrue);
    });

    testWidgets('motion allowed ticks the sky within the repaint cadence '
        'cap', (tester) async {
      await tester.pumpWidget(
        scene(presetId: AppearancePresetIds.starlitGold, reduced: false),
      );
      expect(LicoAmbientClock.shared.isRunning, isTrue);

      var repaints = 0;
      final painter =
          tester.widget<CustomPaint>(find.byKey(paintKey)).painter!
              as LicoGalaxyPainter;
      void countRepaint() => repaints++;
      painter.clock.addListener(countRepaint);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      painter.clock.removeListener(countRepaint);
      // One second of ticking may schedule at most 30 repaints.
      expect(repaints, lessThanOrEqualTo(LicoGalaxyPainter.maxFramesPerSecond));
      expect(repaints, greaterThan(0));
    });

    testWidgets(
      'an ambient tick between layout invalidation and repaint is safe',
      (tester) async {
        await tester.pumpWidget(
          scene(presetId: AppearancePresetIds.starlitGold, reduced: false),
        );
        final clock = LicoAmbientClock.shared;
        expect(clock.isRunning, isTrue);
        tester
            .renderObject<RenderBox>(find.byType(LicoGalaxy))
            .markNeedsLayout();
        clock.value += const Duration(milliseconds: 34);
        expect(tester.takeException(), isNull);
        await tester.pump();
        expect(tester.getSize(find.byKey(paintKey)), isNot(Size.zero));
      },
    );

    testWidgets('the same size reproduces the same sky', (tester) async {
      await tester.pumpWidget(scene(presetId: AppearancePresetIds.starlitGold));
      final first = await capture(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(scene(presetId: AppearancePresetIds.starlitGold));
      final second = await capture(tester);
      expect(listEquals(first, second), isTrue);
    });

    testWidgets(
      'pointer motion repaints only on a tick, with the latest sample',
      (tester) async {
        final interaction = LicoAmbientInteraction();
        addTearDown(interaction.dispose);
        final site = _FakeGroundSite(interaction);
        await tester.pumpWidget(
          scene(
            presetId: AppearancePresetIds.starlitGold,
            site: site,
            reduced: false,
          ),
        );
        await tester.pump();
        final render = tester.renderObject<RenderCustomPaint>(
          find.byKey(paintKey),
        );
        final painter = render.painter! as LicoGalaxyPainter;
        var repaints = 0;
        void record() => repaints++;
        painter.addListener(record);
        interaction.pointer.value = const Offset(40, 50);
        interaction.pointer.value = const Offset(160, 110);
        expect(render.debugNeedsPaint, isFalse);
        expect(repaints, 0);
        expect(painter.trail.newestAmplitude, 0);
        await tester.pump(LicoGalaxyPainter.frameInterval);
        painter.removeListener(record);
        expect(repaints, 1);
        expect(painter.trail.points.first.x, 160);
        expect(painter.trail.newestAmplitude, greaterThan(0));
        expect(painter.parallax().dx, greaterThan(0));
      },
    );

    testWidgets('reduced motion ignores the pointer', (tester) async {
      final interaction = LicoAmbientInteraction();
      addTearDown(interaction.dispose);
      final site = _FakeGroundSite(interaction);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(
            presetId: AppearancePresetIds.starlitGold,
            platformBrightness: Brightness.dark,
          ),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: SizedBox.expand(child: LicoGalaxy(site: site)),
          ),
        ),
      );
      final idle = await capture(tester);
      interaction.pointer.value = const Offset(320, 280);
      expect(
        tester
            .renderObject<RenderCustomPaint>(find.byKey(paintKey))
            .debugNeedsPaint,
        isFalse,
      );
      await tester.pump();
      expect(listEquals(idle, await capture(tester)), isTrue);
    });
  });

  group('window ground ambient ownership', () {
    const paintKey = Key('lico-galaxy-paint');

    Widget nested() => MaterialApp(
      theme: buildLicoTheme(
        presetId: AppearancePresetIds.starlitGold,
        platformBrightness: Brightness.dark,
      ),
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: LicoWindowGround(
          color: const Color(0xFF0B0B0E),
          child: LicoWindowGround(
            color: const Color(0x00000000),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );

    testWidgets('a nested ground mounts no second ambient layer', (
      tester,
    ) async {
      await tester.pumpWidget(nested());
      expect(find.byType(LicoGalaxy), findsOneWidget);
      expect(find.byKey(paintKey), findsOneWidget);
    });
  });

  group('paintsGlassSmoke', () {
    testWidgets('tracks the shader program availability', (tester) async {
      // The shader loads in this environment, so the flag mirrors it;
      // with the program absent the same getter returns false.
      final expected =
          LicoGalaxyProgram.isLoaded &&
          licoColorsFor(AppearancePresetIds.starlitGold).ambientEffect ==
              LicoAmbientEffect.starfield;
      bool? flag;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(
            presetId: AppearancePresetIds.starlitGold,
            platformBrightness: Brightness.dark,
          ),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: LicoWindowGround(
              color: const Color(0xFF0B0B0E),
              child: Builder(
                builder: (context) {
                  flag = LicoWindowGroundScope.paintsGlassSmokeOf(context);
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      );
      expect(flag, expected);
    });
  });
}

/// Minimal [LicoWindowGroundSite] for ungrounded galaxy tests: carries the
/// pointer input but no render box, so no glass regions resolve.
final class _FakeGroundSite implements LicoWindowGroundSite {
  _FakeGroundSite(this.interaction);

  @override
  final LicoAmbientInteraction interaction;

  @override
  final LicoGlassRegionRegistry glassRegions = LicoGlassRegionRegistry();

  @override
  RenderBox? get renderBox => null;

  @override
  bool get paintsGlassSmoke => false;

  @override
  bool get animatesAmbient => false;
}
