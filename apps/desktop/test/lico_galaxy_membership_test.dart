import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/frontend/shared/ui/lico_galaxy.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass_region.dart';
import 'package:licoup/src/frontend/shared/ui/lico_window_ground.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

void main() {
  for (final mode in ['live', 'reduced', 'inactive']) {
    for (final mount in [true, false]) {
      testWidgets(
        '$mode sky updates in the first frame of ${mount ? 'mount' : 'removal'}',
        (tester) async {
          final visible = ValueNotifier(!mount);
          addTearDown(visible.dispose);
          await tester.runAsync(LicoGalaxyProgram.ensureLoaded);
          await tester.pumpWidget(
            MaterialApp(
              theme: buildLicoTheme(platformBrightness: Brightness.dark),
              home: MediaQuery(
                data: MediaQueryData(disableAnimations: mode == 'reduced'),
                child: Center(
                  child: SizedBox(
                    width: 120,
                    height: 80,
                    child: LicoWindowGround(
                      color: Colors.black,
                      child: ValueListenableBuilder(
                        valueListenable: visible,
                        builder: (_, show, _) => show
                            ? const LicoGlassRegion(
                                borderRadius: BorderRadius.zero,
                                child: SizedBox.expand(),
                              )
                            : const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          if (mode == 'inactive') {
            final lifecycle = tester.binding.handleAppLifecycleStateChanged;
            addTearDown(() => lifecycle(AppLifecycleState.resumed));
            lifecycle(AppLifecycleState.inactive);
          }
          final paint = tester.renderObject<RenderCustomPaint>(
            find.byKey(const Key('lico-galaxy-paint')),
          );
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.descendant(
              of: find.byType(LicoGalaxy),
              matching: find.byType(RepaintBoundary),
            ),
          );
          Future<Uint8List> pixels() async {
            final image = (boundary.debugLayer! as OffsetLayer).toImageSync(
              Offset.zero & boundary.size,
            );
            final bytes = await tester.runAsync(
              () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
            );
            image.dispose();
            return bytes!.buffer.asUint8List();
          }

          await tester.pump();
          final initial = await pixels();
          visible.value = mount;
          await tester.pump();
          final first = await pixels();
          final picture = (boundary.debugLayer! as OffsetLayer).firstChild;
          await tester.pump();
          expect(
            (boundary.debugLayer! as OffsetLayer).firstChild,
            same(picture),
          );
          paint.markNeedsPaint();
          await tester.pump();
          final refreshed = await pixels();
          expect(listEquals(initial, refreshed), isFalse);
          expect(listEquals(first, refreshed), isTrue);
        },
      );
    }
  }
}
