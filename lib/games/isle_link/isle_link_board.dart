/// One numbered island on the grid.
class IsleLinkIsland {
  const IsleLinkIsland(this.row, this.col, this.need);

  final int row;
  final int col;

  /// How many bridges must end on this island.
  final int need;
}

/// A place where bridges can go: two islands in one row or column with
/// nothing but water between them.
class IsleLinkEdge {
  const IsleLinkEdge(this.a, this.b, {required this.horizontal});

  /// Island indexes; [a] is left of or above [b].
  final int a;
  final int b;
  final bool horizontal;

  int other(int island) => island == a ? b : a;
}

/// Most bridges between one pair of islands.
const int isleLinkMaxBridges = 2;

/// One Isle Link puzzle: islands on a [size] x [size] grid, the edges
/// between neighbouring islands and the one solution.
class IsleLinkPuzzle {
  IsleLinkPuzzle({
    required this.size,
    required List<IsleLinkIsland> islands,
    List<int>? solution,
  }) : islands = List.unmodifiable(islands) {
    _buildEdges();
    this.solution = List.unmodifiable(
      solution ?? List<int>.filled(edges.length, 0),
    );
    assert(this.solution.length == edges.length);
  }

  final int size;
  final List<IsleLinkIsland> islands;

  /// Every pair of neighbouring islands, row by row.
  late final List<IsleLinkEdge> edges;

  /// Bridges per edge in the one solution.
  late final List<int> solution;

  /// Per edge: the edges whose bridges would cross it.
  late final List<List<int>> crossings;

  /// Per island: the edges that touch it.
  late final List<List<int>> edgesOf;

  /// Island index per cell, row by row, or -1 for water.
  late final List<int> _islandAt;

  int islandAt(int row, int col) {
    if (row < 0 || col < 0 || row >= size || col >= size) return -1;
    return _islandAt[row * size + col];
  }

  /// The edge from [island] in the direction ([dRow], [dCol]), or -1.
  int edgeFrom(int island, int dRow, int dCol) {
    for (final e in edgesOf[island]) {
      final edge = edges[e];
      final other = islands[edge.other(island)];
      final from = islands[island];
      if ((other.row - from.row).sign == dRow &&
          (other.col - from.col).sign == dCol) {
        return e;
      }
    }
    return -1;
  }

  /// Water cells between the two islands of edge [e].
  Iterable<(int, int)> cellsOf(int e) sync* {
    final edge = edges[e];
    final a = islands[edge.a], b = islands[edge.b];
    if (edge.horizontal) {
      for (var c = a.col + 1; c < b.col; c++) {
        yield (a.row, c);
      }
    } else {
      for (var r = a.row + 1; r < b.row; r++) {
        yield (r, a.col);
      }
    }
  }

  void _buildEdges() {
    _islandAt = List.filled(size * size, -1);
    for (var i = 0; i < islands.length; i++) {
      _islandAt[islands[i].row * size + islands[i].col] = i;
    }
    final found = <IsleLinkEdge>[];
    for (var i = 0; i < islands.length; i++) {
      final from = islands[i];
      for (var c = from.col + 1; c < size; c++) {
        final j = islandAt(from.row, c);
        if (j < 0) continue;
        found.add(IsleLinkEdge(i, j, horizontal: true));
        break;
      }
      for (var r = from.row + 1; r < size; r++) {
        final j = islandAt(r, from.col);
        if (j < 0) continue;
        found.add(IsleLinkEdge(i, j, horizontal: false));
        break;
      }
    }
    edges = List.unmodifiable(found);
    edgesOf = [
      for (var i = 0; i < islands.length; i++)
        [
          for (var e = 0; e < edges.length; e++)
            if (edges[e].a == i || edges[e].b == i) e,
        ],
    ];
    crossings = [
      for (var e = 0; e < edges.length; e++)
        [
          for (var f = 0; f < edges.length; f++)
            if (_cross(edges[e], edges[f])) f,
        ],
    ];
  }

  bool _cross(IsleLinkEdge e, IsleLinkEdge f) {
    if (e.horizontal == f.horizontal) return false;
    final h = e.horizontal ? e : f;
    final v = e.horizontal ? f : e;
    final row = islands[h.a].row;
    final col = islands[v.a].col;
    return col > islands[h.a].col &&
        col < islands[h.b].col &&
        row > islands[v.a].row &&
        row < islands[v.b].row;
  }
}

/// What a cycle on an edge did.
enum IsleLinkOutcome {
  /// One more bridge, no island over its number.
  added,

  /// The bridges of the pair were taken away.
  removed,

  /// A bridge was added but an island now has too many: a mistake.
  over,

  /// The bridge would cross another bridge, so it was not built: a
  /// mistake.
  crossed,

  /// Nothing happened (solved, or no such edge).
  ignored,
}

/// Stars for a solved puzzle: 3 without mistakes, 2 for one or two, 1
/// for more.
int isleLinkStars(int mistakes) {
  if (mistakes <= 0) return 3;
  if (mistakes <= 2) return 2;
  return 1;
}

