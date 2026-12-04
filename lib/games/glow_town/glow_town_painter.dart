import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, TextAlign, FontWeight;

import '../../ui/app_theme.dart';
import 'glow_town_game.dart';
import 'town_model.dart';

/// Color of [piece] in the theme [palette].
Color townPieceColor(List<Color> palette, TownPiece piece) => switch (piece) {
  TownPiece.home => palette[0],
  TownPiece.garden => palette[3 % palette.length],
  TownPiece.lamp => palette[1 % palette.length],
  TownPiece.park => Color.lerp(
    palette[3 % palette.length],
    palette[2 % palette.length],
    0.5,
  )!,
  TownPiece.market => palette[4 % palette.length],
  TownPiece.mill => palette[5 % palette.length],
  TownPiece.tower => palette[2 % palette.length],
};

/// Draws Glow Town: the tip, the score bar with its three star marks,
/// the grid of lots in the glass look, the buildings as small neon
/// signs, what the building in hand would score on every free lot, the
/// tray and the Undo button.
class GlowTownPainter {
  /// Width of the score bar fill that runs under the score number.
  static const double _scoreLabelRoom = 24;

  final Map<String, TextPainter> _texts = {};

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _wellFill = Paint()..color = AppColors.well;
  final Paint _white = Paint()..color = AppColors.text;
  final Paint _halo = Paint()..isAntiAlias = true;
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

