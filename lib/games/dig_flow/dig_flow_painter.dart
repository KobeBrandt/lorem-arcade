import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter;

import '../../arcade/canvas_kit.dart';
import '../../arcade/cell_shape.dart';
import '../../ui/app_theme.dart';
import 'dig_flow_game.dart';
import 'dig_flow_model.dart';

/// Draws Dig Flow in the app's dark glass style: dusky violet sand with
/// dark tunnels, rock, the metal tank with its valve, water with a bright
/// surface, glowing lava, sponges, the cups with their sprouts, the dig
/// meter and the brush. Every material is one smooth [CellShape].
class DigFlowPainter {
  static const Color _sand = AppMaterials.earth;
  static const Color _sandTop = AppMaterials.earthTop;
  static const Color _loose = Color(0xFF675B85);
  static const Color _wet = Color(0xFF2A345A);
  static const Color _grain = Color(0x2EFFFFFF);
  static const Color _rim = Color(0x40FFFFFF);
  static const Color _tunnel = AppColors.well;
  static const Color _metal = Color(0xFF3B4A66);
  static const Color _metalLight = Color(0xFF6FA8FF);
  static const Color _valve = AppColors.danger;
  static const Color _valvePulse = Color(0xFFFFA3AE);
  static const Color _water = AppMaterials.water;
  static const Color _waterDeep = AppMaterials.waterDeep;
  static const Color _waterTop = AppMaterials.waterTop;
  static const Color _stone = Color(0xFF221F30);
  static const Color _sponge = Color(0xFFFFD86B);
  static const Color _spongeWet = Color(0xFF8FB3C9);
  static const Color _soil = Color(0xFF1A1726);
  static const Color _leafDry = Color(0xFF7D7590);
  static const Color _leaf = AppColors.accentMint;
  static const Color _bloom = Color(0xFFFF6FB5);

  /// Share of the sand cells with a light grain.
  static const double _grainShare = 0.12;

  final CellShape _groundShape = CellShape(flowCols, flowRows);
  final Map<int, CellShape> _shapes = {};
  final List<Offset> _grains = [
    for (var i = 0, rng = Random(7); i < flowCols * flowRows; i++)
      if (rng.nextDouble() < _grainShare)
        Offset(
          i % flowCols + 0.2 + 0.6 * rng.nextDouble(),
          i ~/ flowCols + 0.2 + 0.6 * rng.nextDouble(),
        ),
  ];
  final CanvasTexts _texts = CanvasTexts();
  final Paint _fill = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

  TextPainter _text(String value, double size, Color color) =>
      _texts.get(value, size, color);

