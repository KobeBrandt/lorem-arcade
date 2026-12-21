/// Directions a beam travels in: 0 up, 1 right, 2 down, 3 left.
const List<int> beamDRow = [-1, 0, 1, 0];
const List<int> beamDCol = [0, 1, 0, -1];

/// Beam colors. White is the plain light of an untinted emitter; 1 to 3
/// are tints, drawn in theme colors.
const int beamWhite = 0;
const int beamColorCount = 3;

/// What a target needs: any light, no light at all, or one tint (1-3).
const int targetAny = 0;
const int targetDark = -1;

/// Where a beam leaving a mirror goes. [slash] is a `/` mirror, else `\`.
int beamReflect(int dir, bool slash) => slash ? dir ^ 1 : 3 - dir;

enum BeamPieceKind { mirror, splitter, filter }

/// A piece on the grid. Mirrors bend the beam by 90 degrees, splitters
/// let it through and bend a copy, filters tint it to [color].
class BeamPiece {
  const BeamPiece(this.kind, {this.slash = true, this.color = beamWhite});

  const BeamPiece.mirror({bool slash = true})
    : this(BeamPieceKind.mirror, slash: slash);

  const BeamPiece.splitter({bool slash = true})
    : this(BeamPieceKind.splitter, slash: slash);

  const BeamPiece.filter(int color) : this(BeamPieceKind.filter, color: color);

  final BeamPieceKind kind;

  /// `/` when true, `\` when false. Filters ignore it.
  final bool slash;

  /// Tint of a filter (1-3), else [beamWhite].
  final int color;

  /// Mirrors and splitters can be flipped; filters have no direction.
  bool get flips => kind != BeamPieceKind.filter;

  BeamPiece flipped() =>
      flips ? BeamPiece(kind, slash: !slash, color: color) : this;

  /// The tray slot this piece belongs to: same kind and tint, `/` side.
  BeamPiece get trayKind =>
      slash ? this : BeamPiece(kind, slash: true, color: color);

  @override
  bool operator ==(Object other) =>
      other is BeamPiece &&
      other.kind == kind &&
      other.slash == slash &&
      other.color == color;

  @override
  int get hashCode => Object.hash(kind, slash, color);

  @override
  String toString() => switch (kind) {
    BeamPieceKind.mirror => slash ? '/' : r'\',
    BeamPieceKind.splitter => slash ? 's/' : r's\',
    BeamPieceKind.filter => 'f$color',
  };
}

/// A light source on a cell, shining in [dir] with [color].
class BeamEmitter {
  const BeamEmitter(this.index, this.dir, this.color);

  final int index;
  final int dir;
  final int color;
}

/// A piece that is on the grid from the start. A [rotatable] one flips
/// on a tap; the others are locked.
class BeamFixed {
  const BeamFixed(this.piece, {this.rotatable = false});

  final BeamPiece piece;
  final bool rotatable;
}

/// One Beam Bend puzzle on a [size] x [size] grid. Cells are row-major
/// indexes.
class BeamPuzzle {
  const BeamPuzzle({
    required this.size,
    required this.walls,
    required this.emitters,
    required this.targets,
    required this.fixed,
    required this.tray,
    required this.solution,
    required this.solutionFixed,
  });

  final int size;
  final Set<int> walls;
  final List<BeamEmitter> emitters;

  /// What each target cell needs, see [targetAny] and [targetDark].
  final Map<int, int> targets;

  /// Pieces on the grid from the start, in their starting orientation.
  final Map<int, BeamFixed> fixed;

  /// The pieces the player can place, each with the `/` side up.
  final List<BeamPiece> tray;

  /// A known solution: where each tray piece goes.
  final Map<int, BeamPiece> solution;

  /// Orientation of each rotatable fixed piece in the known solution.
  final Map<int, bool> solutionFixed;

  int get cellCount => size * size;

  int rowOf(int index) => index ~/ size;
  int colOf(int index) => index % size;

  BeamEmitter? emitterAt(int index) {
    for (final e in emitters) {
      if (e.index == index) return e;
    }
    return null;
  }

  /// True for cells where nothing stands at the start: pieces go there.
  bool isOpen(int index) =>
      index >= 0 &&
      index < cellCount &&
      !walls.contains(index) &&
      !targets.containsKey(index) &&
      !fixed.containsKey(index) &&
      emitterAt(index) == null;

  /// Targets that need light (all but the dark ones).
  int get litGoal => targets.values.where((t) => t != targetDark).length;

  /// The fewest moves the known solution takes: one per placed piece,
  /// one more for each `\` (pieces arrive as `/`), one per rotatable
  /// fixed piece (they start the wrong way round).
  int get par {
    var moves = 0;
    for (final piece in solution.values) {
      moves += piece.flips && !piece.slash ? 2 : 1;
    }
    for (final entry in solutionFixed.entries) {
      if (fixed[entry.key]!.piece.slash != entry.value) moves++;
    }
    return moves;
  }