/// Group id per island when the islands are joined by the edges where
/// [bridges] is above 0: islands with the same id are linked.
List<int> isleLinkGroupIds(IsleLinkPuzzle puzzle, List<int> bridges) {
  final n = puzzle.islands.length;
  final parent = List<int>.generate(n, (i) => i);
  int find(int i) {
    while (parent[i] != i) {
      parent[i] = parent[parent[i]];
      i = parent[i];
    }
    return i;
  }

  for (var e = 0; e < puzzle.edges.length; e++) {
    if (bridges[e] <= 0) continue;
    final a = find(puzzle.edges[e].a), b = find(puzzle.edges[e].b);
    if (a != b) parent[a] = b;
  }
  return [for (var i = 0; i < n; i++) find(i)];
}

/// Number of groups the islands form when joined by the edges where
/// [bridges] is above 0. Shared by the board and the solver.
int isleLinkGroups(IsleLinkPuzzle puzzle, List<int> bridges) =>
    isleLinkGroupIds(puzzle, bridges).toSet().length;

/// The player's bridges on an [IsleLinkPuzzle] and the rule checks. Free
/// of Flame so it can be tested on its own.
class IsleLinkBoard {
  IsleLinkBoard(this.puzzle) : _bridges = List.filled(puzzle.edges.length, 0);

  final IsleLinkPuzzle puzzle;
  final List<int> _bridges;

  /// Bridges built over an island's number plus crossing attempts.
  int mistakes = 0;

  int bridgesOn(int edge) => _bridges[edge];

  /// Sets the bridges of [edge] without rules or mistakes. For tests.
  void setBridges(int edge, int count) => _bridges[edge] = count;

  /// Bridges that end on [island].
  int countAt(int island) {
    var sum = 0;
    for (final e in puzzle.edgesOf[island]) {
      sum += _bridges[e];
    }
    return sum;
  }

  bool isSatisfied(int island) =>
      countAt(island) == puzzle.islands[island].need;

  bool isOver(int island) => countAt(island) > puzzle.islands[island].need;

  int get satisfiedCount {
    var count = 0;
    for (var i = 0; i < puzzle.islands.length; i++) {
      if (isSatisfied(i)) count++;
    }
    return count;
  }

  bool get allSatisfied => satisfiedCount == puzzle.islands.length;

  /// How many separate groups the bridges join the islands into.
  int get groups => isleLinkGroups(puzzle, _bridges);

  /// Group id per island, see [isleLinkGroupIds].
  List<int> get groupIds => isleLinkGroupIds(puzzle, _bridges);

  /// True when every island has its number and all form one group.
  bool get solved => allSatisfied && groups == 1;

  /// True when [edge] would cross a bridge that stands.
  bool isBlocked(int edge) =>
      puzzle.crossings[edge].any((f) => _bridges[f] > 0);

  /// True when [edge] can take one more bridge without a mistake.
  bool canAdd(int edge) {
    final IsleLinkEdge(:a, :b) = puzzle.edges[edge];
    return _bridges[edge] < maxBridges &&
        !isBlocked(edge) &&
        !isSatisfied(a) &&
        !isSatisfied(b) &&
        !isOver(a) &&
        !isOver(b);
  }

  /// The most bridges between two islands.
  static const int maxBridges = 2;

  /// The bridges as they stand, to [restore] later.
  List<int> snapshot() => List.of(_bridges);

  /// Puts a [snapshot] back. Mistakes stay.
  void restore(List<int> bridges) => _bridges.setAll(0, bridges);

  /// Gives one edge the bridges it has in the solution and returns it, or
  /// null when all are right. Edges with too many come first, so nothing
  /// stands in the way of a missing bridge.
  int? hint() {
    int? missing;
    for (var e = 0; e < _bridges.length; e++) {
      final off = _bridges[e] - puzzle.solution[e];
      if (off > 0) {
        _bridges[e] = puzzle.solution[e];
        return e;
      }
      if (off < 0) missing ??= e;
    }
    if (missing != null) _bridges[missing] = puzzle.solution[missing];
    return missing;
  }

  /// Steps the bridges of [edge] 0 -> 1 -> 2 -> 0.
  ///
  /// A first bridge that would cross another one is not built and counts
  /// a mistake. A first bridge on a full island is built, turns the
  /// island red and counts a mistake. When the second bridge would put an
  /// island over its number, the step goes to 0 instead, so clearing a
  /// pair never costs a star.
  IsleLinkOutcome cycle(int edge) {
    if (solved || edge < 0 || edge >= _bridges.length) {
      return IsleLinkOutcome.ignored;
    }
    final current = _bridges[edge];
    final e = puzzle.edges[edge];
    if (current == 0) {
      if (isBlocked(edge)) {
        mistakes++;
        return IsleLinkOutcome.crossed;
      }
      _bridges[edge] = 1;
      if (isOver(e.a) || isOver(e.b)) {
        mistakes++;
        return IsleLinkOutcome.over;
      }
      return IsleLinkOutcome.added;
    }
    final fits =
        countAt(e.a) < puzzle.islands[e.a].need &&
        countAt(e.b) < puzzle.islands[e.b].need;
    if (current == 1 && fits) {
      _bridges[edge] = 2;
      return IsleLinkOutcome.added;
    }
    _bridges[edge] = 0;
    return IsleLinkOutcome.removed;
  }
}
