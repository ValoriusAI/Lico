import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/frontend/shared/ui/lico_galaxy.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass_region.dart';
import 'package:licoup/src/frontend/shared/ui/lico_window_ground.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

enum _Change { size, position, radius, ancestor, scroll }

enum _Mode { reduced, live, inactive }

void main() {
  for (final mode in _Mode.values) {
    for (final change in _Change.values) {
      testWidgets('${mode.name} sky follows ${change.name} exactly once', (
        tester,
      ) async {
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        final shifted = ValueNotifier(false);
        addTearDown(shifted.dispose);
        final translated = ValueNotifier(false);
        addTearDown(translated.dispose);
        final slab = ValueListenableBuilder(
          valueListenable: shifted,
          builder: (_, moved, _) => Padding(
            padding: EdgeInsets.only(
              left: moved && change == _Change.position ? 20 : 0,
            ),
            child: LicoGlassRegion(
              borderRadius: BorderRadius.circular(
                moved && change == _Change.radius ? 22 : 4,
              ),
              child: SizedBox(
                width: moved && change == _Change.size ? 84 : 64,
                height: 48,
              ),
            ),
          ),
        );
        await tester.runAsync(LicoGalaxyProgram.ensureLoaded);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildLicoTheme(platformBrightness: Brightness.dark),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: mode == _Mode.reduced),
              child: Center(
                child: SizedBox(
                  width: 160,
                  height: 100,
                  child: LicoWindowGround(
                    color: Colors.black,
                    child: SingleChildScrollView(
                      controller: scroll,
                      child: SizedBox(
                        height: 180,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ValueListenableBuilder(
                            valueListenable: translated,
                            builder: (_, moved, child) => Transform.translate(
                              offset: Offset(
                                moved && change == _Change.ancestor ? 16 : 0,
                                0,
                              ),
                              child: child,
                            ),
                            child: RepaintBoundary(child: slab),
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
        final paint = tester.renderObject<RenderCustomPaint>(
          find.byKey(const Key('lico-galaxy-paint')),
        );
        final painter = paint.painter! as LicoGalaxyPainter;
        expect(painter.shader, isNotNull);
        if (mode == _Mode.inactive) {
          final lifecycle = tester.binding.handleAppLifecycleStateChanged;
          addTearDown(() => lifecycle(AppLifecycleState.resumed));
          painter.site!.interaction.pointer.value = const Offset(50, 20);
          await tester.pump(LicoGalaxyPainter.frameInterval * 2);
          lifecycle(AppLifecycleState.inactive);
        }
        await tester.pump();
        final phase = painter.clock.value;
        final points = painter.trail.points;
        final parallax = painter.parallax();
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.descendant(
            of: find.byType(LicoGalaxy),
            matching: find.byType(RepaintBoundary),
          ),
        );
        Layer? picture() => (boundary.debugLayer! as OffsetLayer).firstChild;
        var last = picture();
        expect(last, isNotNull);
        var paints = 0;
        Future<void> frame() async {
          await tester.pump();
          if (last != picture()) paints++;
          last = picture();
        }

        await frame();
        await frame();
        expect(paints, 0);
        if (change == _Change.scroll) {
          scroll.jumpTo(35);
        } else if (change == _Change.ancestor) {
          translated.value = true;
        } else {
          shifted.value = true;
        }
        await frame();
        await frame();
        await frame();
        if (mode == _Mode.live) {
          expect(paints, 0);
          await tester.pump(LicoGalaxyPainter.frameInterval);
          expect(picture(), isNot(same(last)));
          return;
        }
        expect(paints, 1);
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(painter.clock.value, phase);
        expect(painter.trail.points, points);
        expect(painter.parallax(), parallax);
      });
    }
  }
}
