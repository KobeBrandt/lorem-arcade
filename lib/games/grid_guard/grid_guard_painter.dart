import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, TextAlign, FontWeight;

import '../../ui/app_theme.dart';
import 'grid_guard_game.dart';
import 'grid_guard_model.dart';

/// Color of guard [hero] in the theme [palette].
Color guardHeroColor(List<Color> palette, int hero) =>
    palette[const [2, 3, 1][hero % 3] % palette.length];

/// Color of a foe of [kind] in the theme [palette].
Color guardFoeColor(List<Color> palette, FoeKind kind) => switch (kind) {
  FoeKind.biter => palette[4 % palette.length],
  FoeKind.shell => palette[5 % palette.length],
  FoeKind.spitter => palette[0],
  FoeKind.ram => Color.lerp(
    palette[4 % palette.length],
    AppColors.danger,
    0.5,
  )!,
};

/// Draws Grid Guard: the board in the glass look, walls and pits, the red
/// squares foes will hit, the lit squares of the chosen card, the units,
/// the hand of cards and the Wait and Undo buttons.
class GridGuardPainter {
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
    if (_texts.length > 80) _texts.clear();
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

  void render(Canvas canvas, GridGuardGame game) {
    _drawHint(canvas, game);
    _drawBoard(canvas, game);
    _drawThreats(canvas, game);
    _drawTargets(canvas, game);
    _drawUnits(canvas, game);
    _drawFlashes(canvas, game);
    _drawCards(canvas, game);
    _drawButton(canvas, game.waitRect, 'Wait', true);
    _drawButton(canvas, game.undoRect, 'Undo', game.canUndo);
  }

  Rect _cellRect(GridGuardGame game, int cell) {
    final n = game.level.layout.size;
    return Rect.fromLTWH(
      game.boardRect.left + (cell % n) * game.cell,
      game.boardRect.top + (cell ~/ n) * game.cell,
      game.cell,
      game.cell,
    );
  }

  void _drawHint(Canvas canvas, GridGuardGame game) {
    final r = game.hintRect;
    final text = _text(
      game.hintText,
      14,
      AppColors.textMuted,
      maxWidth: r.width,
      weight: FontWeight.w500,
    );
    text.paint(
      canvas,
      Offset(r.center.dx - text.width / 2, r.center.dy - text.height / 2),
    );
  }

