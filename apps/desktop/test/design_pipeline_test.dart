import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/contracts/appearance/appearance_preset_config.dart';
import 'package:licoup/src/frontend/appearance/appearance_projection_adapter.dart';
import 'package:licoup/src/frontend/appearance/design_inspector.dart';
import 'package:licoup/src/frontend/appearance/design_styles.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_conversation_overlay_glass.dart';
import 'package:licoup/src/frontend/shared/ui/lico_glass.dart';
import 'package:licoup/src/frontend/shared/ui/lico_prompt_bubble.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/platform/appearance/appearance_preset_catalog_service.dart';
import 'package:licoup/src/platform/storage/portable_data_root.dart';
import 'package:licoup/src/presentation/appearance/appearance_projection.dart';

import '../tool/design/catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the catalog rejects duplicate names, cycles, unit mistakes and unsafe overrides',
    () {
      expect(
        () => decodeObject('{"x": 1, "x": 2}', 'example.json'),
        throwsFormatException,
      );
      void reject(Map<String, dynamic> fields) {
        expect(
          () => Catalog(
            {'version': 1},
            {
              'layout.json': {'slot': fields},
            },
          ),
          throwsFormatException,
        );
      }

      reject({
        'x': {'type': 'px', 'ref': 'slot.missing'},
      });
      reject({
        'x': {'type': 'px', 'ref': 'slot.y'},
        'y': {'type': 'px', 'ref': 'slot.x'},
      });
      reject({
        'x': {'type': 'sp', 'ref': 'slot.y'},
        'y': {'type': 'px', 'value': 2},
      });
      reject({
        'x': {'type': 'blur', 'value': 1, 'token': 'glass-geometry'},
      });
      reject({
        'x': {'type': 'alpha', 'value': 1.1},
      });
      reject({
        'x': {'type': 'color', 'value': '#ffffff'},
      });
      reject({
        'x': {'type': 'px', 'value': double.nan},
      });
      reject({
        'x': {'type': 'px', 'value': 1, 'onTap': 'toggle'},
      });
    },
  );

  test(
    'variants inherit missing slots and a replacement ends the inherited path',
    () {
      Catalog palette(String value) => Catalog(
        {'version': 1},
        {
          'primitives.json': {
            'ink': {
              'smoke': {'type': 'color', 'value': value},
            },
          },
          'materials.json': {
            'glass': {
              'wash': {
                'type': 'color',
                'ref': 'ink.smoke',
                'token': 'glass-wash',
              },
            },
          },
          'components.json': {
            'busy': {r'$extends': 'card'},
            'embedded': {
              r'$extends': 'busy',
              'fill': {'type': 'color', 'value': '#00000000'},
            },
            'card': {
              'fill': {'type': 'color', 'ref': 'glass.wash'},
            },
          },
        },
      );
      for (final value in ['#75111420', '#B84D358B']) {
        final c = palette(value);
        expect(c.params['busy.fill']!.value, value);
        expect(c.params['busy.fill']!.token, 'glass-wash');
        expect(c.chain('busy.fill'), [
          'busy.fill',
          'card.fill',
          'glass.wash',
          'ink.smoke',
        ]);
        expect(
          c.dependents('ink.smoke'),
          unorderedEquals(['glass.wash', 'card.fill', 'busy.fill']),
        );
        expect(c.params['embedded.fill']!.value, '#00000000');
        expect(c.params['embedded.fill']!.token, isNull);
      }
    },
  );

  test('component parents cannot cycle, invent slots or change units', () {
    void reject(Map<String, dynamic> groups) {
      expect(
        () => Catalog({'version': 1}, {'components.json': groups}),
        throwsFormatException,
      );
    }

    const base = {
      'fill': {'type': 'color', 'value': '#FFFFFFFF'},
    };
    reject({
      'card': {r'$extends': 'missing'},
    });
    reject({
      'card': {r'$extends': 'sub'},
      'sub': {r'$extends': 'card'},
    });
    reject({
      'card': base,
      'sub': {
        r'$extends': 'card',
        'flll': {'type': 'color', 'value': '#FFFFFF00'},
      },
    });
    reject({
      'card': base,
      'sub': {
        r'$extends': 'card',
        'fill': {'type': 'px', 'value': 1},
      },
    });
  });

  test(
    'theme override follows the prompt variants without changing the primitive or overlays',
    () {
      final config = AppearancePresetConfig.fromJson(
        extendAppearancePresetDocument({
          'id': 'preview',
          'extends': AppearancePresetIds.starlitGold,
          'tokens': {'glass-prompt-fill': '#BE214384'},
        }, bundledAppearancePresets),
      ).withSource('external');
      final styles = buildLicoTheme(
        presetId: 'preview',
        presets: [...bundledAppearancePresets, config],
      ).extension<DesignStyles>()!;
      final initial = buildLicoTheme().extension<DesignStyles>()!;
      expect(styles.promptGlass.fill, const Color(0xBE214384));
      expect(styles.promptContrast.fill, styles.promptGlass.fill);
      expect(styles.promptContrast.sheenEnabled, isFalse);
      expect(styles.promptGlass.sheenEnabled, isTrue);
      expect(styles.promptGlass.ambientFill, initial.promptGlass.ambientFill);
      expect(styles.overlayStandardFill, initial.overlayStandardFill);
      expect(
        styles.trace('promptBase.smoke')['value'],
        initial.trace('promptBase.smoke')['value'],
      );
      expect(styles.trace('glass-prompt-fill')['source'], 'external:preview');
      final trace = styles.trace('promptContrast.fill');
      expect(trace['chain'], [
        'promptContrast.fill',
        'promptGlass.fill',
        'prompt.darkFill',
        'glass.promptFill',
        'promptBase.smoke',
      ]);
      expect(trace['definition'], 'design/primitives.json#promptBase.smoke');
      expect(trace['source'], 'external:preview');
    },
  );

  test(
    'system selects a fixed palette before a resource supplies materials',
    () {
      final projection = AppearanceProjection(
        presetId: AppearancePresetIds.defaultSystem,
        planTokens: const {'glass-standard-blur': '13'},
        presets: [
          for (final config in bundledAppearancePresets)
            AppearancePresetProjection(
              id: config.id,
              label: config.labelFor(),
              modeId: config.mode.id,
              lightPresetId: config.lightPresetId,
              darkPresetId: config.darkPresetId,
              tokens: [
                for (final e in config.tokens.entries)
                  AppearanceTokenProjection(
                    name: e.key,
                    value: e.value,
                    source: config.sourceOf(e.key),
                  ),
              ],
            ),
        ],
      );
      for (final mode in Brightness.values) {
        final styles = buildAppearanceTheme(
          projection,
          platformBrightness: mode,
        ).extension<DesignStyles>()!;
        final data = styles.trace('prompt.blur');
        expect(data['source'], 'resource');
        expect(
          data['resolved'],
          mode == Brightness.dark
              ? AppearancePresetIds.starlitGold
              : AppearancePresetIds.taroWaffle,
        );
        expect(styles.promptBlur, 13);
        expect(styles.overlayStandardBlur, 13);
        expect(styles.overlayFrostedBlur, 18);
        expect(styles.trace('glass-standard-blur')['value'], 13);
        expect(styles.trace('hover-overlay')['renderedArgb'], isA<int>());
      }
    },
  );

  test(
    'inheritance is independent of filenames and rejects the entire cycle',
    () async {
      final dir = await Directory.systemTemp.createTemp('inheritance-');
      addTearDown(() => dir.delete(recursive: true));
      const service = AppearancePresetCatalogService();
      final data = PortableDataRoot(dataDirectoryOverride: dir);
      final folder = await service.presetsDirectory(data);
      await folder.create(recursive: true);
      Future<void> put(
        String id,
        String base, [
        Map<String, String>? tokens,
      ]) async {
        await File('${folder.path}/$id.json').writeAsString(
          jsonEncode({'id': id, 'extends': base, 'tokens': ?tokens}),
        );
      }

      await put('aaa', 'zzz');
      await put('zzz', AppearancePresetIds.starlitGold, {
        'glass-standard-blur': '14',
      });
      var result = await service.loadCatalog(data);
      expect(result.problems, isEmpty);
      final derived = result.configs.singleWhere((x) => x.id == 'aaa');
      expect(
        derived.sourceOf('glass-standard-blur'),
        'external:zzz → inherited:aaa',
      );
      expect(derived.tokens['glass-standard-blur'], '14');
      await put('zzz', 'aaa');
      result = await service.loadCatalog(data);
      expect(result.failedIds, {'aaa', 'zzz'});
      expect(result.problems, everyElement(contains('cycle')));
      await put('zzz', AppearancePresetIds.starlitGold, {
        'glass-standard-blur': '99',
      });
      result = await service.loadCatalog(data);
      expect(result.failedIds, {'aaa', 'zzz'});
      expect(result.problems, everyElement(contains('glass-standard-blur')));
    },
  );

  test(
    'compiled and hydrated values preserve their original distinction',
    () async {
      expect(
        builtInAppearancePresetConfigs.last.tokens['selected-surface'],
        '#1d1b27',
      );
      expect(
        bundledAppearancePresets.last.tokens['selected-surface'],
        'rgba(184, 164, 255, 0.14)',
      );
      for (final (i, path) in builtInAppearancePresetAssetPaths.indexed) {
        final parsed = AppearancePresetConfig.fromJson(
          jsonDecode(await rootBundle.loadString(path)),
        );
        final bundled = bundledAppearancePresets[i];
        final startup = builtInAppearancePresetConfigs[i];
        expect(bundled.id, parsed.id);
        expect(bundled.mode, parsed.mode);
        expect(bundled.tokens, parsed.tokens);
        expect(bundled.label, parsed.label);
        expect(bundled.lightPresetId, parsed.lightPresetId);
        expect(bundled.darkPresetId, parsed.darkPresetId);
        final expected = {...parsed.tokens}
          ..remove('selection-ink')
          ..remove('text-on-selection');
        if (parsed.mode == AppearancePresetMode.dark) {
          expected['selected-surface'] = '#1d1b27';
        }
        expect(startup.tokens, expected);
      }
    },
  );

  testWidgets(
    'file override reaches only the bound material, with provenance',
    (tester) async {
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('theme-'),
      );
      final data = PortableDataRoot(dataDirectoryOverride: dir!);
      addTearDown(() => dir.delete(recursive: true));
      const service = AppearancePresetCatalogService();
      final themes = await tester.runAsync(
        () => service.presetsDirectory(data),
      );
      final custom = File('${themes!.path}/theme.json');
      Future<void> render(String? blur) async {
        final catalog = await tester.runAsync(() async {
          await themes.create(recursive: true);
          if (blur == null) {
            await custom.delete();
          } else {
            await custom.writeAsString(
              jsonEncode({
                'id': 'audition',
                'extends': AppearancePresetIds.starlitGold,
                'tokens': {'glass-popover-blur': blur},
              }),
            );
          }
          return service.loadCatalog(data);
        });
        expect(catalog!.problems, isEmpty);
        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: buildLicoTheme(
              presetId: blur == null
                  ? AppearancePresetIds.starlitGold
                  : 'audition',
              presets: catalog.configs,
            ),
            home: const Scaffold(
              body: Column(
                children: [
                  MessagingConversationOverlayGlass(
                    borderRadius: BorderRadius.zero,
                    child: SizedBox.square(dimension: 32),
                  ),
                  MessagingConversationOverlayGlass(
                    frostedPopover: true,
                    borderRadius: BorderRadius.zero,
                    child: SizedBox.square(dimension: 32),
                  ),
                  LicoPromptBubble(child: Text('Example')),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        final widgets = tester
            .widgetList<LicoGlass>(find.byType(LicoGlass))
            .toList();
        expect(widgets.map((w) => w.blurSigma), [
          12,
          blur == null ? 18 : double.parse(blur),
          12,
        ]);
        final trace = tester
            .element(find.byType(LicoPromptBubble))
            .designStyles
            .trace('overlay.frostedBlur');
        expect(
          trace['source'],
          blur == null ? 'design catalog' : 'external:audition',
        );
        expect(trace['chain'], ['overlay.frostedBlur', 'glass.popoverBlur']);
        final root = tester.binding.rootElement!;
        final live = inspectDesign(root, 'overlay.frostedBlur');
        final surface = (live['surfaces'] as List).single as Map;
        expect(surface['effectiveBlur'], blur == null ? 18 : 16);
        expect((live['themes'] as List).last['source'], trace['source']);
        expect(tester.takeException(), isNull);
      }

      await render('16');
      await render(null);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLicoTheme(),
          home: const MediaQuery(
            data: MediaQueryData(highContrast: true),
            child: MessagingConversationOverlayGlass(
              frostedPopover: true,
              borderRadius: BorderRadius.zero,
              child: SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pump();
      final output = inspectDesign(
        tester.binding.rootElement!,
        'overlay.frostedBlur',
      );
      final decision = (output['surfaces'] as List).single as Map;
      expect(decision['fallback'], 'high contrast');
      expect(decision['effectiveBlur'], 0);
      expect(
        tester.widget<BackdropFilter>(find.byType(BackdropFilter)).enabled,
        isFalse,
      );
    },
  );
}
