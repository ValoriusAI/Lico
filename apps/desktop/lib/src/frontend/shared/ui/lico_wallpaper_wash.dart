import 'package:flutter/painting.dart';

import 'package:licoup/src/contracts/presentation/wallpaper_preference.dart';
import 'package:licoup/src/frontend/appearance/design_values.g.dart';
import 'package:licoup/src/frontend/shared/ui/theme_colors.dart';

/// Ready-made plain colors. Each preserves its serialized [rgb] id across
/// themes and pairs a clean light ground with a curated nocturnal [darkRgb]
/// so dark mode never crushes warm pastels into muddy olive or brown.
enum WallpaperColorPreset {
  oat(0xF1E8D9, darkRgb: 0x11100E),
  apricot(0xF6E3CF, darkRgb: 0x15100D),
  rose(0xF0DEDB, darkRgb: 0x160D13),
  taro(0xE6DFF2, darkRgb: 0x110D1D),
  mist(0xDAE6EF, darkRgb: 0x0B121F),
  sage(0xDCE7DA, darkRgb: 0x0A1412),
  stone(0xE4E3E0, darkRgb: 0x0F0F12),
  slate(0xCDD3DF, darkRgb: 0x0C1018);

  const WallpaperColorPreset(this.rgb, {required this.darkRgb});

  final int rgb;
  final int darkRgb;

  String get id => WallpaperIds.color(rgb);
}

/// Resolves a stored 24-bit wallpaper [rgb] for the active [colors] theme,
/// applying curated nocturnal tones for built-in presets in dark mode and
/// readability clamping for custom hues.
Color resolveWallpaperColor(LicoThemeColors colors, int rgb) {
  if (colors.isDark) {
    for (final preset in WallpaperColorPreset.values) {
      if (preset.rgb == rgb) {
        return readableGround(colors, Color(0xFF000000 | preset.darkRgb));
      }
    }
  }
  return readableGround(colors, Color(0xFF000000 | rgb));
}

/// Whether text placed straight on a ground this bright stays readable:
/// secondary text at 4.5:1 and metadata at 3:1.
bool _reads(LicoThemeColors colors, double luminance) {
  double contrast(Color ink) {
    final other = ink.computeLuminance();
    return colors.isDark
        ? (other + 0.05) / (luminance + 0.05)
        : (luminance + 0.05) / (other + 0.05);
  }

  return contrast(colors.textSecondary) >= 4.5 &&
      contrast(colors.textMuted) >= 3;
}

/// The plain ground [color] becomes in this theme: itself while text reads on
/// it, else the nearest lightness of the same hue on which it does.
Color readableGround(LicoThemeColors colors, Color color) {
  if (_reads(colors, color.computeLuminance())) return color;
  var chosen = HSLColor.fromColor(color);
  // Warm yellow/orange custom hues turn olive-muddy when darkened at high
  // saturation; gently damping saturation keeps dark grounds refined.
  if (colors.isDark && chosen.hue >= 18 && chosen.hue <= 78) {
    chosen = chosen.withSaturation((chosen.saturation * 0.42).clamp(0.0, 0.30));
  }
  var fails = chosen.lightness;
  var reads = colors.isDark ? 0.0 : 1.0;
  while ((reads - fails).abs() > 0.004) {
    final middle = (reads + fails) / 2;
    final candidate = chosen.withLightness(middle).toColor();
    _reads(colors, candidate.computeLuminance())
        ? reads = middle
        : fails = middle;
  }
  return chosen.withLightness(reads).toColor();
}

/// How an imported wallpaper recedes into the ground so that text placed
/// straight on it stays readable.
///
/// The ground color covers [veil] of the picture. Covering drains color, so
/// what is left is saturated first; otherwise a dark photo turns to grey milk
/// on a light ground.
final class LicoWallpaperWash {
  const LicoWallpaperWash({required this.ground, required this.veil});

  /// The lightest wash under which secondary text reads at 4.5:1 and metadata
  /// at 3:1 over every one of [tones].
  factory LicoWallpaperWash.of(LicoThemeColors colors, List<Color> tones) {
    bool reads(double veil) {
      final wash = LicoWallpaperWash(ground: colors.background, veil: veil);
      return tones.every(
        (tone) => _reads(colors, wash.apply(tone).computeLuminance()),
      );
    }

    var low = _lightest;
    var high = _heaviest;
    if (reads(low)) high = low;
    while (high - low > 0.01) {
      final middle = (low + high) / 2;
      reads(middle) ? high = middle : low = middle;
    }
    return LicoWallpaperWash(ground: colors.background, veil: high);
  }

  static const _lightest = 0.2;
  static const _heaviest = 0.94;
  static const _saturation = 1.35;
  static const _red = 0.2126;
  static const _green = 0.7152;
  static const _blue = 0.0722;

  final Color ground;
  final double veil;

  /// The wash as one color matrix, so picture and veil are a single pass.
  ColorFilter get filter {
    final keep = 1 - veil;
    List<double> row(double red, double green, double blue, double ground) => [
      keep * red,
      keep * green,
      keep * blue,
      0,
      veil * ground * 255,
    ];
    const grey = 1 - _saturation;
    return ColorFilter.matrix([
      ...row(grey * _red + _saturation, grey * _green, grey * _blue, ground.r),
      ...row(grey * _red, grey * _green + _saturation, grey * _blue, ground.g),
      ...row(grey * _red, grey * _green, grey * _blue + _saturation, ground.b),
      ...const [0, 0, 0, 1, 0],
    ]);
  }

  /// What [filter] makes of [color].
  Color apply(Color color) {
    final grey = color.r * _red + color.g * _green + color.b * _blue;
    double channel(double value, double ground) =>
        ((1 - veil) * (grey + (value - grey) * _saturation) + veil * ground)
            .clamp(0, 1);
    return Color.from(
      alpha: DsLicoWallpaperWash.compositeAlpha,
      red: channel(color.r, ground.r),
      green: channel(color.g, ground.g),
      blue: channel(color.b, ground.b),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LicoWallpaperWash &&
      other.ground == ground &&
      other.veil == veil;

  @override
  int get hashCode => Object.hash(ground, veil);
}
