import 'dart:math';

import 'rail_lay_board.dart';

/// How a level is built. See [railParamsFor].
class RailParams {
  const RailParams({
    required this.size,
    required this.lines,
    required this.blocked,
    required this.minLength,
    required this.maxLength,
    required this.decoys,
    required this.kinds,
    this.straightOnly = false,
    this.mustTurn = false,
    this.tees = 0,
    this.crosses = 0,
    this.bridges = false,
    this.lakes = false,
  });

  final int size;

  /// Station pairs.
  final int lines;

  /// Rocks and lakes.
  final int blocked;

  /// Tiles between the two stations of one line in the known solution.
  final int minLength;
  final int maxLength;

  /// Extra tiles mixed into the queue that the known solution lays off
  /// the lines.
  final int decoys;

  /// Kinds that decoy and spare tiles are drawn from.
  final List<RailKind> kinds;

  /// Lines run straight (level 1).
  final bool straightOnly;

  /// Every line has a bend (level 2).
  final bool mustTurn;

  /// Line tiles swapped for a tee or a cross where the extra arms point
  /// at nothing.
  final int tees;
  final int crosses;

  /// A later line may pass over an earlier one on a bridge.
  final bool bridges;

  /// Some blocked cells are lakes instead of rocks.
  final bool lakes;
}

/// Spare tiles at the end of every queue. Winning with them all left
/// gives 3 stars, see [railStars].
const int railSpares = 2;

/// Largest grid.
const int railMaxSize = 7;

/// The build of [level] (1-based). One rule at a time: level 1 is one
/// straight line, 2 adds bends, 3 a second line and a rock, 4 a decoy
/// tile (and the skip) and lakes, 5 tees, 8 crosses and 11 bridges. The
/// grid grows from 5x5 to 6x6 at level 7 and 7x7 at level 15; lines,
/// rocks and decoys grow with the level.
RailParams railParamsFor(int level) {
  final l = max(1, level);
  final size = l < 7 ? 5 : (l < 15 ? 6 : railMaxSize);
  final kinds = [
    RailKind.straight,
    if (l >= 2) RailKind.curve,
    if (l >= 5) RailKind.tee,
    if (l >= 8) RailKind.cross,
    if (l >= 11) RailKind.bridge,
  ];
  final lines = l <= 2 ? 1 : (l < 10 ? 2 : (l < 25 ? 3 : 4));
  final int blocked;
  if (l <= 2) {
    blocked = 0;
  } else if (size == 5) {
    blocked = min(3, l - 2);
  } else if (size == 6) {
    blocked = min(5, 2 + (l - 7) ~/ 2);
  } else {
    blocked = min(7, 3 + (l - 15) ~/ 3);
  }
  return RailParams(
    size: size,
    lines: lines,
    blocked: blocked,
    minLength: l == 1 ? 3 : size - 2,
    maxLength: l == 1 ? 3 : size + (lines > 2 ? 0 : 1),
    decoys: l < 4 ? 0 : (l < 10 ? 1 : (l < 20 ? 2 : 3)),
    kinds: kinds,
    straightOnly: l == 1,
    mustTurn: l == 2,
    tees: l < 5 ? 0 : (l < 12 ? 1 : 2),
    crosses: l < 8 ? 0 : 1,
    bridges: l >= 11,
    lakes: l >= 4,
  );
}

/// Builds the level: the same [level] always gives the same puzzle.
///
/// It lays the solution first: stations and a route for each line,
/// a few tiles swapped for tees and crosses, then decoy tiles off the
/// lines. The queue is those tiles shuffled, then [railSpares] spare
/// tiles, and [RailPuzzle.plan] keeps where each one goes.
RailPuzzle generateRailPuzzle(int level) {
  final params = railParamsFor(level);
  final random = Random(max(1, level) * 6007 + 31);
  while (true) {
    final puzzle = _RailBuilder(params, random).build();
    if (puzzle != null) return puzzle;
  }
}

class _RailBuilder {
  _RailBuilder(this.p, this.random)
    : n = p.size,
      terrain = List<int>.filled(p.size * p.size, railOpen),
      pieces = List<RailPiece?>.filled(p.size * p.size, null);

  final RailParams p;
  final Random random;
  final int n;
  final List<int> terrain;
  final List<RailPiece?> pieces;
  final Set<int> _bridgeCells = {};

  // Route search state.
  final List<int> _path = [];
  final List<int> _dirs = [];
  int _budget = 0;
  int _target = 0;
  bool _needBridge = false;

  bool _free(int cell) =>
      cell >= 0 && terrain[cell] == railOpen && pieces[cell] == null;

  RailPuzzle? build() {
    _placeBlocked();
    for (var color = 0; color < p.lines; color++) {
      if (!_addLine(color)) return null;
    }
    if (p.bridges && p.lines > 1 && _bridgeCells.isEmpty) return null;
    _upgrade(RailKind.tee, p.tees);
    _upgrade(RailKind.cross, p.crosses);
    final placements = <(RailKind, RailPlacement)>[
      for (var cell = 0; cell < n * n; cell++)
        if (pieces[cell] != null)
          (pieces[cell]!.kind, RailPlacement(cell, pieces[cell]!.turns)),
    ];
    if (!_solved()) return null;
    for (var i = 0; i < p.decoys; i++) {
      final decoy = _addDecoy();
      if (decoy == null) return null;
      placements.add(decoy);
    }
    placements.shuffle(random);
    final queue = [for (final e in placements) e.$1];
    final plan = <RailPlacement?>[for (final e in placements) e.$2];
    for (var i = 0; i < railSpares; i++) {
      queue.add(p.kinds[random.nextInt(p.kinds.length)]);
      plan.add(null);
    }
    return RailPuzzle(
      size: n,
      terrain: List.unmodifiable(terrain),
      colors: p.lines,
      queue: List.unmodifiable(queue),
      plan: List.unmodifiable(plan),
      spares: railSpares,
    );
  }

