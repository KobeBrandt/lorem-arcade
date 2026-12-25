import 'dart:math';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/arrow_out/arrow_out_board.dart';
import 'package:lorem_arcade/games/arrow_out/arrow_out_game.dart';
import 'package:lorem_arcade/games/arrow_out/arrow_out_generator.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

ArrowOutPuzzle _puzzle(
  int size,
  List<ArrowBlock> blocks, {
  Set<int> stones = const {},
}) => ArrowOutPuzzle(
  size: size,
  blocks: blocks,
  stones: stones,
  solution: const [],
);

/// Block ids that can move right now.
List<int> _movable(ArrowOutBoard board) => [
  for (var id = 0; id < board.blocks.length; id++)
    if (board.peek(id).move case ArrowMove.exit || ArrowMove.park) id,
];

void main() {
  test('no level from 1 to 300 gets stuck without a mistake', () {
    // Other plays than the ones the generator tries.
    const seed = 99;
    final stuck = [
      for (var level = 1; level <= 300; level++)
        if (arrowOutCanStick(generateArrowOutPuzzle(level), seed: seed)) level,
    ];
    expect(stuck, isEmpty);
  });

  group('Arrow Out rules', () {
    test('a clear block slides out, a blocked one bumps and costs a heart', () {
      // 0 at (0,0) points right at 1 at (0,2), which points up.
      final board = ArrowOutBoard(
        _puzzle(4, const [
          ArrowBlock(id: 0, row: 0, col: 0, dir: ArrowDir.right),
          ArrowBlock(id: 1, row: 0, col: 2, dir: ArrowDir.up),
        ]),
      );
      final bump = board.tap(0);
      expect(bump.move, ArrowMove.bump);
      expect(bump.blocker, 1);
      expect(bump.distance, 1);
      expect(board.mistakes, 1);
      expect(board.heartsLeft, 2);
      expect(board.blockAt(0, 0), 0); // slid back
      expect(board.tapCell(0, 2).move, ArrowMove.exit);
      expect(board.blockAt(0, 2), -1);
      expect(board.tap(0).move, ArrowMove.exit);
      expect(board.cleared, isTrue);
      expect(board.tap(0).move, ArrowMove.ignored);
      expect(board.tapCell(3, 3).move, ArrowMove.ignored);
      expect(board.mistakes, 1);
    });

    test('a long block covers its cells and needs its whole lane', () {
      final board = ArrowOutBoard(
        _puzzle(4, const [
          ArrowBlock(id: 0, row: 3, col: 1, dir: ArrowDir.up, length: 3),
          ArrowBlock(id: 1, row: 0, col: 1, dir: ArrowDir.left),
        ]),
      );
      expect([for (var r = 1; r <= 3; r++) board.blockAt(r, 1)], [0, 0, 0]);
      expect(board.tapCell(2, 1).move, ArrowMove.bump);
      expect(board.tap(1).move, ArrowMove.exit);
      expect(board.tap(0).move, ArrowMove.exit);
      expect(board.cleared, isTrue);
    });

    test('a frozen block waits for its neighbours to leave', () {
      final board = ArrowOutBoard(
        _puzzle(4, const [
          ArrowBlock(
            id: 0,
            row: 2,
            col: 0,
            dir: ArrowDir.down,
            kind: ArrowKind.frozen,
            value: 2,
          ),
          ArrowBlock(id: 1, row: 2, col: 1, dir: ArrowDir.up),
          ArrowBlock(id: 2, row: 1, col: 0, dir: ArrowDir.up),
          ArrowBlock(id: 3, row: 3, col: 3, dir: ArrowDir.right),
        ]),
      );
      expect(board.tap(0).move, ArrowMove.frozen);
      expect(board.mistakes, 1);
      board.tap(3); // not a neighbour
      expect(board.iceOf(0), 2);
      board.tap(1);
      expect(board.iceOf(0), 1);
      board.tap(2);
      expect(board.iceOf(0), 0);
      expect(board.tap(0).move, ArrowMove.exit);
      expect(board.cleared, isTrue);
    });

    test('a lock opens once its key has left', () {
      final board = ArrowOutBoard(
        _puzzle(4, const [
          ArrowBlock(
            id: 0,
            row: 3,
            col: 3,
            dir: ArrowDir.left,
            kind: ArrowKind.lock,
          ),
          ArrowBlock(
            id: 1,
            row: 0,
            col: 0,
            dir: ArrowDir.up,
            kind: ArrowKind.key,
          ),
        ]),
      );
      expect(board.isLocked(0), isTrue);
      expect(board.tap(0).move, ArrowMove.locked);
      expect(board.tap(1).move, ArrowMove.exit);
      expect(board.isLocked(0), isFalse);
      expect(board.tap(0).move, ArrowMove.exit);
      expect(board.mistakes, 1);
    });

    test('a block stops at a stone, breaks it and goes on later', () {
      final board = ArrowOutBoard(
        _puzzle(
          5,
          const [
            ArrowBlock(id: 0, row: 2, col: 0, dir: ArrowDir.right, length: 2),
          ],
          stones: {2 * 5 + 3},
        ),
      );
      expect(board.isStone(2, 3), isTrue);
      final park = board.tap(0);
      expect(park.move, ArrowMove.park);
      expect(park.distance, 1);
      expect(board.isStone(2, 3), isFalse);
      expect(board.blockAt(2, 0), -1);
      expect([board.blockAt(2, 1), board.blockAt(2, 2)], [0, 0]);
      expect(board.mistakes, 0);
      expect(board.tap(0).move, ArrowMove.exit);
      expect(board.cleared, isTrue);
    });

    test('three mistakes take every heart; stars come from mistakes', () {
      final board = ArrowOutBoard(
        _puzzle(4, const [
          ArrowBlock(id: 0, row: 0, col: 0, dir: ArrowDir.right),
          ArrowBlock(id: 1, row: 0, col: 1, dir: ArrowDir.down),
        ]),
      );
      for (var i = 0; i < arrowOutHearts; i++) {
        expect(board.tap(0).move, ArrowMove.bump);
      }
      expect(board.outOfHearts, isTrue);
      expect(board.tap(1).move, ArrowMove.ignored);
      expect(arrowOutStars(0), 3);
      expect(arrowOutStars(1), 2);
      expect(arrowOutStars(2), 1);
      expect(arrowOutStars(9), 1);
    });
  });

  group('Arrow Out generator', () {
    test('the grid grows from 4x4 to 9x9', () {
      expect(arrowOutSizeForLevel(1), 4);
      expect(arrowOutSizeForLevel(30), arrowOutMaxSize);
      for (var level = 1; level < 60; level++) {
        expect(
          arrowOutSizeForLevel(level + 1),
          greaterThanOrEqualTo(arrowOutSizeForLevel(level)),
        );
      }
    });

    test('the same level always gives the same board', () {
      for (final level in [1, 8, 17, 30]) {
        final a = generateArrowOutPuzzle(level);
        final b = generateArrowOutPuzzle(level);
        expect(a.solution, b.solution);
        expect(a.stones, b.stones);
        expect(
          [for (final x in a.blocks) (x.row, x.col, x.dir, x.length, x.kind)],
          [for (final x in b.blocks) (x.row, x.col, x.dir, x.length, x.kind)],
        );
      }
    });

    test('levels 1-30 are valid boards and their solution clears them', () {
      final watch = Stopwatch()..start();
      for (var level = 1; level <= 30; level++) {
        final p = generateArrowOutPuzzle(level);
        final n = p.size;
        expect(n, arrowOutSizeForLevel(level));
        // Blocks stay inside and never overlap each other or a stone.
        final used = <int>{...p.stones};
        for (final b in p.blocks) {
          for (var i = 0; i < b.length; i++) {
            final r = b.row + i * b.dir.dr, c = b.col + i * b.dir.dc;
            expect(r >= 0 && c >= 0 && r < n && c < n, isTrue);
            expect(used.add(r * n + c), isTrue, reason: 'level $level');
          }
        }
        expect(arrowOutSolutionWorks(p), isTrue, reason: 'level $level');
        expect(arrowOutDepth(p), greaterThan(1), reason: 'level $level');
      }
      watch.stop();
      // ignore: avoid_print
      print('Generated levels 1-30 in ${watch.elapsedMilliseconds} ms');
    });

    test('rules come in one at a time', () {
      int count(ArrowOutPuzzle p, ArrowKind k) =>
          p.blocks.where((b) => b.kind == k).length;
      for (var level = 1; level <= 30; level++) {
        final p = generateArrowOutPuzzle(level);
        final long = p.blocks.any((b) => b.length > 1);
        expect(long, level >= 4, reason: 'long, level $level');
        expect(
          count(p, ArrowKind.frozen) > 0,
          level >= 7,
          reason: 'frozen, level $level',
        );
        expect(count(p, ArrowKind.lock), count(p, ArrowKind.key));
        expect(count(p, ArrowKind.lock) > 0, level >= 10, reason: '$level');
        expect(p.stones.isNotEmpty, level >= 13, reason: 'stones $level');
      }
    });

    test('without stones any order of moves clears the board', () {
      for (var level = 1; level <= 12; level++) {
        final random = Random(level);
        final board = ArrowOutBoard(generateArrowOutPuzzle(level));
        while (!board.cleared) {
          final moves = _movable(board);
          expect(moves, isNotEmpty, reason: 'stuck on level $level');
          board.tap(moves[random.nextInt(moves.length)]);
        }
        expect(board.mistakes, 0);
      }
    });

    test('chains get deeper as levels grow', () {
      double mean(Iterable<int> levels) =>
          levels
              .map((l) => arrowOutDepth(generateArrowOutPuzzle(l)))
              .reduce((a, b) => a + b) /
          levels.length;
      final early = mean([1, 2, 3, 4, 5]);
      final late = mean([26, 27, 28, 29, 30]);
      expect(late, greaterThan(early * 2));
    });
  });

  group('ArrowOutGame', () {
    test('status, hearts and progress', () {
      final game = ArrowOutGame(_setup(1));
      final total = game.board.blocks.length;
      expect(game.status.value, 'Blocks $total/$total · Hearts 3');
      expect(game.hasProgress, isFalse);
      final blocked = [
        for (var id = 0; id < total; id++)
          if (game.board.peek(id).move == ArrowMove.bump) id,
      ];
      expect(blocked, isNotEmpty);
      expect(game.tapBlock(blocked.first).move, ArrowMove.bump);
      expect(game.hasProgress, isTrue);
      expect(game.status.value, 'Blocks $total/$total · Hearts 2');
      expect(game.bump[blocked.first], greaterThan(0));
      final free = _movable(game.board).first;
      expect(game.tapBlock(free).move, ArrowMove.exit);
      expect(game.flights, hasLength(1));
      expect(game.status.value, 'Blocks ${total - 1}/$total · Hearts 2');
      expect(game.result.value, isNull);
    });

    test('three bumps lose the level', () {
      final game = ArrowOutGame(_setup(3));
      final blocked = [
        for (var id = 0; id < game.board.blocks.length; id++)
          if (game.board.peek(id).move == ArrowMove.bump) id,
      ].first;
      for (var i = 0; i < arrowOutHearts; i++) {
        game.tapBlock(blocked);
      }
      expect(game.result.value?.won, isFalse);
      expect(game.result.value?.reason, 'Out of hearts');
      expect(game.tapBlock(blocked).move, ArrowMove.ignored);
    });

    testWithGame<ArrowOutGame>(
      'playing the solution wins with 3 stars, animations finish',
      () => ArrowOutGame(_setup(14)),
      (game) async {
        game.update(0.016);
        expect(game.cell, greaterThan(1));
        expect(game.board.puzzle.stones, isNotEmpty);
        for (final id in game.board.puzzle.solution) {
          final move = game.tapBlock(id).move;
          expect(move == ArrowMove.exit || move == ArrowMove.park, isTrue);
          game.update(0.05);
          // Draws mid-animation without throwing.
          game.render(Canvas(PictureRecorder()));
        }
        expect(game.result.value?.won, isTrue);
        expect(game.result.value?.stars, 3);
        for (var i = 0; i < 40; i++) {
          game.update(0.05);
        }
        expect(game.flights, isEmpty);
        expect(game.bursts, isEmpty);
        expect(game.lag.every((l) => l == 0), isTrue);
      },
    );
  });
}
