import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter;

import '../../arcade/canvas_kit.dart';
import '../../ui/app_theme.dart';
import '../../ui/color_symbol.dart';
import 'bolt_out_game.dart';
import 'bolt_out_model.dart';

/// Draws Bolt Out: the toolboxes and the next one, the spare tray, the
/// stacked plates with their bolts, and bolts in the air.
class BoltOutPainter {
  /// Dusky tints of the plates that go with the dark glass and let the
  /// bright bolts stand out, see [boltOutTints].
  static const List<Color> tints = [
    Color(0xFF566690), // blue
    Color(0xFF7E5779), // plum
    Color(0xFF7B72A8), // violet
    Color(0xFF47757D), // teal
    Color(0xFF8A6A72), // rose
    Color(0xFF666A80), // slate
  ];

  static const Color _hole = Color(0xFF15131D);
  static const Color _lock = Color(0xFF2A2633);
  static const Color _gold = Color(0xFFFFD86B);

  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final CanvasTexts _texts = CanvasTexts();

  void render(Canvas canvas, BoltOutGame game) {
    _texts.scaler = game.setup.textScaler;
    _boxes(canvas, game);
    _tray(canvas, game);
    _board(canvas, game);
    for (final f in game.flights) {
      if (game.clock < f.start) continue;
      final t = ((game.clock - f.start) / BoltOutGame.flyTime).clamp(0.0, 1.0);
      final e = 1 - (1 - t) * (1 - t);
      final a = f.from();
      final b = f.to();
      final lift = sin(t * pi) * 40;
      final at = Offset.lerp(a, b, e)! - Offset(0, lift);
      final r = lerpDouble(game.unit * 0.28, _smallBolt(game), e)!;
      _bolt(canvas, game, f.bolt, at, r, spin: t * pi * 3);
    }
  }

  double _smallBolt(BoltOutGame game) =>
      min(game.trayRow.height * 0.3, game.boxRow.height * 0.16);

  void _boxes(Canvas canvas, BoltOutGame game) {
    final palette = game.setup.style.palette;
    for (var s = 0; s < boxSlots; s++) {
      final view = game.boxViews[s];
      if (view == null) continue;
      final r = game.boxRect(s).shift(Offset(0, game.boxOffset(s)));
      _boxShape(
        canvas,
        game,
        r,
        palette[view.color % palette.length],
        view.color,
        1,
      );
      final small = _smallBolt(game);
      for (var i = 0; i < boltsPerBox; i++) {
        final spot = game.boxSpot(s, i);
        _fill.color = const Color(0x55000000);
        canvas.drawCircle(spot, small * 0.9, _fill);
      }
      for (var i = 0; i < view.shown.length && i < boltsPerBox; i++) {
        _bolt(canvas, game, view.shown[i], game.boxSpot(s, i), small);
      }
    }
    final queue = game.level.boxes;
    final preview = game.previewRect;
    if (game.previewIndex < queue.length) {
      final color = queue[game.previewIndex];
      _boxShape(
        canvas,
        game,
        preview.deflate(4),
        palette[color % palette.length],
        color,
        0.45,
      );
      final label = _text('Next', 12, AppColors.textMuted);
      label.paint(
        canvas,
        Offset(preview.center.dx - label.width / 2, game.boxRow.top),
      );
    }
  }

