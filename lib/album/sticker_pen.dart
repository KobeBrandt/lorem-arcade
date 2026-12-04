import 'dart:math';

import 'package:flutter/material.dart';

/// Draws one sticker motif with [StickerPen] in a 0..1 unit square.
typedef StickerDraw = void Function(StickerPen pen);

/// Small vector toolkit for the sticker art. Every coordinate is in a
/// 0..1 unit square, so the art scales to any size. In [silhouette]
/// mode every color turns into one flat shade, which shows a locked
/// sticker as its outline only.
class StickerPen {
  StickerPen(this.canvas, this.size, this.tint, {this.silhouette = false});

  final Canvas canvas;
  final Size size;

  /// The set's own color.
  final Color tint;
  final bool silhouette;

  static const Color _shadow = Color(0xFF3B374F);

  /// Any fixed color, or the silhouette shade.
  Color x(Color color) => silhouette ? _shadow : color;

  /// Main color: the set's tint.
  Color get m => x(tint);

  /// Light color: off white.
  Color get l => x(const Color(0xFFFFF8EE));

  /// Dark color: deep ink.
  Color get k => x(const Color(0xFF2A2540));

  /// Gold, for coins, crowns and stars.
  Color get g => x(const Color(0xFFFFD86B));

  /// Warm red, for fire, hearts and danger.
  Color get r => x(const Color(0xFFFF6B6B));

  /// Water blue.
  Color get b => x(const Color(0xFF6BC5FF));

  /// Leaf green.
  Color get n => x(const Color(0xFF7BE0A0));

  /// The disc behind the motif, used to punch holes.
  Color get bg => silhouette
      ? const Color(0xFF1C1A28)
      : Color.lerp(tint, const Color(0xFFFFFFFF), 0.78)!;

  Offset _p(double x, double y) => Offset(x * size.width, y * size.height);

  double _u(double v) => v * size.width;

  Paint _fill(Color c) => Paint()..color = c;

  Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = _u(w)
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Path _path(List<double> xy, {bool close = true}) {
    final path = Path()..moveTo(xy[0] * size.width, xy[1] * size.height);
    for (var i = 2; i + 1 < xy.length; i += 2) {
      path.lineTo(xy[i] * size.width, xy[i + 1] * size.height);
    }
    if (close) path.close();
    return path;
  }

  void circle(double x, double y, double r, Color c) =>
      canvas.drawCircle(_p(x, y), _u(r), _fill(c));

  void ring(double x, double y, double r, double w, Color c) =>
      canvas.drawCircle(_p(x, y), _u(r), _line(c, w));

