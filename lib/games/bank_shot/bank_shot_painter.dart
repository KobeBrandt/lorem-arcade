import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import 'bank_shot_game.dart';
import 'bank_shot_model.dart';

/// Draws Bank Shot: the glass arena, sand, pits, portals, walls, the
/// sliding bar, bumpers, orbs, the ball with its trail, the aim guide up
/// to the first bounce, pops, sparks and the hint line. Paints and texts
/// are cached.
class BankShotPainter {
  static const Color gold = Color(0xFFFFD36E);
  static const Color sandColor = Color(0xFFE8C27A);
  static const Color portalA = Color(0xFFFF9F6B);
  static const Color portalB = Color(0xFF6FA8FF);

  final Map<String, TextPainter> _texts = {};

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = AppColors.glassBorder;
  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

  TextPainter _text(String value, double size, Color color) {
    final key = '$value|${size.round()}|${color.toARGB32()}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 60) _texts.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontSize: size.roundToDouble(),
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return _texts[key] = painter;
  }

  void render(Canvas canvas, BankShotGame game) {
    final panel = RRect.fromRectAndRadius(
      game.arenaRect,
      const Radius.circular(AppRadii.tube),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);
    canvas.save();
    canvas.clipRRect(panel);
    _renderSand(canvas, game);
    _renderPits(canvas, game);
    _renderPortals(canvas, game);
    _renderWalls(canvas, game);
    _renderBumpers(canvas, game);
    _renderTargets(canvas, game);
    _renderTrail(canvas, game);
    _renderAim(canvas, game);
    _renderBall(canvas, game);
    _renderSparks(canvas, game);
    _renderFx(canvas, game);
    _renderHint(canvas, game);
    canvas.restore();
  }

