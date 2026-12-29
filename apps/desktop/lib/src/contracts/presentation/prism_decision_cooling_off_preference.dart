/// Durable user preference for the press-and-hold "cooling-off period"
/// ("冷静期") required before confirming an option on a Prism decision card.
final class PrismDecisionCoolingOffPreference {
  const PrismDecisionCoolingOffPreference({
    this.enabled = defaultEnabled,
    int durationMs = defaultDurationMs,
  }) : durationMs = durationMs < minDurationMs
           ? minDurationMs
           : (durationMs > maxDurationMs ? maxDurationMs : durationMs);

  factory PrismDecisionCoolingOffPreference.fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    final enabled = raw['enabled'] is bool
        ? raw['enabled'] as bool
        : defaultEnabled;
    final rawMs = raw['durationMs'];
    final durationMs = switch (rawMs) {
      final int value => clampDurationMs(value),
      final num value => clampDurationMs(value.round()),
      _ => defaultDurationMs,
    };
    return PrismDecisionCoolingOffPreference(
      enabled: enabled,
      durationMs: durationMs,
    );
  }

  static const int schemaVersion = 1;
  static const bool defaultEnabled = true;
  static const int defaultDurationMs = 2500;
  static const int minDurationMs = 500;
  static const int maxDurationMs = 30000;
  static const int stepDurationMs = 500;

  static const PrismDecisionCoolingOffPreference defaults =
      PrismDecisionCoolingOffPreference();

  static int clampDurationMs(int value) =>
      value.clamp(minDurationMs, maxDurationMs);

  /// Parses user-entered seconds (e.g. `2.5`, `3`, `0.8`) into clamped ms,
  /// or returns `null` when [raw] is not a finite positive number.
  static int? tryParseSecondsToMs(String raw) {
    final normalized = raw
        .trim()
        .replaceAll('秒', '')
        .replaceAll('s', '')
        .trim();
    if (normalized.isEmpty) return null;
    final seconds = double.tryParse(normalized);
    if (seconds == null || !seconds.isFinite || seconds <= 0) return null;
    return clampDurationMs((seconds * 1000).round());
  }

  final bool enabled;
  final int durationMs;

  Duration get effectiveDuration =>
      enabled ? Duration(milliseconds: durationMs) : Duration.zero;

  /// Human-friendly seconds string without trailing `.0` noise unless tenths
  /// or hundredths are non-zero (e.g. `2500` -> `2.5`, `3000` -> `3`).
  String get formattedSeconds {
    if (durationMs % 1000 == 0) {
      return '${durationMs ~/ 1000}';
    }
    if (durationMs % 100 == 0) {
      return (durationMs / 1000).toStringAsFixed(1);
    }
    return (durationMs / 1000)
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  PrismDecisionCoolingOffPreference copyWith({
    bool? enabled,
    int? durationMs,
  }) => PrismDecisionCoolingOffPreference(
    enabled: enabled ?? this.enabled,
    durationMs: clampDurationMs(durationMs ?? this.durationMs),
  );

  Map<String, Object> toJson() => <String, Object>{
    'schemaVersion': schemaVersion,
    'enabled': enabled,
    'durationMs': durationMs,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PrismDecisionCoolingOffPreference &&
          other.enabled == enabled &&
          other.durationMs == durationMs;

  @override
  int get hashCode => Object.hash(enabled, durationMs);
}