  /// Tray slots in a fixed order with how many pieces each holds.
  Map<BeamPiece, int> get trayCounts {
    final counts = <BeamPiece, int>{};
    final sorted = [...tray]
      ..sort((a, b) {
        final k = a.kind.index - b.kind.index;
        return k != 0 ? k : a.color - b.color;
      });
    for (final p in sorted) {
      counts[p.trayKind] = (counts[p.trayKind] ?? 0) + 1;
    }
    return counts;
  }
}

/// A straight piece of beam between two points in cell units (the
/// center of cell (row, col) is (col + 0.5, row + 0.5)).
class BeamRun {
  const BeamRun(this.x0, this.y0, this.x1, this.y1, this.color);

  final double x0, y0, x1, y1;
  final int color;
}

/// Where the light goes on a grid.
class BeamTrace {
  BeamTrace(this.runs, this.hits, this.visited, this.hitLog);

  final List<BeamRun> runs;

  /// Colors that reach each target cell.
  final Map<int, Set<int>> hits;

  /// Cells the beams enter (open cells and pieces), in trace order,
  /// without repeats.
  final List<int> visited;

  /// Every hit as (target, color, order): order is how many cells
  /// [visited] held when the beam got there. Every cell on that beam's
  /// way comes before it.
  final List<(int, int, int)> hitLog;

  /// True when [target] gets exactly what it [need]s.
  bool satisfied(int target, int need) {
    final colors = hits[target];
    if (need == targetDark) return colors == null || colors.isEmpty;
    if (colors == null || colors.isEmpty) return false;
    if (need == targetAny) return true;
    return colors.length == 1 && colors.first == need;
  }
}

/// Traces every beam of [puzzle] with [pieceAt] giving the piece on a
/// cell (fixed or placed), or null.
BeamTrace traceBeams(BeamPuzzle puzzle, BeamPiece? Function(int) pieceAt) {
  final n = puzzle.size;
  final runs = <BeamRun>[];
  final hits = <int, Set<int>>{};
  final hitLog = <(int, int, int)>[];
  final visited = <int>[];
  final seenCells = <int>{};
  // (cell, dir, color) leaving a piece, so loops end.
  final started = <int>{};
  final queue = <(int, int, int)>[
    for (final e in puzzle.emitters) (e.index, e.dir, e.color),
  ];
  final blockers = {...puzzle.walls, for (final e in puzzle.emitters) e.index};

  var head = 0;
  while (head < queue.length) {
    final (start, dir, color) = queue[head++];
    final key = (start * 4 + dir) * (beamColorCount + 1) + color;
    if (!started.add(key)) continue;
    var row = start ~/ n, col = start % n;
    final x0 = col + 0.5, y0 = row + 0.5;
    void run(double x1, double y1) => runs.add(BeamRun(x0, y0, x1, y1, color));
    while (true) {
      final nr = row + beamDRow[dir], nc = col + beamDCol[dir];
      if (nr < 0 ||
          nc < 0 ||
          nr >= n ||
          nc >= n ||
          blockers.contains(nr * n + nc)) {
        run(col + 0.5 + beamDCol[dir] * 0.5, row + 0.5 + beamDRow[dir] * 0.5);
        break;
      }
      row = nr;
      col = nc;
      final index = row * n + col;
      final need = puzzle.targets[index];
      if (need != null) {
        run(col + 0.5, row + 0.5);
        (hits[index] ??= {}).add(color);
        hitLog.add((index, color, visited.length));
        break;
      }
      if (seenCells.add(index)) visited.add(index);
      final piece = pieceAt(index);
      if (piece == null) continue;
      run(col + 0.5, row + 0.5);
      switch (piece.kind) {
        case BeamPieceKind.mirror:
          queue.add((index, beamReflect(dir, piece.slash), color));
        case BeamPieceKind.splitter:
          queue.add((index, dir, color));
          queue.add((index, beamReflect(dir, piece.slash), color));
        case BeamPieceKind.filter:
          queue.add((index, dir, piece.color));
      }
      break;
    }
  }
  return BeamTrace(runs, hits, visited, hitLog);
}

/// True when every target of [puzzle] gets what it needs in [trace].
bool beamSolved(BeamPuzzle puzzle, BeamTrace trace) =>
    puzzle.targets.entries.every((t) => trace.satisfied(t.key, t.value));

/// What a move on the board did.
enum BeamMove {
  /// A piece came off the tray onto the grid.
  placed,

  /// A piece turned round.
  flipped,

  /// A piece went from one cell to another.
  moved,

  /// A piece went back to the tray.
  removed,

  /// Nothing happened.
  ignored,
}

/// The player's pieces on a [BeamPuzzle], the move count and the light.
/// Free of Flame so it can be tested on its own.
class BeamBoard {
  BeamBoard(this.puzzle)
    : fixedSlash = {
        for (final e in puzzle.fixed.entries) e.key: e.value.piece.slash,
      };

  final BeamPuzzle puzzle;

  /// Pieces the player put down, by cell.
  final Map<int, BeamPiece> placed = {};

  /// Current orientation of each fixed piece.
  final Map<int, bool> fixedSlash;

  /// Places, flips, moves and removals so far.
  int moves = 0;

  BeamTrace? _trace;

  int get size => puzzle.size;

