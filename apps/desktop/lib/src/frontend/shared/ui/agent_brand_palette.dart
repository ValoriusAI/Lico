import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/contracts/agent_product_identity.dart';
import 'package:licoup/src/contracts/target_candidate.dart';

const int _sampleSize = 32;
const int _hueBinCount = 12;

const Map<String, String> _agentBrandAssets = <String, String>{
  'openclaw': 'assets/agent-icons/openclaw.svg',
  'claude-code': 'assets/agent-icons/claude-code.svg',
  // ChatGPT blossom mark (no app-icon background).
  'codex': 'assets/agent-icons/codex-light.svg',
  'code': 'assets/agent-icons/vscode.png',
  'vscode': 'assets/agent-icons/vscode.png',
  // Official Antigravity mark extracted from the local app icon (no squircle).
  'antigravity': 'assets/agent-icons/antigravity.png',
  'opencode': 'assets/agent-icons/opencode.svg',
  'copilot': 'assets/agent-icons/copilot.svg',
  'kilo-code': 'assets/agent-icons/kilo-code.svg',
  'deepseek-harness': 'assets/agent-icons/deepseek-harness.svg',
  'hermes': 'assets/agent-icons/hermes.png',
  'kimi-code': 'assets/agent-icons/kimi-light.svg',
  'pi': 'assets/agent-icons/pi.svg',
  'grok': 'assets/agent-icons/grok.svg',
  'command-code': 'assets/agent-icons/command-code.svg',
  'devin': 'assets/agent-icons/devin.svg',
  'factory': 'assets/agent-icons/factory.svg',
};

const Map<String, String> _agentBrandDarkAssets = <String, String>{
  'codex': 'assets/agent-icons/codex-dark.svg',
  'kimi-code': 'assets/agent-icons/kimi-dark.svg',
  'opencode': 'assets/agent-icons/opencode-dark.svg',
};

const Set<String> _currentColorBrandKeys = <String>{
  'copilot',
  'devin',
  'factory',
};

/// Algorithmically extracted perceptual brand palette for an agent logo.
@immutable
final class AgentBrandPalette {
  const AgentBrandPalette({
    required this.primary,
    required this.secondary,
    required this.ringStops,
    this.isMultiHue = false,
    this.isMonochrome = false,
  });

  final Color primary;
  final Color secondary;

  /// Closed sweep stops (length >= 3, first == last) ready for SweepGradient.
  final List<Color> ringStops;
  final bool isMultiHue;
  final bool isMonochrome;

  @override
  bool operator ==(Object other) =>
      other is AgentBrandPalette &&
      other.primary == primary &&
      other.secondary == secondary &&
      other.isMultiHue == isMultiHue &&
      other.isMonochrome == isMonochrome &&
      listEquals(other.ringStops, ringStops);

  @override
  int get hashCode => Object.hash(
    primary,
    secondary,
    isMultiHue,
    isMonochrome,
    Object.hashAll(ringStops),
  );
}

/// Canonical asset key for [agentKeyOrId], or null if no brand asset exists.
String? resolveAgentBrandKey(String agentKeyOrId) {
  final trimmed = agentKeyOrId.trim();
  if (trimmed.isEmpty) return null;
  final canonical = canonicalAgentBrandKey(trimmed);
  if (canonical != null && _agentBrandAssets.containsKey(canonical)) {
    return canonical;
  }
  final lower = trimmed.toLowerCase();
  if (_agentBrandAssets.containsKey(lower)) {
    return lower;
  }
  return null;
}

/// Whether [agentKeyOrId] uses an SVG mark whose foreground is `currentColor`.
bool usesCurrentColorAgentBrandAsset(String agentKeyOrId) {
  final key = resolveAgentBrandKey(agentKeyOrId);
  return key != null && _currentColorBrandKeys.contains(key);
}

/// Resolves the canonical brand icon asset path for [agentKeyOrId] under
/// [brightness], shared between icon rendering and perceptual color sampling.
String? resolveAgentBrandAsset(
  String agentKeyOrId, {
  required Brightness brightness,
}) {
  final key = resolveAgentBrandKey(agentKeyOrId);
  if (key == null) return null;
  if (brightness == Brightness.dark) {
    return _agentBrandDarkAssets[key] ?? _agentBrandAssets[key];
  }
  return _agentBrandAssets[key];
}

final ValueNotifier<AgentBrandPalette?> _emptyPaletteNotifier =
    ValueNotifier<AgentBrandPalette?>(null);

