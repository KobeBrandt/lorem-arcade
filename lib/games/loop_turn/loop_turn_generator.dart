import 'dart:math';

import 'loop_turn_board.dart';

/// Widest and tallest Loop Turn grid.
const int loopTurnMaxCols = 8;
const int loopTurnMaxRows = 10;

/// The rules a level uses on top of "close every loop".
class LoopTurnRules {
  const LoopTurnRules({
    this.locked = false,
    this.source = false,
    this.pairs = false,
  });

  /// Some tiles are locked and never turn.
  final bool locked;

  /// A power source: every tile must be connected to it.
  final bool source;

  /// Some tiles turn together in pairs.
  final bool pairs;
}

/// Grid size (cols, rows) for [level]: 3x3 on level 1, growing to 8x10
/// from level 26 on.
(int, int) loopTurnSizeForLevel(int level) {
  if (level <= 1) return (3, 3);
  if (level <= 2) return (3, 4);
  if (level <= 3) return (4, 4);
  if (level <= 5) return (4, 5);
  if (level <= 8) return (5, 5);
  if (level <= 12) return (5, 6);
  if (level <= 16) return (6, 7);
  if (level <= 20) return (6, 8);
  if (level <= 25) return (7, 9);
  return (loopTurnMaxCols, loopTurnMaxRows);
}

/// The rules of [level]. Each new rule first comes alone: levels 1-5 only
/// close loops, 6-10 add locked tiles, 11-12 bring the power source, 13-15
/// mix source and locks, 16-17 bring pairs and from 18 on rules mix.
LoopTurnRules loopTurnRulesForLevel(int level) {
  if (level <= 5) return const LoopTurnRules();
  if (level <= 10) return const LoopTurnRules(locked: true);
  if (level <= 12) return const LoopTurnRules(source: true);
  if (level <= 15) return const LoopTurnRules(locked: true, source: true);
  if (level <= 17) return const LoopTurnRules(pairs: true);
  return LoopTurnRules(locked: true, pairs: true, source: level % 4 != 1);
}

/// Most pairs on one level: each pair has its own palette color.
const int loopTurnMaxPairs = 6;

/// Builds the puzzle of [level]. The level number seeds the random
/// numbers, so the same level always gives the same puzzle.
///
/// It lays out a solved board first (a random spanning tree plus a few
/// extra links when there is a source, else random links), then turns
/// the free tiles; paired tiles turn by the same amount, so the solved
/// board always stays reachable.
LoopTurnPuzzle generateLoopTurnPuzzle(int level) {
  final (cols, rows) = loopTurnSizeForLevel(level);
  final rules = loopTurnRulesForLevel(level);
  final random = Random(max(1, level) * 6007 + 31);
  final n = cols * rows;

  final solution = rules.source
      ? _treeMasks(cols, rows, random)
      : _loopMasks(cols, rows, random);

  final source = rules.source ? _pickSource(solution, random) : -1;

  final locked = <int>{};
  if (rules.locked) {
    final count = max(1, n ~/ 9);
    final candidates = [
      for (var i = 0; i < n; i++)
        if (solution[i] != 0 && solution[i] != 15 && i != source) i,
    ]..shuffle(random);
    locked.addAll(candidates.take(count));
  }

  final pairs = <(int, int)>[];
  if (rules.pairs) {
    final count = min(loopTurnMaxPairs, max(2, n ~/ 10));
    final free = [
      for (var i = 0; i < n; i++)
        if (solution[i] != 0 &&
            solution[i] != 15 &&
            i != source &&
            !locked.contains(i))
          i,
    ]..shuffle(random);
    for (var p = 0; p + 1 < free.length && pairs.length < count; p += 2) {
      pairs.add((free[p], free[p + 1]));
    }
  }

  final puzzle = LoopTurnPuzzle(
    cols: cols,
    rows: rows,
    solution: solution,
    start: solution,
    locked: locked,
    source: source,
    pairs: pairs,
  );
  final start = _scramble(puzzle, random);
  return LoopTurnPuzzle(
    cols: cols,
    rows: rows,
    solution: List.unmodifiable(solution),
    start: List.unmodifiable(start),
    locked: Set.unmodifiable(locked),
    source: source,
    pairs: List.unmodifiable(pairs),
  );
}