  void rect(
    double x,
    double y,
    double w,
    double h,
    Color c, {
    double round = 0.04,
  }) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(_u(x), _u(y), _u(w), _u(h)),
      Radius.circular(_u(round)),
    ),
    _fill(c),
  );

  void oval(double x, double y, double w, double h, Color c) => canvas.drawOval(
    Rect.fromCenter(center: _p(x, y), width: _u(w), height: _u(h)),
    _fill(c),
  );

  /// Filled polygon from a flat x, y list.
  void poly(List<double> xy, Color c) => canvas.drawPath(_path(xy), _fill(c));

  /// Open (or [close]d) line through a flat x, y list.
  void stroke(List<double> xy, double w, Color c, {bool close = false}) =>
      canvas.drawPath(_path(xy, close: close), _line(c, w));

  /// Arc of a circle; angles in turns (0..1), 0 is to the right.
  void arc(
    double x,
    double y,
    double r,
    double start,
    double sweep,
    double w,
    Color c,
  ) => canvas.drawArc(
    Rect.fromCircle(center: _p(x, y), radius: _u(r)),
    start * 2 * pi,
    sweep * 2 * pi,
    false,
    _line(c, w),
  );

  void star(double x, double y, double r, Color c, {int points = 5}) {
    final xy = <double>[];
    for (var i = 0; i < points * 2; i++) {
      final a = -pi / 2 + i * pi / points;
      final d = i.isEven ? r : r * 0.45;
      xy
        ..add(x + cos(a) * d)
        ..add(y + sin(a) * d);
    }
    poly(xy, c);
  }

  /// Gear with square teeth and a hole in the middle.
  void cog(double x, double y, double r, Color c, {int teeth = 8}) {
    final xy = <double>[];
    final step = 2 * pi / teeth;
    for (var i = 0; i < teeth; i++) {
      final a = i * step;
      for (final (da, d) in [
        (0.0, r * 0.78),
        (step * 0.2, r),
        (step * 0.5, r),
        (step * 0.7, r * 0.78),
      ]) {
        xy
          ..add(x + cos(a + da) * d)
          ..add(y + sin(a + da) * d);
      }
    }
    poly(xy, c);
    circle(x, y, r * 0.3, bg);
  }

  void heart(double x, double y, double s, Color c) {
    circle(x - s * 0.25, y - s * 0.1, s * 0.28, c);
    circle(x + s * 0.25, y - s * 0.1, s * 0.28, c);
    poly([
      x - s * 0.52,
      y - s * 0.02,
      x + s * 0.52,
      y - s * 0.02,
      x,
      y + s * 0.5,
    ], c);
  }

  /// Water or ink drop.
  void drop(double x, double y, double s, Color c) {
    circle(x, y + s * 0.2, s * 0.4, c);
    poly([
      x - s * 0.36,
      y + s * 0.05,
      x + s * 0.36,
      y + s * 0.05,
      x,
      y - s * 0.6,
    ], c);
  }

  void flame(double x, double y, double s, Color c, Color core) {
    poly([
      x - s * 0.4,
      y + s * 0.3,
      x - s * 0.3,
      y - s * 0.15,
      x - s * 0.1,
      y + s * 0.0,
      x,
      y - s * 0.6,
      x + s * 0.15,
      y - s * 0.1,
      x + s * 0.3,
      y - s * 0.3,
      x + s * 0.4,
      y + s * 0.3,
    ], c);
    circle(x, y + s * 0.3, s * 0.4, c);
    circle(x, y + s * 0.35, s * 0.2, core);
  }

  void crown(double x, double y, double s, Color c) {
    poly([
      x - s * 0.5,
      y + s * 0.3,
      x - s * 0.5,
      y - s * 0.3,
      x - s * 0.25,
      y,
      x,
      y - s * 0.4,
      x + s * 0.25,
      y,
      x + s * 0.5,
      y - s * 0.3,
      x + s * 0.5,
      y + s * 0.3,
    ], c);
  }

  /// Dice face with [pips] pips (1 to 6).
  void dice(double x, double y, double s, int pips, Color face, Color pip) {
    rect(x - s / 2, y - s / 2, s, s, face, round: s * 0.2);
    final o = s * 0.27;
    final spots = switch (pips) {
      1 => [(0.0, 0.0)],
      2 => [(-o, -o), (o, o)],
      3 => [(-o, -o), (0.0, 0.0), (o, o)],
      4 => [(-o, -o), (o, -o), (-o, o), (o, o)],
      5 => [(-o, -o), (o, -o), (0.0, 0.0), (-o, o), (o, o)],
      _ => [(-o, -o), (o, -o), (-o, 0.0), (o, 0.0), (-o, o), (o, o)],
    };
    for (final (dx, dy) in spots) {
      circle(x + dx, y + dy, s * 0.09, pip);
    }
  }

  void text(String value, double x, double y, double s, Color c) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: c,
          fontSize: _u(s),
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      _p(x, y) - Offset(painter.width / 2, painter.height / 2),
    );
  }

  /// Shine dot that makes a shape look glossy.
  void shine(double x, double y, double r) =>
      circle(x, y, r, silhouette ? _shadow : const Color(0x99FFFFFF));
}

/// Paints a die-cut round sticker: white edge, tinted disc, motif.
class StickerPainter extends CustomPainter {
  const StickerPainter({
    required this.draw,
    required this.tint,
    this.silhouette = false,
  });

  final StickerDraw draw;
  final Color tint;
  final bool silhouette;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = StickerPen(canvas, size, tint, silhouette: silhouette);
    if (!silhouette) {
      canvas.drawCircle(
        Offset(size.width * 0.5, size.height * 0.53),
        size.width * 0.47,
        Paint()..color = const Color(0x55000000),
      );
    }
    pen
      ..circle(0.5, 0.5, 0.47, silhouette ? const Color(0xFF2A2838) : pen.l)
      ..circle(0.5, 0.5, 0.42, pen.bg);
    draw(pen);
  }

  @override
  bool shouldRepaint(StickerPainter old) =>
      old.tint != tint || old.silhouette != silhouette || old.draw != draw;
}
