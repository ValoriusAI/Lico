import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/contracts/appearance/appearance_preset_config.dart';
import 'package:licoup/src/contracts/appearance/design_parameter.dart';
import 'package:licoup/src/frontend/appearance/appearance_preset_config.dart';

import 'design_values.g.dart';

part 'design_styles.g.dart';

/// One immutable, typed material snapshot per theme. Only diagnostic queries
/// construct a trace, never the paint path.
final class DesignStyles extends ThemeExtension<DesignStyles>
    with _ResolvedParameters {
  DesignStyles._(
    this._preset,
    this._resolved,
    this._materialOverrides,
    this._fallbackReason,
    this._hover,
    this._pressed,
  );
  final String? _fallbackReason;
  final Color? _hover;
  final Color? _pressed;
  factory DesignStyles.resolve(
    ResolvedAppearancePreset preset, {
    String? planFallbackReason,
    Color? hover,
    Color? pressed,
  }) {
    final values = <String, Object>{};
    final materials = <String, Object>{};
    Object typed(DesignUnit unit, Object value) => unit == DesignUnit.color
        ? Color(int.parse((value as String).substring(1), radix: 16))
        : (value as num).toDouble();
    // Missing and invalid values never enter this cache. A valid explicit
    // value equal to the default must still win over a local adjustment.
    for (final entry in designOverrideUnits.entries) {
      final raw = preset.tokens[entry.key];
      if (raw == null) continue;
      final value = entry.value.parseOverride(raw);
      if (value != null) materials[entry.key] = typed(entry.value, value);
    }
    for (final entry in themeDesignParameters.entries) {
      final p = entry.value;
      values[entry.key] = materials[p.token] ?? typed(p.unit, p.value);
    }
    return DesignStyles._(
      preset,
      Map.unmodifiable(values),
      Map.unmodifiable(materials),
      planFallbackReason,
      hover,
      pressed,
    );
  }

  final ResolvedAppearancePreset _preset;
  final Map<String, Object> _materialOverrides;

  Object? materialOverride(String token) => _materialOverrides[token];

  @override
  final Map<String, Object> _resolved;

  static DesignParameter? _binding(String id) =>
      themeDesignParameters[id] ?? designBindingDefaults[id];

  // Diagnostic only. An override replaces the branch it owns and never
  // changes unrelated siblings which happen to have the same literal.
  static List<String> _chain(String id) {
    final path = <String>[id];
    var next = _binding(id)?.ref;
    while (next != null) {
      path.add(next);
      next = _binding(next)?.ref;
    }
    return path;
  }

  static bool uses(String? role, String id) =>
      role != null && _chain(role).contains(designOverrideRoles[id] ?? id);

  bool contains(String id) =>
      _binding(id) != null ||
      designOverrideUnits.containsKey(id) ||
      _preset.tokens.containsKey(id);

  Map<String, Object> trace(String id) {
    id = designOverrideRoles[id] ?? id;
    final p = _binding(id);
    final key = p?.token ?? id;
    final raw = p != null && p.token == null ? null : _preset.tokens[key];
    if (p == null && raw == null) {
      throw ArgumentError.value(id, 'id', 'Unknown design role');
    }
    final path = _chain(id);
    final override = raw == null ? null : p?.unit.parseOverride(raw);
    final effective = switch (key) {
      'hover-overlay' => _hover,
      'pressed-overlay' => _pressed,
      _ => null,
    };
    final invalid = raw != null && p != null && override == null;
    final winner = raw == null || invalid
        ? 'design catalog'
        : _preset.sourceOf(key);
    return {
      'id': id,
      if (p != null) 'type': p.unit.name,
      if (p != null) ...{
        'definition': 'design/${designBindingSources[path.last]}#${path.last}',
        'bindings': [
          for (final role in path) 'design/${designBindingSources[role]}#$role',
        ],
      },
      'resourceFallback': ?_fallbackReason,
      if (effective != null) 'renderedArgb': effective.toARGB32(),
      'layers': [
        if (p != null) 'design catalog',
        if (raw != null) ..._preset.sourceOf(key).split(' → '),
      ],
      'selected': _preset.selectedId,
      'resolved': _preset.resolvedId,
      'chain': path,
      if (p == null || p.token != null) 'token': key,
      if (p != null) 'default': p.value,
      'value': p == null ? raw! : override ?? p.value,
      'source': winner,
      if (raw != null && p != null && override == null)
        'fallback': 'invalid override',
      'affected': [
        for (final e in themeDesignParameters.entries)
          if (uses(e.key, id)) e.key,
      ],
    };
  }

  @override
  DesignStyles copyWith() => this;
  @override
  DesignStyles lerp(covariant DesignStyles? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension DesignContext on BuildContext {
  DesignStyles get designStyles {
    final theme = Theme.of(this);
    return theme.extension<DesignStyles>() ??
        (theme.brightness == Brightness.dark ? _dark : _light);
  }
}

DesignStyles _fallback(Brightness brightness) => DesignStyles.resolve(
  resolveAppearancePresetConfig(
    AppearancePresetIds.defaultSystem,
    builtInAppearancePresetConfigs,
    brightness,
  ),
);
final _dark = _fallback(Brightness.dark);
final _light = _fallback(Brightness.light);