  TextPainter _text(
    String value,
    double size,
    Color color, {
    double? maxWidth,
    FontWeight weight = FontWeight.w700,
  }) {
    final key = '$value|$size|${color.toARGB32()}|$maxWidth|${weight.value}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 120) _texts.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(fontSize: size, fontWeight: weight, color: color),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
    )..layout(maxWidth: maxWidth ?? double.infinity);
    return _texts[key] = painter;
  }

  void _paintCentered(Canvas canvas, TextPainter text, Offset center) =>
      text.paint(
        canvas,
        Offset(center.dx - text.width / 2, center.dy - text.height / 2),
      );

  void render(Canvas canvas, GlowTownGame game) {
    _drawHint(canvas, game);
    _drawScoreBar(canvas, game);
    _drawBoard(canvas, game);
    _drawBuildings(canvas, game);
    _drawPreview(canvas, game);
    _drawPops(canvas, game);
    _drawTray(canvas, game);
    _drawButton(canvas, game.undoRect, 'Undo', game.canUndo);
  }

  void _drawHint(Canvas canvas, GlowTownGame game) {
    final r = game.hintRect;
    final text = _text(
      game.hintText,
      14,
      AppColors.textMuted,
      maxWidth: r.width,
      weight: FontWeight.w500,
    );
    _paintCentered(canvas, text, r.center);
  }

  /// A glass bar that fills toward the 3-star score, with a star at
  /// each goal that lights up once reached.
  void _drawScoreBar(Canvas canvas, GlowTownGame game) {
    final r = game.barRect;
    final goals = game.level.goals;
    final top = goals.last.toDouble();
    final score = game.state.score;
    final track = RRect.fromRectAndRadius(
      r.deflate(6),
      const Radius.circular(AppRadii.pill),
    );
    canvas.drawRRect(track, _wellFill);
    canvas.drawRRect(track, _border);
    final share = (score / top).clamp(0.0, 1.0);
    if (share > 0) {
      final fill = Rect.fromLTWH(
        track.left,
        track.top,
        track.width * share,
        track.height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(fill, const Radius.circular(AppRadii.pill)),
        _fill
          ..color = AppColors.text
          ..shader = AppColors.accentGradient.createShader(track.outerRect),
      );
      _fill.shader = null;
    }
    for (final goal in goals) {
      final x = track.left + track.width * (goal / top).clamp(0.0, 1.0);
      final at = Offset(min(x, track.right - 8), track.center.dy);
      _drawStar(canvas, at, 9, score >= goal);
    }
    // Dark text once the light fill runs under the number.
    final onFill = track.width * share > _scoreLabelRoom;
    final label = _text(
      '$score',
      13,
      onFill ? AppColors.textOnAccent : AppColors.text,
    );
    label.paint(
      canvas,
      Offset(track.left + 10, track.center.dy - label.height / 2),
    );
  }

  void _drawStar(Canvas canvas, Offset c, double radius, bool lit) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5;
      final d = i.isEven ? radius : radius * 0.45;
      final p = c + Offset(cos(a), sin(a)) * d;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(
      path,
      _fill..color = lit ? AppColors.text : AppColors.bgMid,
    );
    canvas.drawPath(
      path,
      _stroke
        ..color = lit ? AppColors.accentLavender : AppColors.textMuted
        ..strokeWidth = 1.2,
    );
  }

  void _drawBoard(Canvas canvas, GlowTownGame game) {
    final cell = game.cell;
    final panel = RRect.fromRectAndRadius(
      game.boardRect.inflate(8),
      Radius.circular(cell * 0.3 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);
    final ground = game.level.layout.ground;
    for (var i = 0; i < ground.length; i++) {
      final r = game.cellRect(i).deflate(1.5);
      final lot = RRect.fromRectAndRadius(r, Radius.circular(cell * 0.16));
      canvas.drawRRect(lot, _wellFill);
      switch (ground[i]) {
        case TownGround.open:
          break;
        case TownGround.rock:
          _drawRock(canvas, r);
        case TownGround.water:
          _drawPond(canvas, r, lot, game);
        case TownGround.glow:
          _drawGlowLot(canvas, r, lot, game);
      }
    }
  }

  void _drawRock(Canvas canvas, Rect r) {
    final s = r.width;
    Offset at(double x, double y) => Offset(r.left + s * x, r.top + s * y);
    final points = [
      at(0.2, 0.7),
      at(0.28, 0.38),
      at(0.5, 0.24),
      at(0.74, 0.34),
      at(0.82, 0.68),
      at(0.6, 0.8),
      at(0.34, 0.8),
    ];
    final path = Path()..addPolygon(points, true);
    canvas.drawPath(path, _fill..color = const Color(0x40FFFFFF));
    canvas.drawPath(
      path,
      _stroke
        ..color = const Color(0x66FFFFFF)
        ..strokeWidth = 1.5,
    );
    // A crack.
    canvas.drawLine(
      at(0.5, 0.24),
      at(0.46, 0.5),
      _stroke..color = const Color(0x33FFFFFF),
    );
  }

  void _drawPond(Canvas canvas, Rect r, RRect lot, GlowTownGame game) {
    final blue = game.setup.style.palette[2 % game.setup.style.palette.length];
    canvas.drawRRect(lot, _fill..color = blue.withValues(alpha: 0.22));
    _stroke
      ..color = blue.withValues(alpha: 0.75)
      ..strokeWidth = max(1.5, r.width * 0.04);
    final shift = sin(game.clock * 1.5) * r.width * 0.04;
    for (final y in [0.4, 0.62]) {
      final path = Path()
        ..moveTo(r.left + r.width * 0.22 + shift, r.top + r.height * y);
      for (var k = 0; k < 2; k++) {
        final x0 = r.left + r.width * (0.22 + k * 0.28) + shift;
        path.quadraticBezierTo(
          x0 + r.width * 0.07,
          r.top + r.height * (y - 0.07),
          x0 + r.width * 0.14,
          r.top + r.height * y,
        );
        path.quadraticBezierTo(
          x0 + r.width * 0.21,
          r.top + r.height * (y + 0.07),
          x0 + r.width * 0.28,
          r.top + r.height * y,
        );
      }
      canvas.drawPath(path, _stroke);
    }
  }

  void _drawGlowLot(Canvas canvas, Rect r, RRect lot, GlowTownGame game) {
    final pulse = 0.5 + 0.5 * sin(game.clock * 2.5);
    canvas.drawRRect(
      lot,
      _fill
        ..color = AppColors.accentLavender.withValues(
          alpha: 0.1 + 0.08 * pulse,
        ),
    );
    canvas.drawRRect(
      lot.deflate(2),
      _stroke
        ..color = AppColors.accentLavender.withValues(alpha: 0.6 + 0.3 * pulse)
        ..strokeWidth = max(1.5, r.width * 0.04),
    );
    final mark = _text(
      'x$glowFactor',
      max(9, r.width * 0.2),
      AppColors.accentLavender,
    );
    mark.paint(
      canvas,
      Offset(r.right - mark.width - r.width * 0.08, r.top + r.width * 0.04),
    );
  }

  void _drawBuildings(Canvas canvas, GlowTownGame game) {
    final palette = game.setup.style.palette;
    final built = game.state.built;
    for (var i = 0; i < built.length; i++) {
      final piece = built[i];
      if (piece == null) continue;
      final r = game.cellRect(i).deflate(game.cell * 0.08);
      drawPiece(canvas, r, piece, townPieceColor(palette, piece), game.clock);
    }
  }

  /// What the building in hand would score on each free lot.
  void _drawPreview(Canvas canvas, GlowTownGame game) {
    final piece = game.selected;
    if (piece == null || game.result.value != null) return;
    final state = game.state;
    for (final i in state.freeCells) {
      final points = state.pointsFor(piece, i);
      final color = points > 0
          ? AppColors.accentMint
          : points < 0
          ? AppColors.danger
          : AppColors.textMuted;
      final r = game.cellRect(i);
      canvas.drawCircle(
        r.center,
        r.width * 0.28,
        _stroke
          ..color = color.withValues(alpha: 0.5)
          ..strokeWidth = 1.5,
      );
      final label = points > 0 ? '+$points' : '$points';
      _paintCentered(canvas, _text(label, r.width * 0.24, color), r.center);
    }
  }

  void _drawPops(Canvas canvas, GlowTownGame game) {
    for (final pop in game.pops) {
      final t = (pop.age / GlowTownGame.popSeconds).clamp(0.0, 1.0);
      final r = game.cellRect(pop.cell);
      final color = pop.points > 0
          ? AppColors.accentMint
          : pop.points < 0
          ? AppColors.danger
          : AppColors.textMuted;
      final label = pop.points > 0 ? '+${pop.points}' : '${pop.points}';
      final text = _text(label, r.width * 0.3, color.withValues(alpha: 1 - t));
      _paintCentered(
        canvas,
        text,
        r.center - Offset(0, r.height * (0.2 + 0.4 * t)),
      );
    }
  }

  void _drawTray(Canvas canvas, GlowTownGame game) {
    final palette = game.setup.style.palette;
    for (var i = 0; i < game.slotRects.length; i++) {
      final r = game.slotRects[i];
      final piece = game.kinds[i];
      final count = game.state.left[piece.index];
      final picked = piece == game.selected;
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(18));
      canvas.drawRRect(
        rr,
        _fill
          ..color = picked
              ? AppColors.accentMint.withValues(alpha: 0.18)
              : AppColors.glassFill,
      );
      canvas.drawRRect(
        rr,
        _stroke
          ..color = picked ? AppColors.accentMint : AppColors.glassBorder
          ..strokeWidth = picked ? 2.5 : 1,
      );
      final side = min(r.width - 8, r.height - 30);
      final icon = Rect.fromCenter(
        center: Offset(r.center.dx, r.top + 6 + side / 2),
        width: side,
        height: side,
      );
      final color = townPieceColor(palette, piece);
      drawPiece(
        canvas,
        icon,
        piece,
        count > 0 ? color : color.withValues(alpha: 0.3),
        game.clock,
      );
      final label = _text(
        'x$count',
        14,
        count > 0 ? AppColors.text : AppColors.textMuted,
      );
      _paintCentered(canvas, label, Offset(r.center.dx, r.bottom - 13));
    }
  }

  void _drawButton(Canvas canvas, Rect r, String label, bool enabled) {
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(AppRadii.pill));
    canvas.drawRRect(rr, _fill..color = AppColors.glassFill);
    canvas.drawRRect(rr, _border);
    final text = _text(
      label,
      16,
      enabled ? AppColors.text : AppColors.textMuted,
    );
    _paintCentered(canvas, text, r.center);
  }

  /// One building as a small neon sign inside [r]: a soft glow, then
  /// its shape in [color] with a white outline.
  void drawPiece(
    Canvas canvas,
    Rect r,
    TownPiece piece,
    Color color,
    double clock,
  ) {
    canvas.drawCircle(
      r.center,
      r.width * 0.42,
      _fill..color = color.withValues(alpha: color.a * 0.14),
    );
    _stroke
      ..color = AppColors.text.withValues(alpha: color.a)
      ..strokeWidth = max(1.2, r.width * 0.035);
    _fill.color = color;
    switch (piece) {
      case TownPiece.home:
        _drawHome(canvas, r);
      case TownPiece.garden:
        _drawGarden(canvas, r);
      case TownPiece.lamp:
        _drawLamp(canvas, r, color);
      case TownPiece.park:
        _drawPark(canvas, r);
      case TownPiece.market:
        _drawMarket(canvas, r);
      case TownPiece.mill:
        _drawMill(canvas, r, clock);
      case TownPiece.tower:
        _drawTower(canvas, r);
    }
  }

  Offset Function(double, double) _at(Rect r) =>
      (x, y) => Offset(r.left + r.width * x, r.top + r.height * y);

  void _drawHome(Canvas canvas, Rect r) {
    final at = _at(r);
    final path = Path()
      ..addPolygon([
        at(0.22, 0.48),
        at(0.5, 0.2),
        at(0.78, 0.48),
        at(0.72, 0.48),
        at(0.72, 0.8),
        at(0.28, 0.8),
        at(0.28, 0.48),
      ], true);
    canvas.drawPath(path, _fill);
    canvas.drawPath(path, _stroke);
    final window = Rect.fromLTRB(
      at(0.43, 0.56).dx,
      at(0.43, 0.56).dy,
      at(0.57, 0.8).dx,
      at(0.57, 0.8).dy,
    );
    canvas.drawRect(window, _wellFill);
  }

  void _drawGarden(Canvas canvas, Rect r) {
    final at = _at(r);
    final c = at(0.5, 0.48);
    for (var k = 0; k < 5; k++) {
      final a = -pi / 2 + k * 2 * pi / 5;
      final p = c + Offset(cos(a), sin(a)) * r.width * 0.17;
      canvas.drawCircle(p, r.width * 0.12, _fill);
      canvas.drawCircle(p, r.width * 0.12, _stroke);
    }
    canvas.drawCircle(c, r.width * 0.09, _white);
  }

  void _drawLamp(Canvas canvas, Rect r, Color color) {
    final at = _at(r);
    canvas.drawLine(at(0.5, 0.42), at(0.5, 0.82), _stroke);
    canvas.drawLine(at(0.38, 0.82), at(0.62, 0.82), _stroke);
    canvas.drawCircle(
      at(0.5, 0.32),
      r.width * 0.26,
      _halo..color = color.withValues(alpha: color.a * 0.25),
    );
    canvas.drawCircle(at(0.5, 0.32), r.width * 0.13, _fill);
    canvas.drawCircle(at(0.5, 0.32), r.width * 0.13, _stroke);
  }

  void _drawPark(Canvas canvas, Rect r) {
    final at = _at(r);
    // A round tree on a trunk, beside a bench.
    canvas.drawLine(at(0.4, 0.5), at(0.4, 0.8), _stroke);
    canvas.drawCircle(at(0.4, 0.38), r.width * 0.2, _fill);
    canvas.drawCircle(at(0.4, 0.38), r.width * 0.2, _stroke);
    canvas.drawLine(at(0.6, 0.66), at(0.84, 0.66), _stroke);
    canvas.drawLine(at(0.64, 0.66), at(0.64, 0.8), _stroke);
    canvas.drawLine(at(0.8, 0.66), at(0.8, 0.8), _stroke);
  }

  void _drawMarket(Canvas canvas, Rect r) {
    final at = _at(r);
    final stall = Rect.fromLTRB(
      at(0.26, 0.46).dx,
      at(0.26, 0.46).dy,
      at(0.74, 0.8).dx,
      at(0.74, 0.8).dy,
    );
    canvas.drawRect(stall, _wellFill);
    canvas.drawRect(stall, _stroke);
    // Scalloped awning.
    final awning = Path()..moveTo(at(0.18, 0.46).dx, at(0.18, 0.46).dy);
    for (var k = 0; k < 4; k++) {
      final x0 = 0.18 + k * 0.16;
      awning.quadraticBezierTo(
        at(x0 + 0.08, 0.58).dx,
        at(x0 + 0.08, 0.58).dy,
        at(x0 + 0.16, 0.46).dx,
        at(x0 + 0.16, 0.46).dy,
      );
    }
    awning
      ..lineTo(at(0.74, 0.24).dx, at(0.74, 0.24).dy)
      ..lineTo(at(0.26, 0.24).dx, at(0.26, 0.24).dy)
      ..close();
    canvas.drawPath(awning, _fill);
    canvas.drawPath(awning, _stroke);
  }

  void _drawMill(Canvas canvas, Rect r, double clock) {
    final at = _at(r);
    final body = Path()
      ..addPolygon([
        at(0.4, 0.82),
        at(0.44, 0.42),
        at(0.56, 0.42),
        at(0.6, 0.82),
      ], true);
    canvas.drawPath(body, _fill);
    canvas.drawPath(body, _stroke);
    final hub = at(0.5, 0.4);
    for (var k = 0; k < 4; k++) {
      final a = clock * 0.8 + k * pi / 2;
      final dir = Offset(cos(a), sin(a));
      final side = Offset(-dir.dy, dir.dx) * r.width * 0.06;
      final tip = hub + dir * r.width * 0.32;
      final sail = Path()
        ..addPolygon([hub, tip, tip + side, hub + side * 0.4], true);
      canvas.drawPath(sail, _fill);
      canvas.drawPath(sail, _stroke);
    }
    canvas.drawCircle(hub, r.width * 0.04, _white);
  }

  void _drawTower(Canvas canvas, Rect r) {
    final at = _at(r);
    final body = Rect.fromLTRB(
      at(0.38, 0.28).dx,
      at(0.38, 0.28).dy,
      at(0.62, 0.84).dx,
      at(0.62, 0.84).dy,
    );
    canvas.drawRect(body, _fill);
    canvas.drawRect(body, _stroke);
    canvas.drawLine(at(0.5, 0.28), at(0.5, 0.12), _stroke);
    final flag = Path()
      ..addPolygon([at(0.5, 0.12), at(0.66, 0.16), at(0.5, 0.2)], true);
    canvas.drawPath(flag, _fill);
    final slit = _wellFill;
    for (final y in [0.38, 0.54, 0.7]) {
      canvas.drawRect(
        Rect.fromLTRB(
          at(0.47, y).dx,
          at(0.47, y).dy,
          at(0.53, y + 0.08).dx,
          at(0.53, y + 0.08).dy,
        ),
        slit,
      );
    }
  }
}
