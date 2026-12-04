import 'dart:math';

import 'bolt_out_model.dart';
import 'bolt_out_solver.dart';

/// Number of plate tints the painter knows.
const int boltOutTints = 6;

/// How big and how tricky a level is.
class BoltOutParams {
  const BoltOutParams({
    required this.cols,
    required this.rows,
    required this.plates,
    required this.colors,
    required this.mix,
    required this.trayLimit,
    required this.pivots,
    required this.locks,
    required this.glass,
  });

  final int cols;
  final int rows;
  final int plates;

  /// Bolt colors in play (at most 6).
  final int colors;

  /// Chance that the plan sends a bolt to the tray when it may.
  final double mix;

  /// Most bolts the plan puts in the tray at once.
  final int trayLimit;

  /// Pivot plates, locked bolts (with one key bolt) and glass plates.
  final int pivots;
  final int locks;
  final int glass;
}

/// The size of [level] (1-based). Plates grow from 3 to 14 and colors
/// from 2 to 6. New rules come one at a time: the plan needs the tray
/// from level 2, pivot plates join on level 6, locked bolts on level 10
/// and glass plates on level 14.
BoltOutParams boltOutParams(int level) {
  final l = max(1, level);
  final plates = min(3 + (l - 1) ~/ 2, 14);
  final (cols, rows) = plates <= 4
      ? (4, 5)
      : plates <= 6
      ? (5, 6)
      : plates <= 8
      ? (5, 7)
      : (6, 8);
  return BoltOutParams(
    cols: cols,
    rows: rows,
    plates: plates,
    colors: min(2 + (l - 1) ~/ 4, 6),
    mix: l == 1 ? 0 : min(0.2 + 0.02 * l, 0.55),
    trayLimit: l == 1 ? 0 : 2,
    pivots: l < 6 ? 0 : min(1 + (l - 6) ~/ 8, 3),
    locks: l < 10 ? 0 : min(1 + (l - 10) ~/ 8, 3),
    glass: l < 14 ? 0 : min(1 + (l - 14) ~/ 8, 3),
  );
}

/// Builds [level]. The level number seeds the random numbers, so the
/// same level is always the same board.
///
/// It stacks the plates bottom first, each one over some bolts of the
/// plates below. Then it picks a random order to take the bolts out
/// (only bolts no plate covers), and colors the bolts along that order
/// so the toolboxes fill up with at most [BoltOutParams.trayLimit] bolts
/// waiting in the tray. That order is kept as [BoltOutLevel.plan].
BoltOutLevel buildBoltOutLevel(int level) {
  final params = boltOutParams(level);
  final random = Random(max(1, level) * 7349 + 23);
  while (true) {
    final built = _tryBuild(params, random);
    if (built != null) return built;
  }
}

BoltOutLevel? _tryBuild(BoltOutParams p, Random random) {
  final plates = <BoltPlate>[];
  final bolts = <BoltSpec>[];
  var lastTint = -1;
  for (var i = 0; i < p.plates; i++) {
    var tint = random.nextInt(boltOutTints);
    if (tint == lastTint) tint = (tint + 1) % boltOutTints;
    lastTint = tint;
    if (!_addPlate(p, random, plates, bolts, tint)) return null;
  }
  if (!_evenOut(p, random, plates, bolts)) return null;
  _markPlates(p, random, plates, bolts);

  // A plan from the geometry alone: every bolt the same color, so they
  // all go straight into boxes.
  final plain = BoltOutLevel(
    cols: p.cols,
    rows: p.rows,
    plates: plates,
    bolts: bolts,
    boxes: List.filled(bolts.length ~/ boltsPerBox, 0),
    plan: const [],
  );
  final board = BoltOutBoard(plain);
  final plan = <int>[];
  while (!board.won) {
    final free = [
      for (var i = 0; i < bolts.length; i++)
        if (board.canRemove(i)) i,
    ];
    if (free.isEmpty) return null;
    final pick = free[random.nextInt(free.length)];
    board.tap(pick);
    plan.add(pick);
  }

  _addLocks(p, random, bolts, plan);
  final boxes = _boxQueue(p, random, bolts.length ~/ boltsPerBox);
  _colorAlongPlan(p, random, bolts, plan, boxes);

  final result = BoltOutLevel(
    cols: p.cols,
    rows: p.rows,
    plates: List.unmodifiable(plates),
    bolts: List.unmodifiable(bolts),
    boxes: List.unmodifiable(boxes),
    plan: List.unmodifiable(plan),
  );
  final check = playBoltOutPlan(result, plan);
  if (!check.won || check.rack.trayPeak > p.trayLimit) return null;
  return result;
}

int _pointKey(int x, int y) => x * 100 + y;

