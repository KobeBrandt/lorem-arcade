import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../../ui/app_theme.dart';
import '../../ui/color_symbol.dart';
import 'arrow_out_board.dart';
import 'arrow_out_game.dart';

/// Fill color of a block: one theme color per arrow direction, so lanes
/// read at a glance.
Color arrowOutBlockColor(List<Color> palette, ArrowDir dir) =>
    palette[dir.index % palette.length];

/// Badge color of key/lock pair [pair].
Color arrowOutPairColor(List<Color> palette, int pair) => switch (pair % 3) {
  0 => palette[4 % palette.length],
  1 => palette[5 % palette.length],
  _ => AppColors.accentMint,
};

/// Draws Arrow Out: a glass panel with cell wells, rounded arrow blocks
/// in the theme colors, cracked stones, ice and locks, blocks flying off
/// and hearts above the grid.
class ArrowOutPainter {
  static const Color _ink = AppColors.textOnAccent;
  static const Color _ice = Color(0xFFDDF1FF);
  static const Color _stoneFill = Color(0xFF3B3750);
  static const Color _stoneEdge = Color(0xFF6C6688);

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
  final Map<String, TextPainter> _texts = {};

  TextPainter _text(String value, double size, Color color) {
    final key = '$value|$size|${color.toARGB32()}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 60) _texts.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return _texts[key] = painter;
  }

  void render(Canvas canvas, ArrowOutGame game) {
    final grid = game.gridRect;
    final cell = game.cell;
    final board = game.board;
    final n = board.size;

    final panel = RRect.fromRectAndRadius(
      grid.inflate(8),
      Radius.circular(cell * 0.25 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);
    final wellRadius = Radius.circular(cell * 0.16);
    for (var row = 0; row < n; row++) {
      for (var col = 0; col < n; col++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            _cell(game, row, col).deflate(1.5),
            wellRadius,
          ),
          _wellFill,
        );
      }
    }

    for (final s in board.stones) {
      _drawStone(canvas, _cell(game, s ~/ n, s % n));
    }
    for (final burst in game.bursts) {
      _drawBurst(canvas, game, burst);
    }

    for (var id = 0; id < board.blocks.length; id++) {
      if (board.isGone(id)) continue;
      _drawBlock(
        canvas,
        game,
        id,
        board.rowOf(id),
        board.colOf(id),
        _offset(game, id),
        1,
      );
    }
    for (final f in game.flights) {
      final t = (f.time / f.duration).clamp(0.0, 1.0);
      _drawBlock(canvas, game, f.block, f.row, f.col, f.travelled, 1 - t * t);
    }

