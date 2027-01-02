import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'fixture_data.dart' show fixtureHome;

/// Deterministic 240x140 dark starry UI preview PNGs for the M2 design fixture.
/// Generated purely in Dart with `dart:io` `zlib` so the fixture carries zero
/// external binary assets while rendering crisp, realistic dark-mode cards.
const int fixturePreviewPngWidth = 240;
const int fixturePreviewPngHeight = 140;

enum FixturePreviewVariant {
  dashboardRail('dashboard-rail-preview.png'),
  approvalCardDark('approval-card-dark-preview.png');

  const FixturePreviewVariant(this.fileName);
  final String fileName;
}

final Map<FixturePreviewVariant, _CachedFixturePng> _cache = {};

final class _CachedFixturePng {
  _CachedFixturePng(this.bytes, this.base64, this.filePath);

  final Uint8List bytes;
  final String base64;
  final String filePath;
}

/// Returns the cached PNG bytes, base64 payload, and materialized local path
/// under [fixtureHome] for [variant].
({Uint8List bytes, String base64, String dataUrl, String filePath, String name})
fixturePreviewPng(FixturePreviewVariant variant) {
  final cached = _cache.putIfAbsent(variant, () {
    final bytes = _encodeRgbPng(
      fixturePreviewPngWidth,
      fixturePreviewPngHeight,
      _renderPreviewPixels(
        fixturePreviewPngWidth,
        fixturePreviewPngHeight,
        variant,
      ),
    );
    final encoded = base64Encode(bytes);
    final filePath = _materializePreviewFile(variant.fileName, bytes);
    return _CachedFixturePng(bytes, encoded, filePath);
  });
  return (
    bytes: cached.bytes,
    base64: cached.base64,
    dataUrl: 'data:image/png;base64,${cached.base64}',
    filePath: cached.filePath,
    name: variant.fileName,
  );
}

String _materializePreviewFile(String fileName, Uint8List bytes) {
  final target = File('$fixtureHome/attachments/$fileName');
  try {
    target.parent.createSync(recursive: true);
    if (!target.existsSync() || target.lengthSync() != bytes.length) {
      target.writeAsBytesSync(bytes, flush: true);
    }
    return target.path;
  } on Object {
    return '';
  }
}

