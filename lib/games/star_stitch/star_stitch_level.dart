import 'dart:math';

/// First level whose line must end on a marked end star.
const int stitchEndFromLevel = 8;

/// First level with numbered stars to link in order.
const int stitchOrderFromLevel = 15;

/// First level with three numbered stars instead of two.
const int stitchThreeNumbersFromLevel = 22;

/// Smallest and largest grid side.
const int stitchMinSide = 4;
const int stitchMaxSide = 7;

/// Levels per grid size step.
const int _levelsPerStep = 4;

/// Share of the grid that holds stars on level 1, the most it grows to,
/// and how much it grows per level.
const double _firstFill = 0.7;
const double _maxFill = 0.9;
const double _fillPerLevel = 0.01;

/// Walks tried per level; the longest one is kept.
const int _walkTries = 40;

/// Chance that a walk step takes the neighbour with the fewest onward
/// moves (Warnsdorff's rule) instead of a random one.
const double _greedyChance = 0.75;

/// Seed offset, so Star Stitch levels differ from other games' levels.
const int _seedSalt = 7177;

/// One Star Stitch sky: a [cols] x [rows] grid where some cells hold a
/// star. Link every star in one line of side-by-side steps, starting on
/// [start].
///
/// Cells are row-major indexes (`row * cols + col`).
class StitchLevel {
  const StitchLevel({
    required this.cols,
    required this.rows,
    required this.stars,
    required this.start,
    required this.solution,
    this.end,
    this.numbered = const [],
  });

  final int cols;
  final int rows;

  /// Cells that hold a star; the rest is empty sky.
  final Set<int> stars;

  /// Where the line starts.
  final int start;

  /// Where the line must end, or null when any star may be last.
  final int? end;

  /// Numbered stars, in the order they must be linked (star 1 first).
  final List<int> numbered;

  /// One line that links every star: the walk the level was built from.
  /// It proves the level can be won.
  final List<int> solution;

  int get cellCount => cols * rows;

  int rowOf(int cell) => cell ~/ cols;
  int colOf(int cell) => cell % cols;

  /// True when [a] and [b] share a side.
  bool adjacent(int a, int b) {
    final dr = (rowOf(a) - rowOf(b)).abs();
    final dc = (colOf(a) - colOf(b)).abs();
    return dr + dc == 1;
  }

  /// Cells sharing a side with [cell], inside the grid.
  List<int> neighbours(int cell) {
    final r = rowOf(cell), c = colOf(cell);
    return [
      if (r > 0) cell - cols,
      if (c < cols - 1) cell + 1,
      if (r < rows - 1) cell + cols,
      if (c > 0) cell - 1,
    ];
  }

  /// 1-based number of a numbered star, or 0 for any other cell.
  int numberOf(int cell) => numbered.indexOf(cell) + 1;
}

/// Grid size (cols, rows) of [level]: 4x4 at first, one side a step
/// bigger every [_levelsPerStep] levels, up to 7x7. Rows grow first, as
/// phones are tall.
(int, int) stitchSizeForLevel(int level) {
  final step = min((level - 1) ~/ _levelsPerStep, 2 * (stitchMaxSide - 4));
  return (stitchMinSide + step ~/ 2, stitchMinSide + (step + 1) ~/ 2);
}

/// Stars wanted on [level] for a grid of [cells] cells.
int _starTarget(int level, int cells) {
  final fill = min(_maxFill, _firstFill + (level - 1) * _fillPerLevel);
  return max(4, (cells * fill).round());
}

/// Builds [level] from its number, so the same level is always the same
/// sky. The stars are a random walk that never crosses itself, so the
/// walk is a solution by construction.
StitchLevel buildStitchLevel(int level) {
  final (cols, rows) = stitchSizeForLevel(level);
  final rng = Random(level * _seedSalt);
  final grid = StitchLevel(
    cols: cols,
    rows: rows,
    stars: const {},
    start: 0,
    solution: const [],
  );
  var best = <int>[];
  for (var i = 0; i < _walkTries; i++) {
    final walk = _walk(grid, rng);
    if (walk.length > best.length) best = walk;
    if (best.length == grid.cellCount) break;
  }
  final path = best.take(_starTarget(level, grid.cellCount)).toList();
  return StitchLevel(
    cols: cols,
    rows: rows,
    stars: path.toSet(),
    start: path.first,
    end: level >= stitchEndFromLevel ? path.last : null,
    numbered: _numbered(level, path),
    solution: path,
  );
}

/// A self-avoiding walk from a random cell until it is stuck. Mostly
/// greedy toward cells with few free neighbours, which makes long walks.
List<int> _walk(StitchLevel grid, Random rng) {
  final path = [rng.nextInt(grid.cellCount)];
  final used = {path.first};
  while (true) {
    final options = [
      for (final n in grid.neighbours(path.last))
        if (!used.contains(n)) n,
    ];
    if (options.isEmpty) return path;
    int onward(int cell) =>
        grid.neighbours(cell).where((n) => !used.contains(n)).length;
    options.shuffle(rng);
    final next = rng.nextDouble() < _greedyChance
        ? options.reduce((a, b) => onward(b) < onward(a) ? b : a)
        : options.first;
    path.add(next);
    used.add(next);
  }
}

/// The numbered stars of [level]: evenly spaced along [path], never the
/// start or the end.
List<int> _numbered(int level, List<int> path) {
  if (level < stitchOrderFromLevel) return const [];
  final count = level >= stitchThreeNumbersFromLevel ? 3 : 2;
  if (path.length < count + 2) return const [];
  return [
    for (var i = 1; i <= count; i++) path[(path.length - 1) * i ~/ (count + 1)],
  ];
}
