import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import 'totter_levels.dart';
import 'totter_model.dart';
import 'totter_physics.dart';
import 'totter_tower_game.dart';

/// Draws Totter Tower: the glass panel, the base, the goal line with its
/// hold bar, the blocks with their jelly wobble, the hanging block and
/// its drop guide, wind arrows, the next-block preview, lives and hints.
class TotterPainter {
  static const Color rock = Color(0xFF34304A);
  static const Color rockEdge = Color(0xFF5A5478);
  static const Color wood = Color(0xFFB48A62);

  /// Share of the jelly squash drawn with reduced motion.
  static const double _reducedSquash = 0.25;

  final Map<String, TextPainter> _texts = {};

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = AppColors.glassBorder;
  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 2;
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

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

  Color _colorOf(TotterTowerGame game, PieceKind kind) {
    final palette = game.setup.style.palette;
    return palette[kind.index % palette.length];
  }

  void render(Canvas canvas, TotterTowerGame game) {
    final view = game.viewRect;
    final panel = RRect.fromRectAndRadius(
      view,
      const Radius.circular(AppRadii.tube),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);
    canvas.save();
    canvas.clipRRect(panel);
    _renderGoal(canvas, game);
    _renderBase(canvas, game);
    for (final body in game.play.pieces) {
      _renderPiece(canvas, game, body);
    }
    _renderHanging(canvas, game);
    _renderWind(canvas, game);
    canvas.restore();
    _renderPreview(canvas, game);
    _renderLives(canvas, game);
    _renderHint(canvas, game);
  }