  void _drawBoard(Canvas canvas, GridGuardGame game) {
    final grid = game.boardRect;
    final cell = game.cell;
    final layout = game.level.layout;
    final panel = RRect.fromRectAndRadius(
      grid.inflate(8),
      Radius.circular(cell * 0.3 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);
    final radius = Radius.circular(cell * 0.16);
    for (var i = 0; i < layout.terrain.length; i++) {
      final r = _cellRect(game, i).deflate(1.5);
      switch (layout.terrain[i]) {
        case GuardTerrain.floor:
          canvas.drawRRect(RRect.fromRectAndRadius(r, radius), _wellFill);
        case GuardTerrain.wall:
          final block = RRect.fromRectAndRadius(r.deflate(2), radius);
          canvas.drawRRect(block, _fill..color = const Color(0x40FFFFFF));
          canvas.drawRRect(
            block,
            _stroke
              ..color = const Color(0x66FFFFFF)
              ..strokeWidth = 1.5,
          );
          // Brick lines.
          _stroke
            ..color = const Color(0x33FFFFFF)
            ..strokeWidth = 1.5;
          final y = r.center.dy;
          canvas.drawLine(
            Offset(r.left + 6, y),
            Offset(r.right - 6, y),
            _stroke,
          );
          canvas.drawLine(
            Offset(r.center.dx, r.top + 6),
            Offset(r.center.dx, y),
            _stroke,
          );
        case GuardTerrain.pit:
          canvas.drawRRect(RRect.fromRectAndRadius(r, radius), _wellFill);
          final c = r.center;
          canvas.drawCircle(
            c,
            r.width * 0.42,
            _fill..color = const Color(0xFF1B2A4A),
          );
          canvas.drawCircle(
            c,
            r.width * 0.3,
            _fill..color = const Color(0xFF02030A),
          );
          canvas.drawCircle(
            c,
            r.width * 0.42,
            _stroke
              ..color = const Color(0x806FA8FF)
              ..strokeWidth = 1.5,
          );
      }
    }
  }

  void _drawThreats(Canvas canvas, GridGuardGame game) {
    final state = game.state;
    final cell = game.cell;
    final pulse = 0.5 + 0.5 * sin(game.clock * 4);
    final radius = Radius.circular(cell * 0.16);
    for (final foe in state.foes) {
      final cells = state.threatCells(foe);
      for (final c in cells) {
        final r = RRect.fromRectAndRadius(
          _cellRect(game, c).deflate(3),
          radius,
        );
        canvas.drawRRect(
          r,
          _fill..color = AppColors.danger.withValues(alpha: 0.18 + 0.1 * pulse),
        );
        canvas.drawRRect(
          r,
          _stroke
            ..color = AppColors.danger.withValues(alpha: 0.8)
            ..strokeWidth = max(1.5, cell * 0.035),
        );
      }
      final from = _cellRect(game, foe.pos).center;
      final dir = guardDirs[foe.dir];
      final unit = Offset(dir.$2.toDouble(), dir.$1.toDouble());
      _stroke
        ..color = AppColors.danger
        ..strokeWidth = max(2.0, cell * 0.05);
      if (cells.length > 1) {
        final end = _cellRect(game, cells.last).center;
        canvas.drawLine(from + unit * cell * 0.45, end, _stroke);
      }
      // Arrow head on the edge of the foe's square.
      final tip = from + unit * cell * 0.62;
      final side = Offset(-unit.dy, unit.dx) * cell * 0.12;
      final back = tip - unit * cell * 0.14;
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo((back + side).dx, (back + side).dy)
          ..lineTo((back - side).dx, (back - side).dy)
          ..close(),
        _fill..color = AppColors.danger,
      );
    }
  }

  void _drawTargets(Canvas canvas, GridGuardGame game) {
    final cell = game.cell;
    for (final move in game.selectedMoves) {
      final c = _cellRect(game, move.target).center;
      if (move.strikes) {
        canvas.drawCircle(
          c,
          cell * 0.46,
          _stroke
            ..color = AppColors.accentLavender
            ..strokeWidth = max(2.5, cell * 0.06),
        );
      } else {
        canvas.drawCircle(
          c,
          cell * 0.22,
          _fill..color = AppColors.accentMint.withValues(alpha: 0.35),
        );
        canvas.drawCircle(
          c,
          cell * 0.22,
          _stroke
            ..color = AppColors.accentMint
            ..strokeWidth = 2,
        );
      }
    }
  }

