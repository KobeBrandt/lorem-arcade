import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/beam_bend/beam_bend_board.dart';
import 'package:lorem_arcade/games/beam_bend/beam_bend_game.dart';
import 'package:lorem_arcade/games/beam_bend/beam_bend_generator.dart';
import 'package:lorem_arcade/games/beam_bend/beam_bend_solver.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// A 4x4 puzzle: a white emitter (E) on (0, 0) shining right, a target
/// (T) on (3, 3), a dark target (D) on (0, 3) and a wall. A `\` on
/// (0, 2) sends the light down column 2, a `\` on (3, 2) turns it right
/// onto the target.
///
///     E . m D
///     . . . .
///     . # . .
///     . . m T
const BeamPuzzle _small = BeamPuzzle(
  size: 4,
  walls: {9},
  emitters: [BeamEmitter(0, 1, beamWhite)],
  targets: {15: targetAny, 3: targetDark},
  fixed: {},
  tray: [BeamPiece.mirror(), BeamPiece.mirror()],
  solution: {
    2: BeamPiece.mirror(slash: false),
    14: BeamPiece.mirror(slash: false),
  },
  solutionFixed: {},
);

void main() {
  group('Beam Bend light', () {
    test('mirrors bend the light both ways', () {
      // `/`: right turns up, up turns right, left down, down left.
      expect([for (var d = 0; d < 4; d++) beamReflect(d, true)], [1, 0, 3, 2]);
      // `\`: up turns left, right turns down.
      expect([for (var d = 0; d < 4; d++) beamReflect(d, false)], [3, 2, 1, 0]);
    });

    test('light runs straight, stops on walls and targets', () {
      final board = BeamBoard(_small);
      // Straight along row 0 into the dark target.
      expect(board.trace.hits[3], {beamWhite});
      expect(board.solved, isFalse);
      expect(board.place(2, const BeamPiece.mirror()), BeamMove.placed);
      // `/` sends it up, off the grid: the dark target is dark again.
      expect(board.trace.hits[3], isNull);
      expect(board.tapPiece(2), BeamMove.flipped);
      expect(board.place(14, const BeamPiece.mirror()), BeamMove.placed);
      expect(board.solved, isFalse); // `/` on (3, 2) turns it left
      expect(board.tapPiece(14), BeamMove.flipped);
      expect(board.solved, isTrue);
      expect(board.moves, 4);
      expect(_small.par, 4);
      expect(board.litCount, 1);
    });

    test('splitters send light both ways, filters tint it', () {
      const puzzle = BeamPuzzle(
        size: 3,
        walls: {},
        emitters: [BeamEmitter(3, 1, beamWhite)],
        targets: {5: 2, 1: targetAny},
        fixed: {4: BeamFixed(BeamPiece.splitter())},
        tray: [BeamPiece.filter(2)],
        solution: {},
        solutionFixed: {},
      );
      final board = BeamBoard(puzzle);
      // The splitter lights (0, 1) above and (1, 2) ahead, in white.
      expect(board.trace.hits[1], {beamWhite});
      expect(board.trace.hits[5], {beamWhite});
      expect(board.solved, isFalse); // (1, 2) needs tint 2
      expect(board.place(4, const BeamPiece.filter(2)), BeamMove.ignored);
      expect(board.trace.satisfied(5, 2), isFalse);
      expect(board.trace.satisfied(1, targetAny), isTrue);
    });

    test('a filter on the way tints the light', () {
      const puzzle = BeamPuzzle(
        size: 4,
        walls: {},
        emitters: [BeamEmitter(0, 1, 1)],
        targets: {3: 3},
        fixed: {},
        tray: [BeamPiece.filter(3)],
        solution: {1: BeamPiece.filter(3)},
        solutionFixed: {},
      );
      final board = BeamBoard(puzzle);
      expect(board.solved, isFalse);
      expect(board.place(1, const BeamPiece.filter(3)), BeamMove.placed);
      expect(board.trace.hits[3], {3});
      expect(board.solved, isTrue);
    });

    test('rotatable pieces flip, locked ones do not', () {
      const puzzle = BeamPuzzle(
        size: 3,
        walls: {},
        emitters: [BeamEmitter(0, 1, beamWhite)],
        targets: {8: targetAny},
        fixed: {
          2: BeamFixed(BeamPiece.mirror(), rotatable: true),
          4: BeamFixed(BeamPiece.mirror()),
        },
        tray: [],
        solution: {},
        solutionFixed: {2: false},
      );
      final board = BeamBoard(puzzle);
      expect(board.tapPiece(4), BeamMove.ignored);
      expect(board.solved, isFalse);
      expect(board.tapPiece(2), BeamMove.flipped);
      expect(board.solved, isTrue);
      expect(puzzle.par, 1);
    });

    test('pieces move, go back to the tray and run out', () {
      final board = BeamBoard(_small);
      const m = BeamPiece.mirror();
      expect(board.left(m), 2);
      expect(board.place(5, m), BeamMove.placed);
      expect(board.place(6, m), BeamMove.placed);
      expect(board.left(m), 0);
      expect(board.place(7, m), BeamMove.ignored); // tray empty
      expect(board.place(9, m), BeamMove.ignored); // wall
      expect(board.move(5, 6), BeamMove.ignored); // taken
      expect(board.move(5, 7), BeamMove.moved);
      expect(board.remove(7), BeamMove.removed);
      expect(board.left(m), 1);
      expect(board.moves, 4);
    });
  });

  group('Beam Bend levels', () {
    test('rules arrive one level at a time', () {
      final c = [for (var l = 1; l <= 12; l++) BeamLevelConfig.forLevel(l)];
      expect(c[0].maxTurns, 1);
      expect(c[1].maxTurns, 2);
      expect(c[1].walls, 0);
      expect(c[2].walls, greaterThan(0));
      expect(c[2].rotatable + c[2].locked, 0);
      expect(c[3].rotatable, greaterThan(0));
      expect(c[3].darks, 0);
      expect(c[4].darks, greaterThan(0));
      expect(c[4].splitters, 0);
      expect(c[5].splitters, greaterThan(0));
      expect(c[6].colored, isFalse);
      expect(c[7].colored, isTrue);
      expect(c[9].filters, 0);
      expect(c[10].filters, greaterThan(0));
      for (var l = 1; l < 60; l++) {
        final a = BeamLevelConfig.forLevel(l);
        final b = BeamLevelConfig.forLevel(l + 1);
        expect(b.size, greaterThanOrEqualTo(a.size));
        expect(b.walls, greaterThanOrEqualTo(a.walls));
      }
    });

    test('the same level always gives the same puzzle', () {
      for (final level in [1, 9, 23]) {
        final a = generateBeamPuzzle(level);
        final b = generateBeamPuzzle(level);
        expect(a.walls, b.walls);
        expect(a.targets, b.targets);
        expect(a.solution, b.solution);
        expect(a.emitters.map((e) => e.index), b.emitters.map((e) => e.index));
      }
      expect(
        generateBeamPuzzle(4).targets,
        isNot(generateBeamPuzzle(5).targets),
      );
    });

    test('levels 1-30: the known solution works and the solver finds one', () {
      final watch = Stopwatch()..start();
      for (var level = 1; level <= 30; level++) {
        final p = generateBeamPuzzle(level);
        expect(p.tray, isNotEmpty, reason: 'level $level');
        expect(BeamBoard(p).solved, isFalse, reason: 'level $level');
        expect(
          solvesPuzzle(p, p.solution, p.solutionFixed),
          isTrue,
          reason: 'level $level',
        );
        for (final cell in p.solution.keys) {
          expect(p.isOpen(cell), isTrue, reason: 'level $level');
        }
        final found = solveBeamPuzzle(p);
        expect(found, isNotNull, reason: 'level $level');
        expect(
          solvesPuzzle(p, found!.placed, found.fixedSlash),
          isTrue,
          reason: 'level $level',
        );
      }
      watch.stop();
      // ignore: avoid_print
      print(
        'Generated and solved levels 1-30 in ${watch.elapsedMilliseconds} ms',
      );
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('the solver says no when the tray is too small', () {
      final p = BeamPuzzle(
        size: _small.size,
        walls: _small.walls,
        emitters: _small.emitters,
        targets: _small.targets,
        fixed: _small.fixed,
        tray: const [BeamPiece.mirror()],
        solution: const {},
        solutionFixed: const {},
      );
      expect(solveBeamPuzzle(p), isNull);
      expect(solveBeamPuzzle(_small), isNotNull);
    });
  });

  group('BeamBendGame', () {
    test('status, progress, moves and stars', () {
      final game = BeamBendGame(_setup(2));
      final p = game.puzzle;
      expect(game.status.value, 'Lit 0/1 · Moves 0 · Par ${p.par}');
      expect(game.hasProgress, isFalse);
      // A wasted place and removal, then the known solution.
      final spare = [
        for (var i = 0; i < p.cellCount; i++)
          if (p.isOpen(i) && !p.solution.containsKey(i)) i,
      ].first;
      expect(game.tapCell(spare), BeamMove.placed);
      expect(game.hasProgress, isTrue);
      expect(game.removePiece(spare), BeamMove.removed);
      for (final e in p.solution.entries) {
        game.tapCell(e.key);
        if (!e.value.slash) game.tapCell(e.key);
      }
      expect(game.result.value?.won, isTrue);
      expect(game.result.value?.stars, starsFor(p.par + 2, p.par));
      expect(game.tapCell(spare), BeamMove.ignored);
    });

    test('dragging a piece off the grid sends it back', () {
      final game = BeamBendGame(_setup(3));
      final p = game.puzzle;
      final open = [
        for (var i = 0; i < p.cellCount; i++)
          if (p.isOpen(i)) i,
      ];
      expect(game.tapCell(open[0]), BeamMove.placed);
      expect(game.dropPiece(open[0], open[1]), BeamMove.moved);
      expect(game.dropPiece(open[1], null), BeamMove.removed);
      expect(game.board.placed, isEmpty);
      expect(game.board.moves, 3);
    });

    testWithGame<BeamBendGame>(
      'playing the known solution wins with 3 stars',
      () => BeamBendGame(_setup(9)),
      (game) async {
        game.update(0.016);
        expect(game.cell, greaterThanOrEqualTo(40));
        final p = game.puzzle;
        for (final e in p.solutionFixed.entries) {
          game.tapCell(e.key);
        }
        for (final e in p.solution.entries) {
          game.selectSlot(e.value.trayKind);
          expect(game.tapCell(e.key), BeamMove.placed);
          if (!e.value.slash) game.tapCell(e.key);
        }
        game.dragCell = p.solution.keys.first;
        game.dragAt = game.gridRect.center;
        game.render(Canvas(PictureRecorder()));
        game.dragCell = null;
        game.dragAt = null;
        expect(game.result.value?.won, isTrue);
        expect(game.result.value?.stars, 3);
        expect(game.board.moves, p.par);
      },
    );
  });
}
