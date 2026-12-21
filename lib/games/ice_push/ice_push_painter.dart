import 'dart:math';
import 'dart:ui';

import '../../ui/app_theme.dart';
import '../../ui/color_symbol.dart';
import 'ice_push_board.dart';
import 'ice_push_game.dart';

/// Palette index of crate color id [color]: yellow first, then blue.
const List<int> _crateShades = [1, 2, 4, 3];

/// Color of crates and goals with color id [color].
Color iceCrateColor(List<Color> palette, int color) =>
    palette[_crateShades[color % _crateShades.length] % palette.length];

/// Draws Ice Push: a glass panel of pale ice tiles, frosted rough patches,
/// round rocks, dark holes, goal rings, crates and the skater. On a remix
/// level the key ring has a gold ring and the locked crate a padlock, as
/// in Bolt Out, until the lock opens.
class IcePushPainter {
  static const Color _ice = Color(0x24B4B0FF);
  static const Color _iceShine = Color(0x38FFFFFF);
  static const Color _rough = Color(0x52C9B8FF);
  static const Color _roughDot = Color(0x55FFFFFF);
  static const Color _rock = AppMaterials.rock;
  static const Color _rockTop = AppMaterials.rockTop;
  static const Color _hole = Color(0xFF030308);
  static const Color _skater = AppColors.accentLavender;
  static const Color _scarf = AppColors.danger;
  static const Color _eye = AppColors.textOnAccent;
  static const Color _gold = Color(0xFFFFD86B);
  static const Color _lock = Color(0xFF2A2633);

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
    ..strokeCap = StrokeCap.round;

