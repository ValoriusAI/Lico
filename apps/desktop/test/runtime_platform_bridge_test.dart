import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:licoup/src/platform/runtime_platform_bridge.dart';

void main() {
  group('RuntimePlatformBridge (Windows)', () {
    test(
      'normalizes directory path and treats explorer exit code 1 as success when directory exists',
      () async {
        String? capturedExecutable;
        List<String>? capturedArgs;
        bool? capturedRunInShell;
        final bridge = RuntimePlatformBridge.forTesting(
          isMacos: false,
          isWindows: true,
          runProcess: (executable, arguments, {bool runInShell = false}) async {
            capturedExecutable = executable;
            capturedArgs = arguments;
            capturedRunInShell = runInShell;
            return ProcessResult(1, 1, '', '');
          },
          directoryExists: (path) async => path == r'D:\DevSpace\LicoLand\Lico',
        );

        final result = await bridge.openDirectory(
          'D:/DevSpace/LicoLand/sub/../Lico',
        );

        expect(capturedExecutable, 'explorer');
        expect(capturedArgs, [r'D:\DevSpace\LicoLand\Lico']);
        expect(capturedRunInShell, isFalse);
        expect(result.exitCode, 0);
      },
    );

    test(
      'preserves explorer exit code 1 when the target directory does not exist',
      () async {
        final bridge = RuntimePlatformBridge.forTesting(
          isMacos: false,
          isWindows: true,
          runProcess: (_, _, {bool runInShell = false}) async =>
              ProcessResult(1, 1, '', ''),
          directoryExists: (_) async => false,
        );

        final result = await bridge.openDirectory(r'D:\missing\dir');
        expect(result.exitCode, 1);
      },
    );

    test('preserves explorer exit code 0 and non-1 failure codes', () async {
      final okBridge = RuntimePlatformBridge.forTesting(
        isMacos: false,
        isWindows: true,
        runProcess: (_, _, {bool runInShell = false}) async =>
            ProcessResult(1, 0, '', ''),
        directoryExists: (_) async => false,
      );
      expect((await okBridge.openDirectory(r'D:\ok')).exitCode, 0);

      final failBridge = RuntimePlatformBridge.forTesting(
        isMacos: false,
        isWindows: true,
        runProcess: (_, _, {bool runInShell = false}) async =>
            ProcessResult(1, 2, '', ''),
        directoryExists: (_) async => true,
      );
      expect((await failBridge.openDirectory(r'D:\fail')).exitCode, 2);
    });

    test(
      'openHttps invokes rundll32 directly on Windows and rejects non-HTTPS URIs',
      () async {
        String? capturedExecutable;
        List<String>? capturedArgs;
        bool? capturedRunInShell;
        final bridge = RuntimePlatformBridge.forTesting(
          isMacos: false,
          isWindows: true,
          runProcess: (executable, arguments, {bool runInShell = false}) async {
            capturedExecutable = executable;
            capturedArgs = arguments;
            capturedRunInShell = runInShell;
            return ProcessResult(1, 0, '', '');
          },
        );

        expect(
          await bridge.openHttps(Uri.parse('http://example.com')),
          isFalse,
        );
        expect(capturedExecutable, isNull);

        expect(await bridge.openHttps(Uri.parse('https://lico.land')), isTrue);
        expect(capturedExecutable, 'rundll32');
        expect(capturedArgs, [
          'url.dll,FileProtocolHandler',
          'https://lico.land',
        ]);
        expect(capturedRunInShell, isFalse);
      },
    );
  });
}
