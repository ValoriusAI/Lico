import 'dart:ui';

/// A repaint boundary retains the drawImage command, not the expensive
/// commands that produced its pixels. The display list owns its own image
/// reference, so neither the painter nor a global cache needs to keep one.
void paintRetainedPixels(
  Canvas canvas,
  Size size,
  double dpr,
  void Function(Canvas canvas, Size size) paint,
) {
  if (size.isEmpty) return;
  final recorder = PictureRecorder();
  final layer = Canvas(recorder)..scale(dpr);
  paint(layer, size);
  final picture = recorder.endRecording();
  try {
    final image = picture.toImageSync(
      (size.width * dpr).ceil(),
      (size.height * dpr).ceil(),
    );
    try {
      canvas.save();
      canvas.clipRect(Offset.zero & size, doAntiAlias: false);
      canvas.scale(1 / dpr);
      canvas.drawImage(
        image,
        Offset.zero,
        Paint()..filterQuality = FilterQuality.none,
      );
      canvas.restore();
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}
