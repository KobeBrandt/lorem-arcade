import 'dart:math';
import 'dart:typed_data';

/// Width of the Dig Flow field in cells.
const int flowCols = 28;

/// Height of the Dig Flow field in cells.
const int flowRows = 50;

/// Radius of the digging brush in cells.
const double brushRadius = 1.7;

/// Steps without any water or lava progress after which the flow counts
/// as settled.
const int settleSteps = 90;

/// One in this many water cells resting on dry sand soaks into it per
/// step. The sand turns wet and soaks no more.
const int soakChance = 18;

/// What fills one cell of the field.
abstract final class Tile {
  static const int empty = 0;

  /// Packed sand: stays put, can be dug.
  static const int sand = 1;

  /// Loose sand: falls into holes, can be dug.
  static const int loose = 2;

  /// Sand that soaked up water. Packed, can be dug, soaks no more.
  static const int wet = 3;

  /// Rock: can not be dug.
  static const int rock = 4;

  /// Tank and cup walls.
  static const int metal = 5;

  /// The closed valve in the tank floor. Opening it empties the cell.
  static const int valve = 6;
  static const int water = 7;
  static const int lava = 8;

  /// What water and lava turn into when they meet. Can not be dug.
  static const int stone = 9;

  /// Sponge: drinks the water that touches it, can not be dug.
  static const int sponge = 10;

  /// A sponge that is full.
  static const int soaked = 11;

  static bool diggable(int t) => t == sand || t == loose || t == wet;

  static bool hard(int t) =>
      t == rock || t == metal || t == stone || t == sponge || t == soaked;
}

/// What one brush dab did.
typedef DigOutcome = ({int dug, bool hitHard});

/// The cell field of one Dig Flow level and its fixed-step simulation.
///
/// Water falls, slides down slopes and spreads sideways. Loose sand falls
/// and sinks through water. Lava flows like water at a third of the
/// speed. Water next to lava turns both into stone, water next to a
/// sponge is drunk, water resting on dry sand slowly soaks in. Water in
/// a goal cup is counted and taken away; lava in a cup is a loss.
class FlowGrid {
  FlowGrid(this.goalCount)
    : cells = Uint8List(flowCols * flowRows),
      goals = Int8List(flowCols * flowRows)
        ..fillRange(0, flowCols * flowRows, -1),
      goalTotals = List.filled(goalCount, 0),
      _stamp = Int32List(flowCols * flowRows);

  FlowGrid._copy(FlowGrid other)
    : goalCount = other.goalCount,
      cells = Uint8List.fromList(other.cells),
      goals = Int8List.fromList(other.goals),
      goalTotals = List.of(other.goalTotals),
      _stamp = Int32List(flowCols * flowRows),
      tick = other.tick,
      lastProgress = other.lastProgress,
      lavaInGoal = other.lavaInGoal,
      opened = other.opened,
      soakedAway = other.soakedAway;

  static const int cols = flowCols;
  static const int rows = flowRows;

  final int goalCount;
  final Uint8List cells;

  /// Goal index of every cell, -1 outside the cups.
  final Int8List goals;

  /// Water cells each cup took in.
  final List<int> goalTotals;

  final Int32List _stamp;

  int tick = 0;

  /// Last step on which something fell, soaked, reacted or arrived.
  int lastProgress = 0;

  bool lavaInGoal = false;
  bool opened = false;

  /// Water cells lost to sand, sponges and lava.
  int soakedAway = 0;

  FlowGrid copy() => FlowGrid._copy(this);

  int at(int x, int y) => cells[y * cols + x];

  void set(int x, int y, int tile) => cells[y * cols + x] = tile;

  bool inside(int x, int y) => x >= 0 && y >= 0 && x < cols && y < rows;

  int get collected => goalTotals.fold(0, (a, b) => a + b);

  int count(int tile) {
    var n = 0;
    for (final c in cells) {
      if (c == tile) n++;
    }
    return n;
  }

  /// True once nothing has moved down or reacted for [settleSteps].
  bool get settled => tick - lastProgress > settleSteps;

  /// Marks the flow as busy, for example after a dig.
  void touch() => lastProgress = tick;

  /// Opens every valve; the tank water starts to flow.
  void openValves() {
    if (opened) return;
    opened = true;
    for (var i = 0; i < cells.length; i++) {
      if (cells[i] == Tile.valve) cells[i] = Tile.empty;
    }
    touch();
  }

  /// Digs every diggable cell whose center lies within [radius] of the
  /// point ([cx], [cy]) in cell units, at most [limit] cells.
  DigOutcome dig(
    double cx,
    double cy, {
    double radius = brushRadius,
    int limit = 1 << 30,
  }) {
    var dug = 0;
    var hitHard = false;
    final r2 = radius * radius;
    for (var y = (cy - radius).floor(); y <= (cy + radius).floor(); y++) {
      for (var x = (cx - radius).floor(); x <= (cx + radius).floor(); x++) {
        if (!inside(x, y)) continue;
        final dx = x + 0.5 - cx;
        final dy = y + 0.5 - cy;
        if (dx * dx + dy * dy > r2) continue;
        final t = at(x, y);
        if (Tile.hard(t)) hitHard = true;
        if (!Tile.diggable(t) || dug >= limit) continue;
        set(x, y, Tile.empty);
        dug++;
      }
    }
    if (dug > 0) touch();
    return (dug: dug, hitHard: hitHard);
  }

