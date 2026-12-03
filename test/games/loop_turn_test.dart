import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/loop_turn/loop_turn_board.dart';
import 'package:lorem_arcade/games/loop_turn/loop_turn_game.dart';
import 'package:lorem_arcade/games/loop_turn/loop_turn_generator.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// Taps every free tile and pair the fewest times back to the solution.
void _solveByPar(LoopTurnPuzzle p, void Function(int row, int col) tap) {
  final inPair = {
    for (final q in p.pairs) ...[q.$1, q.$2],
  };
  final masks = List.of(p.start);
  for (var i = 0; i < masks.length; i++) {
    if (inPair.contains(i) || p.locked.contains(i)) continue;
    final k = loopTurnsBetween(masks[i], p.solution[i]);
    for (var t = 0; t < k; t++) {
      tap(i ~/ p.cols, i % p.cols);
    }
  }
  for (final (a, b) in p.pairs) {
    var k = 0;
    while (loopRotate(masks[a], k) != p.solution[a] ||
        loopRotate(masks[b], k) != p.solution[b]) {
      k++;
    }
    for (var t = 0; t < k; t++) {
      tap(a ~/ p.cols, a % p.cols);
    }
  }
}

void main() {
  group('Loop Turn tiles', () {
    test('rotate turns the sides clockwise', () {
      expect(loopRotate(LoopSide.up), LoopSide.right);
      expect(loopRotate(LoopSide.left), LoopSide.up);
      expect(loopRotate(5), 10); // straight
      expect(loopRotate(5, 2), 5);
      expect(loopRotate(15), 15);
      expect(loopTurnsBetween(LoopSide.up, LoopSide.left), 3);
      expect(loopTurnsBetween(5, 3), -1);
      expect(loopIsCurve(3), isTrue);
      expect(loopIsCurve(5), isFalse);
    });

    test('stars by taps against par', () {
      expect(loopTurnStars(5, 5), 3);
      expect(loopTurnStars(7, 5), 2);
      expect(loopTurnStars(8, 5), 1);
      expect(loopTurnStars(14, 10), 2);
      expect(loopTurnStars(16, 10), 1);
    });
  });

  group('Loop Turn board', () {
    // Two straights side by side: a 2x1 grid of end tiles.
    const ends = LoopTurnPuzzle(
      cols: 2,
      rows: 1,
      solution: [LoopSide.right, LoopSide.left],
      start: [LoopSide.up, LoopSide.down],
    );

    test('open ends, taps and solve', () {
      final b = LoopTurnBoard(ends);
      expect(b.par, 1 + 1);
      expect(b.openEnds, 2);
      expect(b.solved, isFalse);
      expect(b.tap(0, 0), LoopTapOutcome.turned);
      expect(b.openEnds, 2);
      expect(b.tap(0, 1), LoopTapOutcome.turned);
      expect(b.solved, isTrue);
      expect(b.closed, [true, true]);
      expect(b.taps, 2);
      expect(b.tap(0, 0), LoopTapOutcome.ignored);
    });

    test('any closed layout wins, not only the generated one', () {
      // Four end tiles pair up across rows (the generated solution) or
      // across columns.
      const p = LoopTurnPuzzle(
        cols: 2,
        rows: 2,
        solution: [
          LoopSide.right,
          LoopSide.left,
          LoopSide.right,
          LoopSide.left,
        ],
        start: [LoopSide.up, LoopSide.up, LoopSide.up, LoopSide.up],
      );
      final b = LoopTurnBoard(p);
      // Vertical bars: top tiles down, bottom tiles stay up.
      b.tap(0, 0);
      b.tap(0, 0);
      b.tap(0, 1);
      b.tap(0, 1);
      expect(b.solved, isTrue);
      expect(b.masks, isNot(p.solution));
    });

    test('locked tiles do not turn', () {
      const p = LoopTurnPuzzle(
        cols: 2,
        rows: 1,
        solution: [LoopSide.right, LoopSide.left],
        start: [LoopSide.right, LoopSide.up],
        locked: {0},
      );
      final b = LoopTurnBoard(p);
      expect(b.tap(0, 0), LoopTapOutcome.blocked);
      expect(b.masks[0], LoopSide.right);
      expect(b.taps, 0);
      expect(b.par, 3);
    });

    test('pairs turn together', () {
      const p = LoopTurnPuzzle(
        cols: 3,
        rows: 1,
        solution: [LoopSide.right, 10, LoopSide.left],
        start: [LoopSide.up, 10, LoopSide.down],
        pairs: [(0, 2)],
      );
      final b = LoopTurnBoard(p);
      expect(b.par, 1);
      b.tap(0, 2);
      expect(b.masks, [LoopSide.right, 10, LoopSide.left]);
      expect(b.solved, isTrue);
    });

    test('with a source every tile must be lit', () {
      // Two closed bars, only one touches the source.
      const p = LoopTurnPuzzle(
        cols: 2,
        rows: 2,
        solution: [6, 12, 3, 9],
        start: [LoopSide.right, LoopSide.left, LoopSide.right, LoopSide.left],
        source: 0,
      );
      final b = LoopTurnBoard(p);
      expect(b.openEnds, 0);
      expect(b.litCount, 2);
      expect(b.solved, isFalse);
      expect(LoopTurnBoard(p, p.solution).solved, isTrue);
    });
  });

  group('Loop Turn generator', () {
    test('the grid grows with the level up to 8x10', () {
      expect(loopTurnSizeForLevel(1), (3, 3));
      expect(loopTurnSizeForLevel(500), (loopTurnMaxCols, loopTurnMaxRows));
      for (var level = 1; level < 60; level++) {
        final (c0, r0) = loopTurnSizeForLevel(level);
        final (c1, r1) = loopTurnSizeForLevel(level + 1);
        expect(c1 * r1, greaterThanOrEqualTo(c0 * r0));
      }
    });

    test('new rules come one at a time', () {
      for (var level = 1; level <= 5; level++) {
        final r = loopTurnRulesForLevel(level);
        expect([r.locked, r.source, r.pairs], [false, false, false]);
      }
      final six = loopTurnRulesForLevel(6);
      expect([six.locked, six.source, six.pairs], [true, false, false]);
      final eleven = loopTurnRulesForLevel(11);
      expect(
        [eleven.locked, eleven.source, eleven.pairs],
        [false, true, false],
      );
      final sixteen = loopTurnRulesForLevel(16);
      expect(
        [sixteen.locked, sixteen.source, sixteen.pairs],
        [false, false, true],
      );
    });

    test('the same level always gives the same puzzle', () {
      for (final level in [1, 7, 14, 22, 31]) {
        final a = generateLoopTurnPuzzle(level);
        final b = generateLoopTurnPuzzle(level);
        expect(a.start, b.start);
        expect(a.solution, b.solution);
        expect(a.locked, b.locked);
        expect(a.source, b.source);
        expect(a.pairs, b.pairs);
      }
      expect(
        generateLoopTurnPuzzle(4).start,
        isNot(generateLoopTurnPuzzle(5).start),
      );
    });

    test('levels 1-30 are solvable in par taps and start unsolved', () {
      for (var level = 1; level <= 30; level++) {
        final p = generateLoopTurnPuzzle(level);
        final rules = loopTurnRulesForLevel(level);
        final reason = 'level $level';
        expect(LoopTurnBoard(p, p.solution).solved, isTrue, reason: reason);
        expect(p.solution.every((m) => m != 0), isTrue, reason: reason);
        final board = LoopTurnBoard(p);
        expect(board.solved, isFalse, reason: reason);
        expect(board.par, greaterThan(0), reason: reason);
        expect(p.hasSource, rules.source, reason: reason);
        expect(p.locked.isNotEmpty, rules.locked, reason: reason);
        expect(p.pairs.isNotEmpty, rules.pairs, reason: reason);
        expect(p.pairs.length, lessThanOrEqualTo(loopTurnMaxPairs));
        for (final i in p.locked) {
          expect(p.start[i], p.solution[i], reason: reason);
        }
        _solveByPar(p, board.tap);
        expect(board.solved, isTrue, reason: reason);
        expect(board.taps, board.par, reason: reason);
      }
    });
  });

  group('LoopTurnGame', () {
    test('status and progress', () {
      final game = LoopTurnGame(_setup(1));
      final par = game.board.par;
      expect(game.status.value, startsWith('Taps 0/$par · Open ends '));
      expect(game.hasProgress, isFalse);
      final p = game.board.puzzle;
      final i = List.generate(
        p.cellCount,
        (i) => i,
      ).firstWhere(game.board.canTurn);
      expect(game.tapCell(i ~/ p.cols, i % p.cols), LoopTapOutcome.turned);
      expect(game.hasProgress, isTrue);
      expect(game.status.value, startsWith('Taps 1/$par'));
      expect(game.spin[i], 1);
      for (var t = 0; t < 10; t++) {
        game.update(0.1);
      }
      expect(game.spin[i], 0);
    });

    test('a source level shows the lit count', () {
      final game = LoopTurnGame(_setup(11));
      expect(game.status.value, contains('Lit '));
    });

    testWithGame<LoopTurnGame>(
      'solving in par wins with 3 stars after the finish wave',
      () => LoopTurnGame(_setup(18)),
      (game) async {
        game.update(0.016);
        expect(game.cell, greaterThanOrEqualTo(1));
        _solveByPar(game.board.puzzle, game.tapCell);
        expect(game.board.solved, isTrue);
        expect(game.solvedAt, isNotNull);
        expect(game.result.value, isNull);
        expect(game.tapCell(0, 0), LoopTapOutcome.ignored);
        for (var t = 0; t < 20; t++) {
          game.update(0.1);
        }
        expect(game.result.value?.won, isTrue);
        expect(game.result.value?.stars, 3);
      },
    );
  });
}
