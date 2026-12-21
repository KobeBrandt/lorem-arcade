import 'dart:math';
import 'dart:ui';

import '../../ui/app_theme.dart';
import '../../ui/color_symbol.dart';
import 'loop_turn_board.dart';
import 'loop_turn_game.dart';

/// Draws Loop Turn: a glass panel with dark cell wells and the line of
/// each tile. Closed groups (or, with a source, lit tiles) glow mint;
/// loose ends get a small red dot. Locked tiles show corner bolts, paired
/// tiles share a palette tint, the source is a lavender core. When the
/// board is solved a light wave runs out from the last tap or the source.
class LoopTurnPainter {
  static const Color _line = Color(0x8CFFFFFF);
  static const Color _glow = AppColors.accentMint;
  static const Color _core = AppColors.accentLavender;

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
  final Paint _blur = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  void render(Canvas canvas, LoopTurnGame game) {
    final grid = game.gridRect;
    final cell = game.cell;
    final board = game.board;
    final puzzle = board.puzzle;
    final palette = game.setup.style.palette;

    final panel = RRect.fromRectAndRadius(
      grid.inflate(8),
      Radius.circular(cell * 0.22 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);

    final wellRadius = Radius.circular(cell * 0.16);
    for (var i = 0; i < board.masks.length; i++) {
      final r = _cellRect(game, i).deflate(1.5);
      final well = RRect.fromRectAndRadius(r, wellRadius);
      canvas.drawRRect(well, _wellFill);
      final pair = puzzle.pairOf(i);
      if (pair >= 0) {
        final color = palette[pair % palette.length];
        canvas.drawRRect(well, _fill..color = color.withValues(alpha: 0.2));
        canvas.drawRRect(
          well.deflate(1),
          _stroke
            ..color = color.withValues(alpha: 0.7)
            ..strokeWidth = max(1.5, cell * 0.035),
        );
        if (game.setup.style.showShapes) {
          final at = r.topLeft + Offset(cell * 0.16, cell * 0.16);
          drawColorSymbol(canvas, pair, at, cell * 0.16, _fill..color = color);
        }
      }
      if (puzzle.locked.contains(i)) _drawBolts(canvas, r);
    }

    final wave = _waveTime(game);
    for (var i = 0; i < board.masks.length; i++) {
      final mask = board.masks[i];
      if (mask == 0) continue;
      final r = _cellRect(game, i);
      var light = game.glow[i];
      var scale = 1.0;
      if (wave != null) {
        final d = _distance(board, game.waveFrom, i);
        final bump = max(0.0, 1 - (wave * 9 - d).abs() / 1.5);
        light = max(light, bump);
        scale = 1 + 0.08 * bump;
      }
      canvas.save();
      canvas.translate(r.center.dx, r.center.dy);
      canvas.scale(scale);
      canvas.rotate(-game.spin[i] * pi / 2);
      _drawTile(canvas, mask, cell, light);
      canvas.restore();
      if (game.spin[i] == 0 && board.loose[i] && wave == null) {
        _drawLooseDots(canvas, board, i, r);
      }
      if (i == puzzle.source) _drawCore(canvas, r, light, game.clock);
    }
  }

  /// Seconds since the board was solved, or null.
  double? _waveTime(LoopTurnGame game) {
    final at = game.solvedAt;
    return at == null ? null : game.clock - at;
  }

  double _distance(LoopTurnBoard board, int a, int b) {
    final dr = (a ~/ board.cols - b ~/ board.cols).toDouble();
    final dc = (a % board.cols - b % board.cols).toDouble();
    return sqrt(dr * dr + dc * dc);
  }

  Rect _cellRect(LoopTurnGame game, int i) => Rect.fromLTWH(
    game.gridRect.left + (i % game.board.cols) * game.cell,
    game.gridRect.top + (i ~/ game.board.cols) * game.cell,
    game.cell,
    game.cell,
  );

  /// The line of [mask] around the origin, with a glow by [light].
  void _drawTile(Canvas canvas, int mask, double cell, double light) {
    final path = _tilePath(mask, cell / 2);
    final width = max(3.0, cell * 0.13);
    if (light > 0.02) {
      _blur
        ..color = _glow.withValues(alpha: 0.55 * light)
        ..strokeWidth = width * 2.2
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.8);
      canvas.drawPath(path, _blur);
    }
    _stroke
      ..color = Color.lerp(_line, _glow, light)!
      ..strokeWidth = width;
    canvas.drawPath(path, _stroke);
    if (loopEnds(mask) == 1) {
      // An end tile: a round cap in the middle.
      canvas.drawCircle(
        Offset.zero,
        width * 1.25,
        _fill..color = Color.lerp(_line, _glow, light)!,
      );
    }
  }