Uint8List _renderPreviewPixels(
  int width,
  int height,
  FixturePreviewVariant variant,
) {
  final rgb = Uint8List(width * height * 3);

  void blendPixel(int x, int y, int r, int g, int b, double alpha) {
    if (x < 0 || x >= width || y < 0 || y >= height || alpha <= 0) return;
    final i = (y * width + x) * 3;
    final inv = 1.0 - alpha;
    rgb[i] = (rgb[i] * inv + r * alpha).round().clamp(0, 255);
    rgb[i + 1] = (rgb[i + 1] * inv + g * alpha).round().clamp(0, 255);
    rgb[i + 2] = (rgb[i + 2] * inv + b * alpha).round().clamp(0, 255);
  }

  void fillRect(
    int x0,
    int y0,
    int w,
    int h,
    int r,
    int g,
    int b,
    double alpha, {
    int radius = 0,
  }) {
    final x1 = x0 + w - 1;
    final y1 = y0 + h - 1;
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        if (radius > 0) {
          final dx = x < x0 + radius
              ? (x0 + radius - x)
              : x > x1 - radius
              ? (x - (x1 - radius))
              : 0;
          final dy = y < y0 + radius
              ? (y0 + radius - y)
              : y > y1 - radius
              ? (y - (y1 - radius))
              : 0;
          if (dx > 0 && dy > 0 && dx * dx + dy * dy > radius * radius) {
            continue;
          }
        }
        blendPixel(x, y, r, g, b, alpha);
      }
    }
  }

  void strokeRect(
    int x0,
    int y0,
    int w,
    int h,
    int r,
    int g,
    int b,
    double alpha,
  ) {
    for (var x = x0; x < x0 + w; x++) {
      blendPixel(x, y0, r, g, b, alpha);
      blendPixel(x, y0 + h - 1, r, g, b, alpha);
    }
    for (var y = y0 + 1; y < y0 + h - 1; y++) {
      blendPixel(x0, y, r, g, b, alpha);
      blendPixel(x0 + w - 1, y, r, g, b, alpha);
    }
  }

  // Deep starry night gradient with subtle violet + cyan ambient nebulae.
  for (var y = 0; y < height; y++) {
    final ty = y / (height - 1);
    for (var x = 0; x < width; x++) {
      final tx = x / (width - 1);
      var r = 10.0 + tx * 8.0 + ty * 6.0;
      var g = 13.0 + tx * 7.0 + ty * 8.0;
      var b = 24.0 + tx * 14.0 + ty * 12.0;

      // Violet nebula top-left.
      final dvx = (tx - 0.24) * 1.4;
      final dvy = (ty - 0.28) * 1.6;
      final violet = math.exp(-(dvx * dvx + dvy * dvy) * 4.5);
      r += violet * 52.0;
      g += violet * 24.0;
      b += violet * 96.0;

      // Cyan nebula bottom-right.
      final dcx = (tx - 0.78) * 1.3;
      final dcy = (ty - 0.74) * 1.6;
      final cyan = math.exp(-(dcx * dcx + dcy * dcy) * 5.0);
      r += cyan * 14.0;
      g += cyan * 64.0;
      b += cyan * 84.0;

      final i = (y * width + x) * 3;
      rgb[i] = r.round().clamp(0, 255);
      rgb[i + 1] = g.round().clamp(0, 255);
      rgb[i + 2] = b.round().clamp(0, 255);
    }
  }

  // Crisp deterministic stars.
  for (var s = 0; s < 28; s++) {
    final sx = ((s * 73 + 19) % (width - 8)) + 4;
    final sy = ((s * 41 + 11) % (height - 8)) + 4;
    final bright = 0.35 + (s % 4) * 0.16;
    blendPixel(sx, sy, 232, 240, 255, bright);
    if (s % 3 == 0) {
      blendPixel(sx + 1, sy, 180, 210, 255, bright * 0.45);
      blendPixel(sx, sy + 1, 180, 210, 255, bright * 0.45);
    }
  }

  if (variant == FixturePreviewVariant.dashboardRail) {
    // Sleek 72px-proportioned dark frosted rail + workspace preview card.
    fillRect(10, 10, 34, 120, 8, 10, 18, 0.84, radius: 9);
    strokeRect(10, 10, 34, 120, 255, 255, 255, 0.16);
    // Avatar dot + 3 rail buttons (active one highlighted in cyan-violet).
    fillRect(18, 18, 18, 18, 128, 114, 255, 0.9, radius: 9);
    fillRect(17, 46, 20, 20, 76, 208, 255, 0.28, radius: 6);
    strokeRect(17, 46, 20, 20, 114, 224, 255, 0.55);
    fillRect(17, 74, 20, 20, 255, 255, 255, 0.10, radius: 6);
    fillRect(17, 102, 20, 20, 255, 255, 255, 0.08, radius: 6);

    // Main workspace glass panel.
    fillRect(52, 10, 178, 120, 10, 12, 20, 0.78, radius: 10);
    strokeRect(52, 10, 178, 120, 255, 255, 255, 0.16);
    // Header accent pill + chat bubble silhouettes + composer bar.
    fillRect(64, 20, 62, 10, 220, 232, 255, 0.22, radius: 5);
    fillRect(188, 20, 30, 10, 102, 214, 255, 0.32, radius: 5);
    fillRect(64, 42, 110, 24, 255, 255, 255, 0.09, radius: 7);
    fillRect(114, 72, 104, 20, 134, 112, 255, 0.34, radius: 7);
    fillRect(64, 104, 154, 16, 6, 8, 14, 0.75, radius: 8);
    strokeRect(64, 104, 154, 16, 255, 255, 255, 0.18);
  } else {
    // Dark approval card contrast preview: faint white transcript behind a
    // crisp translucent black approval card.
    fillRect(18, 16, 132, 8, 245, 245, 250, 0.26, radius: 3);
    fillRect(18, 30, 176, 8, 245, 245, 250, 0.22, radius: 3);
    fillRect(18, 116, 148, 8, 245, 245, 250, 0.24, radius: 3);

    // Centered pure-black translucent approval card with rim highlight.
    fillRect(26, 28, 188, 84, 9, 11, 16, 0.88, radius: 11);
    strokeRect(26, 28, 188, 84, 255, 255, 255, 0.22);
    // Amber-gold approval dot + title + body lines.
    fillRect(40, 42, 10, 10, 255, 198, 92, 0.92, radius: 5);
    fillRect(58, 43, 86, 8, 240, 244, 255, 0.82, radius: 3);
    fillRect(40, 62, 156, 6, 204, 212, 232, 0.44, radius: 3);
    fillRect(40, 74, 122, 6, 204, 212, 232, 0.34, radius: 3);
    // Deny & Allow buttons.
    fillRect(114, 88, 42, 16, 255, 255, 255, 0.12, radius: 6);
    fillRect(162, 88, 42, 16, 82, 214, 255, 0.85, radius: 6);
  }

  return rgb;
}

Uint8List _encodeRgbPng(int width, int height, Uint8List rgb) {
  final raw = BytesBuilder(copy: false);
  final stride = width * 3;
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // filter type 0 (None)
    final start = y * stride;
    raw.add(Uint8List.sublistView(rgb, start, start + stride));
  }
  final compressed = zlib.encode(raw.takeBytes());

  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 2) // color type: Truecolor RGB
    ..setUint8(10, 0) // compression
    ..setUint8(11, 0) // filter
    ..setUint8(12, 0); // interlace

  final out = BytesBuilder(copy: false)
    ..add(const [137, 80, 78, 71, 13, 10, 26, 10])
    ..add(_pngChunk('IHDR', ihdr.buffer.asUint8List()))
    ..add(_pngChunk('IDAT', compressed))
    ..add(_pngChunk('IEND', const []));
  return out.takeBytes();
}

Uint8List _pngChunk(String type, List<int> data) {
  final typeBytes = ascii.encode(type);
  final length = ByteData(4)..setUint32(0, data.length);
  final crcInput = BytesBuilder(copy: false)
    ..add(typeBytes)
    ..add(data);
  final crc = ByteData(4)..setUint32(0, _crc32(crcInput.takeBytes()));
  return (BytesBuilder(copy: false)
        ..add(length.buffer.asUint8List())
        ..add(typeBytes)
        ..add(data)
        ..add(crc.buffer.asUint8List()))
      .takeBytes();
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) != 0 ? (crc >>> 1) ^ 0xEDB88320 : (crc >>> 1);
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
