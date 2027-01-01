import 'package:material_ui/material_ui.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/theme.dart';

import 'agent_usage_timeline_models.dart';

/// Explicit assignments are permanent, so insertion and usage rank do not
/// recolor existing Agents. Hues stay in the brand's cool-to-warm ring, with
/// the blue-to-violet band spread wide enough that neighbours never read as
/// the same color. Luminance alternates deliberately across the ring so
/// adjacent ranks differ even at one hue.
const _agentColors = <String, Color>{
  'antigravity': DsAgentUsageSeriesColorPolicy.agentColors15,
  'kimi': DsAgentUsageSeriesColorPolicy.agentColors14,
  'kimicode': DsAgentUsageSeriesColorPolicy.agentColors13,
  'githubcopilot': DsAgentUsageSeriesColorPolicy.agentColors12,
  'copilot': DsAgentUsageSeriesColorPolicy.agentColors11,
  'kilocode': DsAgentUsageSeriesColorPolicy.agentColors10,
  'claudecode': DsAgentUsageSeriesColorPolicy.agentColors9,
  'codex': DsAgentUsageSeriesColorPolicy.agentColors8,
  'hermesagent': DsAgentUsageSeriesColorPolicy.agentColors7,
  'hermes': DsAgentUsageSeriesColorPolicy.agentColors6,
  'openclaw': DsAgentUsageSeriesColorPolicy.agentColors5,
  'opencode': DsAgentUsageSeriesColorPolicy.agentColors4,
  'piagent': DsAgentUsageSeriesColorPolicy.agentColors3,
  'pi': DsAgentUsageSeriesColorPolicy.agentColors2,
  'deepseekharness': DsAgentUsageSeriesColorPolicy.agentColors,
};

const _additionalColors = [
  DsAgentUsageSeriesColorPolicy.additionalColors6,
  DsAgentUsageSeriesColorPolicy.additionalColors5,
  DsAgentUsageSeriesColorPolicy.additionalColors4,
  DsAgentUsageSeriesColorPolicy.additionalColors3,
  DsAgentUsageSeriesColorPolicy.additionalColors2,
  DsAgentUsageSeriesColorPolicy.additionalColors,
];

Color agentUsageSeriesColor(
  LicoThemeColors colors,
  String label, {
  AgentUsageChartGrouping grouping = AgentUsageChartGrouping.agent,
  String? displayName,
}) {
  final key = label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
  if (key.isEmpty) return colors.primaryStrong;
  if (key == 'others') return colors.textSecondary;
  final dark = colors.isDark;
  if (grouping != AgentUsageChartGrouping.model) {
    final base = _agentColors[key] ?? _additionalColors[_stableIndex(key)];
    return dark ? base : Color.lerp(base, Colors.black, 0.28)!;
  }
  final lower = (displayName ?? label).toLowerCase();
  final base = switch (lower) {
    _ when lower.startsWith('claude') => _agentColors['claudecode']!,
    _ when lower.startsWith('gpt') || RegExp(r'^o[134]\b').hasMatch(lower) =>
      _agentColors['codex']!,
    _ when lower.startsWith('gemini') =>
      DsAgentUsageSeriesColorPolicy.agentUsageSeriesColorBaseColor3,
    _ when lower.startsWith('kimi') => _agentColors['kimi']!,
    _ when lower.startsWith('deepseek') => _agentColors['deepseekharness']!,
    _ when lower.startsWith('grok') =>
      DsAgentUsageSeriesColorPolicy.agentUsageSeriesColorBaseColor2,
    _ when lower.startsWith('glm') => _agentColors['opencode']!,
    _ when lower.startsWith('qwen') =>
      DsAgentUsageSeriesColorPolicy.agentUsageSeriesColorBaseColor,
    _ => _additionalColors[_stableIndex(key)],
  };
  final tier = switch (lower) {
    _
        when lower.contains('fable') ||
            lower.contains('astra') ||
            lower.contains('ultra') =>
      4,
    _
        when lower.contains('opus') ||
            lower.contains('sol') ||
            lower.contains('pro') ||
            lower.contains('large') =>
      3,
    _ when lower.contains('sonnet') || lower.contains('terra') => 2,
    _
        when lower.contains('haiku') ||
            lower.contains('luna') ||
            lower.contains('flash') ||
            lower.contains('mini') ||
            lower.contains('spark') ||
            lower.contains('lite') =>
      1,
    _ => 2,
  };
  final version = _versionStrength(lower);
  // Tier differences remain visible; numeric version components deepen their
  // own tier. Floating color channels retain even small version differences.
  final depth = ((tier - 1) * 0.22 + (version / 20).clamp(0.0, 0.34));
  return Color.lerp(
    dark
        ? Color.lerp(base, Colors.white, 0.36)
        : Color.lerp(base, Colors.black, 0.28),
    Color.lerp(base, Colors.black, dark ? 0.20 : 0.50),
    depth,
  )!;
}

double _versionStrength(String label) {
  final match = RegExp(r'\d+(?:\.\d+)*').firstMatch(label);
  final parts =
      match?.group(0)?.split('.').map(int.parse).toList() ?? const <int>[];
  if (parts.isEmpty) return 0;
  var fraction = 0.0;
  for (var index = parts.length - 1; index > 0; index--) {
    final component = parts[index] + fraction;
    fraction = component / (component + 1);
  }
  return parts.first + fraction;
}

int _stableIndex(String key) {
  var hash = 0;
  for (final codeUnit in key.codeUnits) {
    hash = (hash * 31 + codeUnit) & 0x1fffffff;
  }
  return hash % _additionalColors.length;
}
