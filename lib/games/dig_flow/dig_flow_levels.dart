import 'dart:math';

import 'dig_flow_model.dart';

/// The rules a level brings in, for its hint line.
enum FlowRule { dig, rock, loose, lava, sponge, twoGoals }

/// Where a goal cup sits: interior columns [x]-2 to [x]+2, from row
/// [top] down to the second to last row.
class FlowCup {
  const FlowCup(this.x, this.top);

  final int x;
  final int top;

  Point<double> get mouth => Point(x + 0.5, top + 0.5);
}

/// One Dig Flow level: the start field, a known dig path that wins it,
/// and the numbers for the stars.
class DigFlowLevel {
  const DigFlowLevel({
    required this.level,
    required this.grid,
    required this.paths,
    required this.cups,
    required this.tankLeft,
    required this.tankRight,
    required this.tankBottom,
    required this.budget,
    required this.par,
    required this.need,
    required this.great,
    required this.newRule,
  });

  final int level;

  /// The field before any digging. Games work on a [FlowGrid.copy].
  final FlowGrid grid;

  /// The known solution: polylines in cell units, dug in order, then the
  /// valve is opened.
  final List<List<Point<double>>> paths;

  final List<FlowCup> cups;

  /// The tank's outer columns and its floor row, for taps.
  final int tankLeft;
  final int tankRight;
  final int tankBottom;

  /// How many cells the player may dig.
  final int budget;

  /// Digging at most this many cells earns a star.
  final int par;

  /// Water each cup needs.
  final List<int> need;

  /// Water in all cups together that earns a star.
  final int great;

  /// The rule this level brings in, or null.
  final FlowRule? newRule;

  int get needTotal => need.fold(0, (a, b) => a + b);
}

/// Stars of a won level: one for winning, one for digging at most [par]
/// cells, one for at least [great] water in the cups.
int digFlowStars({
  required int dug,
  required int par,
  required int collected,
  required int great,
}) => 1 + (dug <= par ? 1 : 0) + (collected >= great ? 1 : 0);

/// Result of playing a path on a grid until the flow settles.
typedef FlowRun = ({FlowGrid grid, int dug});

/// Digs [paths] on a copy of [start], opens the valves and runs the
/// simulation until the flow settles or [maxSteps] pass.
FlowRun runFlowPaths(
  FlowGrid start,
  List<List<Point<double>>> paths, {
  int limit = 1 << 30,
  int maxSteps = 4000,
}) {
  final grid = start.copy();
  var dug = 0;
  for (final path in paths) {
    for (var i = 1; i < path.length; i++) {
      dug += grid.digLine(path[i - 1], path[i], limit: limit - dug).dug;
    }
  }
  // Let loose sand slump before the water comes.
  for (var i = 0; i < 30; i++) {
    grid.step();
  }
  grid.openValves();
  for (var i = 0; i < maxSteps; i++) {
    grid.step();
    if (grid.lavaInGoal) break;
    if (grid.settled || grid.count(Tile.water) == 0) break;
  }
  return (grid: grid, dug: dug);
}

/// Builds level [level]. The same number always gives the same level.
///
/// Level 1 digs straight down, level 2 to the side, level 3 brings rock,
/// 5 loose sand, 8 lava, 11 sponges and 14 two cups. Later levels mix
/// them, add more and give less slack. Every level is checked by
/// running its known path; a layout whose path does not deliver enough
/// water is thrown away and built again.
DigFlowLevel buildDigFlowLevel(int level) {
  final n = max(1, level);
  for (var attempt = 0; ; attempt++) {
    final built = _FlowBuilder(
      n,
      Random(n * 9973 + attempt * 131 + 17),
    ).build();
    if (built != null || attempt > 40) {
      return built ?? _FlowBuilder(1, Random(17)).build()!;
    }
  }
}

class _FlowBuilder {
  _FlowBuilder(this.level, this.rng);

  final int level;
  final Random rng;
  final List<List<Point<double>>> paths = [];
  final List<FlowCup> cups = [];
  int tankLeft = 0;
  int tankRight = 0;

  static const int tankBottom = 8;
  static const int cols = flowCols;
  static const int rows = flowRows;

  FlowRule? get newRule => switch (level) {
    1 => FlowRule.dig,
    3 => FlowRule.rock,
    5 => FlowRule.loose,
    8 => FlowRule.lava,
    11 => FlowRule.sponge,
    14 => FlowRule.twoGoals,
    _ => null,
  };

  bool get twoGoals => level == 14 || (level > 15 && level % 3 == 1);

