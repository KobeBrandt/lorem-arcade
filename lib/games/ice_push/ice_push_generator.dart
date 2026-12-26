import 'dart:math';

import '../../arcade/level_cache.dart';
import '../../arcade/remix.dart';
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

/// First remix level: from here every [remixEvery]th level gets a lock
/// borrowed from Bolt Out, see [IceLock]. It needs two crates to place,
/// so the first remix comes once the hole and color rules are in.
const int iceRemixFrom = 20;

/// True when [level] is a remix level, see [iceRemixFrom].
bool isIceRemix(int level) => isRemixLevel(level, from: iceRemixFrom);

/// Most states the solver may visit for each lock it tries on a remix
/// level.
const int _remixSolveStates = 60000;

/// Boards a remix level tries before it settles for a lock that adds
/// moves.
const int _remixBoardTries = 20;

/// Range of par from level [_steadyFrom] on, so a hard level never comes
/// right next to an easy one. Earlier levels keep the board they had.
const int _highestPar = 30;
const int _lowestLatePar = 16;
const int _steadyFrom = 100;

int _lowestPar(int level) => level < _steadyFrom ? 1 : _lowestLatePar;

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
    maxPar: min(_highestPar, minPar + 1 + l ~/ 8),
  );
}

/// Builds the level [level]. The same level always gives the same board.
///
/// Each try lays out a random board, explores every state it allows with
/// [exploreIcePush] and keeps the crate layouts that first show up at a
/// move count in the wanted range. The deepest one becomes the goals,
/// so the level is solvable by construction; [solveIcePush] then gives
/// the true fewest moves as par.
///
/// A remix level ([isIceRemix]) is the plain board of the same level
/// with a lock added, see [remixIcePush], as long as that keeps par at
/// most the plain par. When no lock does, it takes the next board of the
/// same recipe that fits one, so a remix is never harder than the plain
/// level it stands in for. Only if [_remixBoardTries] boards all fail does
/// the plain board keep its easiest lock (the tests check this never
/// happens up to level 150).
IcePushPuzzle generateIcePush(int level) {
  final lowest = _lowestPar(level);
  final boards = _boards(level).iterator..moveNext();
  final plain = boards.current;
  if (!isIceRemix(level)) return plain;
  var board = plain;
  for (var tries = 0; tries < _remixBoardTries; tries++) {
    final remix = remixIcePush(board, minPar: lowest, maxPar: plain.par);
    if (remix != null) return remix;
    boards.moveNext();
    board = boards.current;
  }
  return remixIcePush(plain, minPar: lowest) ?? plain;
}

/// The board of [level] without its remix lock: what [generateIcePush]
/// gives for a level that is not a remix.
IcePushPuzzle generatePlainIcePush(int level) => _boards(level).first;

/// The boards of [level]'s recipe in the order its seed makes them; the
/// first is the level.
Iterable<IcePushPuzzle> _boards(int level) sync* {
  final recipe = icePushRecipe(level);
  final random = Random(level * 7919 + 17);
  final lowest = _lowestPar(level);
  var minPar = recipe.minPar;
  for (var attempt = 1; ; attempt++) {
    final puzzle = _tryBoard(recipe, minPar, random);
    if (puzzle != null && puzzle.par >= lowest) yield puzzle;
    if (attempt % 25 == 0 && minPar > lowest) minPar--;
  }
}

/// [plain] with a lock borrowed from Bolt Out: one goal becomes the key
/// ring and one crate is locked until a crate sits on it. The crates,
/// rings and tiles stay where they are.
///
/// Tries every free ring with every crate. A lock counts only when the
/// locked crate has to move to win (so the key ring must come first) and
/// the fewest moves stay from [minPar] to [maxPar]. Keeps the lock with the fewest
/// moves (ties: the first); par is that fewest. Null when no lock fits.
IcePushPuzzle? remixIcePush(
  IcePushPuzzle plain, {
  int minPar = 1,
  int? maxPar,
}) {
  IcePushPuzzle? best;
  for (final ring in plain.goals.entries) {
    // A ring a crate starts on would look filled while the lock is shut.
    if (plain.start.crateAt(ring.key) >= 0) continue;
    for (final crate in plain.start.crates) {
      final lock = IceLock(
        ring: ring.key,
        ringColor: ring.value,
        crates: {crate.cell},
      );
      final par = _lockedPar(plain, lock);
      if (par == null || par < minPar) continue;
      if (maxPar != null && par > maxPar) continue;
      if (best != null && par >= best.par) continue;
      best = _withLock(plain, lock, par: par);
    }
  }
  return best;
}

/// Fewest moves that win [plain] with [lock], or null when it can not be
/// won or the lock changes nothing (the locked crate never has to move).
int? _lockedPar(IcePushPuzzle plain, IceLock lock) {
  final solution = solveIcePush(
    _withLock(plain, lock),
    maxStates: _remixSolveStates,
  );
  if (solution == null) return null;
  // A key ring nothing can reach keeps the crate locked for good.
  final stuck = IceLock(ring: -1, ringColor: 0, crates: lock.crates);
  final without = solveIcePush(
    _withLock(plain, stuck),
    maxStates: _remixSolveStates,
  );
  return without == null ? solution.length : null;
}

IcePushPuzzle _withLock(IcePushPuzzle plain, IceLock lock, {int par = 0}) {
  final terrain = plain.terrain;
  return IcePushPuzzle(
    terrain: IceTerrain(
      cols: terrain.cols,
      rows: terrain.rows,
      tiles: terrain.tiles,
      lock: lock,
    ),
    start: plain.start,
    goals: plain.goals,
    par: par,
    colors: plain.colors,
  );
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

/// Built levels, shared by restarts and built ahead in the background.
final LevelCache<int, IcePushPuzzle> icePushPuzzles = LevelCache(
  generateIcePush,
);
