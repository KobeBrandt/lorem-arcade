import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import '../../ui/color_symbol.dart';
import 'ink_ramp_game.dart';
import 'ink_ramp_model.dart';

/// Draws Ink Ramp: the board, its zones and parts, the ink lines, the
/// balls with their trails, the cups and the ink meter.
class InkRampPainter {
  static const Color ink = Color(0xFFE4DBFF);
  static const Color gold = Color(0xFFFFD36E);
  static const Color plainBall = Color(0xFFF4F1FF);
  static const Color popColor = AppColors.danger;

  final Map<String, TextPainter> _texts = {};

  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _glow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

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
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return _texts[key] = painter;
  }

  void render(Canvas canvas, InkRampGame game) {
    final s = game.scale;
    final board = game.board;
    final time = game.sim?.time ?? 0;
    _board(canvas, game);
    canvas.save();
    canvas.translate(game.boardRect.left, game.boardRect.top);
    canvas.scale(s);
    for (final f in board.fans) {
      _fan(canvas, f, game.clock);
    }
    for (final r in board.noDraw) {
      _noDraw(canvas, r);
    }
    for (final r in board.solids) {
      _solid(canvas, r);
    }
    for (final g in board.gates) {
      _gate(canvas, g, time);
    }
    for (final p in board.pads) {
      _pad(canvas, p);
    }
    for (final sp in board.spikes) {
      _spikes(canvas, sp);
    }
    for (var i = 0; i < board.pickups.length; i++) {
      final taken = game.sim?.pickedUp.contains(i) ?? false;
      _star(canvas, board.pickups[i], game.clock, taken);
    }
    for (var i = 0; i < board.cups.length; i++) {
      _cup(canvas, game, i);
    }
    for (final sp in board.spouts) {
      _spout(canvas, game, sp);
    }
    for (final line in game.strokes) {
      _line(canvas, line);
    }
    final current = game.current;
    if (current != null) _line(canvas, current);
    final run = game.sim;
    if (run != null) {
      for (final b in run.balls) {
        _ball(canvas, game, b);
      }
    }
    for (final p in game.puffs) {
      final t = p.age / InkRampGame.puffLife;
      _stroke
        ..strokeWidth = 0.8
        ..color = p.color.withValues(alpha: 1 - t);
      canvas.drawCircle(p.at, ballRadius + t * 5, _stroke);
    }
    if (game.blockedFlash > 0) {
      _fill.color = popColor.withValues(alpha: 0.35 * game.blockedFlash);
      canvas.drawCircle(game.blockedAt, 3.5, _fill);
    }
    canvas.restore();
    _meter(canvas, game);
    _hint(canvas, game);
  }

  void _board(Canvas canvas, InkRampGame game) {
    final r = RRect.fromRectAndRadius(
      game.boardRect,
      const Radius.circular(AppRadii.tube),
    );
    _fill.color = AppColors.well;
    canvas.drawRRect(r, _fill);
    _fill.color = AppColors.glassFillLow;
    final s = game.scale;
    for (var y = 10.0; y < worldHeight; y += 10) {
      for (var x = 10.0; x < worldWidth; x += 10) {
        canvas.drawCircle(
          game.toScreen(Offset(x, y)),
          max(0.8, s * 0.25),
          _fill,
        );
      }
    }
    _stroke
      ..strokeWidth = 1
      ..color = AppColors.glassBorder;
    canvas.drawRRect(r, _stroke);
  }

  void _noDraw(Canvas canvas, Rect r) {
    canvas.save();
    canvas.clipRect(r);
    _fill.color = AppColors.danger.withValues(alpha: 0.06);
    canvas.drawRect(r, _fill);
    _stroke
      ..strokeWidth = 1.1
      ..color = AppColors.danger.withValues(alpha: 0.28);
    for (var x = r.left - r.height; x < r.right; x += 3.5) {
      canvas.drawLine(
        Offset(x, r.bottom),
        Offset(x + r.height, r.top),
        _stroke,
      );
    }
    canvas.restore();
    _stroke
      ..strokeWidth = 0.4
      ..color = AppColors.danger.withValues(alpha: 0.5);
    canvas.drawRect(r, _stroke);
  }

  void _solid(Canvas canvas, Rect r) {
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(1.5));
    _fill.color = const Color(0xFF2A2640);
    canvas.drawRRect(rr, _fill);
    _stroke
      ..strokeWidth = 0.5
      ..color = AppColors.glassBorder;
    canvas.drawRRect(rr, _stroke);
  }

  void _fan(Canvas canvas, Fan f, double clock) {
    final r = f.area;
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(2));
    _fill.color = AppColors.accentMint.withValues(alpha: 0.05);
    canvas.drawRRect(rr, _fill);
    final dir = f.push > 0 ? 1.0 : -1.0;
    canvas.save();
    canvas.clipRRect(rr);
    _stroke
      ..strokeWidth = 0.6
      ..color = AppColors.accentMint.withValues(alpha: 0.35);
    final shift = (clock * 18) % 10;
    for (var y = r.top + 4; y < r.bottom - 2; y += 6) {
      for (var x = r.left - 10 + shift; x < r.right + 10; x += 10) {
        final cx = dir > 0 ? x : r.right - (x - r.left);
        canvas.drawLine(
          Offset(cx - dir * 1.5, y - 1.5),
          Offset(cx, y),
          _stroke,
        );
        canvas.drawLine(
          Offset(cx - dir * 1.5, y + 1.5),
          Offset(cx, y),
          _stroke,
        );
      }
    }
    canvas.restore();
    _stroke
      ..strokeWidth = 0.3
      ..color = AppColors.accentMint.withValues(alpha: 0.4);
    canvas.drawRRect(rr, _stroke);
  }

  void _gate(Canvas canvas, Gate g, double time) {
    _stroke
      ..strokeWidth = 0.4
      ..color = AppColors.glassBorder;
    final y = g.rest.center.dy;
    canvas.drawLine(Offset(g.sweep.left, y), Offset(g.sweep.right, y), _stroke);
    final bar = RRect.fromRectAndRadius(g.at(time), const Radius.circular(1.5));
    _fill.color = AppColors.accentLavender;
    canvas.drawRRect(bar, _fill);
  }

  void _pad(Canvas canvas, Strip p) {
    _glow
      ..strokeWidth = 2.6
      ..color = AppColors.accentMint.withValues(alpha: 0.5);
    canvas.drawLine(p.a, p.b, _glow);
    _stroke
      ..strokeWidth = wallRadius * 2
      ..color = AppColors.accentMint;
    canvas.drawLine(p.a, p.b, _stroke);
  }

  void _spikes(Canvas canvas, Strip sp) {
    final d = sp.b - sp.a;
    final len = d.distance;
    if (len < 0.1) return;
    final u = d / len;
    final n = Offset(u.dy, -u.dx);
    final count = max(2, (len / 2.2).round());
    final path = Path();
    for (var i = 0; i < count; i++) {
      final a = sp.a + u * (len * i / count);
      final b = sp.a + u * (len * (i + 1) / count);
      final mid = (a + b) / 2;
      for (final side in [1.0, -1.0]) {
        path
          ..moveTo(a.dx, a.dy)
          ..lineTo(mid.dx + n.dx * 2.2 * side, mid.dy + n.dy * 2.2 * side)
          ..lineTo(b.dx, b.dy)
          ..close();
      }
    }
    _fill.color = AppColors.danger;
    canvas.drawPath(path, _fill);
  }

  void _star(Canvas canvas, Offset at, double clock, bool taken) {
    final path = Path();
    final turn = clock * 0.8;
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 2.8 : 1.2;
      final a = turn + i * pi / 5 - pi / 2;
      final p = at + Offset(cos(a), sin(a)) * r;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    _fill.color = taken ? gold.withValues(alpha: 0.18) : gold;
    canvas.drawPath(path, _fill);
  }

  void _cup(Canvas canvas, InkRampGame game, int index) {
    final cup = game.board.cups[index];
    final color = cup.color == anyColor
        ? AppColors.accentMint
        : game.colorOf(cup.color);
    final r = cup.inner;
    _fill.color = color.withValues(alpha: 0.10);
    canvas.drawRect(r, _fill);
    final path = Path();
    for (final (a, b) in cup.walls) {
      path
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy);
    }
    _stroke
      ..strokeWidth = wallRadius * 2
      ..color = color;
    canvas.drawPath(path, _stroke);
    final caught = game.sim?.caught[index] ?? 0;
    final label = _text('${min(caught, cup.need)}/${cup.need}', 11, color);
    // Labels are drawn in world space; scale the text down to it.
    canvas.save();
    final k = 1 / game.scale;
    canvas.translate(r.center.dx, r.center.dy + 1);
    canvas.scale(k);
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
    canvas.restore();
    _symbol(canvas, game, cup.color, r.bottomCenter - const Offset(0, 2), 2.6);
  }

  /// The shape of ball color [id] at [at], for players who cannot tell
  /// the colors apart. Only when cups care about the color.
  void _symbol(
    Canvas canvas,
    InkRampGame game,
    int id,
    Offset at,
    double size, {
    Color ink = AppColors.text,
  }) {
    if (id == anyColor || game.board.cups.length < 2) return;
    if (!game.setup.style.showShapes) return;
    _fill.color = ink;
    drawColorSymbol(canvas, id, at, size, _fill);
  }

  void _spout(Canvas canvas, InkRampGame game, Spout sp) {
    final tint = sp.colors.isEmpty
        ? AppColors.textMuted
        : _ballColor(game, sp.colors.first);
    final at = sp.at;
    final path = Path()
      ..moveTo(at.dx - 5, at.dy - 5)
      ..lineTo(at.dx + 5, at.dy - 5)
      ..lineTo(at.dx + 2.4, at.dy + 1)
      ..lineTo(at.dx + 2.4, at.dy + 3)
      ..lineTo(at.dx - 2.4, at.dy + 3)
      ..lineTo(at.dx - 2.4, at.dy + 1)
      ..close();
    _fill.color = const Color(0xFF2A2640);
    canvas.drawPath(path, _fill);
    _stroke
      ..strokeWidth = 0.6
      ..color = tint;
    canvas.drawPath(path, _stroke);
    final run = game.sim;
    final spouts = game.board.spouts;
    final i = spouts.indexOf(sp);
    final left = sp.count - (run?.emitted[i] ?? 0);
    for (var k = 0; k < min(left, 6); k++) {
      _fill.color = _ballColor(
        game,
        sp.colors[sp.count - 1 - k],
      ).withValues(alpha: 0.8);
      canvas.drawCircle(Offset(at.dx - 3.5 + k * 1.4, at.dy - 3.2), 0.6, _fill);
    }
    if (left > 0) {
      final next = sp.colors[sp.count - left];
      _symbol(canvas, game, next, at + const Offset(0, -0.6), 2.4);
    }
  }

  /// Balls only show their color when cups care about it.
  Color _ballColor(InkRampGame game, int id) =>
      game.colorOf(game.board.cups.length > 1 ? id : anyColor);

  void _line(Canvas canvas, List<Offset> points) {
    if (points.isEmpty) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    if (points.length == 1) path.lineTo(points.first.dx, points.first.dy);
    _glow
      ..strokeWidth = inkRadius * 3
      ..color = AppColors.accentLavender.withValues(alpha: 0.35);
    canvas.drawPath(path, _glow);
    _stroke
      ..strokeWidth = inkRadius * 2
      ..color = ink;
    canvas.drawPath(path, _stroke);
  }

  void _ball(Canvas canvas, InkRampGame game, Ball b) {
    final color = _ballColor(game, b.color);
    final trail = b.trail;
    for (var i = 0; i < trail.length; i++) {
      final t = (i + 1) / (trail.length + 1);
      _fill.color = color.withValues(alpha: 0.18 * t);
      canvas.drawCircle(trail[i], ballRadius * (0.4 + 0.5 * t), _fill);
    }
    _fill.color = color;
    canvas.drawCircle(b.pos, ballRadius, _fill);
    _fill.color = const Color(0x99FFFFFF);
    canvas.drawCircle(b.pos + const Offset(-0.7, -0.7), 0.7, _fill);
    const ink = AppColors.textOnAccent;
    _symbol(canvas, game, b.color, b.pos, ballRadius * 1.2, ink: ink);
  }

  void _meter(Canvas canvas, InkRampGame game) {
    final board = game.board;
    if (board.budget <= 0 || game.setup.zen) return;
    final r = game.boardRect;
    final bar = Rect.fromLTWH(r.left + 14, r.bottom - 14, r.width - 28, 6);
    final rr = RRect.fromRectAndRadius(bar, const Radius.circular(3));
    _fill.color = AppColors.glassStrong;
    canvas.drawRRect(rr, _fill);
    final left = game.inkLeft / board.budget;
    if (left > 0) {
      _fill.color = ink;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bar.left, bar.top, bar.width * left, bar.height),
          const Radius.circular(3),
        ),
        _fill,
      );
    }
    _stroke
      ..strokeWidth = 2
      ..color = gold;
    for (final mark in [board.par, (board.par + board.budget) / 2]) {
      final x = bar.left + bar.width * (1 - mark / board.budget);
      canvas.drawLine(
        Offset(x, bar.top - 3),
        Offset(x, bar.bottom + 3),
        _stroke,
      );
    }
  }

  void _hint(Canvas canvas, InkRampGame game) {
    final hint = game.board.hint;
    if (hint.isEmpty ||
        game.phase.value != InkPhase.drawing ||
        game.strokes.isNotEmpty) {
      return;
    }
    final text = _text(hint, 14, AppColors.textMuted);
    final r = game.boardRect;
    text.paint(
      canvas,
      Offset(r.center.dx - text.width / 2, r.bottom - 22 - text.height),
    );
  }
}
