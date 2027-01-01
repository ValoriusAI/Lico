import 'dart:convert';
import 'dart:io';

import 'design/catalog.dart';
import 'design/generate.dart';
import 'design/trace.dart';

void main(List<String> args) {
  Directory.current = File.fromUri(Platform.script).parent.parent;
  final c = Catalog.load();
  switch (args.firstOrNull) {
    case 'generate':
    case 'check':
      final outputs = generate(c);
      for (final entry in outputs.entries) {
        final file = File(entry.key);
        if (file.existsSync() && file.readAsStringSync() == entry.value) {
          continue;
        }
        if (args.first == 'check') {
          stderr.writeln('Stale output: ${entry.key}');
          exitCode = 1;
        } else {
          file.writeAsStringSync(entry.value);
        }
      }
      stdout.writeln(
        '${c.params.length} parameters, ${c.exposed.length} writable appearance tokens',
      );
    case 'trace':
      stdout.writeln(
        const JsonEncoder.withIndent(
          '  ',
        ).convert(trace(c, args.skip(1).toList())),
      );
    default:
      stderr.writeln('Use generate, check or trace <parameter>');
      exitCode = 64;
  }
}
