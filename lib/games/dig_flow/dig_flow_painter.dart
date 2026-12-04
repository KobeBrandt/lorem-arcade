import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import 'dig_flow_game.dart';
import 'dig_flow_model.dart';

/// Draws Dig Flow in the app's dark glass style: dusky violet sand with
/// dark tunnels, rock, the metal tank
/// with its valve, water with a bright surface, glowing lava, sponges,
/// the cups with their sprouts, the dig meter and the brush.
class DigFlowPainter {
  DigFlowPainter() {
    final rng = Random(7);
    for (var i = 0; i < _noise.length; i++) {
      _noise[i] = rng.nextDouble();
    }
  }

  // Dusky violet sand on the dark glass, so the field sits with the rest
  // of the app; dug tunnels are the app's dark well.
  static const Color _sandLight = Color(0xFF4A4163);
  static const Color _sandDark = Color(0xFF3A3350);
  static const Color _looseLight = Color(0xFF675B85);
  static const Color _looseDark = Color(0xFF574C72);
  static const Color _wetLight = Color(0xFF2E3A5E);
  static const Color _wetDark = Color(0xFF26304F);
  static const Color _grain = Color(0x26FFFFFF);
  static const Color _rim = Color(0x33FFFFFF);
  static const Color _surface = AppColors.accentMint;
  static const Color _tunnel = AppColors.well;
  static const Color _tunnelShade = Color(0xFF06060A);
  static const Color _rock = Color(0xFF7A7690);
  static const Color _rockDark = Color(0xFF66627C);
  static const Color _rockLight = Color(0xFF9C98B4);
  static const Color _metal = Color(0xFF3B4A66);
  static const Color _metalLight = Color(0xFF6FA8FF);
  static const Color _valve = AppColors.danger;
  static const Color _valvePulse = Color(0xFFFFA3AE);
  static const Color _water = Color(0xFF3FA9F5);
  static const Color _waterDeep = Color(0xFF2479C9);
  static const Color _waterTop = Color(0xFF9EE6FF);
  static const Color _lava = Color(0xFFFF8A2A);
  static const Color _lavaCore = Color(0xFFFFE07A);
  static const Color _stone = Color(0xFF221F30);
  static const Color _stoneDot = Color(0x40FFFFFF);
  static const Color _sponge = Color(0xFFFFD86B);
  static const Color _spongeWet = Color(0xFF8FB3C9);
  static const Color _soil = Color(0xFF1A1726);
  static const Color _leafDry = Color(0xFF7D7590);
  static const Color _leaf = AppColors.accentMint;
  static const Color _bloom = Color(0xFFFF6FB5);

  final List<double> _noise = List.filled(flowCols * flowRows, 0);
  final Map<String, TextPainter> _texts = {};
  final Paint _fill = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