final Map<(String, bool), ValueNotifier<AgentBrandPalette?>> _paletteCache =
    <(String, bool), ValueNotifier<AgentBrandPalette?>>{};

final Set<(String, bool)> _inFlightExtractions = <(String, bool)>{};

/// Clears cached extracted palettes (for isolated unit tests).
@visibleForTesting
void resetAgentBrandPaletteCache() {
  for (final notifier in _paletteCache.values) {
    notifier.dispose();
  }
  _paletteCache.clear();
  _inFlightExtractions.clear();
}

/// Returns a cached listenable palette for [target], resolving `target` before
/// `id` in the same priority order as [AgentBrandIcon].
ValueListenable<AgentBrandPalette?> listenAgentBrandPalette(
  TargetCandidate target, {
  required bool isDark,
}) {
  final key =
      resolveAgentBrandKey(target.target) ?? resolveAgentBrandKey(target.id);
  if (key == null) return _emptyPaletteNotifier;
  return listenAgentBrandPaletteByKey(key, isDark: isDark);
}

/// Returns a cached listenable palette for [agentKey], rasterizing its actual
/// PNG or SVG asset offscreen once per `(assetPath, isDark)` pair.
ValueListenable<AgentBrandPalette?> listenAgentBrandPaletteByKey(
  String agentKey, {
  required bool isDark,
}) {
  final key = resolveAgentBrandKey(agentKey);
  if (key == null) return _emptyPaletteNotifier;
  final asset = resolveAgentBrandAsset(
    key,
    brightness: isDark ? Brightness.dark : Brightness.light,
  );
  if (asset == null) return _emptyPaletteNotifier;

  final cacheKey = (asset, isDark);
  final notifier = _paletteCache.putIfAbsent(
    cacheKey,
    () => ValueNotifier<AgentBrandPalette?>(null),
  );
  if (notifier.value == null && _inFlightExtractions.add(cacheKey)) {
    unawaited(_loadAndExtract(cacheKey, key, asset, isDark, notifier));
  }
  return notifier;
}

Future<void> _loadAndExtract(
  (String, bool) cacheKey,
  String brandKey,
  String asset,
  bool isDark,
  ValueNotifier<AgentBrandPalette?> notifier,
) async {
  try {
    final rgba = asset.endsWith('.svg')
        ? await _rasterizeSvgAsset(
            asset,
            usesCurrentColor: _currentColorBrandKeys.contains(brandKey),
            isDark: isDark,
          )
        : await _rasterizeRasterAsset(asset);
    if (rgba == null || rgba.length < _sampleSize * _sampleSize * 4) return;
    final palette = extractBrandPaletteFromRgba(
      rgba,
      _sampleSize,
      _sampleSize,
      isDark: isDark,
    );
    if (identical(_paletteCache[cacheKey], notifier)) {
      notifier.value = palette;
    }
  } catch (_) {
    // Asset unavailable or decoder error in stripped test bundles: leave null
    // so callers use their theme fallback cleanly.
  } finally {
    _inFlightExtractions.remove(cacheKey);
  }
}

Future<Uint8List?> _rasterizeRasterAsset(String asset) async {
  final raw = await rootBundle.load(asset);
  final codec = await ui.instantiateImageCodec(
    raw.buffer.asUint8List(),
    targetWidth: _sampleSize,
    targetHeight: _sampleSize,
  );
  ui.Image? image;
  try {
    final frame = await codec.getNextFrame();
    image = frame.image;
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return bytes?.buffer.asUint8List();
  } finally {
    image?.dispose();
    codec.dispose();
  }
}

Future<Uint8List?> _rasterizeSvgAsset(
  String asset, {
  required bool usesCurrentColor,
  required bool isDark,
}) async {
  final currentColor = isDark ? Colors.white : Colors.black;
  final loader = SvgAssetLoader(
    asset,
    theme: usesCurrentColor ? SvgTheme(currentColor: currentColor) : null,
  );
  final pictureInfo = await vg.loadPicture(loader, null);
  ui.Picture? recorded;
  ui.Image? image;
  try {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final srcSize = pictureInfo.size;
    if (srcSize.width > 0 && srcSize.height > 0) {
      final scale = math.min(
        _sampleSize / srcSize.width,
        _sampleSize / srcSize.height,
      );
      final dx = (_sampleSize - srcSize.width * scale) / 2;
      final dy = (_sampleSize - srcSize.height * scale) / 2;
      canvas.translate(dx, dy);
      canvas.scale(scale);
    }
    canvas.drawPicture(pictureInfo.picture);
    recorded = recorder.endRecording();
    image = await recorded.toImage(_sampleSize, _sampleSize);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return bytes?.buffer.asUint8List();
  } finally {
    image?.dispose();
    recorded?.dispose();
    pictureInfo.picture.dispose();
  }
}