  void _drawUnits(Canvas canvas, GridGuardGame game) {
    final state = game.state;
    final palette = game.setup.style.palette;
    for (var i = 0; i < state.heroPos.length; i++) {
      if (state.heroHp[i] <= 0) continue;
      final r = _cellRect(game, state.heroPos[i]);
      final picked = i == game.selectedHero;
      if (picked && state.heroPos.length > 1 ||
          picked && game.selectedSlot >= 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            r.deflate(3),
            Radius.circular(r.width * 0.16),
          ),
          _stroke
            ..color = AppColors.accentMint
            ..strokeWidth = 2.5,
        );
      }
      _drawHero(canvas, r, guardHeroColor(palette, i));
      _drawPips(canvas, r, state.heroHp[i], guardMaxHp, AppColors.accentMint);
    }
    for (final foe in state.foes) {
      final r = _cellRect(game, foe.pos);
      _drawFoe(canvas, r, foe, guardFoeColor(palette, foe.kind));
      if (foe.maxHp > 1) {
        _drawPips(canvas, r, foe.hp, foe.maxHp, AppColors.danger);
      }
    }
  }

  /// A shield.
  void _drawHero(Canvas canvas, Rect r, Color color) {
    final s = r.width;
    Offset at(double x, double y) => Offset(r.left + s * x, r.top + s * y);
    final top = at(0.5, 0.16);
    final path = Path()
      ..moveTo(at(0.24, 0.24).dx, at(0.24, 0.24).dy)
      ..quadraticBezierTo(
        top.dx,
        top.dy - s * 0.04,
        at(0.76, 0.24).dx,
        at(0.76, 0.24).dy,
      )
      ..lineTo(at(0.74, 0.5).dx, at(0.74, 0.5).dy)
      ..quadraticBezierTo(
        at(0.7, 0.72).dx,
        at(0.7, 0.72).dy,
        at(0.5, 0.8).dx,
        at(0.5, 0.8).dy,
      )
      ..quadraticBezierTo(
        at(0.3, 0.72).dx,
        at(0.3, 0.72).dy,
        at(0.26, 0.5).dx,
        at(0.26, 0.5).dy,
      )
      ..close();
    canvas.drawPath(path, _fill..color = color);
    canvas.drawPath(
      path,
      _stroke
        ..color = AppColors.text
        ..strokeWidth = max(1.5, s * 0.03),
    );
    // A cross on the shield.
    _stroke
      ..color = AppColors.textOnAccent
      ..strokeWidth = max(2.0, s * 0.06);
    canvas.drawLine(at(0.5, 0.3), at(0.5, 0.66), _stroke);
    canvas.drawLine(at(0.36, 0.43), at(0.64, 0.43), _stroke);
  }

  void _drawFoe(Canvas canvas, Rect r, GuardFoe foe, Color color) {
    final s = r.width;
    final c = r.center;
    final dir = guardDirs[foe.dir];
    final unit = Offset(dir.$2.toDouble(), dir.$1.toDouble());
    final side = Offset(-unit.dy, unit.dx);
    _fill.color = color;
    switch (foe.kind) {
      case FoeKind.biter:
        canvas.drawCircle(c, s * 0.3, _fill);
        // Teeth on the side it bites.
        _fill.color = AppColors.text;
        for (final k in [-1.0, 0.0, 1.0]) {
          final base = c + unit * s * 0.22 + side * s * 0.1 * k;
          final tip = base + unit * s * 0.1;
          canvas.drawPath(
            Path()
              ..moveTo((base + side * s * 0.05).dx, (base + side * s * 0.05).dy)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo((base - side * s * 0.05).dx, (base - side * s * 0.05).dy)
              ..close(),
            _fill,
          );
        }
      case FoeKind.shell:
        final hex = Path();
        for (var i = 0; i < 6; i++) {
          final a = pi / 6 + i * pi / 3;
          final p = c + Offset(cos(a), sin(a)) * s * 0.33;
          if (i == 0) {
            hex.moveTo(p.dx, p.dy);
          } else {
            hex.lineTo(p.dx, p.dy);
          }
        }
        hex.close();
        canvas.drawPath(hex, _fill);
        canvas.drawPath(
          hex,
          _stroke
            ..color = AppColors.text
            ..strokeWidth = max(2.5, s * 0.07),
        );
      case FoeKind.spitter:
        final barrel = c + unit * s * 0.3;
        _stroke
          ..color = color
          ..strokeWidth = s * 0.16;
        canvas.drawLine(c, barrel, _stroke);
        canvas.drawCircle(c, s * 0.27, _fill);
        canvas.drawCircle(barrel, s * 0.05, _fill..color = AppColors.well);
      case FoeKind.ram:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: s * 0.56, height: s * 0.56),
            Radius.circular(s * 0.1),
          ),
          _fill,
        );
        // Two horns pointing where it charges.
        _fill.color = AppColors.text;
        for (final k in [-1.0, 1.0]) {
          final base = c + unit * s * 0.24 + side * s * 0.17 * k;
          final tip = base + unit * s * 0.16 + side * s * 0.05 * k;
          canvas.drawPath(
            Path()
              ..moveTo((base + side * s * 0.06).dx, (base + side * s * 0.06).dy)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo((base - side * s * 0.06).dx, (base - side * s * 0.06).dy)
              ..close(),
            _fill,
          );
        }
    }
    // Eyes looking where it attacks.
    final look = c + unit * s * 0.06;
    for (final k in [-1.0, 1.0]) {
      final eye = look + side * s * 0.09 * k - unit * s * 0.04;
      canvas.drawCircle(eye, s * 0.055, _fill..color = AppColors.text);
      canvas.drawCircle(
        eye + unit * s * 0.02,
        s * 0.028,
        _fill..color = AppColors.well,
      );
    }
  }

  void _drawPips(Canvas canvas, Rect r, int hp, int maxHp, Color color) {
    final s = r.width;
    final gap = s * 0.13;
    final y = r.bottom - s * 0.09;
    final x0 = r.center.dx - gap * (maxHp - 1) / 2;
    for (var i = 0; i < maxHp; i++) {
      final p = Offset(x0 + i * gap, y);
      if (i < hp) {
        canvas.drawCircle(p, s * 0.045, _fill..color = color);
      } else {
        canvas.drawCircle(
          p,
          s * 0.04,
          _stroke
            ..color = AppColors.textMuted
            ..strokeWidth = 1,
        );
      }
    }
  }

  void _drawFlashes(Canvas canvas, GridGuardGame game) {
    for (final flash in game.flashes) {
      final t = (flash.age / 0.6).clamp(0.0, 1.0);
      final r = _cellRect(game, flash.cell);
      canvas.drawCircle(
        r.center,
        r.width * (0.25 + 0.3 * t),
        _stroke
          ..color = AppColors.text.withValues(alpha: 1 - t)
          ..strokeWidth = 3,
      );
    }
  }

  void _drawCards(Canvas canvas, GridGuardGame game) {
    final state = game.state;
    for (var i = 0; i < game.cardRects.length && i < state.hand.length; i++) {
      final r = game.cardRects[i];
      final card = state.hand[i];
      final picked = i == game.selectedSlot;
      final usable =
          game.result.value == null &&
          state.movesFor(game.selectedHero, i).isNotEmpty;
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
      final color = usable ? AppColors.text : AppColors.textMuted;
      final title = _text(card.title, 16, color);
      title.paint(canvas, Offset(r.center.dx - title.width / 2, r.top + 8));
      _drawPattern(
        canvas,
        Rect.fromLTRB(
          r.left + 10,
          r.top + 14 + title.height,
          r.right - 10,
          r.bottom - 10,
        ),
        card,
        usable,
      );
    }
  }

  /// A 5x5 dot picture of the squares [card] reaches.
  void _drawPattern(Canvas canvas, Rect area, GuardCard card, bool usable) {
    final side = min(area.width, area.height);
    if (side <= 4) return;
    final step = side / 5;
    final origin = Offset(area.center.dx - side / 2, area.center.dy - side / 2);
    final reach = {for (final p in card.pattern) p};
    final on = usable ? AppColors.accentMint : AppColors.textMuted;
    for (var row = -2; row <= 2; row++) {
      for (var col = -2; col <= 2; col++) {
        final c = origin + Offset((col + 2.5) * step, (row + 2.5) * step);
        if (row == 0 && col == 0) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: c, width: step * 0.7, height: step * 0.7),
              Radius.circular(step * 0.15),
            ),
            _fill..color = AppColors.text,
          );
        } else if (reach.contains((row, col))) {
          canvas.drawCircle(c, step * 0.3, _fill..color = on);
        } else {
          canvas.drawCircle(
            c,
            step * 0.1,
            _fill..color = AppColors.glassBorder,
          );
        }
      }
    }
    if (card == GuardCard.dash) {
      // Arrows out: Dash keeps going.
      _stroke
        ..color = on
        ..strokeWidth = 2;
      final c = origin + Offset(side / 2, side / 2);
      for (final d in guardDirs.take(4)) {
        final u = Offset(d.$2.toDouble(), d.$1.toDouble());
        final tip = c + u * side * 0.5;
        canvas.drawLine(c + u * side * 0.42, tip, _stroke);
      }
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
    text.paint(
      canvas,
      Offset(r.center.dx - text.width / 2, r.center.dy - text.height / 2),
    );
  }
}