  TextPainter _text(String value, double size, Color color) {
    final key = '$value|$size|${color.toARGB32()}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 40) _texts.clear();
    return _texts[key] = TextPainter(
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
  }

  void render(Canvas canvas, DigFlowGame game) {
    final field = game.fieldRect;
    final panel = RRect.fromRectAndRadius(
      field.inflate(4),
      const Radius.circular(AppRadii.block + 4),
    );
    _fill.color = _tunnel;
    canvas.drawRRect(panel, _fill);
    canvas.save();
    canvas.clipRRect(panel);
    _renderCups(canvas, game);
    _renderCells(canvas, game);
    _renderSprouts(canvas, game);
    _renderValveHint(canvas, game);
    canvas.restore();
    _stroke
      ..color = AppColors.glassBorder
      ..strokeWidth = 1;
    canvas.drawRRect(panel, _stroke);
    _renderMeter(canvas, game);
    _renderBrush(canvas, game);
  }

  Rect _cellRect(DigFlowGame game, int x, int y, [double grow = 0]) {
    final c = game.cell;
    return Rect.fromLTWH(
      game.fieldRect.left + x * c - grow,
      game.fieldRect.top + y * c - grow,
      c + grow * 2,
      c + grow * 2,
    );
  }

  void _renderCells(Canvas canvas, DigFlowGame game) {
    final grid = game.grid;
    final c = game.cell;
    final t = game.clock;
    for (var y = 0; y < FlowGrid.rows; y++) {
      for (var x = 0; x < FlowGrid.cols; x++) {
        final i = y * FlowGrid.cols + x;
        final tile = grid.cells[i];
        final n = _noise[i];
        final above = y > 0 ? grid.cells[i - FlowGrid.cols] : Tile.empty;
        switch (tile) {
          case Tile.empty:
            if (Tile.diggable(above) || Tile.hard(above)) {
              _fill.color = _tunnelShade;
              final r = _cellRect(game, x, y);
              canvas.drawRect(
                Rect.fromLTWH(r.left, r.top, r.width, r.height * 0.35),
                _fill,
              );
            }
          case Tile.sand:
          case Tile.loose:
          case Tile.wet:
            _renderSand(canvas, game, x, y, tile, n, above);
          case Tile.rock:
            _block(canvas, game, x, y, Color.lerp(_rockDark, _rock, n)!);
            if (above != Tile.rock) {
              _fill.color = _rockLight;
              final r = _cellRect(game, x, y);
              canvas.drawRect(
                Rect.fromLTWH(r.left, r.top, r.width, c * 0.22),
                _fill,
              );
            }
          case Tile.stone:
            _block(canvas, game, x, y, _stone);
            _dot(canvas, game, x, y, n, _stoneDot);
          case Tile.metal:
            _block(canvas, game, x, y, _metal);
            if (above != Tile.metal) {
              _fill.color = _metalLight;
              final r = _cellRect(game, x, y);
              canvas.drawRect(
                Rect.fromLTWH(r.left, r.top, r.width, c * 0.25),
                _fill,
              );
            }
          case Tile.valve:
            final pulse = 0.5 + 0.5 * sin(t * 5);
            _block(
              canvas,
              game,
              x,
              y,
              Color.lerp(_valve, _valvePulse, pulse * 0.5)!,
            );
          case Tile.water:
            _renderWater(canvas, game, x, y, above, n);
          case Tile.lava:
            final flicker = 0.5 + 0.5 * sin(t * 4 + n * 9);
            _block(canvas, game, x, y, _lava, 0.3);
            _fill.color = _lavaCore.withValues(alpha: 0.35 + 0.4 * flicker);
            canvas.drawCircle(_cellRect(game, x, y).center, c * 0.3, _fill);
          case Tile.sponge:
          case Tile.soaked:
            final color = tile == Tile.sponge ? _sponge : _spongeWet;
            _block(canvas, game, x, y, color);
            _fill.color = const Color(0x40000000);
            final r = _cellRect(game, x, y);
            canvas.drawCircle(
              Offset(r.left + c * (0.25 + n * 0.5), r.top + c * 0.4),
              c * 0.14,
              _fill,
            );
        }
      }
    }
  }

  void _block(
    Canvas canvas,
    DigFlowGame game,
    int x,
    int y,
    Color color, [
    double grow = 0.25,
  ]) {
    _fill.color = color;
    canvas.drawRect(_cellRect(game, x, y, grow), _fill);
  }

  void _dot(
    Canvas canvas,
    DigFlowGame game,
    int x,
    int y,
    double n,
    Color color,
  ) {
    final r = _cellRect(game, x, y);
    final c = game.cell;
    _fill.color = color;
    canvas.drawRect(
      Rect.fromLTWH(
        r.left + c * (0.15 + 0.6 * n),
        r.top + c * (0.15 + 0.6 * ((n * 7) % 1)),
        max(1.0, c * 0.14),
        max(1.0, c * 0.14),
      ),
      _fill,
    );
  }

  void _renderSand(
    Canvas canvas,
    DigFlowGame game,
    int x,
    int y,
    int tile,
    double n,
    int above,
  ) {
    final (light, dark) = switch (tile) {
      Tile.loose => (_looseLight, _looseDark),
      Tile.wet => (_wetLight, _wetDark),
      _ => (_sandLight, _sandDark),
    };
    // Soft bands with depth, broken up by per-cell noise.
    final band = 0.5 + 0.5 * sin(y * 0.7 + x * 0.15);
    _block(canvas, game, x, y, Color.lerp(light, dark, n * 0.6 + band * 0.3)!);
    _dot(canvas, game, x, y, n, _grain);
    if (n > 0.55) _dot(canvas, game, x, y, (n * 3) % 1, _grain);
    if (above == Tile.empty && y > 0) {
      // A light rim along every dug edge.
      _fill.color = _rim;
      final r = _cellRect(game, x, y);
      canvas.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, game.cell * 0.18),
        _fill,
      );
    }
    if (y == 0) {
      _fill.color = _surface;
      final r = _cellRect(game, x, y);
      canvas.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, game.cell * 0.18),
        _fill,
      );
    }
  }

  void _renderWater(
    Canvas canvas,
    DigFlowGame game,
    int x,
    int y,
    int above,
    double n,
  ) {
    final c = game.cell;
    final shimmer = 0.5 + 0.5 * sin(game.clock * 3 + x * 0.8 + y * 0.5);
    _block(
      canvas,
      game,
      x,
      y,
      Color.lerp(_waterDeep, _water, 0.5 + shimmer * 0.5)!,
    );
    if (above != Tile.water) {
      final r = _cellRect(game, x, y);
      _fill.color = _waterTop;
      canvas.drawRect(
        Rect.fromLTWH(r.left - 0.25, r.top, r.width + 0.5, c * 0.28),
        _fill,
      );
    } else if (n > 0.85) {
      _dot(canvas, game, x, y, shimmer, const Color(0x66FFFFFF));
    }
  }

  /// Dry soil in each cup and a water level that rises with its share.
  void _renderCups(Canvas canvas, DigFlowGame game) {
    for (var g = 0; g < game.level.cups.length; g++) {
      final cup = game.level.cups[g];
      final inner = Rect.fromLTRB(
        game.fieldRect.left + (cup.x - 2) * game.cell,
        game.fieldRect.top + cup.top * game.cell,
        game.fieldRect.left + (cup.x + 3) * game.cell,
        game.fieldRect.top + (FlowGrid.rows - 1) * game.cell,
      );
      _fill.color = _soil;
      canvas.drawRect(inner, _fill);
      final share = _share(game, g);
      if (share <= 0) continue;
      final h = inner.height * 0.85 * share;
      final level = Rect.fromLTRB(
        inner.left,
        inner.bottom - h,
        inner.right,
        inner.bottom,
      );
      _fill.color = _water;
      canvas.drawRect(level, _fill);
      _fill.color = _waterTop;
      canvas.drawRect(
        Rect.fromLTWH(level.left, level.top, level.width, 2),
        _fill,
      );
    }
  }

  double _share(DigFlowGame game, int g) =>
      min(1.0, game.grid.goalTotals[g] / max(1, game.level.need[g]));

  /// A sprout in each cup that turns green and stands up as it drinks.
  void _renderSprouts(Canvas canvas, DigFlowGame game) {
    final c = game.cell;
    for (var g = 0; g < game.level.cups.length; g++) {
      final cup = game.level.cups[g];
      final share = _share(game, g);
      final base = Offset(
        game.fieldRect.left + (cup.x + 0.5) * c,
        game.fieldRect.top + (FlowGrid.rows - 1) * c,
      );
      final height = c * (1.4 + 1.6 * share);
      final droop = (1 - share) * c * 0.8;
      final top = base + Offset(droop, -height);
      final color = Color.lerp(_leafDry, _leaf, share)!;
      _stroke
        ..color = color
        ..strokeWidth = max(1.5, c * 0.18)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(base, top, _stroke);
      _fill.color = color;
      final leaf = c * (0.35 + 0.25 * share);
      for (final side in const [-1.0, 1.0]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: top + Offset(side * leaf, leaf * (0.4 - share * 0.4)),
            width: leaf * 2,
            height: leaf,
          ),
          _fill,
        );
      }
      if (share >= 1) {
        _fill.color = _bloom;
        canvas.drawCircle(top + Offset(0, -leaf * 0.5), leaf * 0.5, _fill);
      }
    }
  }

  /// A pulsing ring and a label on the tank until the valve is open.
  void _renderValveHint(Canvas canvas, DigFlowGame game) {
    if (game.opened) return;
    final c = game.cell;
    final level = game.level;
    final center = Offset(
      game.fieldRect.left + (level.tankLeft + level.tankRight + 1) / 2 * c,
      game.fieldRect.top + (level.tankBottom * 0.5) * c,
    );
    if (game.dug == 0) return;
    final pulse = 0.5 + 0.5 * sin(game.clock * 4);
    _glow.color = _valve.withValues(alpha: 0.25 + 0.25 * pulse);
    canvas.drawCircle(center, c * (1.6 + pulse * 0.4), _glow);
    final text = _text('TAP', max(10.0, c * 0.9), AppColors.text);
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
  }

  /// A slim bar along the top of the field: how much digging is left.
  void _renderMeter(Canvas canvas, DigFlowGame game) {
    final field = game.fieldRect;
    final bar = Rect.fromLTWH(field.left, field.top - 9, field.width, 4);
    _fill.color = AppColors.glassStrong;
    canvas.drawRRect(
      RRect.fromRectAndRadius(bar, const Radius.circular(2)),
      _fill,
    );
    final share = game.digLeft / max(1, game.level.budget);
    _fill.color = share > 0.2 ? AppColors.accentMint : AppColors.danger;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(bar.left, bar.top, bar.width * share, bar.height),
        const Radius.circular(2),
      ),
      _fill,
    );
  }

  void _renderBrush(Canvas canvas, DigFlowGame game) {
    final p = game.brush;
    if (p == null) return;
    final center = Offset(
      game.fieldRect.left + p.x * game.cell,
      game.fieldRect.top + p.y * game.cell,
    );
    _stroke
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 2;
    canvas.drawCircle(center, brushRadius * game.cell, _stroke);
  }
}
