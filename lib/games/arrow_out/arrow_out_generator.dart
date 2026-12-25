import 'dart:math';

import 'package:collection/collection.dart';

import 'arrow_out_board.dart';

/// Largest Arrow Out grid.
const int arrowOutMaxSize = 9;

/// What a level holds. Rules come in one at a time: long blocks from
/// level 4, frozen blocks from 7, keys and locks from 10 and stones from
/// 13.
class ArrowOutRules {
  const ArrowOutRules({
    required this.size,
    required this.maxLength,
    required this.frozen,
    required this.keys,
    required this.stones,
    required this.fill,
    required this.greed,
  });

  final int size;

  /// Longest block, in cells.
  final int maxLength;

  /// Frozen blocks, key/lock pairs and stones to place.
  final int frozen;
  final int keys;
  final int stones;

  /// Share of the cells to cover with blocks.
  final double fill;

  /// Chance that a new block goes where it blocks the most others; this
  /// is what makes the chains of blocks deep.
  final double greed;
}

/// Grid size for [level]: 4x4 on levels 1-2, growing to 9x9 from 22 on.
int arrowOutSizeForLevel(int level) {
  if (level <= 2) return 4;
  if (level <= 5) return 5;
  if (level <= 9) return 6;
  if (level <= 14) return 7;
  if (level <= 21) return 8;
  return arrowOutMaxSize;
}

ArrowOutRules arrowOutRulesForLevel(int level) {
  final l = max(1, level);
  return ArrowOutRules(
    size: arrowOutSizeForLevel(l),
    maxLength: l < 4 ? 1 : (l < 6 ? 2 : 3),
    frozen: l < 7 ? 0 : min(1 + (l - 7) ~/ 3, 4),
    keys: l < 10 ? 0 : min(1 + (l - 10) ~/ 6, 3),
    stones: l < 13 ? 0 : min(1 + (l - 13) ~/ 4, 4),
    fill: min(0.92, 0.7 + 0.01 * l),
    greed: min(0.9, 0.35 + 0.03 * l),
  );
}

/// Builds the board of [level]. The level number seeds the random
/// numbers, so a level is always the same board.
///
/// The board is built backwards from an empty grid: each new block must
/// have a clear way out at the moment it is added, so taking the blocks
/// off in the opposite order always works. A stone is added by moving a
/// block back from where it stands and putting the stone in front of it.
/// Frozen counts and keys are chosen afterwards from that order, and the
/// result is played through once to be sure.
ArrowOutPuzzle generateArrowOutPuzzle(int level) {
  final rules = arrowOutRulesForLevel(level);
  final random = Random(max(1, level) * 7907 + 31);
  final target = arrowOutTargetDepth(level);
  final found = <({ArrowOutPuzzle puzzle, int score})>[];
  var kept = 0;
  void build() {
    final puzzle = _Builder(rules, random).build();
    if (puzzle == null) return;
    final depth = arrowOutDepth(puzzle);
    var score = (depth - target).abs();
    if (depth == 0) score += 50;
    if (!_specialsMet(puzzle, rules)) score += 100;
    if (score < 100) kept++;
    found.add((puzzle: puzzle, score: score));
  }

  for (var attempt = 0; attempt < 60 && kept < 8; attempt++) {
    build();
  }
  // Stable: of equal boards the first one found is the level.
  mergeSort(found, compare: (a, b) => a.score.compareTo(b.score));
  final fallback = found.first.puzzle;
  for (var extra = 0; extra < _extraBuilds; extra++) {
    for (final (:puzzle, score: _) in found) {
      if (!arrowOutCanStick(puzzle)) return puzzle;
    }
    found.clear();
    build();
  }
  return fallback;
}

/// Builds tried when a player could get stuck on every board so far.
const int _extraBuilds = 200;