  void _renderSand(Canvas canvas, BankShotGame game) {
    final s = game.scale;
    for (final sand in game.level.layout.sands) {
      final rect = Rect.fromPoints(
        game.toScreen(sand.left, sand.top),
        game.toScreen(sand.right, sand.bottom),
      );
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(3 * s));
      _fill.color = sandColor.withValues(alpha: 0.16);
      canvas.drawRRect(rrect, _fill);
      _fill.color = sandColor.withValues(alpha: 0.35);
      final step = 4 * s;
      var row = 0;
      for (var y = rect.top + step / 2; y < rect.bottom; y += step, row++) {
        final shift = row.isOdd ? step / 2 : 0;
        for (var x = rect.left + step / 2 + shift; x < rect.right; x += step) {
          canvas.drawCircle(Offset(x, y), 0.45 * s, _fill);
        }
      }
    }
  }

  void _renderPits(Canvas canvas, BankShotGame game) {
    final s = game.scale;
    for (final pit in game.level.layout.pits) {
      final c = game.toScreen(pit.x, pit.y);
      _fill.color = AppColors.well;
      canvas.drawCircle(c, pit.r * s, _fill);
      _fill.color = const Color(0xFF000000);
      canvas.drawCircle(c, pit.r * s * 0.65, _fill);
      _stroke
        ..color = AppColors.danger.withValues(alpha: 0.7)
        ..strokeWidth = 0.6 * s;
      canvas.drawCircle(c, pit.r * s, _stroke);
    }
  }

  void _renderPortals(Canvas canvas, BankShotGame game) {
    final p = game.level.layout.portals;
    if (p == null) return;
    final s = game.scale;
    for (final (x, y, color, dir) in [
      (p.ax, p.ay, portalA, 1.0),
      (p.bx, p.by, portalB, -1.0),
    ]) {
      final c = game.toScreen(x, y);
      final r = BankPortals.r * s;
      _glow.color = color.withValues(alpha: 0.35);
      canvas.drawCircle(c, r, _glow);
      _fill.color = color.withValues(alpha: 0.12);
      canvas.drawCircle(c, r, _fill);
      _stroke
        ..color = color
        ..strokeWidth = 0.6 * s;
      final spin = game.clock * 2.4 * dir;
      for (var k = 0; k < 3; k++) {
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: r - k * 1.1 * s),
          spin + k * 2.1,
          2.4,
          false,
          _stroke,
        );
      }
    }
  }

  void _renderWalls(Canvas canvas, BankShotGame game) {
    final s = game.scale;
    _stroke
      ..strokeWidth = 1.8 * s
      ..color = AppColors.accentLavender.withValues(alpha: 0.85);
    for (final w in game.level.layout.walls) {
      canvas.drawLine(
        game.toScreen(w.ax, w.ay),
        game.toScreen(w.bx, w.by),
        _stroke,
      );
    }
    final blocker = game.level.layout.blocker;
    if (blocker == null) return;
    final cx = blocker.centerAt(game.table.blockerTime);
    final a = game.toScreen(cx - blocker.halfLength, blocker.y);
    final b = game.toScreen(cx + blocker.halfLength, blocker.y);
    // The track it slides along.
    _stroke
      ..strokeWidth = 0.5 * s
      ..color = gold.withValues(alpha: 0.2);
    canvas.drawLine(
      game.toScreen(
        blocker.cx - blocker.amplitude - blocker.halfLength,
        blocker.y,
      ),
      game.toScreen(
        blocker.cx + blocker.amplitude + blocker.halfLength,
        blocker.y,
      ),
      _stroke,
    );
    _stroke
      ..strokeWidth = 2.4 * s
      ..color = gold;
    canvas.drawLine(a, b, _stroke);
  }

  void _renderBumpers(Canvas canvas, BankShotGame game) {
    final s = game.scale;
    final bumpers = game.level.layout.bumpers;
    for (var i = 0; i < bumpers.length; i++) {
      final b = bumpers[i];
      final glow = game.bumperGlow[i];
      final c = game.toScreen(b.x, b.y);
      final r = b.r * s * (1 + glow * 0.15);
      _glow.color = AppColors.accentMint.withValues(alpha: 0.25 + glow * 0.5);
      canvas.drawCircle(c, r * 1.1, _glow);
      _fill.color = AppColors.accentMint.withValues(alpha: 0.18 + glow * 0.4);
      canvas.drawCircle(c, r, _fill);
      _stroke
        ..color = AppColors.accentMint
        ..strokeWidth = 0.7 * s;
      canvas.drawCircle(c, r, _stroke);
      canvas.drawCircle(c, r * 0.45, _stroke);
    }
  }

  void _renderTargets(Canvas canvas, BankShotGame game) {
    final s = game.scale;
    final targets = game.level.layout.targets;
    for (var i = 0; i < targets.length; i++) {
      final hp = game.table.hp[i];
      if (hp == 0) continue;
      final t = targets[i];
      final color = game.targetColor(i);
      final c = game.toScreen(t.x, t.y);
      final bob = sin(game.clock * 2 + i) * 0.04;
      final r = t.r * s * (1 + bob);
      _glow.color = color.withValues(alpha: 0.4);
      canvas.drawCircle(c, r, _glow);
      _fill.color = color.withValues(alpha: 0.85);
      canvas.drawCircle(c, r * (t.hp > 1 ? 0.78 : 1), _fill);
      _fill.color = const Color(0xFFFFFFFF).withValues(alpha: 0.55);
      canvas.drawCircle(c - Offset(r * 0.3, r * 0.3), r * 0.22, _fill);
      if (t.hp > 1) {
        _stroke
          ..color = gold.withValues(alpha: hp > 1 ? 1 : 0.45)
          ..strokeWidth = 0.7 * s;
        canvas.drawCircle(c, r, _stroke);
        if (hp < t.hp) {
          _stroke
            ..color = AppColors.bgDeep
            ..strokeWidth = 0.5 * s;
          final path = Path()
            ..moveTo(c.dx - r * 0.5, c.dy - r * 0.4)
            ..lineTo(c.dx - r * 0.05, c.dy + r * 0.05)
            ..lineTo(c.dx + r * 0.2, c.dy - r * 0.2)
            ..lineTo(c.dx + r * 0.5, c.dy + r * 0.4);
          canvas.drawPath(path, _stroke);
        }
      }
    }
  }

  void _renderTrail(Canvas canvas, BankShotGame game) {
    final s = game.scale;
    final trail = game.trail;
    for (var i = 0; i < trail.length; i++) {
      final k = (i + 1) / trail.length;
      _fill.color = AppColors.text.withValues(alpha: 0.28 * k);
      canvas.drawCircle(
        game.toScreen(trail[i].dx, trail[i].dy),
        ballRadius * s * (0.4 + 0.5 * k),
        _fill,
      );
    }
  }

  void _renderAim(Canvas canvas, BankShotGame game) {
    if (!game.aiming) return;
    final s = game.scale;
    final ball = game.toScreen(game.table.x, game.table.y);
    final ready = game.aimPower >= minPower;
    // Power ring around the ball.
    _stroke
      ..strokeWidth = 0.8 * s
      ..color = AppColors.glassBorder;
    final ring = Rect.fromCircle(center: ball, radius: ballRadius * s * 2.4);
    canvas.drawCircle(ball, ballRadius * s * 2.4, _stroke);
    final power = Color.lerp(
      AppColors.accentMint,
      AppColors.danger,
      game.aimPower,
    )!;
    _stroke.color = ready ? power : AppColors.textMuted;
    canvas.drawArc(ring, -pi / 2, game.aimPower * 2 * pi, false, _stroke);
    final end = game.guide;
    if (!ready || end == null) return;
    final to = game.toScreen(end.x, end.y);
    final delta = to - ball;
    final length = delta.distance;
    if (length < 1) return;
    final dir = delta / length;
    final gap = 3.2 * s;
    _fill.color = AppColors.text.withValues(alpha: 0.85);
    for (var d = ballRadius * s * 2.8; d < length; d += gap) {
      canvas.drawCircle(ball + dir * d, 0.55 * s, _fill);
    }
    _stroke
      ..strokeWidth = 0.5 * s
      ..color = AppColors.text.withValues(alpha: 0.6);
    canvas.drawCircle(to, ballRadius * s, _stroke);
  }

  void _renderBall(Canvas canvas, BankShotGame game) {
    final s = game.scale;
    final c = game.toScreen(game.table.x, game.table.y);
    final r = ballRadius * s;
    if (game.canShoot && !game.aiming) {
      // A soft pulse says: your turn.
      final pulse = (sin(game.clock * 4) + 1) / 2;
      _stroke
        ..strokeWidth = 0.5 * s
        ..color = AppColors.accentMint.withValues(alpha: 0.25 + 0.4 * pulse);
      canvas.drawCircle(c, r * (1.6 + 0.4 * pulse), _stroke);
    }
    _glow.color = AppColors.text.withValues(alpha: 0.6);
    canvas.drawCircle(c, r * 1.2, _glow);
    _fill.color = AppColors.text;
    canvas.drawCircle(c, r, _fill);
  }

  void _renderSparks(Canvas canvas, BankShotGame game) {
    final s = game.scale;
    for (final spark in game.sparks) {
      final k = 1 - spark.age / BankShotGame.sparkLife;
      _fill.color = spark.color.withValues(alpha: k.clamp(0.0, 1.0));
      canvas.drawCircle(
        game.toScreen(spark.x, spark.y),
        0.7 * s * k + 0.5,
        _fill,
      );
    }
  }

  void _renderFx(Canvas canvas, BankShotGame game) {
    final s = game.scale;
    for (final f in game.fx) {
      final k = (f.age / f.life).clamp(0.0, 1.0);
      if (f.text.isEmpty) {
        _stroke
          ..strokeWidth = 1.2 * s * (1 - k) + 0.3
          ..color = f.color.withValues(alpha: 1 - k);
        canvas.drawCircle(
          game.toScreen(f.x, f.y),
          f.size * s * (0.4 + k),
          _stroke,
        );
      } else {
        final text = _text(
          f.text,
          max(14.0, f.size * s * 0.9),
          f.color.withValues(alpha: 1 - k * k),
        );
        final at = game.toScreen(f.x, f.y - k * 6);
        text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
      }
    }
  }

  void _renderHint(Canvas canvas, BankShotGame game) {
    if (game.shotsUsed > 0 || game.aiming || game.table.moving) return;
    final text = _text(
      game.level.hint,
      max(13.0, min(17.0, 4 * game.scale)),
      AppColors.textMuted,
    );
    final at = game.toScreen(arenaWidth / 2, arenaHeight - 6);
    text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
  }
}