/// Adds one plate on top with 1 to 3 bolts at free points.
bool _addPlate(
  BoltOutParams p,
  Random random,
  List<BoltPlate> plates,
  List<BoltSpec> bolts,
  int tint,
) {
  final used = {for (final b in bolts) _pointKey(b.x, b.y)};
  for (var t = 0; t < 80; t++) {
    final sx = random.nextInt(min(4, p.cols));
    final sy = random.nextInt(min(5, p.rows));
    if (sx == 0 && sy == 0) continue;
    if ((sx + 1) * (sy + 1) > 12) continue;
    final x0 = random.nextInt(p.cols - sx);
    final y0 = random.nextInt(p.rows - sy);
    final plate = BoltPlate(
      x0: x0,
      y0: y0,
      x1: x0 + sx,
      y1: y0 + sy,
      tint: tint,
    );
    // Lay it over something below most of the time.
    if (plates.isNotEmpty && t < 60) {
      final over = bolts.where((b) => plate.covers(b.x, b.y)).length;
      if (over == 0) continue;
    }
    final corners =
        <(int, int)>{
            (plate.x0, plate.y0),
            (plate.x1, plate.y1),
            (plate.x0, plate.y1),
            (plate.x1, plate.y0),
          }.where((c) => !used.contains(_pointKey(c.$1, c.$2))).toList()
          ..shuffle(random);
    final inner = <(int, int)>[
      for (var x = plate.x0; x <= plate.x1; x++)
        for (var y = plate.y0; y <= plate.y1; y++)
          if (!corners.contains((x, y)) && !used.contains(_pointKey(x, y)))
            (x, y),
    ]..shuffle(random);
    final roll = random.nextDouble();
    final want = roll < 0.2 ? 1 : (roll < 0.75 ? 2 : 3);
    final spots = [...corners, ...inner];
    if (spots.isEmpty) continue;
    final index = plates.length;
    plates.add(plate);
    for (final (x, y) in spots.take(want)) {
      bolts.add(BoltSpec(plate: index, x: x, y: y, color: 0));
    }
    return true;
  }
  return false;
}

/// Adds or drops bolts until the count fills whole boxes.
bool _evenOut(
  BoltOutParams p,
  Random random,
  List<BoltPlate> plates,
  List<BoltSpec> bolts,
) {
  for (var t = 0; t < 40 && bolts.length % boltsPerBox != 0; t++) {
    final i = random.nextInt(plates.length);
    final mine = bolts.where((b) => b.plate == i).toList();
    if (mine.length < 3) {
      final used = {for (final b in bolts) _pointKey(b.x, b.y)};
      final plate = plates[i];
      final free = <(int, int)>[
        for (var x = plate.x0; x <= plate.x1; x++)
          for (var y = plate.y0; y <= plate.y1; y++)
            if (!used.contains(_pointKey(x, y))) (x, y),
      ];
      if (free.isNotEmpty) {
        final (x, y) = free[random.nextInt(free.length)];
        bolts.add(BoltSpec(plate: i, x: x, y: y, color: 0));
      }
    } else if (t > 20) {
      bolts.remove(mine.last);
    }
  }
  if (bolts.length % boltsPerBox != 0) return false;
  bolts.sort((a, b) => a.plate.compareTo(b.plate));
  return true;
}

/// Makes some plates pivot or glass.
void _markPlates(
  BoltOutParams p,
  Random random,
  List<BoltPlate> plates,
  List<BoltSpec> bolts,
) {
  int boltsOf(int i) => bolts.where((b) => b.plate == i).length;
  final order = List.generate(plates.length, (i) => i)..shuffle(random);
  var pivots = p.pivots;
  for (final i in order) {
    if (pivots == 0) break;
    if (boltsOf(i) < 2) continue;
    plates[i] = plates[i].copyWith(pivot: true);
    pivots--;
  }
  var glass = p.glass;
  // Glass shows the bolts under it, so upper plates first.
  for (var i = plates.length - 1; i > 0 && glass > 0; i--) {
    if (plates[i].pivot || random.nextDouble() < 0.3) continue;
    plates[i] = plates[i].copyWith(glass: true);
    glass--;
  }
}

/// Picks a key bolt early in [plan] and locks bolts that come later.
void _addLocks(
  BoltOutParams p,
  Random random,
  List<BoltSpec> bolts,
  List<int> plan,
) {
  if (p.locks == 0 || plan.length < 4) return;
  final k = random.nextInt(max(1, plan.length * 2 ~/ 5));
  bolts[plan[k]] = bolts[plan[k]].copyWith(key: true);
  final later = plan.sublist(k + 1)..shuffle(random);
  for (final id in later.take(p.locks)) {
    bolts[id] = bolts[id].copyWith(locked: true);
  }
}

/// Toolbox colors: every color about as often, no color twice in a row
/// when it can be helped.
List<int> _boxQueue(BoltOutParams p, Random random, int count) {
  final colors = min(p.colors, count);
  final queue = [for (var i = 0; i < count; i++) i % colors]..shuffle(random);
  for (var i = 1; i < queue.length; i++) {
    if (queue[i] != queue[i - 1]) continue;
    for (var j = i + 1; j < queue.length; j++) {
      if (queue[j] != queue[i]) {
        final t = queue[i];
        queue[i] = queue[j];
        queue[j] = t;
        break;
      }
    }
  }
  return queue;
}

/// Colors the bolts in plan order. Each bolt goes into an open box, or
/// now and then waits in the tray for the box that comes next.
void _colorAlongPlan(
  BoltOutParams p,
  Random random,
  List<BoltSpec> bolts,
  List<int> plan,
  List<int> boxes,
) {
  final rack = BoxRack(boxes);
  final events = <BoltEvent>[];
  for (final id in plan) {
    final open = [
      for (final b in rack.open)
        if (b != null) b.color,
    ];
    final next = rack.nextColor;
    final waiting = next == null
        ? 0
        : rack.trayColors.where((c) => c == next).length;
    final canWait =
        next != null &&
        rack.trayCount < p.trayLimit &&
        !rack.takes(next) &&
        waiting < boltsPerBox - 1;
    final color = canWait && random.nextDouble() < p.mix
        ? next
        : open[random.nextInt(open.length)];
    bolts[id] = bolts[id].copyWith(color: color);
    rack.deposit(id, color, events);
  }
}
