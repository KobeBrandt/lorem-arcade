import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import '../../ui/color_symbol.dart';
import 'rail_lay_board.dart';
import 'rail_lay_game.dart';

/// Draws Rail Lay: a glass panel with dark cell wells, rocks and lakes,
/// stations as colored platforms, laid track tinted in the color of the
/// line it reaches (red where two lines meet), and the tray with the
/// skip button, the tile in hand and the next two tiles.
class RailLayPainter {
  /// Track that reaches no station yet.
  static const Color loose = Color(0xFF9A93B8);
  static const Color _rock = Color(0xFF5B5670);
  static const Color _rockLight = Color(0xFF7A7590);
  static const Color _lake = Color(0xFF2F6FB8);
  static const Color _lakeLight = Color(0xFF7FB8F0);

  final Map<String, TextPainter> _texts = {};

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _wellFill = Paint()..color = AppColors.well;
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

  void render(Canvas canvas, RailLayGame game) {
    final grid = game.gridRect;
    final cell = game.cell;
    final board = game.board;
    final puzzle = board.puzzle;
    final layout = board.layout;
    final palette = game.setup.style.palette;
    final n = board.size;

    final panel = RRect.fromRectAndRadius(
      grid.inflate(8),
      Radius.circular(cell * 0.3 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);

    final wellRadius = Radius.circular(cell * 0.16);
    for (var i = 0; i < n * n; i++) {
      final r = _cellRect(game, i);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.deflate(1.5), wellRadius),
        _wellFill,
      );
      final terrain = puzzle.terrain[i];
      if (terrain == railRock) {
        _drawRock(canvas, r);
      } else if (terrain == railLake) {
        _drawLake(canvas, r);
      } else if (terrain >= 0) {
        _drawStation(
          canvas,
          r,
          palette[terrain % palette.length],
          game.setup.style.showShapes ? terrain : null,
          layout.isLinked(terrain),
          layout.stationColor(i) == railMixed,
        );
      }
      final piece = board.pieces[i];
      if (piece != null) {
        drawPiece(
          canvas,
          r,
          piece,
          (s) => _colorOf(layout.segmentColor(i, s), palette),
        );
      }
    }