  /// Intro levels bring only their new rule and the ones before it.
  bool get rocks => level >= 3 && level != 14;
  bool get loose => level >= 5 && level != 8 && level != 11 && level != 14;
  bool get lava => level >= 8 && level != 11 && level != 14 && level != 9;
  bool get sponges => level >= 11 && level != 14 && level != 12;

  int _between(int lo, int hi) => lo + rng.nextInt(hi - lo + 1);

  DigFlowLevel? build() {
    final cupTop = rows - 6;
    final out = FlowGrid(twoGoals ? 2 : 1);
    out.cells.fillRange(0, out.cells.length, Tile.sand);
    final outlets = <int>[];
    if (twoGoals) {
      _tank(out, cols ~/ 2, 8);
      outlets.addAll([cols ~/ 2 - 6, cols ~/ 2 + 6]);
      cups.add(FlowCup(_between(3, 7), cupTop));
      cups.add(FlowCup(_between(cols - 8, cols - 4), cupTop));
    } else {
      final tx = level == 1 ? cols ~/ 2 : _between(6, cols - 7);
      _tank(out, tx, 5);
      outlets.add(_between(tx - 3, tx + 3));
      final int gx;
      if (level == 1) {
        gx = tx + _between(-1, 1);
      } else {
        // Far enough to the side that the straight line is a real choice.
        final far = tx < cols / 2
            ? _between(max(tx + 8, cols - 10), cols - 4)
            : _between(3, min(tx - 8, 9));
        gx = level == 2 ? far : (rng.nextBool() ? far : _between(3, cols - 4));
      }
      cups.add(FlowCup(gx, cupTop));
    }
    for (var g = 0; g < cups.length; g++) {
      _cup(out, cups[g], g);
    }
    for (final ox in outlets) {
      for (var x = ox - 1; x <= ox + 1; x++) {
        out.set(x, tankBottom, Tile.valve);
      }
    }
    for (var g = 0; g < cups.length; g++) {
      final start = Point(outlets[g] + 0.5, tankBottom + 1.6);
      paths.add(_path(start, cups[g].mouth));
    }
    _hazards(out, outlets);

    final run = runFlowPaths(out, paths);
    final grid = run.grid;
    if (grid.lavaInGoal) return null;
    for (final total in grid.goalTotals) {
      if (total < 10) return null;
    }
    final t = min(1.0, (level - 1) / 24);
    final slack = 2.0 - 0.6 * t;
    final needShare = 0.5 + 0.25 * t;
    return DigFlowLevel(
      level: level,
      grid: out,
      paths: paths,
      cups: cups,
      tankLeft: tankLeft,
      tankRight: tankRight,
      tankBottom: tankBottom,
      budget: (run.dug * slack).ceil(),
      par: (run.dug * 1.15).ceil(),
      need: [for (final total in grid.goalTotals) (total * needShare).ceil()],
      great: (grid.collected * 0.9).floor(),
      newRule: newRule,
    );
  }

  /// A tank of water around column [cx] with [half] cells of water on
  /// each side of it, metal walls and a metal floor at [tankBottom].
  void _tank(FlowGrid g, int cx, int half) {
    tankLeft = cx - half - 1;
    tankRight = cx + half + 1;
    for (var y = 0; y <= tankBottom; y++) {
      for (var x = tankLeft; x <= tankRight; x++) {
        final wall = x == tankLeft || x == tankRight || y == tankBottom;
        g.set(x, y, wall ? Tile.metal : (y == 0 ? Tile.empty : Tile.water));
      }
    }
  }

  void _cup(FlowGrid g, FlowCup cup, int index) {
    for (var y = cup.top; y < rows; y++) {
      for (var x = cup.x - 3; x <= cup.x + 3; x++) {
        final wall = x == cup.x - 3 || x == cup.x + 3 || y == rows - 1;
        if (wall) {
          g.set(x, y, Tile.metal);
        } else {
          g.set(x, y, Tile.empty);
          g.goals[y * cols + x] = index;
        }
      }
    }
  }

  /// The known path: from below the valve to the cup mouth, bending
  /// away from the straight line on later levels so hazards fit there.
  List<Point<double>> _path(Point<double> start, Point<double> end) {
    final bends = level <= 2 ? 0 : (level < 10 ? 1 : _between(1, 2));
    final points = [start];
    for (var b = 1; b <= bends; b++) {
      final f = b / (bends + 1);
      final y = start.y + (end.y - start.y) * f + _between(-3, 3);
      final lineX = start.x + (end.x - start.x) * f;
      var off = _between(7, 10) * (rng.nextBool() ? 1 : -1);
      if (lineX + off < 3 || lineX + off > cols - 4) off = -off;
      final x = (lineX + off).clamp(3.0, cols - 4.0);
      points.add(Point(x.roundToDouble() + 0.5, y.roundToDouble() + 0.5));
    }
    points.add(end);
    return points;
  }

