import 'dart:math';

import 'ice_push_board.dart';
import 'ice_push_solver.dart';

/// What a level is built from. See [icePushRecipe].
class IceRecipe {
  const IceRecipe({
    required this.cols,
    required this.rows,
    required this.crates,
    required this.rocks,
    required this.rough,
    required this.holes,
    required this.colors,
    required this.minPar,
    required this.maxPar,
  });

  final int cols;
  final int rows;
  final int crates;
  final int rocks;
  final int rough;
  final int holes;
  final int colors;

  /// The fewest moves of the level lie in this range (the generator
  /// lowers [minPar] when a board will not reach it).
  final int minPar;
  final int maxPar;
}

/// First level with rough tiles, with two crates, with holes and with
/// colored crates. Each rule gets a few levels of its own.
const int iceRoughFrom = 4;
const int iceTwoCratesFrom = 7;
const int iceHolesFrom = 10;
const int iceColorsFrom = 13;

/// From here on every third level has three crates.
const int iceThreeCratesFrom = 20;

/// Size, pieces and the target move count of [level]. The fewest moves
/// grow from 2 or 3 at level 1 to 16 and more from level 29.
IceRecipe icePushRecipe(int level) {
  final l = max(1, level);
  final (cols, rows) = l < iceRoughFrom
      ? (5, 6)
      : l < iceHolesFrom
      ? (6, 7)
      : l < iceThreeCratesFrom
      ? (6, 8)
      : (7, 8);
  // The first hole levels keep a single crate to place.
  final crates =
      l < iceTwoCratesFrom || (l >= iceHolesFrom && l < iceColorsFrom)
      ? 1
      : (l >= iceThreeCratesFrom && l % 3 == 0 ? 3 : 2);
  final minPar = min(18, 2 + (l - 1) ~/ 2);
  return IceRecipe(
    cols: cols,
    rows: rows,
    crates: crates,
    rocks: (cols * rows * 0.16).round(),
    rough: l < iceRoughFrom ? 0 : 2 + min(3, l ~/ 8),
    holes: l < iceHolesFrom ? 0 : (l >= 22 && l.isEven ? 2 : 1),
    colors: l >= iceColorsFrom && crates >= 2 ? 2 : 1,
    minPar: minPar,
    maxPar: minPar + 1 + l ~/ 8,
  );
}

/// Builds the level [level]. The same level always gives the same board.
///
/// Each try lays out a random board, explores every state it allows with
/// [exploreIcePush] and keeps the crate layouts that first show up at a
/// move count in the wanted range. The deepest one becomes the goals,
/// so the level is solvable by construction; [solveIcePush] then gives
/// the true fewest moves as par.
IcePushPuzzle generateIcePush(int level) {
  final recipe = icePushRecipe(level);
  final random = Random(level * 7919 + 17);
  var minPar = recipe.minPar;
  for (var attempt = 1; ; attempt++) {
    final puzzle = _tryBoard(recipe, minPar, random);
    if (puzzle != null) return puzzle;
    if (attempt % 25 == 0 && minPar > 1) minPar--;
  }
}

IcePushPuzzle? _tryBoard(IceRecipe recipe, int minPar, Random random) {
  final cells = recipe.cols * recipe.rows;
  final tiles = List.filled(cells, IceTile.ice);
  final order = List.generate(cells, (i) => i)..shuffle(random);
  var next = 0;
  for (var i = 0; i < recipe.rocks; i++) {
    tiles[order[next++]] = IceTile.rock;
  }
  for (var i = 0; i < recipe.rough; i++) {
    tiles[order[next++]] = IceTile.rough;
  }
  for (var i = 0; i < recipe.holes; i++) {
    tiles[order[next++]] = IceTile.hole;
  }
  final player = order[next++];
  // A hole needs a crate to fill it, so hole levels get one extra crate.
  final crateCount = recipe.crates + (recipe.holes > 0 ? 1 : 0);
  final crates = [
    for (var i = 0; i < crateCount; i++)
      IceCrate(order[next++], i % recipe.colors),
  ];
  final terrain = IceTerrain(
    cols: recipe.cols,
    rows: recipe.rows,
    tiles: tiles,
  );
  final start = IceState(player, crates, 0);
  final nodes = exploreIcePush(
    terrain,
    start,
    maxDepth: recipe.maxPar,
    maxStates: 40000,
  );

  final startCells = {for (final c in crates) c.cell};
  final firstDepth = <int, int>{};
  final layouts = <int, IceState>{};
  for (final node in nodes) {
    final key = node.state.layoutKey;
    if (firstDepth.containsKey(key)) continue;
    firstDepth[key] = node.depth;
    layouts[key] = node.state;
  }
  var best = -1;
  final picks = <IceState>[];
  for (final entry in firstDepth.entries) {
    final depth = entry.value;
    if (depth < minPar || depth < best) continue;
    final layout = layouts[entry.key]!;
    if (layout.crates.length != recipe.crates) continue;
    if (recipe.holes > 0 && layout.filled == 0) continue;
    if (layout.crates.any((c) => startCells.contains(c.cell))) continue;
    if (depth > best) {
      best = depth;
      picks.clear();
    }
    picks.add(layout);
  }
  if (picks.isEmpty) return null;
  final goalLayout = picks[random.nextInt(picks.length)];
  final goals = {for (final c in goalLayout.crates) c.cell: c.color};
  final draft = IcePushPuzzle(
    terrain: terrain,
    start: start,
    goals: goals,
    par: best,
    colors: recipe.colors,
  );
  final solution = solveIcePush(draft);
  if (solution == null || solution.length < minPar) return null;
  return IcePushPuzzle(
    terrain: terrain,
    start: start,
    goals: goals,
    par: solution.length,
    colors: recipe.colors,
  );
}
