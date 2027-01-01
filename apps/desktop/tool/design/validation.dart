import 'package:licoup/src/contracts/appearance/design_parameter.dart';
import 'package:licoup/src/contracts/presentation/loading_effect_preference.dart';
import 'catalog.dart';

Set<String> options(Object? value) {
  if (value == 'LoadingEffectIds.styles') return LoadingEffectIds.styles;
  if (value is! List ||
      value.isEmpty ||
      value.any((v) => v is! String || v.isEmpty) ||
      value.toSet().length != value.length) {
    throw const FormatException('Invalid appearance choices');
  }
  return value.cast<String>().toSet();
}

void validatePreset(Catalog c, String id, Json p, Json tokens) {
  final label = object(p['label'], '$id.label');
  for (final locale in ['en', 'zh-CN']) {
    if (label[locale] is! String || (label[locale] as String).trim().isEmpty) {
      throw FormatException('Missing $id.label.$locale');
    }
  }
  if (p['mode'] == 'system') {
    for (final mode in ['light', 'dark']) {
      final target = p['${mode}PresetId'];
      if (c.presets[target]?['mode'] != mode) {
        throw FormatException('Invalid $mode target at $id');
      }
    }
    if (tokens.isNotEmpty) {
      throw FormatException('System preset $id must delegate all tokens');
    }
    return;
  }
  for (final name in [...requiredRuntimeTokens, ...requiredSchemaTwoTokens]) {
    if (!RegExp(
      r'^#[0-9a-fA-F]{6}$',
    ).hasMatch(tokens[name]?.toString() ?? '')) {
      throw FormatException('Expected a hex color at $id.tokens.$name');
    }
  }
  final choices = object(c.manifest['choices'], 'choices');
  for (final e in tokens.entries) {
    final name = e.key;
    final v = e.value;
    final param = c.params[c.exposed[name]];
    if (v is! String ||
        !RegExp(r'^[a-z][a-z0-9-]*$').hasMatch(name) ||
        !(param != null
            ? param.unit.parseOverride(v) != null
            : choices.containsKey(name)
            ? options(choices[name]).contains(v)
            : !name.startsWith('glass-') && validPaintToken(v))) {
      throw FormatException('Invalid token $id.tokens.$name');
    }
  }
}