/// Extracts a perceptual OKLab brand palette from raw RGBA8888 pixels.
///
/// Uses chroma-exponent weighting (`w = (a / 255) * C^1.65`) across 12 OKLab
/// hue sectors so small vivid accents (like Kimi's electric blue dot inside a
/// monochrome lettermark) win over large neutral white/black strokes, while
/// multicolor marks produce an ordered multi-hue sweep and pure monochrome
/// marks preserve their subtle warm/cool stone or silver tint.
AgentBrandPalette extractBrandPaletteFromRgba(
  Uint8List rgba,
  int width,
  int height, {
  required bool isDark,
}) {
  final pixelCount = math.min(width * height, rgba.length ~/ 4);
  final binWeight = List<double>.filled(_hueBinCount, 0);
  final binL = List<double>.filled(_hueBinCount, 0);
  final binA = List<double>.filled(_hueBinCount, 0);
  final binB = List<double>.filled(_hueBinCount, 0);

  var totalChromaWeight = 0.0;
  var chromaticCoverage = 0.0;
  var totalVisibleCoverage = 0.0;
  var maxChroma = 0.0;

  // Track visible pixels for monochrome tint recovery (preferring non-black
  // midtones/highlights so dark outlines do not wash out subtle stone tones).
  var monoMidWeight = 0.0;
  var monoMidL = 0.0;
  var monoMidA = 0.0;
  var monoMidB = 0.0;

  var monoAllWeight = 0.0;
  var monoAllL = 0.0;
  var monoAllA = 0.0;
  var monoAllB = 0.0;

  for (var i = 0; i < pixelCount; i++) {
    final base = i * 4;
    final alphaByte = rgba[base + 3];
    if (alphaByte < 32) continue;

    final alpha = alphaByte / 255.0;
    final r = rgba[base] / 255.0;
    final g = rgba[base + 1] / 255.0;
    final b = rgba[base + 2] / 255.0;

    final (l, oa, ob) = _srgbToOklab(r, g, b);
    final chroma = math.sqrt(oa * oa + ob * ob);
    if (chroma > maxChroma) maxChroma = chroma;

    totalVisibleCoverage += alpha;
    monoAllWeight += alpha;
    monoAllL += alpha * l;
    monoAllA += alpha * oa;
    monoAllB += alpha * ob;

    if (l >= 0.15) {
      monoMidWeight += alpha;
      monoMidL += alpha * l;
      monoMidA += alpha * oa;
      monoMidB += alpha * ob;
    }

    if (chroma >= 0.04 && l >= 0.08 && l <= 0.97) {
      final w = alpha * math.pow(chroma, 1.65).toDouble();
      var hue = math.atan2(ob, oa);
      if (hue < 0) hue += 2 * math.pi;
      final bin = ((hue / (2 * math.pi)) * _hueBinCount).floor() % _hueBinCount;
      binWeight[bin] += w;
      binL[bin] += w * l;
      binA[bin] += w * oa;
      binB[bin] += w * ob;
      totalChromaWeight += w;
      chromaticCoverage += alpha;
    }
  }

  final isMonochrome =
      maxChroma < 0.04 ||
      totalChromaWeight <= 1e-6 ||
      (totalVisibleCoverage > 0 &&
          chromaticCoverage < totalVisibleCoverage * 0.008 &&
          maxChroma < 0.08);

  if (isMonochrome) {
    return _buildMonochromePalette(
      isDark: isDark,
      weight: monoMidWeight > 0 ? monoMidWeight : monoAllWeight,
      sumL: monoMidWeight > 0 ? monoMidL : monoAllL,
      sumA: monoMidWeight > 0 ? monoMidA : monoAllA,
      sumB: monoMidWeight > 0 ? monoMidB : monoAllB,
    );
  }

  // Group contiguous chromatic bins into distinct hue peaks so a vibrant hue
  // straddling a 30° bin boundary is not split or undercounted.
  final sectors = _extractHueSectors(
    binWeight: binWeight,
    binL: binL,
    binA: binA,
    binB: binB,
    totalWeight: totalChromaWeight,
  );

  // Multi-hue detection:
  // 1) Balanced rainbow: >= 3 sectors separated by >= 45° each >= 10% weight.
  // 2) Dominant-base spectrum (e.g. gradient marks like Antigravity where one
  //    primary fills >60% of the silhouette): >= 3 vivid sectors (C >= 0.10)
  //    separated by >= 60° each >= 5% weight, with >= 18% total weight outside
  //    the single largest sector.
  var multiHueSectors = _selectSeparatedSectors(
    sectors,
    minShare: 0.10,
    minAngleRad: math.pi / 4,
    totalWeight: totalChromaWeight,
  );
  if (multiHueSectors.length < 3 &&
      sectors.isNotEmpty &&
      (1.0 - sectors.first.weight / totalChromaWeight) >= 0.18) {
    final vivid = sectors
        .where((s) => math.sqrt(s.a * s.a + s.b * s.b) >= 0.10)
        .toList();
    final wideSpectrum = _selectSeparatedSectors(
      vivid,
      minShare: 0.05,
      minAngleRad: math.pi / 3,
      totalWeight: totalChromaWeight,
    );
    if (wideSpectrum.length >= 3) {
      multiHueSectors = wideSpectrum;
    }
  }

  if (multiHueSectors.length >= 3) {
    final byWeight = [...multiHueSectors]
      ..sort((a, b) => b.weight.compareTo(a.weight));
    final byHue = [...multiHueSectors]..sort((a, b) => a.hue.compareTo(b.hue));

    final ringColors = [
      for (final s in byHue)
        _oklabToNormalizedColor(
          s.l,
          s.a,
          s.b,
          minL: isDark ? 0.70 : 0.48,
          maxL: isDark ? 0.84 : 0.65,
          minChroma: 0.14,
        ),
    ];
    final primary = _oklabToNormalizedColor(
      byWeight[0].l,
      byWeight[0].a,
      byWeight[0].b,
      minL: isDark ? 0.70 : 0.48,
      maxL: isDark ? 0.84 : 0.65,
      minChroma: 0.14,
    );
    final secondary = _oklabToNormalizedColor(
      byWeight[1].l,
      byWeight[1].a,
      byWeight[1].b,
      minL: isDark ? 0.70 : 0.48,
      maxL: isDark ? 0.84 : 0.65,
      minChroma: 0.14,
    );
    return AgentBrandPalette(
      primary: primary,
      secondary: secondary,
      ringStops: List<Color>.unmodifiable([...ringColors, ringColors.first]),
      isMultiHue: true,
      isMonochrome: false,
    );
  }

  // Single or dual chromatic mark: merge peak hue bin +/- 1 neighbor.
  var peakBin = 0;
  for (var b = 1; b < _hueBinCount; b++) {
    if (binWeight[b] > binWeight[peakBin]) peakBin = b;
  }
  var sumW = 0.0;
  var sumL = 0.0;
  var sumA = 0.0;
  var sumB = 0.0;
  for (final delta in const [-1, 0, 1]) {
    final idx = (peakBin + delta + _hueBinCount) % _hueBinCount;
    sumW += binWeight[idx];
    sumL += binL[idx];
    sumA += binA[idx];
    sumB += binB[idx];
  }
  final primaryL = sumL / sumW;
  final primaryA = sumA / sumW;
  final primaryB = sumB / sumW;
  final primaryChroma = math.sqrt(primaryA * primaryA + primaryB * primaryB);
  final primaryHue = math.atan2(primaryB, primaryA);

  final primary = _oklabToNormalizedColor(
    primaryL,
    primaryA,
    primaryB,
    minL: isDark ? 0.70 : 0.46,
    maxL: isDark ? 0.85 : 0.64,
    minChroma: 0.10,
  );

  // Check if a strong secondary hue peak exists >= 45° away; otherwise derive
  // a luminous shifted highlight from primary.
  _HueSector? secondSector;
  for (final s in sectors) {
    if (s.weight < totalChromaWeight * 0.18) continue;
    if (_angularDistance(s.hue, primaryHue) >= math.pi / 4) {
      if (secondSector == null || s.weight > secondSector.weight) {
        secondSector = s;
      }
    }
  }

  final Color secondary;
  if (secondSector != null) {
    secondary = _oklabToNormalizedColor(
      secondSector.l,
      secondSector.a,
      secondSector.b,
      minL: isDark ? 0.74 : 0.48,
      maxL: isDark ? 0.88 : 0.66,
      minChroma: 0.10,
    );
  } else {
    final shiftedHue = primaryHue + (18.0 * math.pi / 180.0);
    final shiftedC = math.max(primaryChroma * 0.92, 0.08);
    final targetL = isDark
        ? (primaryL.clamp(0.70, 0.85) + 0.09).clamp(0.78, 0.93)
        : (primaryL.clamp(0.46, 0.64) - 0.09).clamp(0.36, 0.56);
    secondary = _oklabToSrgbColor(
      targetL,
      math.cos(shiftedHue) * shiftedC,
      math.sin(shiftedHue) * shiftedC,
    );
  }

  final deeperL = isDark
      ? (primaryL.clamp(0.70, 0.85) - 0.12).clamp(0.54, 0.74)
      : (primaryL.clamp(0.46, 0.64) + 0.12).clamp(0.56, 0.76);
  final deeper = _oklabToSrgbColor(deeperL, primaryA, primaryB);

  return AgentBrandPalette(
    primary: primary,
    secondary: secondary,
    ringStops: List<Color>.unmodifiable([primary, secondary, deeper, primary]),
    isMultiHue: false,
    isMonochrome: false,
  );
}

