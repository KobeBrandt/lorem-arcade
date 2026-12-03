/// Rules of Ice Push, in pure Dart.
///
/// The grid edge is a wall. The skater and the crates slide over ice until
/// something stops them:
/// - a rock, a crate or the edge stops them in front of it,
/// - a rough tile stops them on it,
/// - an open hole stops the skater in front of it, but a crate falls in
///   and fills it; a filled hole is ice from then on.
///
/// One move is one direction. The skater slides; when it ends up against a
/// crate (and did not stop on rough first) it kicks that crate, which then
/// slides on its own. The skater stays where it stood.
library;

/// One tile of the frozen grid.
enum IceTile { ice, rough, rock, hole }

/// The four ways to move.
enum Slide {
  up(0, -1),
  down(0, 1),
  left(-1, 0),
  right(1, 0);

  const Slide(this.dx, this.dy);

  final int dx;
  final int dy;
}

/// A crate on [cell] with color id [color] (0 when the level has one
/// color).
class IceCrate {
  const IceCrate(this.cell, this.color);

  final int cell;
  final int color;

  /// Packs cell and color into one small number, 1 or more.
  int get code => cell * 4 + color + 1;

  @override
  bool operator ==(Object other) =>
      other is IceCrate && other.cell == cell && other.color == color;

  @override
  int get hashCode => code;

  @override
  String toString() => 'IceCrate($cell, $color)';
}

/// Where everything is after some moves. [crates] are sorted by cell.
/// Bit i of [filled] is set when hole i (see [IceTerrain.holes]) is filled.
class IceState {
  IceState(this.player, List<IceCrate> crates, this.filled)
    : crates = List.unmodifiable(
        [...crates]..sort((a, b) => a.cell.compareTo(b.cell)),
      );

  final int player;
  final List<IceCrate> crates;
  final int filled;

  /// Crates and filled holes as one number, without the skater.
  int get layoutKey {
    var key = filled;
    for (final crate in crates) {
      key = key * 512 + crate.code;
    }
    return key;
  }

  /// The whole state as one number. Uses multiplication only, so it stays
  /// exact on the web up to 2^53 (grids up to 127 cells, 4 crates).
  int get key => layoutKey * 128 + player;

  int crateAt(int cell) {
    for (var i = 0; i < crates.length; i++) {
      if (crates[i].cell == cell) return i;
    }
    return -1;
  }
}

/// What one move did, for the animation.
class IceMove {
  const IceMove({
    required this.slide,
    required this.before,
    required this.after,
    required this.playerFrom,
    required this.playerTo,
    this.crateFrom = -1,
    this.crateTo = -1,
    this.crateColor = 0,
    this.fell = false,
  });

  final Slide slide;
  final IceState before;
  final IceState after;
  final int playerFrom;
  final int playerTo;

  /// Cells of the kicked crate, -1 when no crate moved.
  final int crateFrom;
  final int crateTo;
  final int crateColor;

  /// True when the kicked crate fell into a hole at [crateTo].
  final bool fell;

  bool get kicked => crateFrom >= 0;
}

/// The fixed part of a level: size and tiles.
class IceTerrain {
  IceTerrain({required this.cols, required this.rows, required this.tiles})
    : assert(tiles.length == cols * rows),
      holes = [
        for (var i = 0; i < tiles.length; i++)
          if (tiles[i] == IceTile.hole) i,
      ];

  final int cols;
  final int rows;
  final List<IceTile> tiles;

  /// Cells of the holes, in cell order. Index i is bit i of
  /// [IceState.filled].
  final List<int> holes;

  int get cellCount => cols * rows;

  /// The cell next to [cell] in [slide], or -1 past the edge.
  int step(int cell, Slide slide) {
    final c = cell % cols + slide.dx;
    final r = cell ~/ cols + slide.dy;
    if (c < 0 || r < 0 || c >= cols || r >= rows) return -1;
    return r * cols + c;
  }

  bool isOpenHole(int cell, int filled) {
    if (tiles[cell] != IceTile.hole) return false;
    return (filled >> holes.indexOf(cell)) & 1 == 0;
  }

