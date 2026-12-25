import 'dart:math';
import 'dart:ui';

/// Draws one shape per color id, so colors can be told apart without
/// color vision: circle, triangle, square, diamond, star, plus.
/// The shapes match the ones on the Color Flow blocks.
///
/// [size] is the width of the shape, [paint] its fill.
void drawColorSymbol(
  Canvas canvas,
  int colorId,
  Offset c,
  double size,
  Paint paint,
) {
  final h = size / 2;
  switch (colorId % 6) {
    case 0: // circle
      canvas.drawCircle(c, h, paint);
    case 1: // triangle
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - h)
          ..lineTo(c.dx + h, c.dy + h * 0.8)
          ..lineTo(c.dx - h, c.dy + h * 0.8)
          ..close(),
        paint,
      );
    case 2: // square
      canvas.drawRect(
        Rect.fromCenter(center: c, width: size * 0.85, height: size * 0.85),
        paint,
      );
    case 3: // diamond
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - h)
          ..lineTo(c.dx + h, c.dy)
          ..lineTo(c.dx, c.dy + h)
          ..lineTo(c.dx - h, c.dy)
          ..close(),
        paint,
      );
    case 4: // star
      final path = Path();
      for (var k = 0; k < 10; k++) {
        final radius = k.isEven ? h : h * 0.45;
        final a = -pi / 2 + k * pi / 5;
        final p = c + Offset(cos(a), sin(a)) * radius;
        k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path..close(), paint);
    default: // plus
      final bar = size * 0.3;
      canvas.drawRect(
        Rect.fromCenter(center: c, width: size, height: bar),
        paint,
      );
      canvas.drawRect(
        Rect.fromCenter(center: c, width: bar, height: size),
        paint,
      );
  }
}

const Color _darkInk = Color(0xFF14121F);
const Color _lightInk = Color(0xFFFFFFFF);

/// Contrast ratio of two solid colors, as WCAG counts it: 1 to 21.
double contrastRatio(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

/// Color of a symbol drawn on top of [base]: dark ink, or light on the
/// few colors where that stands out more. Always at least 3:1.
Color symbolColorOn(Color base) =>
    contrastRatio(_darkInk, base) >= contrastRatio(_lightInk, base)
    ? _darkInk
    : _lightInk;

/// Spoken name of color id [color] by the shape drawn on it (see
/// [drawColorSymbol]), so it stays right in every theme: 'circle'.
String colorSymbolName(int color) => const [
  'circle',
  'triangle',
  'square',
  'diamond',
  'star',
  'plus',
][color % 6];
