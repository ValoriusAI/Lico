import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/features/agents/ui/messaging/messaging_bubble_edge_glow.dart';
import 'package:licoup/src/frontend/shared/ui/agent_brand_palette.dart';

TargetCandidate _candidate(String target, {String? id}) => TargetCandidate(
  id: id,
  target: target,
  label: target,
  kind: 'cli',
  status: 'detected',
  configured: true,
  confidence: 1,
  adapterStatus: 'ready',
);

Future<AgentBrandPalette> _loadPalette(
  WidgetTester tester,
  String key, {
  bool isDark = true,
}) async {
  late final ValueListenable<AgentBrandPalette?> listenable;
  await tester.runAsync(() async {
    listenable = listenAgentBrandPaletteByKey(key, isDark: isDark);
    for (var i = 0; i < 60 && listenable.value == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  expect(
    listenable.value,
    isNotNull,
    reason: 'Expected extracted palette for $key (isDark: $isDark)',
  );
  return listenable.value!;
}

void main() {
  tearDown(resetAgentBrandPaletteCache);

  group('messagingBubbleGlow', () {
    test('empty or unresolved keys fall back to the default white light', () {
      for (final key in ['', 'unknown-agent-xyz']) {
        final glow = messagingBubbleGlow(isDark: true, agentKey: key);
        final rim = glow.rimGradient as LinearGradient;
        expect(rim.colors.first.withAlpha(255), Colors.white, reason: key);
      }
    });

    test('single-hue extracted palette drives LinearGradient rim band', () {
      const palette = AgentBrandPalette(
        primary: Color(0xFFD97757),
        secondary: Color(0xFFF0997A),
        ringStops: [
          Color(0xFFD97757),
          Color(0xFFF0997A),
          Color(0xFFB55639),
          Color(0xFFD97757),
        ],
      );
      final glow = messagingBubbleGlow(isDark: true, palette: palette);
      final rim = glow.rimGradient as LinearGradient;
      expect(rim.colors.first.withAlpha(255), const Color(0xFFD97757));
    });

    test('multi-hue extracted palette drives a closed SweepGradient rim', () {
      const palette = AgentBrandPalette(
        primary: Color(0xFFEA4335),
        secondary: Color(0xFF4285F4),
        ringStops: [
          Color(0xFFEA4335),
          Color(0xFFFBBC05),
          Color(0xFF34A853),
          Color(0xFF4285F4),
          Color(0xFFEA4335),
        ],
        isMultiHue: true,
      );
      final glow = messagingBubbleGlow(isDark: true, palette: palette);
      expect(glow.rimGradient, isA<SweepGradient>());
      final rim = glow.rimGradient as SweepGradient;
      expect(rim.colors.length, 5);
      expect(rim.colors.first, rim.colors.last);
    });

    testWidgets('MessagingBubbleEdgeGlow updates from real logo extraction', (
      tester,
    ) async {
      final claude = await _loadPalette(tester, 'claude-code', isDark: true);
      final antigravity = await _loadPalette(
        tester,
        'antigravity',
        isDark: true,
      );
      expect(antigravity.isMultiHue, isTrue);

      final claudeGlow = messagingBubbleGlow(
        isDark: true,
        agentKey: 'claude-code',
      );
      expect(claudeGlow.rimGradient, isA<LinearGradient>());
      expect(
        (claudeGlow.rimGradient as LinearGradient).colors.first.withAlpha(255),
        claude.primary,
      );

      final agGlow = messagingBubbleGlow(isDark: true, agentKey: 'antigravity');
      expect(agGlow.rimGradient, isA<SweepGradient>());
      final sweep = agGlow.rimGradient as SweepGradient;
      expect(sweep.colors.first, sweep.colors.last);
    });
  });

  group('messagingAgentBubbleGlowKey', () {
    test('null and unknown candidates return the empty default key', () {
      expect(messagingAgentBubbleGlowKey(null), '');
      expect(messagingAgentBubbleGlowKey(_candidate('unknown-agent')), '');
    });

    test('resolves any candidate with a brand asset, target first then id', () {
      for (final key in [
        'claude-code',
        'kimi-code',
        'kilo-code',
        'deepseek-harness',
        'openclaw',
        'copilot',
        'antigravity',
        'codex',
        'opencode',
        'pi',
        'hermes',
      ]) {
        expect(messagingAgentBubbleGlowKey(_candidate(key)), key, reason: key);
      }
      expect(
        messagingAgentBubbleGlowKey(_candidate('custom', id: 'claude-code')),
        'claude-code',
      );
      expect(
        messagingAgentBubbleGlowKey(_candidate('Claude-Code')),
        'claude-code',
      );
    });
  });
}