  void render(Canvas canvas, IcePushGame game) {
    final grid = game.gridRect;
    final cell = game.cell;
    final puzzle = game.board.puzzle;
    final terrain = puzzle.terrain;
    final palette = game.setup.style.palette;
    final state = game.shownState;

    final panel = RRect.fromRectAndRadius(
      grid.inflate(8),
      Radius.circular(cell * 0.3 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);

    for (var i = 0; i < terrain.cellCount; i++) {
      _tile(canvas, game, i, terrain, state.filled);
    }
    for (final goal in puzzle.goals.entries) {
      _goal(
        canvas,
        game,
        goal.key,
        iceCrateColor(palette, goal.value),
        puzzle.colors > 1 ? goal.value : -1,
      );
    }
    final lock = terrain.lock;
    if (lock != null && !state.open) {
      _keyRing(canvas, game.cellCenter(lock.ring), cell);
    }

    final move = game.animating;
    for (final crate in state.crates) {
      if (move != null && move.kicked && crate.cell == move.crateFrom) {
        continue;
      }
      final done = puzzle.goals[crate.cell] == crate.color;
      final at = game.cellCenter(crate.cell);
      _crate(canvas, game, at, crate.color, 1, done);
      if (terrain.isLocked(state, crate.cell)) _padlock(canvas, at, cell);
    }
    if (move != null && move.kicked) {
      final at = game.crateOffset;
      final shrink = move.fell ? 1 - game.fallProgress * 0.6 : 1.0;
      _crate(canvas, game, at, move.crateColor, shrink, false);
    }
    _skaterAt(canvas, game.playerOffset, cell, game.facing);
  }

  Rect _rect(IcePushGame game, int i) {
    final cols = game.board.puzzle.cols;
    return Rect.fromLTWH(
      game.gridRect.left + (i % cols) * game.cell,
      game.gridRect.top + (i ~/ cols) * game.cell,
      game.cell,
      game.cell,
    );
  }

  void _tile(
    Canvas canvas,
    IcePushGame game,
    int i,
    IceTerrain terrain,
    int filled,
  ) {
    final cell = game.cell;
    final r = _rect(game, i).deflate(1.5);
    final rr = RRect.fromRectAndRadius(r, Radius.circular(cell * 0.16));
    canvas.drawRRect(rr, _wellFill);
    final tile = terrain.tiles[i];
    final open = tile == IceTile.hole && terrain.isOpenHole(i, filled);
    if (tile == IceTile.rock || open) {
      if (tile == IceTile.rock) _rockAt(canvas, r, cell);
      if (open) {
        _fill.color = _hole;
        canvas.drawOval(r.deflate(cell * 0.1), _fill);
        _stroke
          ..color = _ice
          ..strokeWidth = max(1.5, cell * 0.04);
        canvas.drawOval(r.deflate(cell * 0.1), _stroke);
      }
      return;
    }
    _fill.color = tile == IceTile.rough ? _rough : _ice;
    canvas.drawRRect(rr, _fill);
    if (tile == IceTile.rough) {
      _fill.color = _roughDot;
      final rnd = Random(i);
      for (var k = 0; k < 9; k++) {
        canvas.drawCircle(
          Offset(
            r.left + r.width * (0.15 + rnd.nextDouble() * 0.7),
            r.top + r.height * (0.15 + rnd.nextDouble() * 0.7),
          ),
          cell * 0.035,
          _fill,
        );
      }
    } else {
      // A short shine stripe, so ice reads as slippery.
      _stroke
        ..color = _iceShine
        ..strokeWidth = max(1.5, cell * 0.04);
      canvas.drawLine(
        Offset(r.left + r.width * 0.22, r.top + r.height * 0.42),
        Offset(r.left + r.width * 0.42, r.top + r.height * 0.22),
        _stroke,
      );
      if (tile == IceTile.hole) {
        // A filled hole: a faint ring where it was.
        _stroke
          ..color = _roughDot
          ..strokeWidth = max(1.0, cell * 0.025);
        canvas.drawOval(r.deflate(cell * 0.14), _stroke);
      }
    }
  }

  void _rockAt(Canvas canvas, Rect r, double cell) {
    final body = r.deflate(cell * 0.08);
    _fill.color = _rock;
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(cell * 0.3)),
      _fill,
    );
    _fill.color = _rockTop;
    canvas.drawOval(
      Rect.fromLTWH(
        body.left + body.width * 0.15,
        body.top + body.height * 0.12,
        body.width * 0.5,
        body.height * 0.35,
      ),
      _fill,
    );
  }

  void _goal(Canvas canvas, IcePushGame game, int i, Color color, int symbol) {
    final c = game.cellCenter(i);
    final cell = game.cell;
    _stroke
      ..color = color
      ..strokeWidth = max(2.0, cell * 0.07);
    canvas.drawCircle(c, cell * 0.3, _stroke);
    _fill.color = color.withValues(alpha: 0.25);
    canvas.drawCircle(c, cell * 0.3, _fill);
    if (symbol >= 0 && game.setup.style.showShapes) {
      _fill.color = color;
      drawColorSymbol(canvas, symbol, c, cell * 0.2, _fill);
    }
  }

  void _crate(
    Canvas canvas,
    IcePushGame game,
    Offset c,
    int color,
    double scale,
    bool done,
  ) {
    final cell = game.cell;
    final base = iceCrateColor(game.setup.style.palette, color);
    final half = cell * 0.38 * scale;
    final box = Rect.fromCenter(center: c, width: half * 2, height: half * 2);
    final rr = RRect.fromRectAndRadius(box, Radius.circular(cell * 0.1));
    if (done) {
      _fill.color = base.withValues(alpha: 0.35);
      canvas.drawRRect(rr.inflate(cell * 0.06), _fill);
    }
    _fill.color = base;
    canvas.drawRRect(rr, _fill);
    final mark = symbolColorOn(base);
    _stroke
      ..color = mark.withValues(alpha: 0.45)
      ..strokeWidth = max(1.5, cell * 0.05);
    final inner = box.deflate(half * 0.35);
    canvas.drawLine(inner.topLeft, inner.bottomRight, _stroke);
    canvas.drawLine(inner.topRight, inner.bottomLeft, _stroke);
    canvas.drawRRect(rr.deflate(cell * 0.05), _stroke);
    if (game.board.puzzle.colors > 1 && game.setup.style.showShapes) {
      _fill.color = mark;
      drawColorSymbol(canvas, color, c, half * 0.6, _fill);
    }
  }

  /// A gold ring around the key ring, with a key hole on its rim.
  void _keyRing(Canvas canvas, Offset c, double cell) {
    _stroke
      ..color = _gold
      ..strokeWidth = max(2.0, cell * 0.05);
    canvas.drawCircle(c, cell * 0.43, _stroke);
    final hole = c + Offset(-cell * 0.3, -cell * 0.3);
    _fill.color = _gold;
    canvas.drawCircle(hole, cell * 0.11, _fill);
    _fill.color = _lock;
    canvas.drawCircle(hole, cell * 0.045, _fill);
  }

  /// A dark padlock with a gold key hole on a locked crate.
  void _padlock(Canvas canvas, Offset c, double cell) {
    final r = cell * 0.3;
    final body = Rect.fromCenter(
      center: c + Offset(0, r * 0.25),
      width: r * 1.2,
      height: r * 0.9,
    );
    _stroke
      ..color = _lock
      ..strokeWidth = max(2.0, r * 0.2);
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(c.dx, body.top),
        width: r * 0.75,
        height: r * 0.95,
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
    canvas.drawCircle(body.center, r * 0.14, _fill);
  }

  void _skaterAt(Canvas canvas, Offset c, double cell, Slide facing) {
    final r = cell * 0.34;
    _fill.color = _skater;
    canvas.drawCircle(c, r, _fill);
    // Scarf: a band across the lower half.
    _stroke
      ..color = _scarf
      ..strokeWidth = r * 0.28;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.82),
      pi * 0.2,
      pi * 0.6,
      false,
      _stroke,
    );
    final look = Offset(facing.dx * r * 0.28, facing.dy * r * 0.28);
    final up = c + look - Offset(0, r * 0.18);
    _fill.color = _eye;
    canvas.drawCircle(up - Offset(r * 0.3, 0), r * 0.13, _fill);
    canvas.drawCircle(up + Offset(r * 0.3, 0), r * 0.13, _fill);
  }
}
