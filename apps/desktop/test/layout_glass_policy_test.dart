import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/frontend/appearance/layout_glass.g.dart';

import '../tool/design/catalog.dart';
import '../tool/design/glass.dart';

void main() {
  late Catalog catalog;
  late Json config;
  late Json sites;
  setUp(() {
    catalog = Catalog.load();
    config = readObject('design/glass.json');
    sites = readObject('design/glass_sites.json');
  });

  GlassCatalog compile() => GlassCatalog(catalog, config, sites);
  Json diff(String layout) => object(config['layouts'][layout], layout);
  void reject(String reason) {
    expect(
      compile,
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'reason',
          contains(reason),
        ),
      ),
    );
  }

  test(
    'defaults are sparse and the eight routes keep their original consumers',
    () {
      final glass = compile();
      expect(
        glass.overrides.keys,
        unorderedEquals([
          'card',
          'plain',
          'dashboardMobile',
          'desktop',
          'desktopMobile',
        ]),
      );
      expect(
        layoutGlassOverrides.keys,
        unorderedEquals(
          glass.overrides.keys.where((key) => glass.overrides[key]!.isNotEmpty),
        ),
      );
      expect(glass.tokens, layoutGlassTokens);
      expect(glass.tokens.values.toSet(), catalog.exposed.keys.toSet());
      expect(glass.tokens['dialog.blur'], 'glass-modal-blur');
      expect(glass.tokens['prompt.ambientFill'], 'glass-prompt-ambient');
      expect(glass.tokens['prompt.fill'], 'glass-prompt-fill');
      expect(glass.tokens['smallFallback.blur'], 'glass-small-blur');
      for (final role in [
        'runtimePopover',
        'permissionPopover',
        'floatingComposer',
      ]) {
        expect(glass.tokens['$role.blur'], 'glass-popover-blur');
        expect(glass.tokens['$role.fill'], 'glass-popover-fill');
      }
      for (final role in [
        'headerBar',
        'conversationStandard',
        'conversationVeiled',
        'prompt',
      ]) {
        expect(glass.tokens['$role.blur'], 'glass-standard-blur');
      }
      expect(glass.tokens['conversationVeiled.fill'], 'glass-standard-fill');
      expect(glass.tokens, isNot(contains('agentBubble.fillDarkColor')));
      expect(glass.tokens, isNot(contains('applePopup.backdropBlurSigmaX')));
    },
  );

  test('local blur, independent popup axes and zero do not change sibling defaults', () {
    for (final layout in GlassCatalog.layouts) {
      diff(layout).clear();
    }
    diff('card')['prompt.blur'] = 13;
    diff('desktop')['applePopup.backdropBlurSigmaX'] = 0;
    diff('dashboardMobile')['permissionPopover.fill'] = '#7F132435';
    final glass = compile();
    expect(glass.overrides['card']!.keys, ['prompt.blur']);
    expect(glass.overrides['card']!['prompt.blur']!.value, 13);
    expect(
      glass.overrides['card']!['prompt.blur']!.token,
      'glass-standard-blur',
    );
    expect(
      glass.overrides['desktop']!['applePopup.backdropBlurSigmaX']!.value,
      0,
    );
    expect(glass.defaults['applePopup.backdropBlurSigmaY']!.value, 18);
    expect(glass.defaults['prompt.blur']!.value, 12);
    expect(glass.defaults['conversationStandard.blur']!.value, 12);
    expect(glass.overrides['plain'], isEmpty);
    expect(glass.overrides['desktopMobile'], isEmpty);
    expect(
      glass.overrides['dashboardMobile']!['permissionPopover.fill']!.token,
      'glass-popover-fill',
    );
  });

  test('an unregistered use or a dock outside Desktop is rejected', () {
    diff('plain')['newGlass.blur'] = 15;
    reject('Unregistered glass owner');
    diff('plain')
      ..clear()
      ..['dock.radius'] = 17;
    reject('Unregistered glass owner');
  });

  test('a prompt cannot bind to the same role in another layout', () {
    diff('card')['prompt.blur'] = {'ref': 'desktop.prompt.blur'};
    reject('literal blur');
    diff('plain')[r'$extends'] = 'card';
    diff('card').clear();
    reject('Unregistered glass owner');
  });

  test('equal material or token does not authorize cross-use references', () {
    diff('card')['runtimePopover.blur'] = {
      'ref': 'card.permissionPopover.blur',
    };
    reject('literal blur');
    diff('card')['runtimePopover.blur'] = {
      'ref': 'card.conversationVeiled.blur',
    };
    reject('literal blur');
    diff('card')['prompt.blur'] = {'ref': 'shared.blur'};
    diff('plain')['prompt.blur'] = {'ref': 'shared.blur'};
    diff('card').remove('runtimePopover.blur');
    reject('literal blur');
  });

  test('a third catalog value cannot join two existing owners, even at 12', () {
    final manifest = readObject('design/catalog.json');
    final docs = {
      for (final f in (manifest['sources'] as List).cast<String>())
        f: readObject('design/$f'),
    };
    final components = docs['components.json']!;
    components['bridge'] = {
      'blur': {'type': 'blur', 'ref': 'glass.standardBlur'},
    };
    components['prompt']['blur']['ref'] = 'bridge.blur';
    components['overlay']['standardBlur']['ref'] = 'bridge.blur';
    catalog = Catalog(manifest, docs);
    expect(catalog.chain('promptGlass.blur'), contains('bridge.blur'));
    expect(catalog.params['overlay.standardBlur']!.value, 12);
    reject('changed shared binding');
  });

  test(
    'a new glass declaration must be registered, including inherited aliases',
    () {
      final manifest = readObject('design/catalog.json');
      final docs = {
        for (final f in (manifest['sources'] as List).cast<String>())
          f: readObject('design/$f'),
      };
      docs['components.json']!['newGlass'] = {r'$extends': 'promptGlass'};
      catalog = Catalog(manifest, docs);
      reject('Unregistered glass');
    },
  );

  test(
    'a registered physical call cannot be reassigned to a different use',
    () {
      final site = sites.keys.firstWhere(
        (id) => id.endsWith(' -> LicoGlassDialog'),
      );
      sites[site] = ['runtimePopover'];
      reject('changed shared binding');
    },
  );

  test('a change in field order does not change ownership', () {
    final entries = object(config['roles'], 'roles').entries.toList().reversed;
    config['roles'] = Map<String, dynamic>.fromEntries(entries);
    expect(compile().tokens, layoutGlassTokens);
  });

  test('the Apple popup cannot opt into a frosted conversation route', () {
    (config['routes']['glass-popover-blur'] as List).add(
      'applePopup.backdropBlurSigmaX',
    );
    reject('Illegal glass route');
  });

  test('a layout cannot change a unit, copy a default or exceed its range', () {
    for (final value in ['12', 65, -1, false]) {
      diff('desktopMobile')['prompt.blur'] = value;
      reject('literal blur');
    }
    diff('desktopMobile')['prompt.blur'] = 12;
    reject('Redundant glass default');
  });
}
