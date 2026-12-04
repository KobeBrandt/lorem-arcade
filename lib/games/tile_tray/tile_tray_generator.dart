import 'dart:math';

import 'tile_tray_model.dart';

/// First level with side piles.
const int pilesFromLevel = 4;

/// First level that offers the one-use Undo.
const int undoFromLevel = 6;

/// First level with frozen tiles.
const int frozenFromLevel = 8;

/// First level that offers the one-use "send back" tool.
const int sendBackFromLevel = 10;

/// The knobs of one level.
class TileTraySpec {
  const TileTraySpec({
    required this.cols,
    required this.rows,
    required this.layers,
    required this.kinds,
    required this.keep,
    required this.piles,
    required this.pileHeight,
    required this.frozen,
    required this.peak,
  });

  /// Size of the bottom layer in tiles; each layer above is one smaller
  /// and shifted half a tile.
  final int cols;
  final int rows;
  final int layers;

  /// Different symbols in play.
  final int kinds;

  /// Chance that a layer slot holds a tile.
  final double keep;

  /// Side piles under the main pile and tiles in each.
  final int piles;
  final int pileHeight;

  /// Frozen tiles.
  final int frozen;

  /// Most tiles the stored plan ever holds in the tray.
  final int peak;
}

/// What level [level] (1-based) looks like. Rules join one at a time:
/// layers first, then side piles, Undo, frozen tiles and "send back".
TileTraySpec tileTraySpec(int level) {
  final n = max(1, level);
  return TileTraySpec(
    cols: min(3 + n ~/ 5, 6),
    rows: min(3 + n ~/ 5, 7),
    layers: min(2 + n ~/ 5, 5),
    kinds: min(3 + n ~/ 3, tileKindCount),
    keep: n < 4 ? 1.0 : 0.85,
    piles: n < pilesFromLevel ? 0 : (n < pilesFromLevel + 2 ? 1 : 2),
    pileHeight: n < pilesFromLevel ? 0 : min(3 + (n - pilesFromLevel) ~/ 5, 6),
    frozen: n < frozenFromLevel ? 0 : min(1 + (n - frozenFromLevel) ~/ 4, 4),
    peak: n < 4 ? 4 : (n < 12 ? 5 : 6),
  );
}

/// Builds level [level]. The same level is always the same pile.
///
/// The tile spots come first. Then a random order of removing them is
/// drawn in which every tile is free when its turn comes, and the symbols
/// are dealt along that order in triples so the tray never holds more
/// than [TileTraySpec.peak] tiles. That order is kept as the plan, so
/// every level can be cleared without tools.
TileTrayLevel generateTileTray(int level) {
  final spec = tileTraySpec(level);
  final rng = Random(level * 7919 + 101);
  final spots = _spots(spec, rng);
  final order = _removalOrder(spots, rng);
  final kinds = _dealKinds(order.length, spec, rng);
  final kindOf = List.filled(spots.length, 0);
  for (var k = 0; k < order.length; k++) {
    kindOf[order[k]] = kinds[k];
  }
  final thaw = _freeze(order, kinds, spots, spec, rng);

  final width = spec.cols * 2;
  final pilesBottom = spec.piles > 0 ? spec.rows * 2 + 3 : spec.rows * 2;
  final hasShelf = level >= sendBackFromLevel;
  return TileTrayLevel(
    tiles: [
      for (var i = 0; i < spots.length; i++)
        TrayTile(
          kind: kindOf[i],
          x: spots[i].x,
          y: spots[i].y,
          z: spots[i].z,
          pile: spots[i].pile,
          thawAt: thaw[i],
        ),
    ],
    plan: order,
    width: width,
    height: hasShelf ? pilesBottom + 3 : pilesBottom,
    undo: level >= undoFromLevel,
    sendBack: hasShelf,
    shelfY: pilesBottom + 1,
  );
}

class _Spot {
  const _Spot(this.x, this.y, this.z, [this.pile = -1]);

  final int x;
  final int y;
  final int z;
  final int pile;

  bool overlaps(_Spot o) => (x - o.x).abs() < 2 && (y - o.y).abs() < 2;
}