AgentBrandPalette _buildMonochromePalette({
  required bool isDark,
  required double weight,
  required double sumL,
  required double sumA,
  required double sumB,
}) {
  final rawA = weight > 0 ? sumA / weight : 0.0;
  final rawB = weight > 0 ? sumB / weight : 0.0;
  // Preserve subtle warm/cool tint of the logo while keeping it crisp metallic
  // silver (capped chroma <= 0.02).
  final rawC = math.sqrt(rawA * rawA + rawB * rawB);
  final scale = rawC > 0.02 ? 0.02 / rawC : 1.0;
  final a = rawA * scale;
  final b = rawB * scale;

  final baseL = isDark ? 0.86 : 0.42;
  final hiL = isDark ? 0.95 : 0.30;
  final loL = isDark ? 0.70 : 0.58;

  final primary = _oklabToSrgbColor(baseL, a, b);
  final secondary = _oklabToSrgbColor(hiL, a * 0.7, b * 0.7);
  final shadow = _oklabToSrgbColor(loL, a, b);

  return AgentBrandPalette(
    primary: primary,
    secondary: secondary,
    ringStops: List<Color>.unmodifiable([primary, secondary, shadow, primary]),
    isMultiHue: false,
    isMonochrome: true,
  );
}

final class _HueSector {
  const _HueSector({
    required this.weight,
    required this.l,
    required this.a,
    required this.b,
    required this.hue,
  });