  Path _path(TotterTowerGame game, List<V> points) {
    final path = Path()..moveTo(0, 0);
    for (var i = 0; i < points.length; i++) {
      final p = game.toScreen(points[i]);
      if (i == 0) {
        path.reset();
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  /// One path for all parts of a body, so an ell has no seam.
  Path _bodyPath(TotterTowerGame game, List<List<V>> parts) {
    var path = _path(game, parts.first);
    for (final part in parts.skip(1)) {
      path = Path.combine(PathOperation.union, path, _path(game, part));
    }
    return path;
  }

  void _renderBase(Canvas canvas, TotterTowerGame game) {
    for (final body in game.play.world.bodies) {
      if (body.tag != baseTag) continue;
      final path = _bodyPath(game, body.worldParts());
      final plank = body == game.play.seesaw;
      _fill.color = plank ? wood : rock;
      canvas.drawPath(path, _fill);
      _stroke.color = plank ? const Color(0xFFE2C29A) : rockEdge;
      canvas.drawPath(path, _stroke);
    }
    final hinge = game.play.seesaw;
    if (hinge != null) {
      _fill.color = AppColors.textMuted;
      canvas.drawCircle(
        game.toScreen(const V(0, -0.2)),
        game.scale * 0.08,
        _fill,
      );
    }
  }

  void _renderPiece(Canvas canvas, TotterTowerGame game, Body body) {
    final kind = PieceKind.values[body.tag];
    final calm = game.setup.reduceMotion ? _reducedSquash : 1.0;
    final squash = (game.wobbles[body]?.squash ?? 0) * calm;
    final c = body.position;
    // Squash about the centre: wider and lower on a landing.
    final parts = [
      for (final part in body.worldParts())
        [
          for (final p in part)
            V(
              c.x + (p.x - c.x) * (1 - squash),
              c.y + (p.y - c.y) * (1 + squash),
            ),
        ],
    ];
    final path = _bodyPath(game, parts);
    final color = _colorOf(game, kind);
    _fill.color = color.withValues(alpha: 0.82);
    canvas.drawPath(path, _fill);
    _stroke.color = Color.lerp(color, AppColors.text, 0.45)!;
    canvas.drawPath(path, _stroke);
  }

  void _renderHanging(Canvas canvas, TotterTowerGame game) {
    final play = game.play;
    final kind = play.hanging;
    if (kind == null || game.result.value != null) return;
    final parts = play.hangingShape();
    final path = _bodyPath(game, parts);
    final color = _colorOf(game, kind);
    // Drop guide: a faint band down to the tower.
    final half = TotterPlay.widthOf(kind, play.turns) / 2;
    final top = game.toScreenY(play.hangBottom);
    final guide = Rect.fromLTRB(
      game.toScreenX(play.hangX - half),
      top,
      game.toScreenX(play.hangX + half),
      game.viewRect.bottom,
    );
    _fill.color = color.withValues(alpha: 0.07);
    canvas.drawRect(guide, _fill);
    final bob = sin(game.clock * 3) * 1.5;
    canvas.save();
    canvas.translate(0, bob);
    _glow.color = color.withValues(alpha: 0.35);
    canvas.drawPath(path, _glow);
    _fill.color = color.withValues(alpha: 0.9);
    canvas.drawPath(path, _fill);
    _stroke.color = AppColors.text;
    canvas.drawPath(path, _stroke);
    canvas.restore();
  }

  void _renderGoal(Canvas canvas, TotterTowerGame game) {
    final play = game.play;
    if (game.endless) {
      if (play.bestHeight <= 0) return;
      _dashed(canvas, game, play.bestHeight, AppColors.accentLavender, 0.5);
      final label = _text('Best ${play.score}', 12, AppColors.accentLavender);
      label.paint(
        canvas,
        Offset(
          game.viewRect.left + 10,
          game.toScreenY(play.bestHeight) - label.height - 2,
        ),
      );
      return;
    }
    final y = game.toScreenY(play.goal);
    final reached = play.hold > 0;
    if (reached) {
      final fraction = (play.hold / TotterPlay.holdTime).clamp(0.0, 1.0);
      _fill.color = AppColors.accentMint.withValues(alpha: 0.25);
      canvas.drawRect(
        Rect.fromLTRB(
          game.viewRect.left,
          y - 3,
          game.viewRect.left + game.viewRect.width * fraction,
          y + 3,
        ),
        _fill,
      );
    }
    _dashed(canvas, game, play.goal, AppColors.accentMint, reached ? 1 : 0.7);
    final label = _text(
      reached
          ? 'Hold ${(TotterPlay.holdTime - play.hold).clamp(0, 3).ceil()}'
          : 'Goal',
      13,
      AppColors.accentMint,
    );
    label.paint(
      canvas,
      Offset(game.viewRect.right - label.width - 10, y - label.height - 3),
    );
  }

  void _dashed(
    Canvas canvas,
    TotterTowerGame game,
    double worldY,
    Color color,
    double alpha,
  ) {
    final y = game.toScreenY(worldY);
    _fill.color = color.withValues(alpha: alpha);
    for (var x = game.viewRect.left + 6; x < game.viewRect.right - 6; x += 16) {
      canvas.drawRect(Rect.fromLTWH(x, y - 1, 9, 2), _fill);
    }
  }

  void _renderWind(Canvas canvas, TotterTowerGame game) {
    final play = game.play;
    if (!play.hasWind || game.result.value != null) return;
    final pull = play.wind;
    var dir = pull.sign.toInt();
    var alpha = min(1.0, pull.abs() / 0.8);
    if (dir == 0) {
      final next = play.upcomingGust;
      if (next == null || next.$1 > gustWarning) return;
      dir = next.$2;
      // Blinking warning.
      alpha = 0.25 + 0.35 * (sin(game.clock * 14) * 0.5 + 0.5);
    }
    final view = game.viewRect;
    final drift = (game.clock * 90 * dir) % 60;
    _stroke
      ..color = AppColors.text.withValues(alpha: alpha * 0.7)
      ..strokeWidth = 3;
    for (var row = 0; row < 3; row++) {
      final y = view.top + view.height * (0.25 + row * 0.2);
      for (var x = view.left - 60 + drift + row * 20; x < view.right; x += 60) {
        final tip = x + 9.0 * dir;
        final path = Path()
          ..moveTo(x - 9.0 * dir, y - 9)
          ..lineTo(tip, y)
          ..lineTo(x - 9.0 * dir, y + 9);
        canvas.drawPath(path, _stroke);
      }
    }
    _stroke.strokeWidth = 2;
  }

  void _renderPreview(Canvas canvas, TotterTowerGame game) {
    final next = game.play.preview;
    final view = game.viewRect;
    const size = 64.0;
    final box = Rect.fromLTWH(
      view.right - size - 10,
      view.top + 10,
      size,
      size,
    );
    final rrect = RRect.fromRectAndRadius(box, const Radius.circular(12));
    _fill.color = AppColors.well.withValues(alpha: 0.7);
    canvas.drawRRect(rrect, _fill);
    canvas.drawRRect(rrect, _border);
    final label = _text('Next', 11, AppColors.textMuted);
    label.paint(canvas, Offset(box.center.dx - label.width / 2, box.top + 3));
    if (next == null) return;
    final probe = Body(next.polygons, position: const V(0, 0));
    final parts = probe.worldParts();
    var x0 = double.infinity, x1 = -double.infinity;
    var y0 = double.infinity, y1 = -double.infinity;
    for (final part in parts) {
      for (final p in part) {
        x0 = min(x0, p.x);
        x1 = max(x1, p.x);
        y0 = min(y0, p.y);
        y1 = max(y1, p.y);
      }
    }
    final s = min(44 / (x1 - x0), 34 / (y1 - y0)).clamp(0.0, 26.0);
    final cx = box.center.dx;
    final cy = box.center.dy + 7;
    final path = Path();
    for (final part in parts) {
      for (var i = 0; i < part.length; i++) {
        final p = Offset(
          cx + (part[i].x - (x0 + x1) / 2) * s,
          cy - (part[i].y - (y0 + y1) / 2) * s,
        );
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
    }
    _fill.color = _colorOf(game, next).withValues(alpha: 0.85);
    canvas.drawPath(path, _fill);
  }

  void _renderLives(Canvas canvas, TotterTowerGame game) {
    if (game.play.zen) return;
    final view = game.viewRect;
    for (var i = 0; i < TotterPlay.startLives; i++) {
      final alive = i < game.play.lives;
      _fill.color = alive
          ? AppColors.danger
          : AppColors.textMuted.withValues(alpha: 0.25);
      final c = Offset(view.left + 22 + i * 22, view.top + 22);
      final heart = Path()
        ..moveTo(c.dx, c.dy + 7)
        ..cubicTo(c.dx - 12, c.dy - 1, c.dx - 6, c.dy - 10, c.dx, c.dy - 4)
        ..cubicTo(c.dx + 6, c.dy - 10, c.dx + 12, c.dy - 1, c.dx, c.dy + 7)
        ..close();
      canvas.drawPath(heart, _fill);
    }
  }

  void _renderHint(Canvas canvas, TotterTowerGame game) {
    final hint = game.hint;
    if (hint.isEmpty || game.result.value != null) return;
    final text = _text(hint, 14, AppColors.text);
    final view = game.viewRect;
    final box = Rect.fromCenter(
      center: Offset(view.center.dx, view.top + 100),
      width: min(view.width - 24, text.width + 28),
      height: text.height + 16,
    );
    _fill.color = AppColors.well.withValues(alpha: 0.8);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(AppRadii.pill)),
      _fill,
    );
    text.paint(canvas, box.center - Offset(text.width / 2, text.height / 2));
  }
}
