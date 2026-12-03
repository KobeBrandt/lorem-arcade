/// The way a block's arrow points and the way it slides.
enum ArrowDir {
  up(-1, 0),
  right(0, 1),
  down(1, 0),
  left(0, -1);

  const ArrowDir(this.dr, this.dc);

  /// Row and column step of one cell in this direction.
  final int dr;
  final int dc;
}

/// What kind of block it is. Every kind slides the same way once it may.
enum ArrowKind {
  /// Slides when tapped.
  plain,

  /// Iced over: it only slides once [ArrowBlock.value] neighbouring
  /// blocks have left the board.
  frozen,

  /// Unlocks the lock with the same [ArrowBlock.value] when it leaves.
  key,

  /// Only slides once the key with the same [ArrowBlock.value] is gone.
  lock,
}

/// One block as a level starts. The block covers [length] cells in a
/// line from its tail ([row], [col]) towards [dir]; the last of them is
/// the head with the arrow.
class ArrowBlock {
  const ArrowBlock({
    required this.id,
    required this.row,
    required this.col,
    required this.dir,
    this.length = 1,
    this.kind = ArrowKind.plain,
    this.value = 0,
  });

  /// Index in [ArrowOutPuzzle.blocks].
  final int id;
  final int row;
  final int col;
  final ArrowDir dir;
  final int length;
  final ArrowKind kind;

  /// Frozen: neighbours that must leave first. Key and lock: pair number.
  final int value;

  ArrowBlock copyWith({ArrowKind? kind, int? value}) => ArrowBlock(
    id: id,
    row: row,
    col: col,
    dir: dir,
    length: length,
    kind: kind ?? this.kind,
    value: value ?? this.value,
  );
}

/// One Arrow Out level: a [size] x [size] grid, its blocks, its stones
/// and one way to clear it.
class ArrowOutPuzzle {
  const ArrowOutPuzzle({
    required this.size,
    required this.blocks,
    required this.stones,
    required this.solution,
  });

  final int size;
  final List<ArrowBlock> blocks;

  /// Cell indexes (row * size + col) of the cracked stones. A block that
  /// slides into a stone stops in front of it and breaks it.
  final Set<int> stones;

  /// Block ids to tap in this order to clear the board without a
  /// mistake. A block that stops at a stone shows up twice.
  final List<int> solution;
}

/// What a tap did.
enum ArrowMove {
  /// The block slid off the board.
  exit,

  /// The block slid up to a stone, stopped and broke it.
  park,

  /// The way out is blocked by another block: a mistake.
  bump,

  /// The block is still frozen: a mistake.
  frozen,

  /// The block is still locked: a mistake.
  locked,

  /// Nothing happened (no block there, or the level is over).
  ignored,
}

/// The result of one tap. [distance] is how many cells the block moved
/// (park) or could move before it hit [blocker] (bump). [blocker] is the
/// blocking block id, or -1.
typedef ArrowTap = ({ArrowMove move, int block, int distance, int blocker});

const ArrowTap _ignored = (
  move: ArrowMove.ignored,
  block: -1,
  distance: 0,
  blocker: -1,
);

/// Hearts at the start of a level. Every mistake costs one.
const int arrowOutHearts = 3;

/// Stars for a cleared board: one less per mistake.
int arrowOutStars(int mistakes) => (3 - mistakes).clamp(1, 3);

/// The live state of a level: where every block is, what is frozen or
/// locked and how many mistakes were made. Free of Flame for tests.
class ArrowOutBoard {
  ArrowOutBoard(this.puzzle)
    : _occ = List.filled(puzzle.size * puzzle.size, _empty),
      _rows = [for (final b in puzzle.blocks) b.row],
      _cols = [for (final b in puzzle.blocks) b.col],
      _gone = List.filled(puzzle.blocks.length, false),
      _ice = [
        for (final b in puzzle.blocks) b.kind == ArrowKind.frozen ? b.value : 0,
      ] {
    for (final s in puzzle.stones) {
      _occ[s] = _stone;
    }
    for (final b in puzzle.blocks) {
      for (final cell in _cellsOf(b.id)) {
        _occ[cell] = b.id;
      }
    }
  }

  static const int _empty = -1;
  static const int _stone = -2;

  final ArrowOutPuzzle puzzle;

  /// Per cell: a block id, [_empty] or [_stone].
  final List<int> _occ;
  final List<int> _rows;
  final List<int> _cols;
  final List<bool> _gone;

  /// Neighbours each frozen block still waits for.
  final List<int> _ice;

  /// Pair numbers whose key has left.
  final Set<int> _openPairs = {};

  int mistakes = 0;

  int get size => puzzle.size;
  List<ArrowBlock> get blocks => puzzle.blocks;

