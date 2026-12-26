import 'dart:io' show Directory, Platform, Process, ProcessResult;

import 'package:licoup/src/contracts/directory_opener.dart';
import 'package:path/path.dart' as p;

typedef DirectoryProcessRunner =
    Future<ProcessResult> Function(
      String executable,
      List<String> arguments, {
      bool runInShell,
    });

class RuntimePlatformBridge implements DirectoryOpener {
  const RuntimePlatformBridge()
    : _isMacosOverride = null,
      _isWindowsOverride = null,
      _runProcessOverride = null,
      _directoryExistsOverride = null;

  const RuntimePlatformBridge.forTesting({
    bool? isMacos,
    bool? isWindows,
    DirectoryProcessRunner? runProcess,
    Future<bool> Function(String directoryPath)? directoryExists,
  }) : _isMacosOverride = isMacos,
       _isWindowsOverride = isWindows,
       _runProcessOverride = runProcess,
       _directoryExistsOverride = directoryExists;

  final bool? _isMacosOverride;
  final bool? _isWindowsOverride;
  final DirectoryProcessRunner? _runProcessOverride;
  final Future<bool> Function(String directoryPath)? _directoryExistsOverride;

  bool get isAndroid => Platform.isAndroid;
  bool get isIos => Platform.isIOS;
  bool get isMacos => _isMacosOverride ?? Platform.isMacOS;
  bool get isWindows => _isWindowsOverride ?? Platform.isWindows;
  bool get isMobileClientRuntime => isAndroid || isIos;

  String? environmentValue(String key) => Platform.environment[key];

  String get localHostname {
    final value = Platform.localHostname.trim();
    return value.isEmpty ? 'Lico' : value;
  }

  static Future<ProcessResult> _defaultRunProcess(
    String executable,
    List<String> arguments, {
    bool runInShell = false,
  }) => Process.run(executable, arguments, runInShell: runInShell);

  @override
  Future<DirectoryOpenResult> openDirectory(String directoryPath) async {
    final command = isMacos
        ? 'open'
        : isWindows
        ? 'explorer'
        : 'xdg-open';
    final normalizedPath = isWindows
        ? p.windows.normalize(directoryPath)
        : directoryPath;
    final runProcess = _runProcessOverride ?? _defaultRunProcess;
    final result = await runProcess(command, [
      normalizedPath,
    ], runInShell: false);
    var exitCode = result.exitCode;
    // explorer.exe routinely returns exit code 1 after delegating a valid open.
    if (isWindows && exitCode == 1) {
      final exists = _directoryExistsOverride != null
          ? await _directoryExistsOverride(normalizedPath)
          : await Directory(normalizedPath).exists();
      if (exists) exitCode = 0;
    }
    return DirectoryOpenResult(exitCode: exitCode);
  }

  /// Opens an official HTTPS homepage with the desktop URL handler.
  ///
  /// Mobile runtimes and non-HTTPS URIs fail closed.
  Future<bool> openHttps(Uri uri) async {
    if (uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      return false;
    }
    if (isMobileClientRuntime) {
      return false;
    }
    final executable = isMacos
        ? 'open'
        : isWindows
        ? 'rundll32'
        : 'xdg-open';
    final arguments = isWindows
        ? <String>['url.dll,FileProtocolHandler', uri.toString()]
        : <String>[uri.toString()];
    final runProcess = _runProcessOverride ?? _defaultRunProcess;
    try {
      final result = await runProcess(executable, arguments, runInShell: false);
      return result.exitCode == 0;
    } on Object {
      return false;
    }
  }
}