/// Whether one of [plays] random plays without a mistake ends on a board
/// where nothing can move. That takes a stone: a block that stops at one
/// can close a lane for good. Half of the plays stop at stones first, as
/// that goes wrong the soonest.
bool arrowOutCanStick(ArrowOutPuzzle puzzle, {int plays = 200, int seed = 1}) {
  if (puzzle.stones.isEmpty) return false;
  final random = Random(seed);
  for (var play = 0; play < plays; play++) {
    if (!_clears(puzzle, random, parkFirst: play.isEven)) return true;
  }
  return false;
}

/// Plays [puzzle] with random taps on blocks that can move.
bool _clears(ArrowOutPuzzle puzzle, Random random, {required bool parkFirst}) {
  final board = ArrowOutBoard(puzzle);
  while (!board.cleared) {
    final exits = <int>[], parks = <int>[];
    for (var id = 0; id < puzzle.blocks.length; id++) {
      final move = board.peek(id).move;
      if (move == ArrowMove.exit) exits.add(id);
      if (move == ArrowMove.park) parks.add(id);
    }
    final choice = parkFirst && parks.isNotEmpty ? parks : exits + parks;
    if (choice.isEmpty) return false;
    board.tap(choice[random.nextInt(choice.length)]);
  }
  return true;
}

/// The chain depth the generator aims for on [level], see
/// [arrowOutDepth]: 2 on level 1, growing to 12.
int arrowOutTargetDepth(int level) => min(12, 2 + (max(1, level) - 1) * 2 ~/ 5);

bool _specialsMet(ArrowOutPuzzle p, ArrowOutRules rules) {
  int count(ArrowKind k) => p.blocks.where((b) => b.kind == k).length;
  return count(ArrowKind.frozen) >= rules.frozen &&
      count(ArrowKind.lock) >= rules.keys &&
      p.stones.length >= rules.stones;
}

/// Plays [puzzle] in the order of its solution. True when that clears it
/// without a single mistake.
bool arrowOutSolutionWorks(ArrowOutPuzzle puzzle) {
  final board = ArrowOutBoard(puzzle);
  for (final id in puzzle.solution) {
    final move = board.tap(id).move;
    if (move != ArrowMove.exit && move != ArrowMove.park) return false;
  }
  return board.cleared && board.mistakes == 0;
}

/// One backwards build of a board.
class _Builder {
  _Builder(this.rules, this.random)
    : n = rules.size,
      occ = List.filled(rules.size * rules.size, _empty);

  static const int _empty = -1;
  static const int _stone = -2;

  final ArrowOutRules rules;
  final Random random;
  final int n;

  /// Per cell: block id, [_empty] or [_stone].
  final List<int> occ;
  final List<int> rows = [];
  final List<int> cols = [];
  final List<ArrowDir> dirs = [];
  final List<int> lengths = [];

  /// Taps in backwards order.
  final List<int> ops = [];
  int stonesPlaced = 0;
  int covered = 0;

  bool _inside(int r, int c) => r >= 0 && c >= 0 && r < n && c < n;

  ArrowOutPuzzle? build() {
    final target = (rules.fill * n * n).round();
    while (covered < target) {
      if (!_addBlock()) break;
      if (stonesPlaced < rules.stones &&
          rows.length >= 3 &&
          random.nextDouble() < 0.3) {
        _addStone();
      }
    }
    if (rows.length < 3) return null;
    final plain = [
      for (var id = 0; id < rows.length; id++)
        ArrowBlock(
          id: id,
          row: rows[id],
          col: cols[id],
          dir: dirs[id],
          length: lengths[id],
        ),
    ];
    final stones = {
      for (var i = 0; i < occ.length; i++)
        if (occ[i] == _stone) i,
    };
    final solution = ops.reversed.toList();
    final puzzle = _addSpecials(
      ArrowOutPuzzle(
        size: n,
        blocks: plain,
        stones: stones,
        solution: solution,
      ),
    );
    return arrowOutSolutionWorks(puzzle) ? puzzle : null;
  }