  final double weight;
  final double l;
  final double a;
  final double b;
  final double hue;
}

List<_HueSector> _extractHueSectors({
  required List<double> binWeight,
  required List<double> binL,
  required List<double> binA,
  required List<double> binB,
  required double totalWeight,
}) {
  // Build candidate sectors from every non-empty bin merged with immediate
  // weaker neighbor if it is a local peak, or standalone if significant.
  final sectors = <_HueSector>[];
  final used = List<bool>.filled(_hueBinCount, false);
  final order = List<int>.generate(_hueBinCount, (i) => i)
    ..sort((a, b) => binWeight[b].compareTo(binWeight[a]));

  for (final bin in order) {
    if (used[bin] || binWeight[bin] <= 0) continue;
    used[bin] = true;
    var w = binWeight[bin];
    var l = binL[bin];
    var a = binA[bin];
    var b = binB[bin];

    // Absorb an adjacent weaker bin belonging to the same hue lobe so a vivid
    // hue straddling a 30° boundary (e.g. red-orange across 0°/30°) stays intact.
    for (final delta in const [-1, 1]) {
      final n = (bin + delta + _hueBinCount) % _hueBinCount;
      if (!used[n] && binWeight[n] > 0 && binWeight[n] <= binWeight[bin]) {
        used[n] = true;
        w += binWeight[n];
        l += binL[n];
        a += binA[n];
        b += binB[n];
      }
    }
    final avgL = l / w;
    final avgA = a / w;
    final avgB = b / w;
    var hue = math.atan2(avgB, avgA);
    if (hue < 0) hue += 2 * math.pi;
    sectors.add(_HueSector(weight: w, l: avgL, a: avgA, b: avgB, hue: hue));
  }
  sectors.sort((a, b) => b.weight.compareTo(a.weight));
  return sectors;
}