  int get blocksLeft => _gone.where((g) => !g).length;
  int get heartsLeft => (arrowOutHearts - mistakes).clamp(0, arrowOutHearts);
  bool get cleared => blocksLeft == 0;
  bool get outOfHearts => mistakes >= arrowOutHearts;

  bool isGone(int id) => _gone[id];
  int rowOf(int id) => _rows[id];
  int colOf(int id) => _cols[id];

  /// Neighbours frozen block [id] still waits for; 0 once thawed.
  int iceOf(int id) => _ice[id];

  /// True while lock [id] waits for its key.
  bool isLocked(int id) {
    final b = blocks[id];
    return b.kind == ArrowKind.lock && !_openPairs.contains(b.value);
  }

  bool isStone(int row, int col) => _occ[row * size + col] == _stone;

  /// Cell indexes of the stones still standing.
  Iterable<int> get stones sync* {
    for (var i = 0; i < _occ.length; i++) {
      if (_occ[i] == _stone) yield i;
    }
  }

  /// The block on a cell, or -1.
  int blockAt(int row, int col) {
    if (row < 0 || col < 0 || row >= size || col >= size) return -1;
    final v = _occ[row * size + col];
    return v >= 0 ? v : -1;
  }

  /// Cell indexes block [id] covers where it stands now.
  List<int> _cellsOf(int id) {
    final b = blocks[id];
    return [
      for (var i = 0; i < b.length; i++)
        (_rows[id] + i * b.dir.dr) * size + _cols[id] + i * b.dir.dc,
    ];
  }

  bool _inside(int r, int c) => r >= 0 && c >= 0 && r < size && c < size;

  /// What tapping block [id] would do, without doing it.
  ArrowTap peek(int id) {
    if (id < 0 || id >= blocks.length || _gone[id] || outOfHearts) {
      return _ignored;
    }
    if (_ice[id] > 0) {
      return (move: ArrowMove.frozen, block: id, distance: 0, blocker: -1);
    }
    if (isLocked(id)) {
      return (move: ArrowMove.locked, block: id, distance: 0, blocker: -1);
    }
    final b = blocks[id];
    var r = _rows[id] + (b.length - 1) * b.dir.dr;
    var c = _cols[id] + (b.length - 1) * b.dir.dc;
    var steps = 0;
    while (true) {
      r += b.dir.dr;
      c += b.dir.dc;
      if (!_inside(r, c)) {
        return (move: ArrowMove.exit, block: id, distance: steps, blocker: -1);
      }
      final v = _occ[r * size + c];
      if (v == _stone) {
        return (move: ArrowMove.park, block: id, distance: steps, blocker: -1);
      }
      if (v >= 0) {
        return (move: ArrowMove.bump, block: id, distance: steps, blocker: v);
      }
      steps++;
    }
  }

  /// True when at least one block can still move.
  bool get hasMove {
    for (var id = 0; id < blocks.length; id++) {
      final m = peek(id).move;
      if (m == ArrowMove.exit || m == ArrowMove.park) return true;
    }
    return false;
  }

  /// Taps the block on a cell.
  ArrowTap tapCell(int row, int col) => tap(blockAt(row, col));

  /// Taps block [id]: it slides out, slides up to a stone, or bumps and
  /// counts a mistake.
  ArrowTap tap(int id) {
    if (cleared) return _ignored;
    final result = peek(id);
    switch (result.move) {
      case ArrowMove.ignored:
        break;
      case ArrowMove.bump:
      case ArrowMove.frozen:
      case ArrowMove.locked:
        mistakes++;
      case ArrowMove.park:
        _park(id, result.distance);
      case ArrowMove.exit:
        _exit(id);
    }
    return result;
  }

  void _park(int id, int distance) {
    final b = blocks[id];
    for (final cell in _cellsOf(id)) {
      _occ[cell] = _empty;
    }
    _rows[id] += distance * b.dir.dr;
    _cols[id] += distance * b.dir.dc;
    final cells = _cellsOf(id);
    for (final cell in cells) {
      _occ[cell] = id;
    }
    final head = cells.last;
    _occ[head + b.dir.dr * size + b.dir.dc] = _empty;
  }

  void _exit(int id) {
    final cells = _cellsOf(id);
    for (final cell in cells) {
      _occ[cell] = _empty;
    }
    _gone[id] = true;
    final b = blocks[id];
    if (b.kind == ArrowKind.key) _openPairs.add(b.value);
    for (var f = 0; f < blocks.length; f++) {
      if (_ice[f] > 0 && !_gone[f] && _touches(cells, _cellsOf(f))) {
        _ice[f]--;
      }
    }
  }

  /// True when a cell of [a] shares a side with a cell of [b].
  bool _touches(List<int> a, List<int> b) {
    for (final x in a) {
      for (final y in b) {
        final dr = (x ~/ size - y ~/ size).abs();
        final dc = (x % size - y % size).abs();
        if (dr + dc == 1) return true;
      }
    }
    return false;
  }
}