  /// Exit lanes of the blocks placed so far, counted per cell.
  List<int> _lanes() {
    final lanes = List.filled(n * n, 0);
    for (var id = 0; id < rows.length; id++) {
      final d = dirs[id];
      var r = rows[id] + lengths[id] * d.dr;
      var c = cols[id] + lengths[id] * d.dc;
      while (_inside(r, c) && occ[r * n + c] != _stone) {
        lanes[r * n + c]++;
        r += d.dr;
        c += d.dc;
      }
    }
    return lanes;
  }

  /// Adds one block with a clear way out. False when none fits.
  bool _addBlock() {
    final wanted = 1 + random.nextInt(rules.maxLength);
    final lanes = _lanes();
    var found = <(int, int, ArrowDir, int, int)>[];
    for (var len = wanted; len >= 1 && found.isEmpty; len--) {
      found = _candidates(len, lanes);
    }
    if (found.isEmpty) return false;
    (int, int, ArrowDir, int, int) pick;
    if (random.nextDouble() < rules.greed) {
      final top = found.map((f) => f.$5).reduce(max);
      final best = found.where((f) => f.$5 == top).toList();
      pick = best[random.nextInt(best.length)];
    } else {
      pick = found[random.nextInt(found.length)];
    }
    final (r, c, d, len, _) = pick;
    final id = rows.length;
    rows.add(r);
    cols.add(c);
    dirs.add(d);
    lengths.add(len);
    for (var i = 0; i < len; i++) {
      occ[(r + i * d.dr) * n + c + i * d.dc] = id;
    }
    covered += len;
    ops.add(id);
    return true;
  }