    _drawTray(canvas, game);
  }

  Color _colorOf(int color, List<Color> palette) {
    if (color == railMixed) return AppColors.danger;
    if (color < 0) return loose;
    return palette[color % palette.length];
  }

  Rect _cellRect(RailLayGame game, int index) {
    final n = game.board.size;
    return Rect.fromLTWH(
      game.gridRect.left + (index % n) * game.cell,
      game.gridRect.top + (index ~/ n) * game.cell,
      game.cell,
      game.cell,
    );
  }

  void _drawTray(Canvas canvas, RailLayGame game) {
    final board = game.board;
    final hand = board.hand;

    // Skip button: a round glass button with the skips left.
    final skip = game.skipRect;
    final canSkip = board.skipsLeft > 0 && !board.over && hand != null;
    canvas.drawCircle(
      skip.center,
      skip.width / 2,
      _fill..color = canSkip ? AppColors.glassStrong : AppColors.glassFillLow,
    );
    canvas.drawCircle(skip.center, skip.width / 2, _border);
    final textColor = canSkip ? AppColors.text : AppColors.textMuted;
    _centerText(
      canvas,
      _text('Skip', skip.width * 0.24, textColor),
      skip.center.translate(0, -skip.width * 0.1),
    );
    _centerText(
      canvas,
      _text('${board.skipsLeft}', skip.width * 0.2, AppColors.textMuted),
      skip.center.translate(0, skip.width * 0.2),
    );

    // Tile in hand, with a pulse ring that says "tap to turn".
    final handRect = game.handRect;
    final handBox = RRect.fromRectAndRadius(
      handRect,
      Radius.circular(handRect.width * 0.18),
    );
    canvas.drawRRect(handBox, _panelFill);
    canvas.drawRRect(handBox.deflate(4), _wellFill);
    if (hand != null) {
      final pulse = 0.5 + 0.5 * sin(game.clock * 3);
      canvas.drawRRect(
        handBox,
        _stroke
          ..color = AppColors.accentMint.withValues(alpha: 0.35 + 0.4 * pulse)
          ..strokeWidth = 2,
      );
      drawPiece(
        canvas,
        handRect.deflate(handRect.width * 0.08),
        hand,
        (_) => loose,
      );
      if (hand.kind.rotations > 1) _drawTurnHint(canvas, handRect);
    } else {
      canvas.drawRRect(handBox, _border);
    }

    final upcoming = board.upcoming;
    for (var i = 0; i < game.nextRects.length; i++) {
      final r = game.nextRects[i];
      final box = RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.18));
      canvas.drawRRect(box, _fill..color = AppColors.glassFillLow);
      canvas.drawRRect(box, _border);
      if (i < upcoming.length) {
        final faded = loose.withValues(alpha: i == 0 ? 0.8 : 0.5);
        drawPiece(
          canvas,
          r.deflate(r.width * 0.1),
          RailPiece(upcoming[i]),
          (_) => faded,
        );
      }
    }
    final more = board.tilesLeft - 1 - upcoming.length;
    if (more > 0 && game.nextRects.isNotEmpty) {
      final last = game.nextRects.last;
      _centerText(
        canvas,
        _text('+$more', last.width * 0.2, AppColors.textMuted),
        Offset(last.center.dx, last.bottom + last.width * 0.2),
      );
    }
  }

  /// A small curved arrow in the top right corner of the hand box.
  void _drawTurnHint(Canvas canvas, Rect r) {
    final s = r.width;
    final c = Offset(r.right - s * 0.16, r.top + s * 0.16);
    final radius = s * 0.07;
    _stroke
      ..color = AppColors.textMuted
      ..strokeWidth = max(1.5, s * 0.025);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: radius),
      -pi * 0.9,
      pi * 1.5,
      false,
      _stroke,
    );
    final tip = c + Offset(cos(pi * 0.6), sin(pi * 0.6)) * radius;
    canvas.drawLine(tip, tip.translate(radius * 0.7, -radius * 0.1), _stroke);
    canvas.drawLine(tip, tip.translate(-radius * 0.1, -radius * 0.7), _stroke);
  }

  /// Draws [piece] in the square [r]; [colorOf] gives the color of each
  /// segment. The first segment of a bridge goes over the second.
  void drawPiece(
    Canvas canvas,
    Rect r,
    RailPiece piece,
    Color Function(int segment) colorOf,
  ) {
    final segments = piece.segments;
    final s = r.width;
    for (var i = segments.length - 1; i >= 0; i--) {
      final path = _segmentPath(r, segments[i]);
      final color = colorOf(i);
      if (i == 0 && segments.length > 1) {
        // The upper deck of a bridge: a dark gap on both sides.
        _stroke
          ..color = AppColors.well
          ..strokeWidth = s * 0.5
          ..strokeCap = StrokeCap.butt;
        canvas.drawPath(
          _segmentPath(r.deflate(s * 0.14), segments[i]),
          _stroke,
        );
        _stroke.strokeCap = StrokeCap.round;
      }
      _stroke
        ..color = color.withValues(alpha: 0.28)
        ..strokeWidth = s * 0.34;
      canvas.drawPath(path, _stroke);
      _stroke
        ..color = color
        ..strokeWidth = max(2.0, s * 0.12);
      canvas.drawPath(path, _stroke);
    }
  }

  /// The track of one segment with port [mask]: a line through, a
  /// quarter circle for a bend, or arms from the middle.
  Path _segmentPath(Rect r, int mask) {
    final c = r.center;
    Offset port(int d) => switch (d) {
      railNorth => r.topCenter,
      railEast => r.centerRight,
      railSouth => r.bottomCenter,
      _ => r.centerLeft,
    };
    final dirs = [
      for (var d = 0; d < 4; d++)
        if (mask & (1 << d) != 0) d,
    ];
    final path = Path();
    if (dirs.length == 2 && dirs[1] - dirs[0] != 2) {
      final a = port(dirs[0]), b = port(dirs[1]);
      path
        ..moveTo(a.dx, a.dy)
        ..conicTo(c.dx, c.dy, b.dx, b.dy, sqrt1_2);
    } else if (dirs.length == 2) {
      final a = port(dirs[0]), b = port(dirs[1]);
      path
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy);
    } else {
      for (final d in dirs) {
        final p = port(d);
        path
          ..moveTo(c.dx, c.dy)
          ..lineTo(p.dx, p.dy);
      }
    }
    return path;
  }

  void _drawStation(
    Canvas canvas,
    Rect r,
    Color color,
    int? symbol,
    bool linked,
    bool clash,
  ) {
    final s = r.width;
    final body = RRect.fromRectAndRadius(
      r.deflate(s * 0.14),
      Radius.circular(s * 0.18),
    );
    canvas.drawRRect(body, _fill..color = color);
    // Platform roof and a door.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          r.left + s * 0.24,
          r.top + s * 0.26,
          r.right - s * 0.24,
          r.top + s * 0.38,
        ),
        Radius.circular(s * 0.04),
      ),
      _fill..color = AppColors.textOnAccent.withValues(alpha: 0.55),
    );
    _fill.color = AppColors.textOnAccent.withValues(alpha: 0.7);
    if (symbol != null) {
      // The color's shape in place of the door.
      final at = Offset(r.center.dx, r.top + s * 0.62);
      drawColorSymbol(canvas, symbol, at, s * 0.3, _fill);
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            r.center.dx - s * 0.09,
            r.top + s * 0.48,
            r.center.dx + s * 0.09,
            r.bottom - s * 0.2,
          ),
          Radius.circular(s * 0.04),
        ),
        _fill,
      );
    }
    if (linked || clash) {
      canvas.drawRRect(
        body.inflate(s * 0.05),
        _stroke
          ..color = clash ? AppColors.danger : AppColors.text
          ..strokeWidth = max(1.5, s * 0.05),
      );
    }
  }

  void _drawRock(Canvas canvas, Rect r) {
    final s = r.width;
    Offset at(double x, double y) => Offset(r.left + s * x, r.top + s * y);
    final points = [
      at(0.2, 0.7),
      at(0.26, 0.4),
      at(0.45, 0.24),
      at(0.68, 0.3),
      at(0.82, 0.56),
      at(0.76, 0.78),
      at(0.36, 0.82),
    ];
    final path = Path()..addPolygon(points, true);
    canvas.drawPath(path, _fill..color = _rock);
    final shine = Path()
      ..addPolygon([
        at(0.32, 0.42),
        at(0.46, 0.3),
        at(0.6, 0.34),
        at(0.42, 0.48),
      ], true);
    canvas.drawPath(shine, _fill..color = _rockLight);
  }

  void _drawLake(Canvas canvas, Rect r) {
    final s = r.width;
    canvas.drawOval(
      Rect.fromCenter(center: r.center, width: s * 0.76, height: s * 0.6),
      _fill..color = _lake,
    );
    _stroke
      ..color = _lakeLight.withValues(alpha: 0.7)
      ..strokeWidth = max(1.2, s * 0.03);
    for (final dy in [-0.06, 0.08]) {
      final y = r.center.dy + s * dy;
      canvas.drawLine(
        Offset(r.center.dx - s * 0.16, y),
        Offset(r.center.dx + s * 0.1, y),
        _stroke,
      );
    }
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

  void _centerText(Canvas canvas, TextPainter text, Offset center) {
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
  }
}
