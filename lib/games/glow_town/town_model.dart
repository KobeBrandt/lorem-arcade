/// Glow Town rules: a small grid of lots, a tray of buildings and the
/// points each building scores the moment it is placed. Pure Dart, no
/// Flame.
///
/// A building only looks at what is already built around it when it is
/// placed, and its points never change after that. So the order is the
/// puzzle: a Garden placed before the Homes around it scores nothing.
library;

import 'package:collection/collection.dart';

/// Points a Home scores on its own.
const int homeBase = 1;

/// Points a Home gets for each Home next to it.
const int homePerHome = 1;

/// Points a Garden gets for each Home next to it.
const int gardenPerHome = 2;

/// Points a Garden gets for each pond next to it.
const int gardenPerWater = 1;

/// Points a Lamp gets for each building in the eight lots around it.
const int lampPerBuilding = 1;

/// Points a Park gets for each free lot next to it.
const int parkPerFree = 2;

/// Points a Market gets for each different kind of building next to it.
const int marketPerKind = 2;

/// Points a Mill scores on its own.
const int millBase = 1;

/// Points a Mill gets for each pond next to it.
const int millPerWater = 2;

/// Points a Mill loses for each Home next to it.
const int millPerHome = -2;

/// Points a Tower gets for each building in its row and its column.
const int towerPerBuilding = 1;

/// A glow lot multiplies the points of the building placed on it.
const int glowFactor = 2;

/// What a lot of the grid is.
enum TownGround {
  /// An empty lot to build on.
  open,

  /// A rock: nothing can be built here.
  rock,

  /// A pond: nothing can be built here, but Gardens and Mills like it.
  water,

  /// A glowing lot: the building placed here scores double.
  glow,
}

/// The kinds of buildings, in tray order.
enum TownPiece {
  home('Home', '1, plus 1 for each Home next to it.'),
  garden('Garden', '2 for each Home next to it, 1 for each pond.'),
  lamp('Lamp', '1 for each building in the 8 lots around it.'),
  park('Park', '2 for each free lot next to it.'),
  market('Market', '2 for each different kind of building next to it.'),
  mill('Mill', '1, plus 2 for each pond next to it, minus 2 for each Home.'),
  tower('Tower', '1 for each building in its row and its column.');

  const TownPiece(this.title, this.rule);

  final String title;

  /// What it scores when placed, in one short line.
  final String rule;

  /// [rule] for a grid with or without [ponds]: a Garden on a dry grid
  /// leaves the ponds out.
  String ruleOn({required bool ponds}) =>
      this == TownPiece.garden && !ponds ? '2 for each Home next to it.' : rule;
}

/// The grid of one level: its side and the ground of every lot, row by
/// row.
class TownLayout {
  const TownLayout({required this.size, required this.ground});

  final int size;
  final List<TownGround> ground;

  int get cellCount => size * size;

  /// True when the grid has at least one pond.
  bool get hasPonds => ground.contains(TownGround.water);

  /// Lots a building may go on.
  bool isBuildable(int cell) =>
      ground[cell] == TownGround.open || ground[cell] == TownGround.glow;

  /// The up to four lots that share a side with [cell].
  List<int> sideNeighbors(int cell) {
    final row = cell ~/ size, col = cell % size;
    return [
      if (row > 0) cell - size,
      if (col < size - 1) cell + 1,
      if (row < size - 1) cell + size,
      if (col > 0) cell - 1,
    ];
  }

  /// The up to eight lots around [cell], corners too.
  List<int> ringNeighbors(int cell) {
    final row = cell ~/ size, col = cell % size;
    return [
      for (var dr = -1; dr <= 1; dr++)
        for (var dc = -1; dc <= 1; dc++)
          if ((dr != 0 || dc != 0) &&
              row + dr >= 0 &&
              row + dr < size &&
              col + dc >= 0 &&
              col + dc < size)
            (row + dr) * size + col + dc,
    ];
  }

  /// Every other lot in the row and the column of [cell].
  List<int> lineNeighbors(int cell) {
    final row = cell ~/ size, col = cell % size;
    return [
      for (var c = 0; c < size; c++)
        if (c != col) row * size + c,
      for (var r = 0; r < size; r++)
        if (r != row) r * size + col,
    ];
  }
}

/// One placement: which building went where and what it scored.
class TownMove {
  const TownMove(this.piece, this.cell, this.points);

  final TownPiece piece;
  final int cell;
  final int points;

  @override
  String toString() => '${piece.name}@$cell(+$points)';
}

/// A level in play: what stands where, what is left in the tray and the
/// score so far.
class TownState {
  TownState(this.layout, List<int> tray)
    : built = List.filled(layout.cellCount, null),
      left = List.of(tray);