  /// The piece on [index], fixed or placed, as it stands now.
  BeamPiece? pieceAt(int index) {
    final fixed = puzzle.fixed[index];
    if (fixed != null) {
      final slash = fixedSlash[index]!;
      return slash == fixed.piece.slash ? fixed.piece : fixed.piece.flipped();
    }
    return placed[index];
  }

  BeamTrace get trace => _trace ??= traceBeams(puzzle, pieceAt);

  bool get solved => beamSolved(puzzle, trace);

  /// Targets that need light and get the right light.
  int get litCount => puzzle.targets.entries
      .where((t) => t.value != targetDark && trace.satisfied(t.key, t.value))
      .length;

  /// How many pieces of tray slot [kind] are not on the grid.
  int left(BeamPiece kind) {
    final total = trayCounts[kind.trayKind] ?? 0;
    final used = placed.values.where((p) => p.trayKind == kind.trayKind);
    return total - used.length;
  }

  /// Tray slots and their sizes.
  late final Map<BeamPiece, int> trayCounts = puzzle.trayCounts;

  void _changed() {
    _trace = null;
    moves++;
  }

  /// Puts a [kind] piece from the tray on the open, free cell [index].
  BeamMove place(int index, BeamPiece kind) {
    if (solved || !puzzle.isOpen(index) || placed.containsKey(index)) {
      return BeamMove.ignored;
    }
    if (left(kind) <= 0) return BeamMove.ignored;
    placed[index] = kind.trayKind;
    _changed();
    return BeamMove.placed;
  }

  /// Flips the placed or rotatable piece on [index]. A placed filter has
  /// nothing to flip and goes back to the tray instead.
  BeamMove tapPiece(int index) {
    if (solved) return BeamMove.ignored;
    final fixed = puzzle.fixed[index];
    if (fixed != null) {
      if (!fixed.rotatable) return BeamMove.ignored;
      fixedSlash[index] = !fixedSlash[index]!;
      _changed();
      return BeamMove.flipped;
    }
    final piece = placed[index];
    if (piece == null) return BeamMove.ignored;
    if (!piece.flips) return remove(index);
    placed[index] = piece.flipped();
    _changed();
    return BeamMove.flipped;
  }

  /// Sends the placed piece on [index] back to the tray.
  BeamMove remove(int index) {
    if (solved || placed.remove(index) == null) return BeamMove.ignored;
    _changed();
    return BeamMove.removed;
  }

  /// The pieces and moves as they are, to [restore] later.
  BeamSnapshot snapshot() =>
      (placed: Map.of(placed), fixedSlash: Map.of(fixedSlash), moves: moves);

  /// Puts a [snapshot] back.
  void restore(BeamSnapshot saved) {
    placed
      ..clear()
      ..addAll(saved.placed);
    fixedSlash.addAll(saved.fixedSlash);
    moves = saved.moves;
    _trace = null;
  }

  /// Sets one cell the way the known solution has it, as one move, and
  /// returns the cell. Null when the board matches the solution.
  int? hint() {
    if (solved) return null;
    final index = _turnFixed() ?? _putRight() ?? _takeExtra();
    if (index != null) _changed();
    return index;
  }

  /// Turns a fixed piece that points the wrong way.
  int? _turnFixed() {
    for (final MapEntry(key: index, value: slash)
        in puzzle.solutionFixed.entries) {
      if (fixedSlash[index] == slash) continue;
      fixedSlash[index] = slash;
      return index;
    }
    return null;
  }

  /// Puts a missing piece of the solution down. When the tray has none
  /// left it comes from a wrong cell.
  int? _putRight() {
    bool isWrong(int i) => placed[i] != puzzle.solution[i];
    final missing = puzzle.solution.keys.where(isWrong);
    if (missing.isEmpty) return null;
    // A cell that holds something wrong is corrected first.
    final index = missing.firstWhere(
      placed.containsKey,
      orElse: () => missing.first,
    );
    final piece = puzzle.solution[index]!;
    placed.remove(index);
    if (left(piece) <= 0) {
      placed.remove(
        placed.keys.firstWhere(
          (i) => isWrong(i) && placed[i]!.trayKind == piece.trayKind,
        ),
      );
    }
    placed[index] = piece;
    return index;
  }

  /// Takes away a piece the solution does not have.
  int? _takeExtra() {
    final index = placed.keys
        .where((i) => !puzzle.solution.containsKey(i))
        .firstOrNull;
    placed.remove(index);
    return index;
  }

  /// Moves the placed piece on [from] to the open, free cell [to].
  BeamMove move(int from, int to) {
    if (solved || from == to) return BeamMove.ignored;
    final piece = placed[from];
    if (piece == null || !puzzle.isOpen(to) || placed.containsKey(to)) {
      return BeamMove.ignored;
    }
    placed
      ..remove(from)
      ..[to] = piece;
    _changed();
    return BeamMove.moved;
  }
}

/// Saved pieces and moves of a [BeamBoard].
typedef BeamSnapshot = ({
  Map<int, BeamPiece> placed,
  Map<int, bool> fixedSlash,
  int moves,
});
