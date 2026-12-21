import 'dart:math';

import 'package:flutter/painting.dart';

import '../../arcade/canvas_kit.dart';

/// Toothed circle centered on the origin. [radius] is the tip radius.
Path gearPath(double radius, int teeth, {double depth = 0.18}) {
  final inner = radius * (1 - depth);
  final step = 2 * pi / teeth;
  final path = Path();
  for (var i = 0; i < teeth; i++) {
    final a = i * step;
    final points = [
      (inner, a),
      (radius, a + step * 0.18),
      (radius, a + step * 0.45),
      (inner, a + step * 0.63),
    ];
    for (final (r, angle) in points) {
      final p = Offset(cos(angle) * r, sin(angle) * r);
      if (i == 0 && angle == a) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
  }
  return path..close();
}

/// The shared canvas texts with named arguments, for the games that draw
/// many different labels.
class TextCache {
  final CanvasTexts _texts = CanvasTexts();

  set scaler(TextScaler scaler) => _texts.scaler = scaler;

  /// Number of cached texts.
  int get length => _texts.length;

  TextPainter get(
    String text, {
    required double size,
    required Color color,
    FontWeight weight = FontWeight.w700,
    double maxWidth = double.infinity,
  }) => _texts.get(text, size, color, weight: weight, maxWidth: maxWidth);

  /// Paints [text] centered on [center].
  void paintCentered(
    Canvas canvas,
    String text,
    Offset center, {
    required double size,
    required Color color,
    FontWeight weight = FontWeight.w700,
    double maxWidth = double.infinity,
  }) {
    final p = get(
      text,
      size: size,
      color: color,
      weight: weight,
      maxWidth: maxWidth,
    );
    p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
  }
}
