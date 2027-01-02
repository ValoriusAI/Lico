import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:licoup/src/frontend/shared/ui/loading_effects/loading_loop.dart';

/// A waffle whose nine wells fill with taro cream corner to corner, then empty
/// in the same order.
class WaffleLoadingPainter extends LoadingLoopPainter {
  WaffleLoadingPainter(super.phase, super.palette);

  static const loop = LoadingLoopStyle(
    painter: WaffleLoadingPainter.new,
    period: Duration(milliseconds: 1900),
    restPhase: 0.34,
  );

  static const Color _darkPlateBase = Color.fromARGB(255, 0x1A, 0x17, 0x2B);
  static const Color _darkRimBase = Color.fromARGB(255, 0x2A, 0x25, 0x42);
  static const Color _darkWellBase = Color.fromARGB(255, 0x0C, 0x0A, 0x15);
  static const Color _darkCellBase = Color.fromARGB(255, 0x6E, 0x56, 0xCF);

  static const Color _lightPlateBase = Color.fromARGB(255, 0xF1, 0xEC, 0xFA);
  static const Color _lightRimBase = Color.fromARGB(255, 0xDF, 0xD5, 0xF2);
  static const Color _lightWellBase = Color.fromARGB(255, 0xE1, 0xD8, 0xF3);

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    if (side <= 0) return;
    // Below this the wafer's rim would leave no room for the wells.
    final plate = !palette.mono && side >= 17;
    final pad = plate ? side * 0.1 : side * 0.03;
    final gap = plate ? side * 0.07 : side * 0.1;
    final cell = (side - pad * 2 - gap * 2) / 3;
    final origin = Offset((size.width - side) / 2, (size.height - side) / 2);
    final isDark = !palette.onLight;
    final primaryTone = palette.tones[0];
    if (plate) {
      final plateColor = isDark
          ? Color.lerp(_darkPlateBase, primaryTone, 0.16)!
          : Color.lerp(_lightPlateBase, primaryTone, 0.12)!;
      final rimColor = isDark
          ? Color.lerp(_darkRimBase, primaryTone, 0.28)!
          : Color.lerp(_lightRimBase, primaryTone, 0.22)!;
      final rimStroke = math.max(0.75, side * 0.03);
      final plateRect = origin & Size.square(side);
      final plateCorner = Radius.circular(side * 0.24);
      canvas.drawRRect(
        RRect.fromRectAndRadius(plateRect, plateCorner),
        Paint()..color = plateColor,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          plateRect.deflate(rimStroke * 0.5),
          Radius.circular(math.max(0, side * 0.24 - rimStroke * 0.5)),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rimStroke
          ..color = rimColor,
      );
    }
    final wellColor = plate
        ? (isDark
              ? Color.lerp(_darkWellBase, primaryTone, 0.06)!
              : Color.lerp(_lightWellBase, primaryTone, 0.18)!)
        : primaryTone.withValues(alpha: primaryTone.a * 0.2);
    final well = Paint()..color = wellColor;
    final darkStartCell = Color.lerp(_darkCellBase, primaryTone, 0.45)!;
    for (var row = 0; row < 3; row++) {
      for (var column = 0; column < 3; column++) {
        final rect =
            origin +
                Offset(pad + column * (cell + gap), pad + row * (cell + gap)) &
            Size.square(cell);
        final corner = Radius.circular(cell * 0.3);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, corner), well);
        final diagonal = (row + column) / 4;
        final fill = _fill(diagonal);
        if (fill <= 0) continue;
        final cellColor = palette.mono
            ? primaryTone
            : isDark
            ? Color.lerp(darkStartCell, palette.tones[2], diagonal)!
            : Color.lerp(primaryTone, palette.tones[2], diagonal)!;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: rect.center,
              width: cell * fill,
              height: cell * fill,
            ),
            corner * fill,
          ),
          Paint()..color = cellColor,
        );
      }
    }
  }

  double _fill(double diagonal) {
    double window(double start, double length) =>
        ((phase.value - start - diagonal * 0.30) / length).clamp(0.0, 1.0);
    final poured = Curves.easeOutBack.transform(window(0.04, 0.18));
    final eaten = Curves.easeInCubic.transform(window(0.54, 0.16));
    return math.max(0, poured * (1 - eaten));
  }
}