  void render(Canvas canvas, DigFlowGame game) {
    _texts.scaler = game.setup.textScaler;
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

  void _renderCells(Canvas canvas, DigFlowGame game) {
    final cells = game.grid.cells;
    final c = game.cell;
    // Liquids first, reaching under the solids around them, so no gap
    // shows where two rounded shapes meet.
    _renderWater(canvas, game);
    _renderLava(canvas, game);
    final ground = _groundShape.of(
      (i) => _solid(cells[i]),
      game.fieldRect.topLeft,
      c,
    );
    canvas.drawPath(ground, _fill..shader = _sandShader(game.fieldRect));
    _fill.shader = null;
    _layer(canvas, game, Tile.loose, _loose);
    _layer(canvas, game, Tile.wet, _wet);
    _renderGrains(canvas, game);
    _layer(canvas, game, Tile.rock, AppMaterials.rock, AppMaterials.rockTop);
    _layer(canvas, game, Tile.stone, _stone, AppMaterials.rock);
    _layer(canvas, game, Tile.sponge, _sponge);
    _layer(canvas, game, Tile.soaked, _spongeWet);
    canvas.drawPath(
      ground,
      _stroke
        ..color = _rim
        ..strokeWidth = 1.5,
    );
    _layer(canvas, game, Tile.metal, _metal, _metalLight);
    final pulse = 0.5 + 0.5 * sin(game.clock * 5);
    _layer(
      canvas,
      game,
      Tile.valve,
      Color.lerp(_valve, _valvePulse, pulse * 0.5)!,
    );
  }

  static bool _solid(int tile) => Tile.diggable(tile) || Tile.hard(tile);

  Rect? _sandRect;
  Shader? _sandGradient;

  Shader _sandShader(Rect field) {
    if (_sandGradient == null || _sandRect != field) {
      _sandRect = field;
      _sandGradient = Gradient.linear(field.topCenter, field.bottomCenter, [
        _sandTop,
        _sand,
      ]);
    }
    return _sandGradient!;
  }

  /// The cells of [tile] in [color], with a light [edge] when given.
  void _layer(
    Canvas canvas,
    DigFlowGame game,
    int tile,
    Color color, [
    Color? edge,
  ]) {
    final cells = game.grid.cells;
    final shape = _shapeOf(tile)
        .of((i) => cells[i] == tile, game.fieldRect.topLeft, game.cell);
    canvas.drawPath(shape, _fill..color = color);
    if (edge == null) return;
    canvas.drawPath(
      shape,
      _stroke
        ..color = edge
        ..strokeWidth = 1.5,
    );
  }

  CellShape _shapeOf(int tile) =>
      _shapes.putIfAbsent(tile, () => CellShape(flowCols, flowRows));

  /// Whether cell [i] holds [liquid], or is a solid next to it.
  static bool _reaches(List<int> cells, int i, int liquid) {
    if (cells[i] == liquid) return true;
    if (!_solid(cells[i]) && cells[i] != Tile.valve) return false;
    final x = i % flowCols;
    return (i >= flowCols && cells[i - flowCols] == liquid) ||
        (i + flowCols < cells.length && cells[i + flowCols] == liquid) ||
        (x > 0 && cells[i - 1] == liquid) ||
        (x + 1 < flowCols && cells[i + 1] == liquid);
  }

  Path _liquid(DigFlowGame game, int liquid) {
    final cells = game.grid.cells;
    return _shapeOf(
      liquid,
    ).of((i) => _reaches(cells, i, liquid), game.fieldRect.topLeft, game.cell);
  }

  void _renderWater(Canvas canvas, DigFlowGame game) {
    final shimmer = 0.5 + 0.5 * sin(game.clock * 3);
    canvas.drawPath(
      _liquid(game, Tile.water),
      _fill..color = Color.lerp(_waterDeep, _water, 0.6 + shimmer * 0.4)!,
    );
    canvas.drawRawPoints(
      PointMode.lines,
      _surface(game),
      _stroke
        ..color = _waterTop
        ..strokeCap = StrokeCap.round
        ..strokeWidth = game.cell * 0.28,
    );
  }

  /// Line pieces along every water cell under open air.
  Float32List _surface(DigFlowGame game) {
    final cells = game.grid.cells;
    final c = game.cell;
    final points = <double>[];
    for (var i = flowCols; i < cells.length; i++) {
      if (cells[i] != Tile.water || cells[i - flowCols] != Tile.empty) continue;
      final x = game.fieldRect.left + (i % flowCols) * c;
      final y = game.fieldRect.top + (i ~/ flowCols + 0.14) * c;
      points.addAll([x, y, x + c, y]);
    }
    return Float32List.fromList(points);
  }

  void _renderLava(Canvas canvas, DigFlowGame game) {
    if (game.grid.count(Tile.lava) == 0) return;
    final flicker = 0.5 + 0.5 * sin(game.clock * 4);
    final shape = _liquid(game, Tile.lava);
    canvas.drawPath(shape, _fill..color = AppMaterials.lava);
    canvas.drawPath(
      shape,
      _stroke
        ..color = AppMaterials.lavaCore.withValues(alpha: 0.5 + 0.4 * flicker)
        ..strokeWidth = game.cell * 0.5,
    );
  }

  void _renderGrains(Canvas canvas, DigFlowGame game) {
    final cells = game.grid.cells;
    final points = <double>[];
    for (final at in _grains) {
      final tile = cells[at.dy.floor() * flowCols + at.dx.floor()];
      if (!Tile.diggable(tile)) continue;
      points
        ..add(game.fieldRect.left + at.dx * game.cell)
        ..add(game.fieldRect.top + at.dy * game.cell);
    }
    canvas.drawRawPoints(
      PointMode.points,
      Float32List.fromList(points),
      _stroke
        ..color = _grain
        ..strokeCap = StrokeCap.round
        ..strokeWidth = max(1.5, game.cell * 0.16),
    );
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