/// Layer slots kept at random (mirrored left to right) plus the side
/// piles, trimmed to a multiple of three.
List<_Spot> _spots(TileTraySpec spec, Random rng) {
  final spots = <_Spot>[];
  for (var z = 0; z < spec.layers; z++) {
    final cols = spec.cols - z;
    final rows = spec.rows - z;
    if (cols < 1 || rows < 1) break;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < (cols + 1) ~/ 2; c++) {
        if (rng.nextDouble() >= spec.keep) continue;
        final mirror = cols - 1 - c;
        spots.add(_Spot(z + c * 2, z + r * 2, z));
        if (mirror != c) spots.add(_Spot(z + mirror * 2, z + r * 2, z));
      }
    }
  }
  final pileY = spec.rows * 2 + 1;
  for (var p = 0; p < spec.piles; p++) {
    final x = p == 0 ? 0 : spec.cols * 2 - 2;
    for (var h = 0; h < spec.pileHeight; h++) {
      spots.add(_Spot(x, pileY, h, p));
    }
  }
  // Trim from the top layer, middle first, to keep the mirror look.
  while (spots.length % 3 != 0) {
    final top = spots.where((s) => s.pile < 0).map((s) => s.z).reduce(max);
    final center = spec.cols - 1;
    var pickIndex = -1;
    for (var i = 0; i < spots.length; i++) {
      final s = spots[i];
      if (s.pile >= 0 || s.z != top) continue;
      if (pickIndex < 0 ||
          (s.x - center).abs() < (spots[pickIndex].x - center).abs()) {
        pickIndex = i;
      }
    }
    spots.removeAt(pickIndex);
  }
  return spots;
}

/// A random order to take all [spots] in which each spot is uncovered
/// when its turn comes.
List<int> _removalOrder(List<_Spot> spots, Random rng) {
  final gone = List.filled(spots.length, false);
  final order = <int>[];
  bool isFree(int i) {
    for (var j = 0; j < spots.length; j++) {
      if (!gone[j] && j != i && spots[j].z > spots[i].z) {
        if (spots[j].overlaps(spots[i])) return false;
      }
    }
    return true;
  }

  while (order.length < spots.length) {
    final free = [
      for (var i = 0; i < spots.length; i++)
        if (!gone[i] && isFree(i)) i,
    ];
    final pick = free[rng.nextInt(free.length)];
    gone[pick] = true;
    order.add(pick);
  }
  return order;
}

/// Symbols for [count] tiles taken in order, dealt as triples. A new
/// triple only starts while the tray stays two under the peak (so a
/// second tile of some triple always fits), and
/// it never shares a symbol with a triple still open.
List<int> _dealKinds(int count, TileTraySpec spec, Random rng) {
  final kinds = <int>[];
  final open = <int, int>{}; // kind -> tiles of it in the tray
  for (var k = 0; k < count; k++) {
    final left = count - k;
    final need = open.values.fold(0, (a, c) => a + (3 - c));
    final inTray = open.values.fold(0, (a, c) => a + c);
    final fresh = [
      for (var kind = 0; kind < spec.kinds; kind++)
        if (!open.containsKey(kind)) kind,
    ];
    final canOpen =
        fresh.isNotEmpty && left - need >= 3 && inTray + 2 <= spec.peak;
    final mustOpen = open.isEmpty;
    int kind;
    if (mustOpen || (canOpen && rng.nextDouble() < 0.55)) {
      kind = fresh[rng.nextInt(fresh.length)];
      open[kind] = 1;
    } else {
      final keys = open.keys.toList();
      kind = keys[rng.nextInt(keys.length)];
      // Third tile clears; the second must still fit under the peak.
      if (open[kind] == 1 && inTray + 1 > spec.peak) {
        kind = keys.firstWhere((c) => open[c] == 2, orElse: () => kind);
      }
      open[kind] = open[kind]! + 1;
      if (open[kind] == 3) open.remove(kind);
    }
    kinds.add(kind);
  }
  return kinds;
}

/// Thaw counts per spot: a few main-pile tiles that the plan only takes
/// after some clears freeze until then.
List<int> _freeze(
  List<int> order,
  List<int> kinds,
  List<_Spot> spots,
  TileTraySpec spec,
  Random rng,
) {
  final thaw = List.filled(spots.length, 0);
  if (spec.frozen == 0) return thaw;
  // Clears done before each plan step.
  final clearsBefore = <int>[];
  final counts = <int, int>{};
  var clears = 0;
  for (final kind in kinds) {
    clearsBefore.add(clears);
    counts[kind] = (counts[kind] ?? 0) + 1;
    if (counts[kind]! % 3 == 0) clears++;
  }
  final candidates = [
    for (var k = 0; k < order.length; k++)
      if (spots[order[k]].pile < 0 && clearsBefore[k] >= 1) k,
  ]..shuffle(rng);
  for (final k in candidates.take(spec.frozen)) {
    thaw[order[k]] = 1 + rng.nextInt(min(clearsBefore[k], 3));
  }
  return thaw;
}