  /// Plays [slide] from [state]. Null when nothing would move.
  IceMove? move(IceState state, Slide slide) {
    var p = state.player;
    var target = -1;
    while (true) {
      final n = step(p, slide);
      if (n < 0 || tiles[n] == IceTile.rock) break;
      if (isOpenHole(n, state.filled)) break;
      if (state.crateAt(n) >= 0) {
        target = n;
        break;
      }
      p = n;
      if (tiles[p] == IceTile.rough) break;
    }
    if (target < 0) {
      if (p == state.player) return null;
      final after = IceState(p, state.crates, state.filled);
      return IceMove(
        slide: slide,
        before: state,
        after: after,
        playerFrom: state.player,
        playerTo: p,
      );
    }
    final index = state.crateAt(target);
    final color = state.crates[index].color;
    var q = target;
    var fell = false;
    while (true) {
      final n = step(q, slide);
      if (n < 0 || tiles[n] == IceTile.rock || state.crateAt(n) >= 0) break;
      q = n;
      if (isOpenHole(n, state.filled)) {
        fell = true;
        break;
      }
      if (tiles[q] == IceTile.rough) break;
    }
    if (q == target && p == state.player) return null;
    final crates = [...state.crates];
    var filled = state.filled;
    if (fell) {
      crates.removeAt(index);
      filled |= 1 << holes.indexOf(q);
    } else {
      crates[index] = IceCrate(q, color);
    }
    return IceMove(
      slide: slide,
      before: state,
      after: IceState(p, crates, filled),
      playerFrom: state.player,
      playerTo: p,
      crateFrom: q == target ? -1 : target,
      crateTo: q == target ? -1 : q,
      crateColor: color,
      fell: fell,
    );
  }
}

/// One Ice Push level: terrain, start, goals and the fewest moves.
class IcePushPuzzle {
  IcePushPuzzle({
    required this.terrain,
    required this.start,
    required Map<int, int> goals,
    required this.par,
    this.colors = 1,
  }) : goals = Map.unmodifiable(goals);

  final IceTerrain terrain;
  final IceState start;

  /// Goal cell to the color id of the crate it wants.
  final Map<int, int> goals;

  /// Fewest moves that win, found by [solveIcePush].
  final int par;

  /// Number of crate colors in the level.
  final int colors;

  int get cols => terrain.cols;
  int get rows => terrain.rows;

  /// True when every goal holds a crate of its color.
  bool isWon(IceState state) {
    for (final goal in goals.entries) {
      final i = state.crateAt(goal.key);
      if (i < 0 || state.crates[i].color != goal.value) return false;
    }
    return true;
  }

  /// Number of goals that hold a crate of their color.
  int goalsDone(IceState state) {
    var done = 0;
    for (final goal in goals.entries) {
      final i = state.crateAt(goal.key);
      if (i >= 0 && state.crates[i].color == goal.value) done++;
    }
    return done;
  }
}

/// Stars for a level won in [moves] when [par] is the fewest: 3 at par,
/// 2 up to half again as many (rounded up), 1 otherwise.
int icePushStars(int moves, int par) {
  if (moves <= par) return 3;
  if (moves <= (par * 1.5).ceil()) return 2;
  return 1;
}

/// The live board of one level: the state, the move count and the undo
/// stack. Undo takes a move back but does not take it off [moves].
class IcePushBoard {
  IcePushBoard(this.puzzle) : state = puzzle.start;

  final IcePushPuzzle puzzle;
  IceState state;

  /// Moves made, undone ones included.
  int moves = 0;

  final List<IceState> _history = [];

  bool get canUndo => _history.isNotEmpty;
  bool get won => puzzle.isWon(state);

  /// Plays [slide]. Null when nothing moved; that does not count.
  IceMove? play(Slide slide) {
    final move = puzzle.terrain.move(state, slide);
    if (move == null) return null;
    _history.add(state);
    state = move.after;
    moves++;
    return move;
  }

  /// Goes back one move. False when there is nothing to undo.
  bool undo() {
    if (_history.isEmpty) return false;
    state = _history.removeLast();
    return true;
  }
}
