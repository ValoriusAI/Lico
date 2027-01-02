import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:licoup/src/contracts/target_candidate.dart';
import 'package:licoup/src/frontend/shared/ui/agent_brand_palette.dart';

Future<AgentBrandPalette> _extractAsset(
  WidgetTester tester,
  String key, {
  bool isDark = true,
}) async {
  late final ValueListenable<AgentBrandPalette?> listenable;
  await tester.runAsync(() async {
    listenable = listenAgentBrandPaletteByKey(key, isDark: isDark);
    for (var i = 0; i < 80 && listenable.value == null; i++) {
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

double _hueDegrees(Color color) => HSLColor.fromColor(color).hue;

Uint8List _solidRgba(int width, int height, Color color) {
  final out = Uint8List(width * height * 4);
  final r = (color.r * 255.0).round().clamp(0, 255);
  final g = (color.g * 255.0).round().clamp(0, 255);
  final b = (color.b * 255.0).round().clamp(0, 255);
  final a = (color.a * 255.0).round().clamp(0, 255);
  for (var i = 0; i < width * height; i++) {
    final o = i * 4;
    out[o] = r;
    out[o + 1] = g;
    out[o + 2] = b;
    out[o + 3] = a;
  }
  return out;
}

void main() {
  tearDown(resetAgentBrandPaletteCache);

  group('extractBrandPaletteFromRgba', () {
    test('chroma-exponent weighting extracts small vivid accent over monochrome body', () {
      // 90% pure white lettermark + 10% Kimi electric blue dot (#1783FF).
      const w = 32;
      const h = 32;
      final rgba = _solidRgba(w, h, Colors.white);
      final dotPixels = (w * h * 0.10).round();
      for (var i = 0; i < dotPixels; i++) {
        final o = i * 4;
        rgba[o] = 0x17;
        rgba[o + 1] = 0x83;
        rgba[o + 2] = 0xFF;
        rgba[o + 3] = 0xFF;
      }
      final palette = extractBrandPaletteFromRgba(rgba, w, h, isDark: true);
      expect(palette.isMonochrome, isFalse);
      expect(palette.isMultiHue, isFalse);
      expect(palette.ringStops.length, greaterThanOrEqualTo(3));
      expect(palette.ringStops.first, palette.ringStops.last);
      final hue = _hueDegrees(palette.primary);
      expect(hue, inInclusiveRange(195, 235));
    });

    test('detects multi-hue marks and returns sorted closed sweep stops', () {
      const w = 32;
      const h = 32;
      final rgba = Uint8List(w * h * 4);
      final quadrants = const [
        Color(0xFFEA4335),
        Color(0xFFFBBC05),
        Color(0xFF34A853),
        Color(0xFF4285F4),
      ];
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final q = (y < h ~/ 2 ? 0 : 2) + (x < w ~/ 2 ? 0 : 1);
          final c = quadrants[q];
          final o = (y * w + x) * 4;
          rgba[o] = (c.r * 255).round();
          rgba[o + 1] = (c.g * 255).round();
          rgba[o + 2] = (c.b * 255).round();
          rgba[o + 3] = 255;
        }
      }
      final palette = extractBrandPaletteFromRgba(rgba, w, h, isDark: true);
      expect(palette.isMultiHue, isTrue);
      expect(palette.isMonochrome, isFalse);
      expect(palette.ringStops.length, greaterThanOrEqualTo(4));
      expect(palette.ringStops.first, palette.ringStops.last);
    });

    test('pure monochrome marks preserve subtle warm vs cool tint', () {
      final warmStone = extractBrandPaletteFromRgba(
        _solidRgba(16, 16, const Color(0xFFF1ECEC)),
        16,
        16,
        isDark: true,
      );
      final coolWhite = extractBrandPaletteFromRgba(
        _solidRgba(16, 16, const Color(0xFFE4E4EC)),
        16,
        16,
        isDark: true,
      );
      expect(warmStone.isMonochrome, isTrue);
      expect(coolWhite.isMonochrome, isTrue);
      expect(warmStone.primary.r, greaterThanOrEqualTo(warmStone.primary.b));
      expect(coolWhite.primary.b, greaterThan(coolWhite.primary.r));
      expect(warmStone.ringStops.first, warmStone.ringStops.last);
    });
  });

  group('real bundled logo extraction', () {
    testWidgets(
      'extracts accurate perceptual palettes for chromatic, multi-hue and monochrome logos',
      (tester) async {
        final claude = await _extractAsset(tester, 'claude-code');
        expect(claude.isMonochrome, isFalse);
        expect(claude.isMultiHue, isFalse);
        expect(
          _hueDegrees(claude.primary),
          inInclusiveRange(5, 40),
          reason: 'Claude terracotta orange',
        );

        final kimiDark = await _extractAsset(tester, 'kimi-code', isDark: true);
        final kimiLight = await _extractAsset(
          tester,
          'kimi-code',
          isDark: false,
        );
        for (final (label, p) in [
          ('kimi-dark', kimiDark),
          ('kimi-light', kimiLight),
        ]) {
          expect(p.isMonochrome, isFalse, reason: label);
          expect(p.isMultiHue, isFalse, reason: label);
          expect(
            _hueDegrees(p.primary),
            inInclusiveRange(195, 240),
            reason: '$label blue dot (#1783FF)',
          );
          expect(p.ringStops.first, p.ringStops.last, reason: label);
        }

        final kilo = await _extractAsset(tester, 'kilo-code');
        expect(kilo.isMonochrome, isFalse);
        expect(
          _hueDegrees(kilo.primary),
          inInclusiveRange(35, 75),
          reason: 'Kilo yellow',
        );

        final deepseek = await _extractAsset(tester, 'deepseek-harness');
        expect(deepseek.isMonochrome, isFalse);
        expect(
          _hueDegrees(deepseek.primary),
          inInclusiveRange(200, 255),
          reason: 'DeepSeek blue',
        );

        final openclaw = await _extractAsset(tester, 'openclaw');
        expect(openclaw.isMonochrome, isFalse);
        final openclawHue = _hueDegrees(openclaw.primary);
        expect(
          openclawHue <= 30 || openclawHue >= 335,
          isTrue,
          reason: 'OpenClaw red/coral (got $openclawHue)',
        );

        final antigravity = await _extractAsset(tester, 'antigravity');
        expect(antigravity.isMultiHue, isTrue);
        expect(antigravity.isMonochrome, isFalse);
        expect(antigravity.ringStops.length, greaterThanOrEqualTo(4));
        expect(antigravity.ringStops.first, antigravity.ringStops.last);

        for (final mono in ['codex', 'opencode', 'pi']) {
          final palette = await _extractAsset(tester, mono);
          expect(palette.isMonochrome, isTrue, reason: mono);
          expect(palette.isMultiHue, isFalse, reason: mono);
          expect(palette.ringStops.length, greaterThanOrEqualTo(3));
          expect(palette.ringStops.first, palette.ringStops.last);
        }

        // Verify listenAgentBrandPalette delegates to target then id.
        final candidate = TargetCandidate(
          id: 'claude-code',
          target: 'custom-target',
          label: 'Claude',
          kind: 'cli',
          status: 'detected',
          configured: true,
          confidence: 1,
          adapterStatus: 'ready',
        );
        expect(
          listenAgentBrandPalette(candidate, isDark: true).value,
          equals(claude),
        );
      },
    );
  });
}
