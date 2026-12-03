import 'dart:math';

import 'beam_bend_board.dart';

/// What a level asks for. Each rule shows up on its own level first:
/// one mirror (1), two mirrors (2), walls (3), fixed pieces (4), dark
/// targets (5), splitters (6), two tinted emitters (8) and filters (11).
class BeamLevelConfig {
  const BeamLevelConfig({
    required this.size,
    required this.beams,
    required this.minTurns,
    required this.maxTurns,
    required this.walls,
    required this.locked,
    required this.rotatable,
    required this.darks,
    required this.splitters,
    required this.filters,
  });

  factory BeamLevelConfig.forLevel(int level) {
    final l = max(1, level);
    final colored = l >= 8;
    final (minTurns, maxTurns) = switch (l) {
      1 => (1, 1),
      2 || 3 => (2, 2),
      4 || 5 => (3, 3),
      < 22 => (2, 2),
      _ => (2, 3),
    };
    return BeamLevelConfig(
      size: l <= 3 ? 5 : (l <= 8 ? 6 : (l <= 16 ? 7 : 8)),
      beams: colored ? 2 : 1,
      minTurns: minTurns,
      maxTurns: maxTurns,
      walls: l < 3 ? 0 : min(2 + (l - 3) ~/ 3, 9),
      locked: l >= 4 ? (l >= 20 ? 2 : 1) : 0,
      rotatable: l >= 4 ? (l >= 16 ? 2 : 1) : 0,
      darks: l < 5 ? 0 : (l < 14 ? 1 : (l < 24 ? 2 : 3)),
      splitters: l < 6 ? 0 : (l < 20 ? 1 : 2),
      filters: l < 11 ? 0 : (l < 25 ? 1 : 2),
    );
  }

  final int size;

  /// Emitters. With two they get different tints and targets need tints.
  final int beams;
  final int minTurns;
  final int maxTurns;
  final int walls;
  final int locked;
  final int rotatable;
  final int darks;
  final int splitters;
  final int filters;

  bool get colored => beams > 1;
}

/// Builds the puzzle of [level]. The level number seeds the random
/// numbers, so the same level is always the same puzzle.
///
/// It lays the light first: each emitter's beam runs straight, hits a
/// piece, runs on, and ends on a target. Those pieces are the known
/// solution; a few stay on the grid as fixed pieces and the rest go in
/// the tray. Walls and dark targets then go on cells no beam crosses.
BeamPuzzle generateBeamPuzzle(int level) {
  final config = BeamLevelConfig.forLevel(level);
  final random = Random(max(1, level) * 7907 + 13);
  while (true) {
    final puzzle = _Builder(config, random).build();
    if (puzzle != null) return puzzle;
  }
}

class _Builder {
  _Builder(this.config, this.random) : n = config.size;

  final BeamLevelConfig config;
  final Random random;
  final int n;

  /// Cells with something on them: emitters, targets, pieces, walls.
  final Set<int> reserved = {};

  /// Cells a beam crosses without a piece.
  final Set<int> crossed = {};
  final List<BeamEmitter> emitters = [];
  final Map<int, int> targets = {};
  final Map<int, BeamPiece> pieces = {};

  bool _inside(int row, int col) => row >= 0 && col >= 0 && row < n && col < n;

  bool _free(int index) =>
      !reserved.contains(index) && !crossed.contains(index);

  BeamPuzzle? build() {
    final colors = [1, 2, 3]..shuffle(random);
    for (var b = 0; b < config.beams; b++) {
      final color = config.colored ? colors[b] : beamWhite;
      final emitter = _placeEmitter(color);
      if (emitter == null) return null;
      final turns =
          config.minTurns +
          random.nextInt(config.maxTurns - config.minTurns + 1);
      final ok = _grow(
        emitter.index,
        emitter.dir,
        color,
        turns,
        split: b < config.splitters,
        filter: b < config.filters,
      );
      if (!ok) return null;
    }
    for (var i = 0; i < config.walls; i++) {
      final cell = _pickFree(nearPieces: false);
      if (cell == null) return null;
      reserved.add(cell);
    }
    final walls = {
      for (final c in reserved)
        if (!targets.containsKey(c) &&
            !pieces.containsKey(c) &&
            !emitters.any((e) => e.index == c))
          c,
    };
    for (var i = 0; i < config.darks; i++) {
      final cell = _pickFree(nearPieces: true);
      if (cell == null) return null;
      reserved.add(cell);
      targets[cell] = targetDark;
    }
    return _split(walls);
  }

  /// Puts an emitter on a free border cell, shining into the grid.
  BeamEmitter? _placeEmitter(int color) {
    for (var tries = 0; tries < 40; tries++) {
      final side = random.nextInt(4);
      final along = random.nextInt(n);
      final (row, col, dir) = switch (side) {
        0 => (0, along, 2),
        1 => (along, n - 1, 3),
        2 => (n - 1, along, 0),
        _ => (along, 0, 1),
      };
      final index = row * n + col;
      if (!_free(index)) continue;
      final ahead = (row + beamDRow[dir]) * n + col + beamDCol[dir];
      if (reserved.contains(ahead)) continue;
      reserved.add(index);
      final emitter = BeamEmitter(index, dir, color);
      emitters.add(emitter);
      return emitter;
    }
    return null;
  }

