import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/contracts/system_uninstall.dart';
import 'package:licoup/src/frontend/features/settings/ui/uninstall_dialog.dart';
import 'package:licoup/src/frontend/l10n/lico_strings.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';
import 'package:licoup/src/platform/native_client/agent_service.dart';
import 'package:licoup/src/platform/native_client/system_uninstall.dart';
import 'package:licoup/src/platform/native_client/uninstall_scanner.dart';
import 'package:licoup/src/platform/storage/portable_data_root.dart';
import 'package:licoup/src/presentation/settings/settings_providers.dart';
import 'package:path/path.dart' as p;

void main() {
  final calls = <UninstallOptions>[];
  int legacy = 0;
  Future<void> open(WidgetTester tester, {bool zh = false}) async {
    calls.clear();
    legacy = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          previewUninstallProvider.overrideWithValue(
            () async => UninstallPreview(
              items: [
                for (final g in UninstallGroup.values)
                  (group: g, path: '/fixture/${g.name}', bytes: 321),
              ],
              localScan: false,
              machine: true,
              uninstall: calls.add,
              legacyPaths: const {'/fixture/legacy'},
              cleanLegacy: () async {
                legacy++;
              },
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildLicoTheme(platformBrightness: Brightness.light),
          locale: Locale(zh ? 'zh' : 'en'),
          supportedLocales: LicoStrings.supportedLocales,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: UninstallButton()),
        ),
      ),
    );
    await tester.tap(
      find.text(zh ? '卸载与残留清理…' : 'Uninstall & Residue Cleanup…'),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final target = find.byKey(Key(key));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'legacy confirmation excludes the current app and every personal opt-in',
    (tester) async {
      await open(tester, zh: true);
      expect(find.text('默认保留'), findsNWidgets(2));
      expect(find.text('321 B'), findsNWidgets(5));
      for (final g in UninstallGroup.values) {
        expect(
          tester.widget<Checkbox>(find.byKey(Key('uninstall-${g.name}'))).value,
          ![
            UninstallGroup.conversations,
            UninstallGroup.credentials,
          ].contains(g),
        );
      }
      await tap(tester, 'uninstall-conversations');
      await tap(tester, 'uninstall-credentials');
      await tap(tester, 'uninstall-legacy-only');
      expect(legacy, 0);
      final confirm = find.byKey(const Key('uninstall-confirmation'));
      expect(
        find.descendant(of: confirm, matching: find.text('/fixture/legacy')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: confirm,
          matching: find.textContaining('/fixture/application'),
        ),
        findsNothing,
      );
      await tester.tap(find.descendant(of: confirm, matching: find.text('取消')));
      await tester.pumpAndSettle();
      expect(legacy, 0);
      await tap(tester, 'uninstall-legacy-only');
      await tap(tester, 'uninstall-confirm');
      expect(legacy, 1);
      expect(calls, isEmpty);
    },
  );

  testWidgets('uninstall commits only after a second confirmation', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Kept by default'), findsNWidgets(2));
    await tap(tester, 'uninstall-machine');
    expect(calls, isEmpty);
    await tap(tester, 'uninstall-confirm');
    expect(calls, [(personal: false, credentials: false)]);
    expect(legacy, 0);
  });

  testWidgets('personal opt-in does not include custody', (tester) async {
    await open(tester);
    await tap(tester, 'uninstall-conversations');
    await tap(tester, 'uninstall-machine');
    await tap(tester, 'uninstall-confirm');
    expect(calls, [(personal: true, credentials: false)]);
  });

  test(
    'native preview never triggers migration and requires a recognized scope',
    () async {
      final home = await Directory.systemTemp.createTemp('lico-machine-');
      addTearDown(() => home.delete(recursive: true));
      final root = PortableDataRoot(dataDirectoryOverride: home);
      var calls = 0;
      final agent = AgentService(
        runCliExecutable: (binary, args, env) async {
          calls++;
          expect(args.skip(2), ['system', 'uninstall', '--preview', '--json']);
          return ProcessResult(
            1,
            0,
            '{"ok":true,"mode":"preview","scope":"data_home","entries":[{"category":"personal_conversations","path":"/fixture/history","selected":false,"bytes":73}]}',
            '',
          );
        },
      );
      addTearDown(agent.dispose);
      final operation = SystemUninstall(agent, root);
      void reject(Future<void> Function() apply) => fail('unexpected apply');
      await expectLater(operation.preview(reject), throwsStateError);
      expect(calls, 0);
      await root.dataHomeSelection();
      final preview = await operation.preview(reject);
      expect(preview.localScan, isFalse);
      expect(preview.items.single.group, UninstallGroup.conversations);
      expect(preview.items.single.bytes, 73);
      expect(preview.uninstall, isNull);
      expect(calls, 1);
    },
  );

  test(
    'CLI preview is isolated and handles legacy helpers without applying',
    () async {
      final dir = await Directory.systemTemp.createTemp('lico-preview-');
      addTearDown(() => dir.delete(recursive: true));
      final cache = File(p.join(dir.path, 'logs', 'sample'));
      await cache.create(recursive: true);
      await cache.writeAsString('abc');
      final commands = <List<String>>[];
      final agent = AgentService(
        runCliExecutable: (binary, args, env) async {
          commands.add(args);
          return ProcessResult(1, 2, '', 'unknown command');
        },
      );
      addTearDown(agent.dispose);
      final root = PortableDataRoot(dataDirectoryOverride: dir);
      await root.dataHomeSelection();
      final plan = await SystemUninstall(
        agent,
        root,
      ).preview((_) => fail('unexpected uninstall'));
      expect(
        commands.single,
        containsAllInOrder(['system', 'uninstall', '--preview', '--json']),
      );
      expect(commands.single, isNot(contains('--apply')));
      expect(plan.items.single.bytes, 3);
      expect(plan.localScan, isTrue);
      expect(plan.uninstall, isNull);
      expect(plan.cleanLegacy, isNull);
      expect(await cache.readAsString(), 'abc');
    },
  );

  test(
    'read-only legacy scan skips links, active roots and mixed personal data',
    () async {
      final dir = await Directory.systemTemp.createTemp('lico-old-');
      addTearDown(() => dir.delete(recursive: true));
      final home = await dir.resolveSymbolicLinks();
      final data = Directory(p.join(home, '.lico'));
      await data.create();
      final old = Directory(p.join(home, '.lico-up'));
      await old.create();
      for (final name in ['logs', 'rooms', 'vault']) {
        final file = File(p.join(old.path, name, 'fixture'));
        await file.create(recursive: true);
        await file.writeAsString('test');
      }
      await Link(p.join(old.path, 'cache')).create(data.path);
      await Link(p.join(old.path, 'logs', 'outside')).create(home);
      final scanner = UninstallScanner(
        data: data,
        home: dir,
        applications: p.join(home, 'apps'),
        bin: p.join(home, 'bin'),
      );
      final items = await scanner.scan();
      expect(
        items.map((item) => item.group),
        unorderedEquals([
          UninstallGroup.legacy,
          UninstallGroup.credentials,
          UninstallGroup.conversations,
        ]),
      );
      expect(items.map((item) => item.bytes), everyElement(4));
      expect(
        (await scanner.scan(legacyOnly: true)).single.path,
        p.join(old.path, 'logs'),
      );
      final active = UninstallScanner(
        data: old,
        home: dir,
        applications: p.join(home, 'apps'),
        bin: p.join(home, 'bin'),
      );
      expect(await active.scan(legacyOnly: true), isEmpty);
      expect(await old.exists(), isTrue);
    },
    skip: Platform.isWindows,
  );
}