  /// Digs along the line from [a] to [b] with dabs a third of a cell
  /// apart, at most [limit] cells in all.
  DigOutcome digLine(Point<double> a, Point<double> b, {int limit = 1 << 30}) {
    final steps = max(1, (a.distanceTo(b) / 0.33).ceil());
    var dug = 0;
    var hitHard = false;
    for (var s = 0; s <= steps; s++) {
      final t = s / steps;
      final out = dig(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        limit: limit - dug,
      );
      dug += out.dug;
      hitHard = hitHard || out.hitHard;
    }
    return (dug: dug, hitHard: hitHard);
  }

  bool _open(int i) => cells[i] == Tile.empty;

  void _move(int from, int to, {bool down = false}) {
    cells[to] = cells[from];
    cells[from] = Tile.empty;
    _stamp[to] = tick;
    if (down) lastProgress = tick;
  }

  /// One fixed simulation step.
  void step() {
    tick++;
    final lavaTurn = tick % 3 == 0;
    for (var y = rows - 1; y >= 0; y--) {
      final ltr = (tick + y).isEven;
      for (var k = 0; k < cols; k++) {
        final x = ltr ? k : cols - 1 - k;
        final i = y * cols + x;
        if (_stamp[i] == tick) continue;
        final c = cells[i];
        if (c == Tile.water || (c == Tile.lava && lavaTurn)) {
          _flow(x, y, i, ltr ? 1 : -1);
        } else if (c == Tile.loose) {
          _fall(x, y, i, ltr ? 1 : -1);
        }
      }
    }
    _react();
  }

  void _flow(int x, int y, int i, int dir) {
    if (y + 1 < rows) {
      final below = i + cols;
      if (_open(below)) return _move(i, below, down: true);
      for (final d in [dir, -dir]) {
        final nx = x + d;
        if (nx < 0 || nx >= cols) continue;
        if (_open(i + d) && _open(below + d)) {
          return _move(i, below + d, down: true);
        }
      }
    }
    for (final d in [dir, -dir]) {
      final nx = x + d;
      if (nx < 0 || nx >= cols) continue;
      if (_open(i + d)) return _move(i, i + d);
    }
  }

  bool _sinkable(int i) => cells[i] == Tile.empty || cells[i] == Tile.water;

  void _fall(int x, int y, int i, int dir) {
    if (y + 1 >= rows) return;
    final below = i + cols;
    int? to;
    if (_sinkable(below)) {
      to = below;
    } else {
      for (final d in [dir, -dir]) {
        final nx = x + d;
        if (nx < 0 || nx >= cols) continue;
        if (_open(i + d) && _sinkable(below + d)) {
          to = below + d;
          break;
        }
      }
    }
    if (to == null) return;
    final swapped = cells[to];
    cells[to] = Tile.loose;
    cells[i] = swapped;
    _stamp[to] = tick;
    _stamp[i] = tick;
    lastProgress = tick;
  }

  static int _hash(int a, int b) {
    var h = _multiply(a, 73856093) ^ _multiply(b, 19349663);
    h = _multiply(h ^ (h >> 13), 1274126177);
    return (h ^ (h >> 16)) & 0x7fffffff;
  }

  /// The low 32 bits of [a] * [b], for 32-bit factors. In two halves, as
  /// a browser only counts exactly up to 2^53.
  static int _multiply(int a, int b) {
    final high = ((a >> 16) * b) & 0xffff;
    return ((a & 0xffff) * b + high * 0x10000) & 0xffffffff;
  }

  void _react() {
    for (var i = 0; i < cells.length; i++) {
      final c = cells[i];
      if (c == Tile.water) {
        _reactWater(i);
      } else if (goals[i] >= 0) {
        if (c == Tile.lava) lavaInGoal = true;
        // The cup takes sand that slumps into it.
        if (c == Tile.loose) cells[i] = Tile.empty;
      }
    }
  }

  void _reactWater(int i) {
    final x = i % cols;
    final y = i ~/ cols;
    for (final (dx, dy) in const [(0, 1), (0, -1), (1, 0), (-1, 0)]) {
      final nx = x + dx;
      final ny = y + dy;
      if (!inside(nx, ny)) continue;
      final n = ny * cols + nx;
      final t = cells[n];
      if (t == Tile.lava || t == Tile.sponge) {
        cells[i] = Tile.empty;
        cells[n] = t == Tile.lava ? Tile.stone : Tile.soaked;
        soakedAway++;
        lastProgress = tick;
        return;
      }
    }
    final g = goals[i];
    if (g >= 0) {
      cells[i] = Tile.empty;
      goalTotals[g]++;
      lastProgress = tick;
      return;
    }
    if (y + 1 >= rows) return;
    final below = cells[i + cols];
    if ((below == Tile.sand || below == Tile.loose) &&
        _hash(i, tick) % soakChance == 0) {
      cells[i] = Tile.empty;
      cells[i + cols] = Tile.wet;
      soakedAway++;
      lastProgress = tick;
    }
  }
}