  /// Every free spot for a block of [len] cells whose way out is clear,
  /// with how many lanes of other blocks it would cut.
  List<(int, int, ArrowDir, int, int)> _candidates(int len, List<int> lanes) {
    final out = <(int, int, ArrowDir, int, int)>[];
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        for (final d in ArrowDir.values) {
          var score = 0;
          var ok = true;
          for (var i = 0; i < len && ok; i++) {
            final rr = r + i * d.dr, cc = c + i * d.dc;
            ok = _inside(rr, cc) && occ[rr * n + cc] == _empty;
            if (ok) score += lanes[rr * n + cc];
          }
          if (!ok) continue;
          var rr = r + len * d.dr, cc = c + len * d.dc;
          while (ok && _inside(rr, cc)) {
            ok = occ[rr * n + cc] == _empty;
            rr += d.dr;
            cc += d.dc;
          }
          if (ok) out.add((r, c, d, len, score));
        }
      }
    }
    return out;
  }

  /// Moves a block back and puts a stone in front of it: played forward,
  /// the block slides up to the stone, stops and breaks it.
  void _addStone() {
    final order = List.generate(rows.length, (i) => i)..shuffle(random);
    for (final id in order) {
      final d = dirs[id];
      final len = lengths[id];
      final ar = rows[id] + len * d.dr, ac = cols[id] + len * d.dc;
      if (!_inside(ar, ac) || occ[ar * n + ac] != _empty) continue;
      var room = 0;
      while (true) {
        final br = rows[id] - (room + 1) * d.dr;
        final bc = cols[id] - (room + 1) * d.dc;
        if (!_inside(br, bc) || occ[br * n + bc] != _empty) break;
        room++;
      }
      if (room == 0) continue;
      final back = 1 + random.nextInt(min(room, 3));
      for (var i = 0; i < len; i++) {
        occ[(rows[id] + i * d.dr) * n + cols[id] + i * d.dc] = _empty;
      }
      rows[id] -= back * d.dr;
      cols[id] -= back * d.dc;
      for (var i = 0; i < len; i++) {
        occ[(rows[id] + i * d.dr) * n + cols[id] + i * d.dc] = id;
      }
      occ[ar * n + ac] = _stone;
      ops.add(id);
      stonesPlaced++;
      return;
    }
  }

  /// Turns some blocks frozen and some into key/lock pairs, using the
  /// order of [plain]'s solution so that order still works.
  ArrowOutPuzzle _addSpecials(ArrowOutPuzzle plain) {
    if (rules.frozen == 0 && rules.keys == 0) return plain;
    final count = plain.blocks.length;
    final firstMove = List.filled(count, -1);
    final exitStep = List.filled(count, -1);
    // Neighbours of each block's start cells that left before it moved.
    final thawed = List.filled(count, 0);
    final board = ArrowOutBoard(plain);
    final start = [for (final b in plain.blocks) _cells(b, b.row, b.col)];
    for (var step = 0; step < plain.solution.length; step++) {
      final id = plain.solution[step];
      if (firstMove[id] < 0) firstMove[id] = step;
      final b = plain.blocks[id];
      final cells = _cells(b, board.rowOf(id), board.colOf(id));
      if (board.tap(id).move == ArrowMove.exit) {
        exitStep[id] = step;
        for (var f = 0; f < count; f++) {
          if (firstMove[f] < 0 && _touch(cells, start[f])) thawed[f]++;
        }
      }
    }

    final blocks = [...plain.blocks];
    final used = <int>{};
    // Stable sorts, so the web and the phone get the same level.
    final byThaw = List.generate(count, (i) => i)..shuffle(random);
    mergeSort(byThaw, compare: (a, b) => thawed[b].compareTo(thawed[a]));
    for (final id in byThaw.take(rules.frozen)) {
      if (thawed[id] == 0) break;
      final need = 1 + random.nextInt(min(thawed[id], 3));
      blocks[id] = blocks[id].copyWith(kind: ArrowKind.frozen, value: need);
      used.add(id);
    }

    final byLate = List.generate(count, (i) => i)..shuffle(random);
    mergeSort(byLate, compare: (a, b) => firstMove[b].compareTo(firstMove[a]));
    var pair = 0;
    for (final lock in byLate) {
      if (pair >= rules.keys) break;
      if (used.contains(lock)) continue;
      final keys = [
        for (var k = 0; k < count; k++)
          if (!used.contains(k) &&
              k != lock &&
              exitStep[k] >= 0 &&
              exitStep[k] < firstMove[lock])
            k,
      ];
      if (keys.isEmpty) continue;
      // A key that leaves late makes the lock wait the longest.
      mergeSort(keys, compare: (a, b) => exitStep[b].compareTo(exitStep[a]));
      final key = keys[random.nextInt(min(keys.length, 3))];
      blocks[lock] = blocks[lock].copyWith(kind: ArrowKind.lock, value: pair);
      blocks[key] = blocks[key].copyWith(kind: ArrowKind.key, value: pair);
      used
        ..add(lock)
        ..add(key);
      pair++;
    }
    return ArrowOutPuzzle(
      size: plain.size,
      blocks: List.unmodifiable(blocks),
      stones: plain.stones,
      solution: plain.solution,
    );
  }

  List<int> _cells(ArrowBlock b, int row, int col) => [
    for (var i = 0; i < b.length; i++)
      (row + i * b.dir.dr) * n + col + i * b.dir.dc,
  ];

  bool _touch(List<int> a, List<int> b) {
    for (final x in a) {
      for (final y in b) {
        if ((x ~/ n - y ~/ n).abs() + (x % n - y % n).abs() == 1) return true;
      }
    }
    return false;
  }
}

/// How deep the chains of [puzzle] go: the number of rounds it takes
/// when every block that can move in a round moves. 0 when that gets
/// stuck (only possible with stones).
int arrowOutDepth(ArrowOutPuzzle puzzle) {
  final board = ArrowOutBoard(puzzle);
  var rounds = 0;
  while (!board.cleared) {
    final movable = [
      for (var id = 0; id < puzzle.blocks.length; id++)
        if (board.peek(id).move case ArrowMove.exit || ArrowMove.park) id,
    ];
    if (movable.isEmpty) return 0;
    for (final id in movable) {
      final m = board.peek(id).move;
      if (m == ArrowMove.exit || m == ArrowMove.park) board.tap(id);
    }
    rounds++;
  }
  return rounds;
}