  /// Distance from ([x], [y]) to the nearest known path.
  double _pathDistance(double x, double y) {
    var best = double.infinity;
    final p = Point(x, y);
    for (final path in paths) {
      for (var i = 1; i < path.length; i++) {
        best = min(best, _segmentDistance(p, path[i - 1], path[i]));
      }
    }
    return best;
  }

  static double _segmentDistance(
    Point<double> p,
    Point<double> a,
    Point<double> b,
  ) {
    final ab = b - a;
    final len2 = ab.x * ab.x + ab.y * ab.y;
    final t = len2 == 0
        ? 0.0
        : (((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / len2).clamp(0.0, 1.0);
    return p.distanceTo(Point(a.x + ab.x * t, a.y + ab.y * t));
  }

  /// Places blobs of [tile] with radii [rx] by [ry] at [center] when it
  /// stays [clear] cells away from the paths, the tank and the cups.
  bool _blob(
    FlowGrid g,
    Point<double> c,
    double rx,
    double ry,
    int tile,
    double clear,
  ) {
    if (c.y - ry < tankBottom + 3 || c.y + ry > rows - 9) return false;
    if (c.x - rx < 0.5 || c.x + rx > cols - 0.5) return false;
    final cells = <int>[];
    for (var y = (c.y - ry).floor(); y <= (c.y + ry).ceil(); y++) {
      for (var x = (c.x - rx).floor(); x <= (c.x + rx).ceil(); x++) {
        if (!g.inside(x, y)) continue;
        final dx = (x + 0.5 - c.x) / rx;
        final dy = (y + 0.5 - c.y) / ry;
        if (dx * dx + dy * dy > 1) continue;
        if (g.at(x, y) != Tile.sand) return false;
        if (_pathDistance(x + 0.5, y + 0.5) < brushRadius + clear) {
          return false;
        }
        cells.add(y * cols + x);
      }
    }
    if (cells.length < 3) return false;
    for (final i in cells) {
      g.cells[i] = tile;
    }
    return true;
  }

  /// Tries to place one hazard, first on the straight line between a
  /// valve and its cup, then anywhere.
  void _place(
    FlowGrid g,
    List<int> outlets,
    int tile,
    double clear,
    double rMin,
    double rMax,
  ) {
    for (var tries = 0; tries < 60; tries++) {
      final Point<double> c;
      if (tries < 20) {
        final k = rng.nextInt(cups.length);
        final a = Point(outlets[k] + 0.5, tankBottom + 1.0);
        final b = cups[k].mouth;
        final f = 0.25 + rng.nextDouble() * 0.5;
        c = Point(a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f);
      } else {
        c = Point(
          1 + rng.nextDouble() * (cols - 2),
          tankBottom + 4 + rng.nextDouble() * (rows - tankBottom - 14),
        );
      }
      final rx = rMin + rng.nextDouble() * (rMax - rMin);
      final ry = rMin + rng.nextDouble() * (rMax - rMin);
      final shape = tile == Tile.sponge ? 0.0 : 0.4;
      if (_blob(g, c, rx + shape, ry, tile, clear)) return;
    }
  }

  void _hazards(FlowGrid g, List<int> outlets) {
    final more = min(4, level ~/ 8);
    if (lava) {
      for (var i = 0; i < 1 + min(2, (level - 8) ~/ 6); i++) {
        _place(g, outlets, Tile.lava, 2.4, 1.4, 2.2);
      }
    }
    if (sponges) {
      for (var i = 0; i < 1 + min(2, (level - 11) ~/ 7); i++) {
        _place(g, outlets, Tile.sponge, 1.6, 1.4, 2.2);
      }
    }
    if (loose) {
      for (var i = 0; i < 1 + min(2, (level - 5) ~/ 6); i++) {
        _place(g, outlets, Tile.loose, 2.2, 2.0, 3.6);
      }
    }
    if (rocks) {
      for (var i = 0; i < 1 + more; i++) {
        _place(g, outlets, Tile.rock, 0.4, 1.5, 3.2);
      }
    }
    // A few loose stones for looks, away from everything.
    for (var i = 0; i < 2 + rng.nextInt(3); i++) {
      final c = Point(
        1 + rng.nextDouble() * (cols - 2),
        tankBottom + 4 + rng.nextDouble() * (rows - tankBottom - 14),
      );
      _blob(g, c, 0.8 + rng.nextDouble() * 0.6, 0.7, Tile.rock, 1.0);
    }
  }
}
