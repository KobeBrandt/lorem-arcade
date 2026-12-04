import 'dart:math';

import 'glyph_glow_model.dart';
import 'glyph_glow_solver.dart';

/// First level whose pictures use two inks.
const int glyphTwoInksFrom = 11;

/// First level whose pictures use three inks.
const int glyphThreeInksFrom = 21;

/// First level past the hand-tuned stages: from here the grid stays at
/// its largest and the ink count cycles.
const int glyphEndlessFrom = 31;

/// Grid size, ink count and share of lit cells of one stage of levels.
class GlyphParams {
  const GlyphParams(
    this.fromLevel,
    this.cols,
    this.rows,
    this.inks,
    this.density,
  );

  /// First level of the stage.
  final int fromLevel;
  final int cols;
  final int rows;
  final int inks;

  /// Chance that a cell of the picture is lit. Fewer lit cells give
  /// more and shorter runs, which makes the logic harder.
  final double density;
}

/// The stages up to [glyphEndlessFrom], easiest first.
const List<GlyphParams> _stages = [
  GlyphParams(1, 5, 5, 1, 0.64),
  GlyphParams(4, 6, 6, 1, 0.6),
  GlyphParams(8, 7, 7, 1, 0.58),
  GlyphParams(glyphTwoInksFrom, 7, 7, 2, 0.62),
  GlyphParams(15, 8, 8, 2, 0.58),
  GlyphParams(glyphThreeInksFrom, 8, 8, 3, 0.62),
  GlyphParams(26, 9, 9, 3, 0.58),
];

/// Grid of the endless levels: as wide as fits a phone with its clues.
const int _endlessCols = 9;
const int _endlessRows = 10;
const double _endlessDensity = 0.56;

/// The parameters of [level] (1-based).
GlyphParams glyphParams(int level) {
  final n = max(1, level);
  if (n >= glyphEndlessFrom) {
    return GlyphParams(
      glyphEndlessFrom,
      _endlessCols,
      _endlessRows,
      1 + n % glyphMaxInks,
      _endlessDensity,
    );
  }
  return _stages.lastWhere((s) => s.fromLevel <= n);
}

/// Most runs a line of [length] cells may hold, so the clues stay
/// readable next to the grid on a phone.
int glyphMaxRuns(int length) => (length + 2) ~/ 3 + 1;

/// Builds the picture of [level] (1-based). The level number is the
/// seed, so a level is always the same picture.
///
/// Each picture is a glyph: random lit cells in the left half, mirrored
/// to the right, with inks spread in patches. A picture is kept only
/// when its clues stay short and [solveGlyphByLines] solves it by line
/// logic alone, so every level has one answer that never needs a guess.
GlyphPuzzle buildGlyphPuzzle(int level) {
  final n = max(1, level);
  final params = glyphParams(n);
  final random = Random(n * 6151 + 29);
  while (true) {
    final puzzle = _attempt(random, params);
    if (puzzle != null) return puzzle;
  }
}

GlyphPuzzle? _attempt(Random random, GlyphParams params) {
  final solution = _drawGlyph(random, params);
  if (params.inks > 1 && !_inkPatches(random, params, solution)) return null;
  final puzzle = GlyphPuzzle(
    cols: params.cols,
    rows: params.rows,
    inks: params.inks,
    solution: solution,
  );
  if (!_cluesFit(puzzle)) return null;
  final solved = solveGlyphByLines(
    cols: puzzle.cols,
    rows: puzzle.rows,
    inks: puzzle.inks,
    rowClues: puzzle.rowClues,
    colClues: puzzle.colClues,
  );
  if (solved == null) return null;
  return puzzle;
}

/// A mirrored picture in one ink: 1 for lit, [glyphBlank] for blank.
List<int> _drawGlyph(Random random, GlyphParams params) {
  final cols = params.cols;
  final half = (cols + 1) ~/ 2;
  final cells = List.filled(cols * params.rows, glyphBlank);
  for (var r = 0; r < params.rows; r++) {
    for (var c = 0; c < half; c++) {
      if (random.nextDouble() >= params.density) continue;
      cells[r * cols + c] = 1;
      cells[r * cols + cols - 1 - c] = 1;
    }
  }
  return cells;
}

/// Spreads the inks over the lit cells of [cells] in patches: each lit
/// cell takes the ink of the nearest of a few random seeds, mirrored like
/// the picture. Returns false when an ink is left unused.
bool _inkPatches(Random random, GlyphParams params, List<int> cells) {
  final cols = params.cols;
  final half = (cols + 1) ~/ 2;
  final seeds = [
    for (var k = 0; k < params.inks; k++)
      (random.nextInt(params.rows), random.nextInt(half)),
  ];
  final used = <int>{};
  for (var r = 0; r < params.rows; r++) {
    for (var c = 0; c < half; c++) {
      if (cells[r * cols + c] == glyphBlank) continue;
      final ink = _nearestSeed(seeds, r, c) + 1;
      used.add(ink);
      cells[r * cols + c] = ink;
      cells[r * cols + cols - 1 - c] = ink;
    }
  }
  return used.length == params.inks;
}

int _nearestSeed(List<(int, int)> seeds, int row, int col) {
  var best = 0;
  var bestDistance = 1 << 30;
  for (var k = 0; k < seeds.length; k++) {
    final d = (seeds[k].$1 - row).abs() + (seeds[k].$2 - col).abs();
    if (d < bestDistance) {
      best = k;
      bestDistance = d;
    }
  }
  return best;
}

/// True when no line is empty and no line has more runs than
/// [glyphMaxRuns] allows.
bool _cluesFit(GlyphPuzzle puzzle) {
  bool fits(List<GlyphClue> clues, int length) =>
      clues.isNotEmpty && clues.length <= glyphMaxRuns(length);
  return puzzle.rowClues.every((c) => fits(c, puzzle.cols)) &&
      puzzle.colClues.every((c) => fits(c, puzzle.rows));
}