  /// Lines from the middle to each side; a curve becomes a quarter arc.
  Path _tilePath(int mask, double half) {
    final path = Path();
    final ends = [
      Offset(0, -half),
      Offset(half, 0),
      Offset(0, half),
      Offset(-half, 0),
    ];
    if (loopIsCurve(mask)) {
      // The arc is centred on the corner between the two sides.
      final a = mask & 1 != 0 ? 0 : 2;
      final b = mask & 2 != 0 ? 1 : 3;
      final corner = Offset(ends[b].dx, ends[a].dy);
      final start = atan2(ends[a].dy - corner.dy, ends[a].dx - corner.dx);
      final endAngle = atan2(ends[b].dy - corner.dy, ends[b].dx - corner.dx);
      var sweep = endAngle - start;
      if (sweep > pi) sweep -= 2 * pi;
      if (sweep < -pi) sweep += 2 * pi;
      path.addArc(Rect.fromCircle(center: corner, radius: half), start, sweep);
      return path;
    }
    for (var s = 0; s < 4; s++) {
      if (mask & (1 << s) == 0) continue;
      path
        ..moveTo(0, 0)
        ..lineTo(ends[s].dx, ends[s].dy);
    }
    return path;
  }

  /// Red dots on the sides of tile [i] whose line end is open.
  void _drawLooseDots(Canvas canvas, LoopTurnBoard board, int i, Rect r) {
    _fill.color = AppColors.danger.withValues(alpha: 0.85);
    final d = r.width * 0.36;
    for (var s = 0; s < 4; s++) {
      if (board.masks[i] & (1 << s) == 0 || board.joined(i, s)) continue;
      final (dr, dc) = LoopSide.steps[s];
      canvas.drawCircle(
        r.center.translate(dc * d, dr * d),
        max(2.0, r.width * 0.05),
        _fill,
      );
    }
  }

  /// Four small bolts in the corners of a locked tile.
  void _drawBolts(Canvas canvas, Rect r) {
    _fill.color = AppColors.textMuted.withValues(alpha: 0.5);
    final d = r.width * 0.16;
    for (final c in [
      r.topLeft.translate(d, d),
      r.topRight.translate(-d, d),
      r.bottomLeft.translate(d, -d),
      r.bottomRight.translate(-d, -d),
    ]) {
      canvas.drawCircle(c, max(1.5, r.width * 0.045), _fill);
    }
  }

  /// The power source: a pulsing lavender core over the tile middle.
  void _drawCore(Canvas canvas, Rect r, double light, double clock) {
    final pulse = 0.5 + 0.5 * sin(clock * 3);
    final radius = r.width * 0.17;
    canvas.drawCircle(
      r.center,
      radius * (1.5 + 0.3 * pulse),
      _fill..color = _core.withValues(alpha: 0.18 + 0.12 * pulse),
    );
    canvas.drawCircle(r.center, radius, _fill..color = _core);
    canvas.drawCircle(
      r.center,
      radius * 0.45,
      _fill..color = AppColors.textOnAccent,
    );
  }
}