  TownState._copy(TownState other)
    : layout = other.layout,
      built = List.of(other.built),
      left = List.of(other.left),
      score = other.score,
      moves = List.of(other.moves);

  final TownLayout layout;

  /// The building on every lot, or null.
  final List<TownPiece?> built;

  /// How many of each [TownPiece] are left in the tray, by index.
  final List<int> left;

  int score = 0;

  /// Placements so far, oldest first.
  List<TownMove> moves = [];

  TownState clone() => TownState._copy(this);

  /// Buildings still in the tray.
  int get piecesLeft => left.fold(0, (a, b) => a + b);

  /// True once the tray is empty.
  bool get done => piecesLeft == 0;

  /// Kinds that are still in the tray.
  List<TownPiece> get trayKinds => [
    for (final p in TownPiece.values)
      if (left[p.index] > 0) p,
  ];

  /// True when [piece] is in the tray and [cell] is a free building lot.
  bool canPlace(TownPiece piece, int cell) =>
      left[piece.index] > 0 &&
      cell >= 0 &&
      cell < built.length &&
      built[cell] == null &&
      layout.isBuildable(cell);

  /// Free building lots.
  List<int> get freeCells => [
    for (var i = 0; i < built.length; i++)
      if (built[i] == null && layout.isBuildable(i)) i,
  ];

  /// What [piece] would score on [cell] right now.
  int pointsFor(TownPiece piece, int cell) {
    final raw = switch (piece) {
      TownPiece.home => homeBase + homePerHome * _countNext(cell, _isHome),
      TownPiece.garden => _gardenPoints(cell),
      TownPiece.lamp => lampPerBuilding * _countRing(cell),
      TownPiece.park => parkPerFree * _countNext(cell, _isFree),
      TownPiece.market => marketPerKind * _kindsNext(cell),
      TownPiece.mill => _millPoints(cell),
      TownPiece.tower => towerPerBuilding * _countLine(cell),
    };
    return layout.ground[cell] == TownGround.glow ? raw * glowFactor : raw;
  }

  /// Places [piece] on [cell] and returns the points it scored. The move
  /// must be legal, see [canPlace].
  int place(TownPiece piece, int cell) {
    assert(canPlace(piece, cell), 'illegal move ${piece.name}@$cell');
    final points = pointsFor(piece, cell);
    built[cell] = piece;
    left[piece.index]--;
    score += points;
    moves.add(TownMove(piece, cell, points));
    return points;
  }

  bool _isHome(int cell) => built[cell] == TownPiece.home;

  bool _isFree(int cell) => built[cell] == null && layout.isBuildable(cell);

  bool _isWater(int cell) => layout.ground[cell] == TownGround.water;

  int _countNext(int cell, bool Function(int) test) =>
      layout.sideNeighbors(cell).where(test).length;

  int _gardenPoints(int cell) =>
      gardenPerHome * _countNext(cell, _isHome) +
      gardenPerWater * _countNext(cell, _isWater);

  int _millPoints(int cell) =>
      millBase +
      millPerWater * _countNext(cell, _isWater) +
      millPerHome * _countNext(cell, _isHome);

  int _countRing(int cell) =>
      layout.ringNeighbors(cell).where((c) => built[c] != null).length;

  int _countLine(int cell) =>
      layout.lineNeighbors(cell).where((c) => built[c] != null).length;

  int _kindsNext(int cell) => {
    for (final c in layout.sideNeighbors(cell))
      if (built[c] != null) built[c],
  }.length;
}

/// Stars for [score] against the three [goals] (1, 2 and 3 stars, low to
/// high). 0 means the level is lost.
int townStars(int score, List<int> goals) {
  var stars = 0;
  for (final goal in goals) {
    if (score >= goal) stars++;
  }
  return stars;
}

/// Finds a strong way to place the whole tray with a beam search: after
/// every placement only the [width] best towns so far are kept. Returns
/// the finished town with the highest score.
TownState searchTown(TownState start, {int width = 24}) {
  var beam = [start];
  while (!beam.first.done) {
    final next = <String, TownState>{};
    for (final town in beam) {
      for (final piece in town.trayKinds) {
        for (final cell in town.freeCells) {
          final child = town.clone()..place(piece, cell);
          final key = _townKey(child);
          final seen = next[key];
          if (seen == null || seen.score < child.score) next[key] = child;
        }
      }
    }
    if (next.isEmpty) break;
    beam = next.values.toList();
    // Stable, so the web and the phone keep the same towns.
    mergeSort(beam, compare: (a, b) => b.score.compareTo(a.score));
    if (beam.length > width) beam = beam.sublist(0, width);
  }
  return beam.first;
}

String _townKey(TownState town) =>
    town.built.map((p) => p == null ? '.' : p.index.toString()).join();
