import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import '../../ui/color_symbol.dart';
import 'glyph_glow_game.dart';
import 'glyph_glow_model.dart';

/// Draws Glyph Glow in the Shikaku look: a glass panel with dark cell
/// wells, the clues beside and above the grid, lit cells as glowing neon
/// tiles in their ink, crosses on blank cells and a red ring on slips.
/// Finished lines dim their clues. Once solved, the glyph shimmers.
class GlyphGlowPainter {
  /// Cells between two guide lines, so long lines are easy to count.
  static const int guideEvery = 5;

  /// Alpha of the clues of a finished line.
  static const double _doneAlpha = 0.32;

  /// Blur of the glow under a lit cell, in logical pixels.
  static const double _glowBlur = 6;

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
    ..strokeCap = StrokeCap.round;
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _glowBlur);

  TextPainter _text(String value, double size, Color color) {
    final key = '$value|$size|${color.toARGB32()}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 200) _texts.clear();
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

  void render(Canvas canvas, GlyphGlowGame game) {
    _drawPanel(canvas, game);
    _drawFocus(canvas, game);
    _drawWells(canvas, game);
    _drawGuides(canvas, game);
    _drawCells(canvas, game);
    _drawRowClues(canvas, game);
    _drawColClues(canvas, game);
  }

  Color _inkColor(GlyphGlowGame game, int ink) {
    final palette = game.setup.style.palette;
    return palette[glyphPaletteIndex(ink) % palette.length];
  }

  /// One glass panel under the grid and its clues.
  void _drawPanel(Canvas canvas, GlyphGlowGame game) {
    final grid = game.gridRect;
    final board = Rect.fromLTRB(
      game.rowClueRect(0).left,
      game.colClueRect(0).top,
      grid.right,
      grid.bottom,
    ).inflate(8);
    final panel = RRect.fromRectAndRadius(
      board,
      Radius.circular(game.cell * 0.3 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);
  }

  /// A faint band along the row and column of the cell last marked or
  /// dragged over, from its clues to the far edge.
  void _drawFocus(Canvas canvas, GlyphGlowGame game) {
    final at = game.strokeTo ?? _lastCell(game);
    if (at == null || game.result.value != null) return;
    final grid = game.gridRect;
    final rowBand = Rect.fromLTRB(
      game.rowClueRect(at.$1).left,
      game.cellRect(at.$1, 0).top,
      grid.right,
      game.cellRect(at.$1, 0).bottom,
    );
    final colBand = Rect.fromLTRB(
      game.cellRect(0, at.$2).left,
      game.colClueRect(at.$2).top,
      game.cellRect(0, at.$2).right,
      grid.bottom,
    );
    final radius = Radius.circular(game.cell * 0.2);
    _fill.color = AppColors.glassStrong;
    canvas.drawRRect(RRect.fromRectAndRadius(rowBand, radius), _fill);
    canvas.drawRRect(RRect.fromRectAndRadius(colBand, radius), _fill);
  }

  (int, int)? _lastCell(GlyphGlowGame game) {
    final index = game.lastMarked;
    if (index == null) return null;
    final cols = game.puzzle.cols;
    return (index ~/ cols, index % cols);
  }

  void _drawWells(Canvas canvas, GlyphGlowGame game) {
    final puzzle = game.puzzle;
    final radius = Radius.circular(game.cell * 0.16);
    for (var row = 0; row < puzzle.rows; row++) {
      for (var col = 0; col < puzzle.cols; col++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(game.cellRect(row, col).deflate(1.5), radius),
          _wellFill,
        );
      }
    }
  }

  /// Lavender lines every [guideEvery] cells inside the grid.
  void _drawGuides(Canvas canvas, GlyphGlowGame game) {
    final puzzle = game.puzzle;
    final grid = game.gridRect;
    _stroke
      ..color = AppColors.accentLavender.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var col = guideEvery; col < puzzle.cols; col += guideEvery) {
      final x = grid.left + col * game.cell;
      canvas.drawLine(Offset(x, grid.top), Offset(x, grid.bottom), _stroke);
    }
    for (var row = guideEvery; row < puzzle.rows; row += guideEvery) {
      final y = grid.top + row * game.cell;
      canvas.drawLine(Offset(grid.left, y), Offset(grid.right, y), _stroke);
    }
  }

  void _drawCells(Canvas canvas, GlyphGlowGame game) {
    final puzzle = game.puzzle;
    final board = game.board;
    for (var row = 0; row < puzzle.rows; row++) {
      for (var col = 0; col < puzzle.cols; col++) {
        final value = board.at(row, col);
        if (value == null) continue;
        final r = game.cellRect(row, col);
        final index = puzzle.index(row, col);
        if (value == glyphBlank) {
          _drawCross(canvas, r);
        } else {
          _drawLit(canvas, game, r, value, _glowOf(game, row, col, index));
        }
        if (board.slipCells.contains(index)) _drawSlip(canvas, r);
      }
    }
  }

  /// Extra glow of a lit cell: the fresh mark flares, and the solved
  /// glyph shimmers in a wave from the top left.
  double _glowOf(GlyphGlowGame game, int row, int col, int index) {
    if (game.result.value != null) {
      return 0.5 + 0.5 * sin(game.clock * 3 - (row + col) * 0.6);
    }
    return index == game.lastMarked ? game.markGlow : 0;
  }

  void _drawLit(
    Canvas canvas,
    GlyphGlowGame game,
    Rect r,
    int ink,
    double flare,
  ) {
    final color = _inkColor(game, ink);
    final tile = RRect.fromRectAndRadius(
      r.deflate(max(2.0, r.width * 0.08)),
      Radius.circular(r.width * 0.18),
    );
    canvas.drawRRect(
      tile.inflate(flare * r.width * 0.1),
      _glow..color = color.withValues(alpha: 0.35 + 0.4 * flare),
    );
    canvas.drawRRect(tile, _fill..color = color);
    // A soft highlight on the top half, like the blocks in Color Flow.
    final shine = Rect.fromLTRB(
      tile.left,
      tile.top,
      tile.right,
      tile.top + tile.height * 0.45,
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        shine,
        topLeft: tile.tlRadius,
        topRight: tile.trRadius,
      ),
      _fill..color = AppColors.text.withValues(alpha: 0.18),
    );
    if (game.puzzle.inks > 1 && game.setup.style.showShapes) {
      drawColorSymbol(
        canvas,
        glyphPaletteIndex(ink),
        r.center,
        r.width * 0.3,
        _fill..color = AppColors.textOnAccent.withValues(alpha: 0.55),
      );
    }
  }

  void _drawCross(Canvas canvas, Rect r) {
    final c = r.center;
    final d = r.width * 0.13;
    _stroke
      ..color = AppColors.textMuted
      ..strokeWidth = max(1.5, r.width * 0.06);
    canvas.drawLine(c.translate(-d, -d), c.translate(d, d), _stroke);
    canvas.drawLine(c.translate(-d, d), c.translate(d, -d), _stroke);
  }

  void _drawSlip(Canvas canvas, Rect r) {
    _stroke
      ..color = AppColors.danger
      ..strokeWidth = max(1.5, r.width * 0.06);
    canvas.drawRRect(
      RRect.fromRectAndRadius(r.deflate(2.5), Radius.circular(r.width * 0.2)),
      _stroke,
    );
  }

  double _clueFont(GlyphGlowGame game) => max(9.0, game.clueSlot * 0.68);

  /// Row clues, right-aligned next to the grid.
  void _drawRowClues(Canvas canvas, GlyphGlowGame game) {
    final slot = game.rowClueSlot;
    for (var row = 0; row < game.puzzle.rows; row++) {
      final clues = game.puzzle.rowClues[row];
      final area = game.rowClueRect(row);
      final done = game.board.rowDone(row);
      for (var k = 0; k < clues.length; k++) {
        final right = area.right - (clues.length - 1 - k) * slot;
        final box = Rect.fromLTRB(right - slot, area.top, right, area.bottom);
        _drawClue(canvas, game, clues[k], box, done);
      }
    }
  }

  /// Column clues, bottom-aligned above the grid.
  void _drawColClues(Canvas canvas, GlyphGlowGame game) {
    final slot = game.clueSlot;
    for (var col = 0; col < game.puzzle.cols; col++) {
      final clues = game.puzzle.colClues[col];
      final area = game.colClueRect(col);
      final done = game.board.colDone(col);
      for (var k = 0; k < clues.length; k++) {
        final bottom = area.bottom - (clues.length - 1 - k) * slot;
        final box = Rect.fromLTRB(area.left, bottom - slot, area.right, bottom);
        _drawClue(canvas, game, clues[k], box, done);
      }
    }
  }

  /// One clue number in [box]. With several inks it sits on a pill of its
  /// ink, with the ink's shape in the corner when shapes are on.
  void _drawClue(
    Canvas canvas,
    GlyphGlowGame game,
    GlyphClue clue,
    Rect box,
    bool done,
  ) {
    final alpha = done ? _doneAlpha : 1.0;
    final font = _clueFont(game);
    if (game.puzzle.inks == 1) {
      final color = AppColors.text.withValues(alpha: alpha);
      _paintCentered(canvas, _text('${clue.length}', font, color), box.center);
      return;
    }
    final color = _inkColor(game, clue.ink);
    final side = game.clueSlot * 0.92;
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(center: box.center, width: side, height: side),
      Radius.circular(side * 0.3),
    );
    canvas.drawRRect(pill, _fill..color = color.withValues(alpha: alpha));
    final ink = AppColors.textOnAccent.withValues(alpha: done ? 0.6 : 1);
    _paintCentered(canvas, _text('${clue.length}', font, ink), box.center);
    if (!game.setup.style.showShapes) return;
    drawColorSymbol(
      canvas,
      glyphPaletteIndex(clue.ink),
      Offset(pill.right - side * 0.16, pill.top + side * 0.16),
      side * 0.2,
      _fill..color = AppColors.textOnAccent.withValues(alpha: 0.6),
    );
  }

  void _paintCentered(Canvas canvas, TextPainter text, Offset center) =>
      text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
}
