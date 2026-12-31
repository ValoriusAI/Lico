import 'dart:convert';
import 'dart:io';

import 'package:licoup/src/platform/native_client/native_cli_ports.dart';
import 'package:licoup/src/platform/native_client/native_conversation_command_policy.dart';

class NativeOneShotCommandExecutor implements NativeCommandExecutor {
  NativeOneShotCommandExecutor({
    required NativeCliProcessContext processContext,
    NativeRunCliExecutable? runCliExecutable,
  }) : _processContext = processContext,
       _runCliExecutable = runCliExecutable ?? _defaultRunCliExecutable;

  final NativeCliProcessContext _processContext;
  final NativeRunCliExecutable _runCliExecutable;

  static Future<ProcessResult> _defaultRunCliExecutable(
    String executable,
    List<String> arguments,
    Map<String, String>? environment,
  ) {
    return Process.run(
      executable,
      arguments,
      environment: environment,
      includeParentEnvironment: false,
      runInShell: false,
    );
  }

  /// Opening a root-backed collection triggers the helper's one-time legacy
  /// migration. This context must not depend on the pending root selection.
  Future<bool> prepareLegacyHome() async {
    try {
      final result = await _run([
        'system',
        'state',
        'get',
        '--collection',
        'settings',
        '--json',
      ]);
      return result.exitCode == 0 &&
          !result.stderr.toString().contains('Lico warning: legacy ') &&
          _decodeResponse(result.stdout)['ok'] == true;
    } on Exception {
      return false;
    }
  }

  @override
  Future<Map<String, dynamic>> execute(List<String> arguments) async {
    final result = await _run(arguments);
    if (result.exitCode != 0) {
      throw Exception(_failureMessage(result));
    }
    return _decodeResponse(result.stdout);
  }

  Future<ProcessResult> _run(List<String> arguments) async {
    late File? cli;
    late Map<String, String>? environment;
    try {
      cli = await _processContext.resolveCliBinary();
      environment = await _processContext.buildEnvironment();
    } on Object {
      throw Exception('lico command could not be completed.');
    }

    // The bundled `licoup` is a core prerequisite: a missing binary is a typed
    // failure, never a PATH lookup.
    if (cli == null) {
      throw Exception('lico command could not be completed.');
    }

    late ProcessResult result;
    try {
      final effectiveArguments = ensureJsonFlagForIsolatedDomain(arguments);
      result = await _runCliExecutable(
        cli.path,
        await _processContext.launchArguments(effectiveArguments),
        environment,
      );
    } on Object {
      throw Exception('lico command could not be completed.');
    }
    return result;
  }

  /// Failure text stays bounded: only a stable snake_case failure code from
  /// the first stderr line is surfaced. Free-form native output, paths, and
  /// runtime detail never enter the exception.
  static final RegExp _stableFailureCode = RegExp(
    r'^(?:Error: )?([a-z][a-z0-9_]{0,63})\s*$',
  );

  static String _failureMessage(ProcessResult result) {
    final firstLine = result.stderr.toString().split('\n').first.trim();
    final match = _stableFailureCode.firstMatch(firstLine);
    final code = match == null ? '' : ': ${match.group(1)}';
    return 'lico command failed$code '
        '(exit code ${result.exitCode}, stderr bytes ${utf8.encode(result.stderr.toString()).length}).';
  }

  Map<String, dynamic> _decodeResponse(Object? stdout) {
    try {
      final decoded = jsonDecode(stdout?.toString() ?? '');
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } on Object {
      // The caller receives a fixed error without native command output.
    }
    throw Exception('lico returned an invalid JSON response.');
  }
}