  bool _solved() => RailLayout(n, terrain, pieces, p.lines).solved;

  void _placeBlocked() {
    var left = p.blocked;
    var tries = 0;
    while (left > 0 && tries++ < 200) {
      final cell = random.nextInt(n * n);
      if (terrain[cell] != railOpen) continue;
      terrain[cell] = p.lakes && random.nextInt(3) == 0 ? railLake : railRock;
      left--;
    }
  }

  bool _addLine(int color) {
    for (var attempt = 0; attempt < 60; attempt++) {
      final start = random.nextInt(n * n);
      if (!_free(start)) continue;
      _target = p.minLength + random.nextInt(p.maxLength - p.minLength + 1);
      _needBridge =
          p.bridges && color > 0 && _bridgeCells.isEmpty && attempt < 40;
      _path
        ..clear()
        ..add(start);
      _dirs.clear();
      _budget = 600;
      if (_route(start, -1, 0, false)) {
        _commit(color);
        return true;
      }
    }
    return false;
  }

  /// Depth-first search for a route from the station at [_path] first
  /// to a free cell for the second station, with exactly [_target] tiles.
  bool _route(int at, int lastDir, int tiles, bool forced) {
    if (--_budget < 0) return false;
    final dirs = forced || (p.straightOnly && lastDir >= 0)
        ? [lastDir]
        : ([0, 1, 2, 3]..shuffle(random));
    for (final d in dirs) {
      final next = railStep(n, at, d);
      if (next < 0 || _path.contains(next)) continue;
      if (tiles == _target) {
        if (!_free(next)) continue;
        _path.add(next);
        _dirs.add(d);
        if (_routeOk()) return true;
        _path.removeLast();
        _dirs.removeLast();
        continue;
      }
      final bool bridge;
      if (_free(next)) {
        bridge = false;
      } else if (p.bridges && _crossable(next, d)) {
        bridge = true;
      } else {
        continue;
      }
      _path.add(next);
      _dirs.add(d);
      if (_route(next, d, tiles + 1, bridge)) return true;
      _path.removeLast();
      _dirs.removeLast();
    }
    return false;
  }

  /// An earlier line's straight across [direction], not a bridge yet.
  bool _crossable(int cell, int direction) {
    final piece = pieces[cell];
    return piece != null &&
        piece.kind == RailKind.straight &&
        piece.ports & (1 << direction) == 0;
  }

  bool _routeOk() {
    if (p.mustTurn && _dirs.toSet().length < 2) return false;
    if (_needBridge) {
      final hasBridge = _path.any((c) => pieces[c] != null);
      if (!hasBridge) return false;
    }
    return true;
  }

  void _commit(int color) {
    terrain[_path.first] = color;
    terrain[_path.last] = color;
    for (var k = 1; k < _path.length - 1; k++) {
      final cell = _path[k];
      if (pieces[cell] != null) {
        pieces[cell] = const RailPiece(RailKind.bridge);
        _bridgeCells.add(cell);
        continue;
      }
      final mask = (1 << railOpposite(_dirs[k - 1])) | (1 << _dirs[k]);
      pieces[cell] = _pieceFor(mask);
    }
  }

  RailPiece _pieceFor(int mask) {
    for (final kind in const [RailKind.straight, RailKind.curve]) {
      for (var t = 0; t < kind.rotations; t++) {
        if (railRotate(kind.baseSegments.first, t) == mask) {
          return RailPiece(kind, t);
        }
      }
    }
    throw StateError('no tile for ports $mask');
  }

  /// Swaps up to [count] line tiles for [kind], turned so it keeps the
  /// line's ports and its extra arms point off the grid, at a rock or
  /// lake, or at a free cell.
  void _upgrade(RailKind kind, int count) {
    var left = count;
    final cells = [
      for (var cell = 0; cell < n * n; cell++)
        if (pieces[cell] != null && pieces[cell]!.kind != RailKind.bridge) cell,
    ]..shuffle(random);
    for (final cell in cells) {
      if (left == 0) return;
      final need = pieces[cell]!.ports;
      if (pieces[cell]!.kind == RailKind.tee ||
          pieces[cell]!.kind == RailKind.cross) {
        continue;
      }
      for (var t = 0; t < kind.rotations; t++) {
        final mask = railRotate(kind.baseSegments.first, t);
        if (mask & need != need || !_armsSafe(cell, mask & ~need)) continue;
        pieces[cell] = RailPiece(kind, t);
        left--;
        break;
      }
    }
  }

  bool _armsSafe(int cell, int arms) {
    for (var d = 0; d < 4; d++) {
      if (arms & (1 << d) == 0) continue;
      final next = railStep(n, cell, d);
      if (next < 0) continue;
      if (terrain[next] == railRock || terrain[next] == railLake) continue;
      if (!_free(next)) return false;
    }
    return true;
  }

  /// A decoy tile on a free cell, turned so every line stays clean.
  (RailKind, RailPlacement)? _addDecoy() {
    final free = [
      for (var cell = 0; cell < n * n; cell++)
        if (_free(cell)) cell,
    ]..shuffle(random);
    final kind = p.kinds[random.nextInt(p.kinds.length)];
    for (final cell in free) {
      for (var t = 0; t < kind.rotations; t++) {
        pieces[cell] = RailPiece(kind, t);
        if (_solved()) return (kind, RailPlacement(cell, t));
      }
      pieces[cell] = null;
    }
    return null;
  }
}
