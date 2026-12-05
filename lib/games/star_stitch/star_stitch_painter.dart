import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import '../../ui/glass_page.dart' show starColor;
import 'star_stitch_game.dart';

/// Draws Star Stitch: a glass panel of night sky with a faint dot per
/// empty cell, the line as a soft lavender glow with a bright core, and
/// every star as a four-pointed sparkle. Free stars twinkle in grey,
/// linked ones shine gold. The line end pulses in mint, and the stars it
/// may link next get a faint mint ring. The start star sits in a ring,
/// the end star in a double ring, numbered stars wear their number.
/// A finished constellation glows mint.
class StitchPainter {
  /// Sparkle radius and ring radius as a share of a cell.
  static const double _starSize = 0.26;
  static const double _ringSize = 0.36;

  /// Twinkle speed of the free stars and pulse speed of the line end.
  static const double _twinkleSpeed = 2.2;
  static const double _pulseSpeed = 4;

  final Map<String, TextPainter> _texts = {};

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = AppColors.glassBorder;
  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void render(Canvas canvas, StarStitchGame game) {
    final grid = game.gridRect;
    final cell = game.cell;
    final panel = RRect.fromRectAndRadius(
      grid.inflate(8),
      Radius.circular(cell * 0.3 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);
    _renderSky(canvas, game);
    _renderLine(canvas, game);
    _renderMarks(canvas, game);
    final stars = game.level.stars.toList()..sort();
    for (final index in stars) {
      _renderStar(canvas, game, index);
    }
  }

  /// A faint dot on every cell without a star.
  void _renderSky(Canvas canvas, StarStitchGame game) {
    _fill.color = AppColors.textMuted.withValues(alpha: 0.16);
    for (var i = 0; i < game.level.cellCount; i++) {
      if (game.level.stars.contains(i)) continue;
      canvas.drawCircle(game.cellCenter(i), game.cell * 0.04, _fill);
    }
  }

  void _renderLine(Canvas canvas, StarStitchGame game) {
    final path = game.board.path;
    if (path.length < 2) return;
    final first = game.cellCenter(path.first);
    final line = Path()..moveTo(first.dx, first.dy);
    for (final index in path.skip(1)) {
      final at = game.cellCenter(index);
      line.lineTo(at.dx, at.dy);
    }
    final solved = game.board.solved;
    final glow = solved ? 0.35 + 0.2 * sin(game.clock * _pulseSpeed) : 0.22;
    final color = solved ? AppColors.accentMint : AppColors.accentLavender;
    canvas.drawPath(
      line,
      _stroke
        ..color = color.withValues(alpha: glow)
        ..strokeWidth = game.cell * 0.28,
    );
    canvas.drawPath(
      line,
      _stroke
        ..color = color
        ..strokeWidth = max(2.0, game.cell * 0.06),
    );
  }

  /// Rings: start, end, the pulsing line end and the stars it may link.
  void _renderMarks(Canvas canvas, StarStitchGame game) {
    final level = game.level;
    final board = game.board;
    final cell = game.cell;
    final ring = cell * _ringSize;
    _stroke.strokeWidth = max(1.5, cell * 0.04);
    canvas.drawCircle(
      game.cellCenter(level.start),
      ring,
      _stroke..color = AppColors.text.withValues(alpha: 0.7),
    );
    final end = level.end;
    if (end != null) {
      _stroke.color = AppColors.accentLavender;
      canvas.drawCircle(game.cellCenter(end), ring, _stroke);
      canvas.drawCircle(game.cellCenter(end), ring * 0.78, _stroke);
    }
    if (board.solved) return;
    final pulse = 0.5 + 0.5 * sin(game.clock * _pulseSpeed);
    _fill.color = AppColors.accentMint.withValues(alpha: 0.18 + 0.2 * pulse);
    canvas.drawCircle(game.cellCenter(board.head), ring, _fill);
    _stroke.color = AppColors.accentMint.withValues(alpha: 0.45);
    for (final n in level.neighbours(board.head)) {
      if (level.stars.contains(n) &&
          !board.isLinked(n) &&
          board.allowedNext(n)) {
        canvas.drawCircle(game.cellCenter(n), ring * 0.9, _stroke);
      }
    }
  }

  void _renderStar(Canvas canvas, StarStitchGame game, int index) {
    final center = game.cellCenter(index);
    final cell = game.cell;
    final linked = game.board.isLinked(index);
    final twinkle = linked
        ? 1.0
        : 0.75 + 0.25 * sin(game.clock * _twinkleSpeed + index * 1.7);
    final radius = cell * _starSize * twinkle;
    _fill.color = linked ? starColor : AppColors.textMuted;
    canvas.drawPath(_sparkle(center, radius), _fill);
    final number = game.level.numberOf(index);
    if (number > 0) {
      final label = _text('$number', max(9.0, cell * 0.26), AppColors.text);
      final at = center + Offset(cell * 0.3, cell * 0.3);
      label.paint(canvas, at - Offset(label.width / 2, label.height / 2));
    }
  }

  /// A four-pointed sparkle of [radius] around [center].
  Path _sparkle(Offset center, double radius) {
    final waist = radius * 0.32;
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final r = i.isEven ? radius : waist;
      final a = -pi / 2 + i * pi / 4;
      final p = center + Offset(cos(a) * r, sin(a) * r);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  TextPainter _text(String value, double size, Color color) {
    final key = '$value|$size|${color.toARGB32()}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 40) _texts.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return _texts[key] = painter;
  }
}