List<_HueSector> _selectSeparatedSectors(
  List<_HueSector> sectors, {
  required double minShare,
  required double minAngleRad,
  required double totalWeight,
}) {
  final chosen = <_HueSector>[];
  for (final sector in sectors) {
    if (sector.weight < totalWeight * minShare) continue;
    final tooClose = chosen.any(
      (existing) => _angularDistance(existing.hue, sector.hue) < minAngleRad,
    );
    if (!tooClose) {
      chosen.add(sector);
    }
  }
  return chosen;
}

double _angularDistance(double a, double b) {
  final diff = (a - b).abs() % (2 * math.pi);
  return diff > math.pi ? (2 * math.pi - diff) : diff;
}

double _srgbToLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _linearToSrgb(double c) {
  final clamped = c.clamp(0.0, 1.0);
  return clamped <= 0.0031308
      ? 12.92 * clamped
      : (1.055 * math.pow(clamped, 1.0 / 2.4).toDouble() - 0.055);
}

double _cbrt(double x) {
  if (x == 0) return 0;
  return x > 0
      ? math.pow(x, 1.0 / 3.0).toDouble()
      : -math.pow(-x, 1.0 / 3.0).toDouble();
}

(double, double, double) _srgbToOklab(double r, double g, double b) {
  final lr = _srgbToLinear(r);
  final lg = _srgbToLinear(g);
  final lb = _srgbToLinear(b);

  final l = 0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb;
  final m = 0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb;
  final s = 0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb;

  final lRoot = _cbrt(l);
  final mRoot = _cbrt(m);
  final sRoot = _cbrt(s);

  return (
    0.2104542553 * lRoot + 0.7936177850 * mRoot - 0.0040720468 * sRoot,
    1.9779984951 * lRoot - 2.4285922050 * mRoot + 0.4505937099 * sRoot,
    0.0259040371 * lRoot + 0.7827717662 * mRoot - 0.8086757660 * sRoot,
  );
}

(double, double, double) _oklabToLinearRgb(double l, double a, double b) {
  final lRoot = l + 0.3963377774 * a + 0.2158037573 * b;
  final mRoot = l - 0.1055613458 * a - 0.0638541728 * b;
  final sRoot = l - 0.0894841775 * a - 1.2914855480 * b;

  final ll = lRoot * lRoot * lRoot;
  final mm = mRoot * mRoot * mRoot;
  final ss = sRoot * sRoot * sRoot;

  return (
    4.0767416621 * ll - 3.3077115913 * mm + 0.2309699292 * ss,
    -1.2684380046 * ll + 2.6097574011 * mm - 0.3413193965 * ss,
    -0.0041960863 * ll - 0.7034186147 * mm + 1.7076147010 * ss,
  );
}

Color _oklabToNormalizedColor(
  double l,
  double a,
  double b, {
  required double minL,
  required double maxL,
  required double minChroma,
}) {
  final targetL = l.clamp(minL, maxL);
  final c = math.sqrt(a * a + b * b);
  final targetC = c > 1e-6 ? math.max(c, minChroma) : 0.0;
  final scale = c > 1e-6 ? targetC / c : 0.0;
  return _oklabToSrgbColor(targetL, a * scale, b * scale);
}

/// Converts OKLab `(l, a, b)` into an opaque sRGB [Color], bisecting chroma
/// along the exact same hue angle when out of sRGB gamut so hue never shifts.
Color _oklabToSrgbColor(double l, double a, double b) {
  final clampedL = l.clamp(0.0, 1.0);
  var (lr, lg, lb) = _oklabToLinearRgb(clampedL, a, b);
  if (lr < 0 || lr > 1 || lg < 0 || lg > 1 || lb < 0 || lb > 1) {
    var lo = 0.0;
    var hi = 1.0;
    for (var step = 0; step < 12; step++) {
      final mid = (lo + hi) * 0.5;
      final (tr, tg, tb) = _oklabToLinearRgb(clampedL, a * mid, b * mid);
      if (tr >= 0 && tr <= 1 && tg >= 0 && tg <= 1 && tb >= 0 && tb <= 1) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    (lr, lg, lb) = _oklabToLinearRgb(clampedL, a * lo, b * lo);
  }
  final r = (_linearToSrgb(lr) * 255.0).round().clamp(0, 255);
  final g = (_linearToSrgb(lg) * 255.0).round().clamp(0, 255);
  final bl = (_linearToSrgb(lb) * 255.0).round().clamp(0, 255);
  return Color.fromARGB(255, r, g, bl);
}