  void _boxShape(
    Canvas canvas,
    BoltOutGame game,
    Rect r,
    Color color,
    int colorId,
    double alpha,
  ) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height * 0.18));
    _fill.color = color.withValues(alpha: 0.28 * alpha);
    canvas.drawRRect(rr, _fill);
    _stroke
      ..color = color.withValues(alpha: alpha)
      ..strokeWidth = 2.5;
    canvas.drawRRect(rr, _stroke);
    // Handle on top.
    final hw = r.width * 0.3;
    _stroke.strokeWidth = 3;
    canvas.drawLine(
      Offset(r.center.dx - hw / 2, r.top + r.height * 0.16),
      Offset(r.center.dx + hw / 2, r.top + r.height * 0.16),
      _stroke,
    );
    if (game.setup.style.showShapes) {
      _fill.color = color.withValues(alpha: alpha);
      drawColorSymbol(
        canvas,
        colorId,
        Offset(r.right - r.height * 0.18, r.top + r.height * 0.18),
        r.height * 0.14,
        _fill,
      );
    }
  }

  void _tray(Canvas canvas, BoltOutGame game) {
    final r = game.trayRow;
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    _fill.color = AppColors.glassFill;
    canvas.drawRRect(rr, _fill);
    final count = game.board.rack.trayCount;
    _stroke
      ..strokeWidth = 1.5
      ..color = count >= traySlots - 1
          ? AppColors.danger.withValues(
              alpha: 0.6 + 0.4 * sin(game.clock * 8).abs(),
            )
          : AppColors.glassBorder;
    canvas.drawRRect(rr, _stroke);
    final small = _smallBolt(game);
    for (var i = 0; i < traySlots; i++) {
      final spot = game.traySpot(i);
      _fill.color = AppColors.well;
      canvas.drawCircle(spot, small * 1.15, _fill);
      final bolt = game.trayView[i];
      if (bolt != null) _bolt(canvas, game, bolt, spot, small);
    }
  }

  void _board(Canvas canvas, BoltOutGame game) {
    final panel = RRect.fromRectAndRadius(
      game.boardRect.inflate(10),
      Radius.circular(game.unit * 0.3 + 10),
    );
    _fill.color = AppColors.glassFillLow;
    canvas.drawRRect(panel, _fill);
    _stroke
      ..strokeWidth = 1
      ..color = AppColors.glassBorder;
    canvas.drawRRect(panel, _stroke);
    // Faint studs at every bolt point.
    _fill.color = const Color(0x14FFFFFF);
    for (var x = 0; x < game.level.cols; x++) {
      for (var y = 0; y < game.level.rows; y++) {
        canvas.drawCircle(game.pointAt(x, y), game.unit * 0.06, _fill);
      }
    }
    final board = game.board;
    for (var p = 0; p < game.level.plates.length; p++) {
      final fall = game.falling[p];
      if (board.plateGone(p) && fall == null) continue;
      _plate(canvas, game, p, fall);
    }
  }

  void _plate(Canvas canvas, BoltOutGame game, int p, double? fall) {
    final level = game.level;
    final plate = level.plates[p];
    final u = game.unit;
    final a = game.pointAt(plate.x0, plate.y0);
    final b = game.pointAt(plate.x1, plate.y1);
    final rect = Rect.fromPoints(a, b).inflate(u * 0.42);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(u * 0.36));
    var alpha = 1.0;
    canvas.save();
    final swing = game.swings[p];
    if (fall != null) {
      final t = ((game.clock - fall) / BoltOutGame.fallTime).clamp(0.0, 1.0);
      alpha = 1 - t;
      canvas.translate(rect.center.dx, rect.center.dy + t * t * u * 9);
      canvas.rotate((p.isEven ? 1 : -1) * t * 1.1);
      canvas.translate(-rect.center.dx, -rect.center.dy);
    } else if (swing != null) {
      final bolt = level.bolts[swing.bolt];
      final pivot = game.pointAt(bolt.x, bolt.y);
      canvas.translate(pivot.dx, pivot.dy);
      canvas.rotate(swing.angle);
      canvas.translate(-pivot.dx, -pivot.dy);
      alpha = 0.55;
    }
    final tint = tints[plate.tint % tints.length];
    _fill.color = tint.withValues(alpha: (plate.glass ? 0.22 : 1) * alpha);
    canvas.drawRRect(rr, _fill);
    // A lighter top edge for a bit of metal shine.
    _fill.color = const Color(0xFFFFFFFF)
        .withValues(alpha: (plate.glass ? 0.06 : 0.16) * alpha);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(rect.left, rect.top, rect.right, rect.center.dy),
        Radius.circular(u * 0.36),
      ),
      _fill,
    );
    _stroke
      ..strokeWidth = plate.glass ? 2 : 1.5
      ..color = AppColors.text.withValues(
        alpha: (plate.glass ? 0.7 : 0.35) * alpha,
      );
    canvas.drawRRect(rr, _stroke);
    if (plate.pivot) _pivotMark(canvas, rect, u, alpha);
    for (var i = 0; i < level.bolts.length; i++) {
      final bolt = level.bolts[i];
      if (bolt.plate != p) continue;
      final at = game.pointAt(bolt.x, bolt.y);
      _fill.color = _hole.withValues(alpha: alpha);
      canvas.drawCircle(at, u * 0.2, _fill);
      if (game.board.removed[i]) continue;
      var spot = at;
      final wrong = i == game.shakeBolt
          ? 1 - (game.clock - game.shakeAt) / 0.3
          : 0.0;
      final calm = game.setup.reduceMotion;
      if (wrong > 0 && !calm) {
        spot += Offset(sin((1 - wrong) * 18) * u * 0.06 * wrong, 0);
      }
      _bolt(canvas, game, i, spot, u * 0.28);
      if (wrong > 0 && calm) {
        _stroke
          ..strokeWidth = 3
          ..color = AppColors.danger;
        canvas.drawCircle(spot, u * 0.33, _stroke);
      }
    }
    canvas.restore();
  }

  /// A small curved arrow: this plate swings on its last bolt.
  void _pivotMark(Canvas canvas, Rect rect, double u, double alpha) {
    final c = rect.center;
    final r = u * 0.16;
    _stroke
      ..strokeWidth = 2
      ..color = const Color(0xCC1A1822).withValues(alpha: 0.8 * alpha);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -pi * 0.9,
      pi * 1.5,
      false,
      _stroke,
    );
    final tip = c + Offset(cos(pi * 0.6), sin(pi * 0.6)) * r;
    canvas.drawLine(tip, tip + Offset(-r * 0.6, -r * 0.1), _stroke);
    canvas.drawLine(tip, tip + Offset(r * 0.1, -r * 0.6), _stroke);
  }

  /// One bolt head of bolt [id] at [at] with radius [r].
  void _bolt(
    Canvas canvas,
    BoltOutGame game,
    int id,
    Offset at,
    double r, {
    double spin = 0,
  }) {
    final spec = game.level.bolts[id];
    final palette = game.setup.style.palette;
    final color = palette[spec.color % palette.length];
    _fill.color = const Color(0x66000000);
    canvas.drawCircle(at + Offset(0, r * 0.12), r * 1.05, _fill);
    _fill.color = color;
    canvas.drawCircle(at, r, _fill);
    _fill.color = const Color(0x33FFFFFF);
    canvas.drawCircle(at - Offset(r * 0.25, r * 0.25), r * 0.45, _fill);
    final shut = spec.locked && game.board.keysLeft > 0;
    if (game.setup.style.showShapes && spin == 0 && !shut) {
      _boltShape(canvas, game, spec.color, at, r * 1.05);
    } else {
      _slot(canvas, at, r, spin, symbolColorOn(color));
    }
    if (spec.key) _keyMark(canvas, at, r);
    if (shut) {
      _lockMark(canvas, at, r);
      if (!game.setup.style.showShapes) return;
      // On a badge, as the padlock covers the middle.
      final badge = at + Offset(r, r) * 0.6;
      canvas.drawCircle(badge, r * 0.5, _fill..color = color);
      _boltShape(canvas, game, spec.color, badge, r * 0.65);
    } else if (spec.locked) {
      final t = game.clock - game.unlockedAt;
      if (t >= 0 && t < 0.5) {
        _stroke
          ..strokeWidth = 2
          ..color = _gold.withValues(alpha: 1 - t * 2);
        canvas.drawCircle(at, r * (1.1 + t), _stroke);
      }
    }
  }

  /// The color's shape on a bolt head, in place of the screw slot.
  void _boltShape(
    Canvas canvas,
    BoltOutGame game,
    int colorId,
    Offset at,
    double size,
  ) {
    final palette = game.setup.style.palette;
    _fill.color = symbolColorOn(palette[colorId % palette.length]);
    drawColorSymbol(canvas, colorId, at, size, _fill);
  }

  void _slot(Canvas canvas, Offset at, double r, double spin, Color ink) {
    _stroke
      ..strokeWidth = max(1.5, r * 0.16)
      ..color = ink;
    final d = Offset(cos(pi / 4 + spin), sin(pi / 4 + spin)) * r * 0.62;
    canvas.drawLine(at - d, at + d, _stroke);
  }

  void _keyMark(Canvas canvas, Offset at, double r) {
    _stroke
      ..strokeWidth = max(1.5, r * 0.14)
      ..color = _gold;
    canvas.drawCircle(at, r * 1.08, _stroke);
    final c = at + Offset(-r * 0.75, -r * 0.75);
    _fill.color = _gold;
    canvas.drawCircle(c, r * 0.3, _fill);
    _fill.color = _hole;
    canvas.drawCircle(c, r * 0.12, _fill);
  }

  void _lockMark(Canvas canvas, Offset at, double r) {
    final body = Rect.fromCenter(
      center: at + Offset(0, r * 0.15),
      width: r * 1.1,
      height: r * 0.85,
    );
    _stroke
      ..strokeWidth = max(2, r * 0.18)
      ..color = _lock;
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(at.dx, body.top),
        width: r * 0.7,
        height: r * 0.9,
      ),
      pi,
      pi,
      false,
      _stroke,
    );
    _fill.color = _lock;
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(r * 0.15)),
      _fill,
    );
    _fill.color = _gold;
    canvas.drawCircle(body.center, r * 0.12, _fill);
  }

  TextPainter _text(String value, double size, Color color) =>
      _texts.get(value, size, color);
}
