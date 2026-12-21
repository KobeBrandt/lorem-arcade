import 'dart:math';

import '../../arcade/level_cache.dart';
import 'isle_link_board.dart';
import 'isle_link_solver.dart';

/// Largest Isle Link grid.
const int isleLinkMaxSize = 9;

/// Grid size for [level] (1-based): 5x5 on levels 1-3, 6x6 on 4-8, 7x7
/// on 9-15, 8x8 on 16-24 and 9x9 from level 25 on.
int isleLinkSizeForLevel(int level) {
  if (level <= 3) return 5;
  if (level <= 8) return 6;
  if (level <= 15) return 7;
  if (level <= 24) return 8;
  return isleLinkMaxSize;
}

/// How many islands [level] aims for: about a fifth of the cells at the
/// start, rising to about 30% of a 9x9 grid.
int isleLinkIslandTarget(int level) {
  final n = isleLinkSizeForLevel(level);
  final density = min(0.3, 0.2 + 0.004 * max(1, level));
  return (n * n * density).round();
}

/// Builds the puzzle of [level]. The level number seeds the random
/// numbers, so the same level always gives the same puzzle, and the
/// puzzle has exactly one solution.
///
/// It grows a connected network of islands and bridges from one island,
/// adds a few extra bridges that close loops, writes each island's
/// bridge count on it and keeps the first network the solver finds only
/// one solution for.
IsleLinkPuzzle generateIsleLinkPuzzle(int level) {
  final n = isleLinkSizeForLevel(level);
  final target = isleLinkIslandTarget(level);
  final random = Random(max(1, level) * 7919 + 303);
  // Later levels close more loops: the numbers then say less.
  final loopChance = min(0.35, 0.1 + 0.01 * level);
  final doubleChance = level <= 3 ? 0.45 : 0.35;
  // Later levels also pick island spots that line up with more islands.
  final picks = min(12, 1 + level ~/ 2);
  // Later levels want more edges per island: more choices to rule out.
  final edgeRatio = min(1.35, 0.9 + 0.015 * max(1, level));
  while (true) {
    final puzzle = _grow(n, target, random, picks, loopChance, doubleChance);
    if (puzzle == null) continue;
    if (puzzle.edges.length < (puzzle.islands.length * edgeRatio).floor()) {
      continue;
    }
    if (solveIsleLink(puzzle).length == 1) return puzzle;
  }
}

const List<(int, int)> _dirs = [(0, 1), (1, 0), (0, -1), (-1, 0)];

/// One try at a network; null when it came out too small.
IsleLinkPuzzle? _grow(
  int n,
  int target,
  Random random,
  int picks,
  double loopChance,
  double doubleChance,
) {
  // 0 water, 1 island, 2 bridge.
  final cells = List<int>.filled(n * n, 0);
  final spots = <(int, int)>[];
  final links = <(int, int), int>{};

  bool inside(int r, int c) => r >= 0 && c >= 0 && r < n && c < n;
  bool islandNear(int r, int c) {
    for (final (dr, dc) in _dirs) {
      final rr = r + dr, cc = c + dc;
      if (inside(rr, cc) && cells[rr * n + cc] == 1) return true;
    }
    return false;
  }

  final first = (random.nextInt(n), random.nextInt(n));
  cells[first.$1 * n + first.$2] = 1;
  spots.add(first);

  // How many islands a new island at (r, c) would see in its row and
  // column: each is one more edge for the player to think about.
  int seen(int r, int c) {
    var count = 0;
    for (final (dr, dc) in _dirs) {
      var rr = r + dr, cc = c + dc;
      while (inside(rr, cc) && cells[rr * n + cc] != 1) {
        rr += dr;
        cc += dc;
      }
      if (inside(rr, cc)) count++;
    }
    return count;
  }

  for (var tries = 0; spots.length < target && tries < 300; tries++) {
    // Sample a few legal spots and keep the one that sees most islands.
    (int, int, int, int, int)? best; // from, dr, dc, length, score
    var legal = 0;
    for (var s = 0; s < 60 && legal < picks; s++) {
      final from = random.nextInt(spots.length);
      final (dr, dc) = _dirs[random.nextInt(4)];
      final length = 2 + random.nextInt(n - 2);
      final (r0, c0) = spots[from];
      final r1 = r0 + dr * length, c1 = c0 + dc * length;
      if (!inside(r1, c1) || cells[r1 * n + c1] != 0 || islandNear(r1, c1)) {
        continue;
      }
      var free = true;
      for (var k = 1; k < length && free; k++) {
        free = cells[(r0 + dr * k) * n + (c0 + dc * k)] == 0;
      }
      if (!free) continue;
      legal++;
      final score = seen(r1, c1);
      if (best == null || score > best.$5) {
        best = (from, dr, dc, length, score);
      }
    }
    if (best == null) continue;
    final (from, dr, dc, length, _) = best;
    final (r0, c0) = spots[from];
    for (var k = 1; k < length; k++) {
      cells[(r0 + dr * k) * n + (c0 + dc * k)] = 2;
    }
    cells[(r0 + dr * length) * n + (c0 + dc * length)] = 1;
    spots.add((r0 + dr * length, c0 + dc * length));
    final to = spots.length - 1;
    links[(min(from, to), max(from, to))] = random.nextDouble() < doubleChance
        ? 2
        : 1;
  }
  if (spots.length < max(3, (target * 0.85).round())) return null;

  // Islands sorted row by row, so island indexes read like the grid.
  final order = List<int>.generate(spots.length, (i) => i)
    ..sort((a, b) {
      final ra = spots[a].$1 * n + spots[a].$2;
      final rb = spots[b].$1 * n + spots[b].$2;
      return ra.compareTo(rb);
    });
  final indexOf = List<int>.filled(spots.length, 0);
  for (var i = 0; i < order.length; i++) {
    indexOf[order[i]] = i;
  }
  final shape = IsleLinkPuzzle(
    size: n,
    islands: [
      for (final i in order) IsleLinkIsland(spots[i].$1, spots[i].$2, 0),
    ],
  );

  final bridges = List<int>.filled(shape.edges.length, 0);
  for (final MapEntry(key: (a, b), value: count) in links.entries) {
    final ia = indexOf[a], ib = indexOf[b];
    final e = shape.edges.indexWhere(
      (edge) =>
          (edge.a == ia && edge.b == ib) || (edge.a == ib && edge.b == ia),
    );
    bridges[e] = count;
  }

  // Extra bridges that close loops, over water no bridge uses yet.
  for (var e = 0; e < shape.edges.length; e++) {
    if (bridges[e] > 0 || random.nextDouble() >= loopChance) continue;
    final path = shape.cellsOf(e).toList();
    if (path.any((p) => cells[p.$1 * n + p.$2] != 0)) continue;
    for (final p in path) {
      cells[p.$1 * n + p.$2] = 2;
    }
    bridges[e] = random.nextDouble() < doubleChance ? 2 : 1;
  }

  final islands = [
    for (var i = 0; i < shape.islands.length; i++)
      IsleLinkIsland(
        shape.islands[i].row,
        shape.islands[i].col,
        shape.edgesOf[i].fold(0, (sum, e) => sum + bridges[e]),
      ),
  ];
  return IsleLinkPuzzle(size: n, islands: islands, solution: bridges);
}

/// Built levels, shared by restarts and built ahead in the background.
final LevelCache<int, IsleLinkPuzzle> isleLinkPuzzles = LevelCache(
  generateIsleLinkPuzzle,
);
