/// Sides of a tile as bits of a mask: up, right, down, left.
abstract final class LoopSide {
  static const int up = 1;
  static const int right = 2;
  static const int down = 4;
  static const int left = 8;

  /// Row and column step per side index 0-3 (up, right, down, left).
  static const List<(int, int)> steps = [(-1, 0), (0, 1), (1, 0), (0, -1)];
}

/// [mask] turned a quarter clockwise: up becomes right, and so on.
int loopRotate(int mask, [int turns = 1]) {
  var m = mask & 15;
  for (var i = 0; i < turns % 4; i++) {
    m = ((m << 1) | (m >> 3)) & 15;
  }
  return m;
}

/// Number of line ends on a tile with [mask].
int loopEnds(int mask) =>
    (mask & 1) + (mask >> 1 & 1) + (mask >> 2 & 1) + (mask >> 3 & 1);

/// True for a curve: two ends on sides that meet at a corner.
bool loopIsCurve(int mask) => loopEnds(mask) == 2 && mask != 5 && mask != 10;

/// Fewest quarter turns (0-3) that take [from] to [to], or -1 if none do.
int loopTurnsBetween(int from, int to) {
  for (var k = 0; k < 4; k++) {
    if (loopRotate(from, k) == to) return k;
  }
  return -1;
}

/// One Loop Turn puzzle: a [cols] x [rows] grid of line tiles.
class LoopTurnPuzzle {
  const LoopTurnPuzzle({
    required this.cols,
    required this.rows,
    required this.solution,
    required this.start,
    this.locked = const {},
    this.source = -1,
    this.pairs = const [],
  });

  final int cols;
  final int rows;

  /// Side masks of the generated solution, row by row. Any other closed
  /// layout counts too.
  final List<int> solution;

  /// Side masks the level starts with: [solution] with turned tiles.
  final List<int> start;

  /// Cell indexes of tiles that never turn.
  final Set<int> locked;

  /// Cell index of the power source, or -1 when the level has none. With
  /// a source every tile must also be connected to it.
  final int source;

  /// Tiles that turn together: a tap on either one turns both.
  final List<(int, int)> pairs;

  int get cellCount => cols * rows;

  bool get hasSource => source >= 0;

  /// Index into [pairs] of the pair [index] belongs to, or -1.
  int pairOf(int index) {
    for (var p = 0; p < pairs.length; p++) {
      if (pairs[p].$1 == index || pairs[p].$2 == index) return p;
    }
    return -1;
  }
}

/// Fewest taps from [start] back to [puzzle.solution]: per free tile the
/// turns it needs, per pair the turns that fix both tiles at once.
int loopTurnPar(LoopTurnPuzzle puzzle, [List<int>? start]) {
  final masks = start ?? puzzle.start;
  final inPair = <int>{
    for (final p in puzzle.pairs) ...[p.$1, p.$2],
  };
  var par = 0;
  for (var i = 0; i < masks.length; i++) {
    if (inPair.contains(i) || puzzle.locked.contains(i)) continue;
    par += loopTurnsBetween(masks[i], puzzle.solution[i]);
  }
  for (final (a, b) in puzzle.pairs) {
    for (var k = 0; k < 4; k++) {
      if (loopRotate(masks[a], k) == puzzle.solution[a] &&
          loopRotate(masks[b], k) == puzzle.solution[b]) {
        par += k;
        break;
      }
    }
  }
  return par;
}

/// Stars for a solve in [taps] taps: 3 at par or better, 2 a little over
/// par, else 1.
int loopTurnStars(int taps, int par) {
  if (taps <= par) return 3;
  if (taps <= par + (par ~/ 2 > 2 ? par ~/ 2 : 2)) return 2;
  return 1;
}

/// What a tap on a tile did.
enum LoopTapOutcome {
  /// The tile (and its partner, if paired) turned a quarter.
  turned,

  /// The tile is locked.
  blocked,

  /// Nothing happened: empty or cross tile, outside, or already solved.
  ignored,
}

/// The tiles as the player has turned them, and the rule checks. Free of
/// Flame so it can be tested on its own.
class LoopTurnBoard {
  LoopTurnBoard(this.puzzle, [List<int>? masks])
    : masks = List.of(masks ?? puzzle.start),
      par = loopTurnPar(puzzle) {
    _refresh();
  }

  final LoopTurnPuzzle puzzle;

  /// Current side mask per cell, row by row.
  final List<int> masks;

  /// Fewest taps that solve the level, see [loopTurnPar].
  final int par;

  int taps = 0;

  /// Line ends that do not meet another line end.
  int openEnds = 0;

  /// Per cell: true when a line end of it is open.
  late List<bool> loose;

  /// Per cell: true when its group of joined tiles has no open end.
  late List<bool> closed;

  /// Per cell: true when it is joined to the power source.
  late List<bool> lit;

  int get cols => puzzle.cols;
  int get rows => puzzle.rows;