/// Masks of a closed layout without a source: each link between two
/// cells is on with some chance, and no cell is left empty.
List<int> _loopMasks(int cols, int rows, Random random) {
  final masks = List.filled(cols * rows, 0);
  void link(int a, int side) {
    final (dr, dc) = LoopSide.steps[side];
    final b = (a ~/ cols + dr) * cols + a % cols + dc;
    masks[a] |= 1 << side;
    masks[b] |= 1 << ((side + 2) % 4);
  }

  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      final i = r * cols + c;
      if (c + 1 < cols && random.nextDouble() < 0.5) link(i, 1);
      if (r + 1 < rows && random.nextDouble() < 0.5) link(i, 2);
    }
  }
  for (var i = 0; i < masks.length; i++) {
    if (masks[i] != 0) continue;
    final sides = [
      for (var s = 0; s < 4; s++)
        if (_inside(cols, rows, i, s)) s,
    ];
    link(i, sides[random.nextInt(sides.length)]);
  }
  return masks;
}

/// Masks of a random spanning tree over all cells plus a few extra links,
/// so every tile can reach the source.
List<int> _treeMasks(int cols, int rows, Random random) {
  final n = cols * rows;
  final masks = List.filled(n, 0);
  final inTree = List.filled(n, false);
  final frontier = <(int, int)>[];
  void add(int i) {
    inTree[i] = true;
    for (var s = 0; s < 4; s++) {
      if (_inside(cols, rows, i, s)) frontier.add((i, s));
    }
  }

  add(random.nextInt(n));
  while (frontier.isNotEmpty) {
    final (a, side) = frontier.removeAt(random.nextInt(frontier.length));
    final b = _across(cols, a, side);
    if (inTree[b]) continue;
    masks[a] |= 1 << side;
    masks[b] |= 1 << ((side + 2) % 4);
    add(b);
  }
  // A few extra links close loops and make crosses and T tiles.
  for (var i = 0; i < n; i++) {
    for (final side in [1, 2]) {
      if (!_inside(cols, rows, i, side) || masks[i] & (1 << side) != 0) {
        continue;
      }
      if (random.nextDouble() < 0.12) {
        masks[i] |= 1 << side;
        masks[_across(cols, i, side)] |= 1 << ((side + 2) % 4);
      }
    }
  }
  return masks;
}

bool _inside(int cols, int rows, int i, int side) {
  final (dr, dc) = LoopSide.steps[side];
  final r = i ~/ cols + dr, c = i % cols + dc;
  return r >= 0 && c >= 0 && r < rows && c < cols;
}

int _across(int cols, int i, int side) {
  final (dr, dc) = LoopSide.steps[side];
  return (i ~/ cols + dr) * cols + i % cols + dc;
}

/// The source sits on a tile with many links, near the middle if it can.
int _pickSource(List<int> masks, Random random) {
  var best = 0;
  var bestScore = -1.0;
  for (var i = 0; i < masks.length; i++) {
    final score = loopEnds(masks[i]) + random.nextDouble();
    if (masks[i] != 15 && score > bestScore) {
      best = i;
      bestScore = score;
    }
  }
  return best;
}

/// Turns the free tiles at random until the board is open and the par
/// is high enough to be a puzzle.
List<int> _scramble(LoopTurnPuzzle puzzle, Random random) {
  final solution = puzzle.solution;
  final turnable = [
    for (var i = 0; i < solution.length; i++)
      if (solution[i] != 0 && !puzzle.locked.contains(i)) i,
  ];
  final goal = max(2, turnable.length * 2 ~/ 3);
  var bestStart = List.of(solution);
  var bestPar = -1;
  for (var attempt = 0; attempt < 40; attempt++) {
    final start = List.of(solution);
    for (final i in turnable) {
      if (puzzle.pairOf(i) < 0) {
        start[i] = loopRotate(solution[i], random.nextInt(4));
      }
    }
    for (final (a, b) in puzzle.pairs) {
      final k = 1 + random.nextInt(3);
      start[a] = loopRotate(solution[a], k);
      start[b] = loopRotate(solution[b], k);
    }
    if (LoopTurnBoard(puzzle, start).solved) continue;
    final par = loopTurnPar(puzzle, start);
    if (par > bestPar) {
      bestPar = par;
      bestStart = start;
    }
    if (par >= goal) break;
  }
  return bestStart;
}
