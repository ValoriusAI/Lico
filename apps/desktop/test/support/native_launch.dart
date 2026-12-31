import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

List<String> nativeCommand(List<String> arguments, {String? dataHome}) {
  final prefix = [
    if (dataHome != null) ...['--data-home', dataHome],
  ];
  final command = arguments.sublist(prefix.length);
  final sharedHost =
      command.contains('--stdio') &&
          !command.contains('--exclusive-data-home') ||
      command.contains('conversation-endpoint');
  if (!Platform.isMacOS || !sharedHost) prefix.addAll(['--owner-pid', '$pid']);
  expect(arguments.take(prefix.length), prefix);
  return arguments.sublist(prefix.length);
}