  /// Tiles with at least one line.
  int get tileCount => masks.where((m) => m != 0).length;

  int get litCount => lit.where((l) => l).length;

  /// True when no line end is open and, with a source, every tile is lit.
  bool get solved =>
      openEnds == 0 && (!puzzle.hasSource || litCount == tileCount);

  /// The neighbour of [index] across side [side] (0-3), or -1 off grid.
  int neighbour(int index, int side) {
    final (dr, dc) = LoopSide.steps[side];
    final r = index ~/ cols + dr, c = index % cols + dc;
    if (r < 0 || c < 0 || r >= rows || c >= cols) return -1;
    return r * cols + c;
  }

  /// True when the line end of [index] on [side] meets a line end.
  bool joined(int index, int side) {
    if (masks[index] & (1 << side) == 0) return false;
    final n = neighbour(index, side);
    return n >= 0 && masks[n] & (1 << ((side + 2) % 4)) != 0;
  }

  /// True when the tile at [index] can turn (alone or with its pair).
  bool canTurn(int index) {
    if (puzzle.locked.contains(index)) return false;
    final m = masks[index];
    if (m == 0) return false;
    final p = puzzle.pairOf(index);
    if (p < 0) return m != 15;
    final (a, b) = puzzle.pairs[p];
    return masks[a] != 15 || masks[b] != 15;
  }

  /// Turns the tile at [row], [col] a quarter clockwise, and its partner.
  LoopTapOutcome tap(int row, int col) {
    if (solved || row < 0 || col < 0 || row >= rows || col >= cols) {
      return LoopTapOutcome.ignored;
    }
    final index = row * cols + col;
    if (masks[index] == 0) return LoopTapOutcome.ignored;
    if (puzzle.locked.contains(index)) return LoopTapOutcome.blocked;
    if (!canTurn(index)) return LoopTapOutcome.ignored;
    for (final i in turnedBy(index)) {
      masks[i] = loopRotate(masks[i]);
    }
    taps++;
    _refresh();
    return LoopTapOutcome.turned;
  }

  /// The tiles and taps as they are, to [restore] later.
  ({List<int> masks, int taps}) snapshot() =>
      (masks: List.of(masks), taps: taps);

  /// Puts a [snapshot] back.
  void restore(({List<int> masks, int taps}) saved) {
    masks.setAll(0, saved.masks);
    taps = saved.taps;
    _refresh();
  }

  /// Turns one wrong tile (and its partner) the way the solution has it.
  /// Returns the tile and its quarter turns, or null when every tile is
  /// right. Tiles with a loose end come first. Each turn counts as a tap.
  ({int index, int turns})? hint() {
    final wrong = [
      for (var i = 0; i < masks.length; i++)
        if (masks[i] != puzzle.solution[i] && canTurn(i)) i,
    ];
    if (wrong.isEmpty) return null;
    final index = wrong.firstWhere((i) => loose[i], orElse: () => wrong.first);
    final cells = turnedBy(index);
    var turns = 1;
    while (turns < 3 &&
        cells.any((i) => loopRotate(masks[i], turns) != puzzle.solution[i])) {
      turns++;
    }
    for (final i in cells) {
      masks[i] = loopRotate(masks[i], turns);
    }
    taps += turns;
    _refresh();
    return (index: index, turns: turns);
  }

  /// The cells a tap on [index] turns: the tile and its partner.
  List<int> turnedBy(int index) {
    final p = puzzle.pairOf(index);
    if (p < 0) return [index];
    return [puzzle.pairs[p].$1, puzzle.pairs[p].$2];
  }

  void _refresh() {
    final n = masks.length;
    loose = List.filled(n, false);
    openEnds = 0;
    for (var i = 0; i < n; i++) {
      for (var s = 0; s < 4; s++) {
        if (masks[i] & (1 << s) != 0 && !joined(i, s)) {
          openEnds++;
          loose[i] = true;
        }
      }
    }
    // Groups of joined tiles; a group is closed without a loose tile.
    closed = List.filled(n, false);
    final seen = List.filled(n, false);
    for (var i = 0; i < n; i++) {
      if (seen[i] || masks[i] == 0) continue;
      final group = _group(i, seen);
      final ok = !group.any((g) => loose[g]);
      for (final g in group) {
        closed[g] = ok;
      }
    }
    lit = List.filled(n, false);
    if (puzzle.hasSource && masks[puzzle.source] != 0) {
      for (final g in _group(puzzle.source, List.filled(n, false))) {
        lit[g] = true;
      }
    }
  }

  /// All tiles joined to [start]; marks them in [seen].
  List<int> _group(int start, List<bool> seen) {
    final group = <int>[start];
    seen[start] = true;
    for (var k = 0; k < group.length; k++) {
      final i = group[k];
      for (var s = 0; s < 4; s++) {
        if (!joined(i, s)) continue;
        final j = neighbour(i, s);
        if (!seen[j]) {
          seen[j] = true;
          group.add(j);
        }
      }
    }
    return group;
  }
}