    _drawHearts(canvas, game);
  }

  /// How far block [id] is drawn from its board spot along its arrow, in
  /// cells: behind after a stone stop, out and back in a bump, a quick
  /// jitter when frozen or locked.
  double _offset(ArrowOutGame game, int id) {
    var off = -game.lag[id];
    final bump = game.bump[id];
    if (bump > 0) {
      final p = 1 - bump / ArrowOutGame.bumpTime;
      off += (game.bumpGap[id] + 0.12) * sin(pi * p);
    }
    final wobble = game.wobble[id];
    if (wobble > 0) {
      final p = 1 - wobble / ArrowOutGame.wobbleTime;
      off += 0.08 * sin(p * pi * 6) * (1 - p);
    }
    return off;
  }

  Rect _cell(ArrowOutGame game, int row, int col) => Rect.fromLTWH(
    game.gridRect.left + col * game.cell,
    game.gridRect.top + row * game.cell,
    game.cell,
    game.cell,
  );

  void _drawBlock(
    Canvas canvas,
    ArrowOutGame game,
    int id,
    int row,
    int col,
    double offset,
    double opacity,
  ) {
    final board = game.board;
    final b = board.blocks[id];
    final cell = game.cell;
    final d = b.dir;
    final tail = _cell(game, row, col);
    final head = _cell(
      game,
      row + (b.length - 1) * d.dr,
      col + (b.length - 1) * d.dc,
    );
    final shift = Offset(d.dc * offset * cell, d.dr * offset * cell);
    final rect = tail.expandToInclude(head).shift(shift).deflate(cell * 0.07);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.22));
    final color = arrowOutBlockColor(game.setup.style.palette, d);
    final a = opacity.clamp(0.0, 1.0);

    canvas.drawRRect(rrect, _fill..color = color.withValues(alpha: a));
    // Soft top light.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          rect.left + cell * 0.08,
          rect.top + cell * 0.06,
          rect.right - cell * 0.08,
          rect.top + min(rect.height * 0.4, cell * 0.32),
        ),
        Radius.circular(cell * 0.14),
      ),
      _fill..color = const Color(0xFFFFFFFF).withValues(alpha: 0.18 * a),
    );

    final headCenter = head.center + shift;
    final tailCenter = tail.center + shift;
    _drawArrow(canvas, tailCenter, headCenter, d, cell, a);

    final flash = id < game.flash.length ? game.flash[id] : 0.0;
    if (flash > 0) {
      _stroke
        ..color = AppColors.danger.withValues(alpha: min(1.0, flash * 3) * a)
        ..strokeWidth = max(2.0, cell * 0.08);
      canvas.drawRRect(rrect, _stroke);
    }

    final badge = tail.shift(shift).topLeft + Offset(cell * 0.27, cell * 0.27);
    final palette = game.setup.style.palette;
    final ice = board.isGone(id) ? 0 : board.iceOf(id);
    if (ice > 0) {
      canvas.drawRRect(rrect, _fill..color = _ice.withValues(alpha: 0.62 * a));
      _drawFrost(canvas, rect, cell, a);
      _drawBadge(canvas, badge, cell, _ice, a);
      final text = _text('$ice', (cell * 0.26).roundToDouble(), _ink);
      text.paint(canvas, badge - Offset(text.width / 2, text.height / 2));
    }
    final pairMark = tail.shift(shift).bottomRight - Offset(cell, cell) * 0.24;
    switch (b.kind) {
      case ArrowKind.lock:
        final locked = board.isLocked(id);
        if (locked) {
          canvas.drawRRect(
            rrect,
            _fill..color = const Color(0xFF000000).withValues(alpha: 0.38 * a),
          );
        }
        _drawBadge(canvas, badge, cell, arrowOutPairColor(palette, b.value), a);
        _drawPadlock(canvas, badge, cell * 0.18, open: !locked, opacity: a);
        _drawPairMark(canvas, game, pairMark, b.value, a);
      case ArrowKind.key:
        _drawBadge(canvas, badge, cell, arrowOutPairColor(palette, b.value), a);
        _drawKey(canvas, badge, cell * 0.18, a);
        _drawPairMark(canvas, game, pairMark, b.value, a);
      case ArrowKind.plain:
      case ArrowKind.frozen:
        break;
    }
  }

  /// The same shape on a lock and its key, for players who cannot tell
  /// the badge colors apart.
  void _drawPairMark(
    Canvas canvas,
    ArrowOutGame game,
    Offset at,
    int pair,
    double a,
  ) {
    if (!game.setup.style.showShapes) return;
    final ink = AppColors.text.withValues(alpha: a);
    drawColorSymbol(canvas, pair, at, game.cell * 0.2, _fill..color = ink);
  }

  /// A shaft from the tail to the head and a chevron at the head.
  void _drawArrow(
    Canvas canvas,
    Offset tail,
    Offset head,
    ArrowDir d,
    double cell,
    double a,
  ) {
    final dir = Offset(d.dc.toDouble(), d.dr.toDouble());
    final side = Offset(-dir.dy, dir.dx);
    final tip = head + dir * (cell * 0.24);
    final back = head - dir * (cell * 0.02);
    _stroke
      ..color = _ink.withValues(alpha: 0.85 * a)
      ..strokeWidth = max(2.0, cell * 0.1);
    canvas.drawLine(tail - dir * (cell * 0.22), back, _stroke);
    final wing = cell * 0.2;
    final path = Path()
      ..moveTo(back.dx + side.dx * wing, back.dy + side.dy * wing)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(back.dx - side.dx * wing, back.dy - side.dy * wing);
    canvas.drawPath(path, _stroke);
  }

  void _drawBadge(Canvas canvas, Offset c, double cell, Color color, double a) {
    canvas.drawCircle(
      c,
      cell * 0.19,
      _fill..color = AppColors.well.withValues(alpha: 0.85 * a),
    );
    canvas.drawCircle(
      c,
      cell * 0.16,
      _fill..color = color.withValues(alpha: a),
    );
  }

  void _drawFrost(Canvas canvas, Rect r, double cell, double a) {
    _stroke
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.75 * a)
      ..strokeWidth = max(1.0, cell * 0.035);
    // A few short frost streaks in a corner.
    final c = r.bottomRight - Offset(cell * 0.3, cell * 0.3);
    for (var i = 0; i < 3; i++) {
      final angle = pi / 6 + i * pi / 3;
      final v = Offset(cos(angle), sin(angle)) * (cell * 0.11);
      canvas.drawLine(c - v, c + v, _stroke);
    }
  }

  void _drawPadlock(
    Canvas canvas,
    Offset c,
    double s, {
    required bool open,
    required double opacity,
  }) {
    final body = Rect.fromCenter(
      center: c + Offset(0, s * 0.25),
      width: s * 1.1,
      height: s * 0.8,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(s * 0.15)),
      _fill..color = _ink.withValues(alpha: opacity),
    );
    _stroke
      ..color = _ink.withValues(alpha: opacity)
      ..strokeWidth = max(1.2, s * 0.2);
    final shackle = Rect.fromCenter(
      center: c + Offset(open ? s * 0.3 : 0, -s * 0.2 - (open ? s * 0.15 : 0)),
      width: s * 0.7,
      height: s * 0.8,
    );
    canvas.drawArc(shackle, pi, pi, false, _stroke);
  }

  void _drawKey(Canvas canvas, Offset c, double s, double a) {
    _stroke
      ..color = _ink.withValues(alpha: a)
      ..strokeWidth = max(1.2, s * 0.2);
    final ring = c + Offset(-s * 0.35, 0);
    canvas.drawCircle(ring, s * 0.3, _stroke);
    final end = c + Offset(s * 0.7, 0);
    canvas.drawLine(ring + Offset(s * 0.3, 0), end, _stroke);
    canvas.drawLine(end, end + Offset(0, s * 0.3), _stroke);
    canvas.drawLine(
      end - Offset(s * 0.3, 0),
      end + Offset(-s * 0.3, s * 0.25),
      _stroke,
    );
  }

  void _drawStone(Canvas canvas, Rect r) {
    final s = r.width;
    Offset at(double x, double y) => Offset(r.left + s * x, r.top + s * y);
    final rock = Path()..moveTo(at(0.18, 0.4).dx, at(0.18, 0.4).dy);
    for (final p in [
      at(0.32, 0.17),
      at(0.66, 0.14),
      at(0.85, 0.36),
      at(0.82, 0.74),
      at(0.55, 0.87),
      at(0.22, 0.78),
    ]) {
      rock.lineTo(p.dx, p.dy);
    }
    rock.close();
    canvas.drawPath(rock, _fill..color = _stoneFill);
    _stroke
      ..color = _stoneEdge
      ..strokeWidth = max(1.5, s * 0.05);
    canvas.drawPath(rock, _stroke);
    // The crack that says it will break.
    final crack = Path()
      ..moveTo(at(0.5, 0.15).dx, at(0.5, 0.15).dy)
      ..lineTo(at(0.44, 0.38).dx, at(0.44, 0.38).dy)
      ..lineTo(at(0.58, 0.5).dx, at(0.58, 0.5).dy)
      ..lineTo(at(0.48, 0.72).dx, at(0.48, 0.72).dy);
    _stroke
      ..color = AppColors.textMuted
      ..strokeWidth = max(1.2, s * 0.035);
    canvas.drawPath(crack, _stroke);
  }

  void _drawBurst(Canvas canvas, ArrowOutGame game, ArrowBurst burst) {
    final n = game.board.size;
    final r = _cell(game, burst.cell ~/ n, burst.cell % n);
    final t = burst.time / ArrowBurst.duration;
    final a = (1 - t).clamp(0.0, 1.0);
    _fill.color = _stoneEdge.withValues(alpha: a);
    for (var i = 0; i < 7; i++) {
      final angle = i * 2 * pi / 7 + 0.4;
      final dist = r.width * (0.1 + 0.55 * t);
      final p = r.center + Offset(cos(angle), sin(angle)) * dist;
      canvas.drawCircle(p, r.width * 0.07 * (1 - t * 0.5), _fill);
    }
  }

  /// Three hearts centered above the grid, when there is room.
  void _drawHearts(Canvas canvas, ArrowOutGame game) {
    final size = min(26.0, game.cell * 0.5);
    final top = game.gridRect.top - 20 - size;
    if (top < 4) return;
    final left = game.gridRect.center.dx - size * 1.7;
    for (var i = 0; i < arrowOutHearts; i++) {
      final full = i < game.board.heartsLeft;
      _drawHeart(
        canvas,
        Rect.fromLTWH(left + i * size * 1.2, top, size, size),
        full,
      );
    }
  }

  void _drawHeart(Canvas canvas, Rect r, bool full) {
    final w = r.width, h = r.height;
    final path = Path()
      ..moveTo(r.left + w / 2, r.top + h * 0.9)
      ..cubicTo(
        r.left - w * 0.1,
        r.top + h * 0.45,
        r.left + w * 0.15,
        r.top - h * 0.05,
        r.left + w / 2,
        r.top + h * 0.25,
      )
      ..cubicTo(
        r.left + w * 0.85,
        r.top - h * 0.05,
        r.left + w * 1.1,
        r.top + h * 0.45,
        r.left + w / 2,
        r.top + h * 0.9,
      )
      ..close();
    if (full) {
      canvas.drawPath(path, _fill..color = AppColors.danger);
    } else {
      _stroke
        ..color = AppColors.textMuted
        ..strokeWidth = 1.5;
      canvas.drawPath(path, _stroke);
    }
  }
}
