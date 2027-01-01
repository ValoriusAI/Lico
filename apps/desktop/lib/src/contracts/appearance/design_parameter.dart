/// Validation shared by the design compiler and the runtime preset reader.
/// Only a parameter with a declared external name can be supplied by a theme.
enum DesignUnit {
  px,
  positive,
  flag,
  matrix,
  paintToken,
  sp,
  blur,
  alpha,
  ratio,
  offset,
  integer,
  byte,
  color,
  ms,
  us,
  weight,
  insets,
  directional,
  cubic,
  curve;

  bool accepts(Object? value) => switch (this) {
    flag => value is bool,
    matrix =>
      value is List &&
          value.length == 20 &&
          value.every((v) => v is num && v.isFinite),
    paintToken => value is String && validPaintToken(value),
    insets || directional || cubic =>
      value is List &&
          value.length == 4 &&
          value.every(
            (v) => v is num && v.isFinite && (this == cubic || v >= 0),
          ),
    color => value is String && RegExp(r'^#[0-9A-Fa-f]{8}$').hasMatch(value),
    curve =>
      value is String &&
          const {
            'easeOutCubic',
            'easeOutQuart',
            'easeInCubic',
            'linear',
          }.contains(value),
    byte => value is int && value >= 0 && value <= 255,
    integer => value is int && value >= 0,
    weight => value is int && value >= 100 && value <= 900 && value % 100 == 0,
    ms || us => value is int && value >= 0 && value <= 2147483647,
    _ =>
      value is num &&
          value.isFinite &&
          switch (this) {
            alpha => value >= 0 && value <= 1,
            blur => value >= 0 && value <= 64,
            sp || positive => value > 0,
            offset => true,
            _ => value >= 0,
          },
  };

  /// Parse the small, explicitly exported appearance vocabulary only.
  Object? parseOverride(String text) {
    if (this == color) return accepts(text) ? text : null;
    if (this != blur && this != alpha) return null;
    final number = double.tryParse(text);
    return accepts(number) ? number : null;
  }
}

final class DesignParameter {
  const DesignParameter(this.unit, this.value, {this.ref, this.token});
  final DesignUnit unit;
  final Object value;
  final String? ref;
  final String? token;

  Map<String, Object> describe() => {
    'type': unit.name,
    'default': value,
    if (unit == DesignUnit.blur || unit == DesignUnit.alpha) 'min': 0,
    if (unit == DesignUnit.blur) 'max': 64,
    if (unit == DesignUnit.alpha) 'max': 1,
    if (unit == DesignUnit.color) 'format': '#AARRGGBB',
    'ref': ?ref,
    'token': ?token,
  };
}

bool validPaintToken(String value) {
  if (RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(value)) return true;
  final match = RegExp(
    r'^rgba\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(0|1|0?\.\d+)\s*\)$',
  ).firstMatch(value);
  return match != null &&
      [1, 2, 3].every((i) => int.parse(match[i]!) <= 255) &&
      DesignUnit.alpha.accepts(double.parse(match[4]!));
}

const requiredRuntimeTokens = [
  'bg-base',
  'bg-surface',
  'bg-subtle',
  'text-primary',
  'text-muted',
  'text-on-brand',
  'brand',
  'brand-strong',
  'brand-subtle',
  'success',
  'warning',
  'danger',
];

/// Roles a preset declaring `appearance-preset-2` must supply itself.
const requiredSchemaTwoTokens = [
  'bg-inset',
  'bg-raised',
  'border-subtle',
  'border-strong',
  'text-secondary',
  'text-disabled',
  'brand-border',
  'accent',
  'accent-strong',
  'accent-surface',
  'accent-border',
  'text-on-accent',
];