  /// Runs a beam from [from] in [dir]: a straight stretch, then a piece
  /// (or a target once [turns] is used up and no splitter or filter is
  /// left to place).
  bool _grow(
    int from,
    int dir,
    int color,
    int turns, {
    required bool split,
    required bool filter,
  }) {
    final end = _stretch(from, dir);
    if (end == null) return false;
    if (turns == 0 && !filter && !split) {
      reserved.add(end);
      targets[end] = config.colored ? color : targetAny;
      return true;
    }
    reserved.add(end);
    if (filter && (turns == 0 || random.nextInt(3) == 0)) {
      final tints = [1, 2, 3]..remove(color);
      final tint = tints[random.nextInt(tints.length)];
      pieces[end] = BeamPiece.filter(tint);
      return _grow(end, dir, tint, turns, split: split, filter: false);
    }
    final turn = _turn(end, dir);
    if (turn == null) return false;
    final slash = beamReflect(dir, true) == turn;
    if (split && (turns <= 1 || random.nextBool())) {
      pieces[end] = BeamPiece.splitter(slash: slash);
      return _grow(
            end,
            turn,
            color,
            max(0, turns - 1),
            split: false,
            filter: filter,
          ) &&
          _grow(
            end,
            dir,
            color,
            random.nextInt(2),
            split: false,
            filter: false,
          );
    }
    pieces[end] = BeamPiece.mirror(slash: slash);
    return _grow(end, turn, color, turns - 1, split: split, filter: filter);
  }

  /// Picks how far the beam runs straight from [from] in [dir], marks the
  /// cells it crosses and returns the free cell it stops on.
  int? _stretch(int from, int dir) {
    var row = from ~/ n, col = from % n;
    final ends = <int>[];
    final path = <int>[];
    while (true) {
      row += beamDRow[dir];
      col += beamDCol[dir];
      if (!_inside(row, col)) break;
      final index = row * n + col;
      if (reserved.contains(index)) break;
      if (!crossed.contains(index)) ends.add(path.length);
      path.add(index);
    }
    if (ends.isEmpty) return null;
    final long = ends.where((i) => i >= 1).toList();
    final pick = long.isNotEmpty && random.nextInt(5) > 0
        ? long[random.nextInt(long.length)]
        : ends[random.nextInt(ends.length)];
    crossed.addAll(path.take(pick));
    return path[pick];
  }

  /// A side the beam can turn to on [at], or null when both are blocked.
  int? _turn(int at, int dir) {
    final sides = [(dir + 1) % 4, (dir + 3) % 4]..shuffle(random);
    final row = at ~/ n, col = at % n;
    for (final side in sides) {
      final r = row + beamDRow[side], c = col + beamDCol[side];
      if (_inside(r, c) && !reserved.contains(r * n + c)) return side;
    }
    return null;
  }

  /// A random free cell, if [nearPieces] next to a piece when one is.
  int? _pickFree({required bool nearPieces}) {
    final free = [
      for (var i = 0; i < n * n; i++)
        if (_free(i)) i,
    ];
    if (free.isEmpty) return null;
    if (nearPieces) {
      final near = free.where((i) {
        final r = i ~/ n, c = i % n;
        return pieces.keys.any(
          (p) => (p ~/ n - r).abs() + (p % n - c).abs() == 1,
        );
      }).toList();
      if (near.isNotEmpty) return near[random.nextInt(near.length)];
    }
    return free[random.nextInt(free.length)];
  }

  /// Splits the solution pieces into fixed ones and the tray, then
  /// checks that the solution lights everything and the start does not.
  BeamPuzzle? _split(Set<int> walls) {
    final cells = pieces.keys.toList()..shuffle(random);
    final fixed = <int, BeamFixed>{};
    final solutionFixed = <int, bool>{};
    var rotatable = config.rotatable;
    var locked = config.locked;
    for (final cell in cells) {
      if (cells.length - fixed.length <= max(2, (cells.length * 0.6).ceil())) {
        break;
      }
      final piece = pieces[cell]!;
      if (rotatable > 0 && piece.flips) {
        rotatable--;
        fixed[cell] = BeamFixed(piece.flipped(), rotatable: true);
        solutionFixed[cell] = piece.slash;
      } else if (locked > 0) {
        locked--;
        fixed[cell] = BeamFixed(piece);
      }
    }
    final solution = {
      for (final e in pieces.entries)
        if (!fixed.containsKey(e.key)) e.key: e.value,
    };
    final puzzle = BeamPuzzle(
      size: n,
      walls: Set.unmodifiable(walls),
      emitters: List.unmodifiable(emitters),
      targets: Map.unmodifiable(targets),
      fixed: Map.unmodifiable(fixed),
      tray: List.unmodifiable([for (final p in solution.values) p.trayKind]),
      solution: Map.unmodifiable(solution),
      solutionFixed: Map.unmodifiable(solutionFixed),
    );
    if (!solvesPuzzle(puzzle, puzzle.solution, puzzle.solutionFixed)) {
      return null;
    }
    final start = BeamBoard(puzzle);
    if (start.solved) return null;
    return puzzle;
  }
}

/// True when [placed] pieces with the rotatable fixed pieces turned to
/// [fixedSlash] light every target of [puzzle] the right way.
bool solvesPuzzle(
  BeamPuzzle puzzle,
  Map<int, BeamPiece> placed,
  Map<int, bool> fixedSlash,
) {
  final board = BeamBoard(puzzle);
  board.placed.addAll(placed);
  board.fixedSlash.addAll(fixedSlash);
  return board.solved;
}
