import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/isle_link/isle_link_board.dart';
import 'package:lorem_arcade/games/isle_link/isle_link_game.dart';
import 'package:lorem_arcade/games/isle_link/isle_link_generator.dart';
import 'package:lorem_arcade/games/isle_link/isle_link_painter.dart';
import 'package:lorem_arcade/games/isle_link/isle_link_solver.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// A 5x5 puzzle with a crossing and no solution:
///
///     2 . 3 . .      islands 0 (0,0), 1 (0,2)
///     . . . . .
///     3 . . . 1      islands 2 (2,0), 3 (2,4)
///     . . . . .
///     . . 2 . .      island 4 (4,2)
///
/// Edges: 0-1 (h), 0-2 (v), 1-4 (v), 2-3 (h); 1-4 and 2-3 cross at
/// (2,2). Island 3 can only use 2-3, which blocks the only edge of 4.
IsleLinkPuzzle _cross() => IsleLinkPuzzle(
  size: 5,
  islands: const [
    IsleLinkIsland(0, 0, 2),
    IsleLinkIsland(0, 2, 3),
    IsleLinkIsland(2, 0, 3),
    IsleLinkIsland(2, 4, 1),
    IsleLinkIsland(4, 2, 2),
  ],
);

/// A 5x5 chain with one solution, edges 0-1, 1-2, 2-3 = 1, 2, 1:
///
///     1 . 3 . .      islands 0 (0,0), 1 (0,2)
///     . . . . .
///     . . 3 . 1      islands 2 (2,2), 3 (2,4)
IsleLinkPuzzle _chain() => IsleLinkPuzzle(
  size: 5,
  islands: const [
    IsleLinkIsland(0, 0, 1),
    IsleLinkIsland(0, 2, 3),
    IsleLinkIsland(2, 2, 3),
    IsleLinkIsland(2, 4, 1),
  ],
  solution: const [1, 2, 1],
);

/// Two pairs of 1s that can never join: no solution, but every number
/// can be met.
IsleLinkPuzzle _split() => IsleLinkPuzzle(
  size: 5,
  islands: const [
    IsleLinkIsland(0, 0, 1),
    IsleLinkIsland(0, 2, 1),
    IsleLinkIsland(4, 0, 1),
    IsleLinkIsland(4, 2, 1),
  ],
);

int _edge(IsleLinkPuzzle p, int a, int b) =>
    p.edges.indexWhere((e) => (e.a == a && e.b == b) || (e.a == b && e.b == a));

void main() {
  group('Isle Link puzzle', () {
    test('edges join nearest neighbours and know their crossings', () {
      final p = _cross();
      expect(p.edges.length, 4);
      final top = _edge(p, 0, 1);
      final left = _edge(p, 0, 2);
      final down = _edge(p, 1, 4);
      final middle = _edge(p, 2, 3);
      expect([top, left, down, middle].every((e) => e >= 0), isTrue);
      expect(p.edges[top].horizontal, isTrue);
      expect(p.edges[down].horizontal, isFalse);
      expect(p.crossings[down], [middle]);
      expect(p.crossings[middle], [down]);
      expect(p.crossings[top], isEmpty);
      expect(p.edgeFrom(1, 1, 0), down);
      expect(p.edgeFrom(1, 0, -1), top);
      expect(p.edgeFrom(1, -1, 0), -1);
      expect(p.cellsOf(middle).toList(), [(2, 1), (2, 2), (2, 3)]);
      expect(_edge(p, 0, 4), -1); // not in one line
    });
  });

  group('Isle Link generator', () {
    test('the grid grows from 5x5 to 9x9 with more islands', () {
      expect(isleLinkSizeForLevel(1), 5);
      expect(isleLinkSizeForLevel(4), 6);
      expect(isleLinkSizeForLevel(9), 7);
      expect(isleLinkSizeForLevel(16), 8);
      expect(isleLinkSizeForLevel(25), 9);
      expect(isleLinkSizeForLevel(500), isleLinkMaxSize);
      for (var level = 1; level < 60; level++) {
        expect(
          isleLinkSizeForLevel(level + 1),
          greaterThanOrEqualTo(isleLinkSizeForLevel(level)),
        );
        expect(
          isleLinkIslandTarget(level + 1),
          greaterThanOrEqualTo(isleLinkIslandTarget(level)),
        );
      }
      expect(
        generateIsleLinkPuzzle(30).islands.length,
        greaterThan(generateIsleLinkPuzzle(1).islands.length * 3),
      );
    });

    test('the same level always gives the same puzzle', () {
      String key(IsleLinkPuzzle p) =>
          [for (final i in p.islands) '${i.row},${i.col},${i.need}'].join(' ');
      for (final level in [1, 9, 22, 31]) {
        expect(
          key(generateIsleLinkPuzzle(level)),
          key(generateIsleLinkPuzzle(level)),
        );
      }
      expect(
        key(generateIsleLinkPuzzle(2)),
        isNot(key(generateIsleLinkPuzzle(3))),
      );
    });

    test('levels 1-30 follow the rules and have one solution', () {
      final watch = Stopwatch()..start();
      for (var level = 1; level <= 30; level++) {
        final p = generateIsleLinkPuzzle(level);
        expect(p.size, isleLinkSizeForLevel(level));
        for (final island in p.islands) {
          expect(island.need, inInclusiveRange(1, 8));
        }
        // No two islands side by side.
        for (final a in p.islands) {
          for (final b in p.islands) {
            final d = (a.row - b.row).abs() + (a.col - b.col).abs();
            expect(d == 0 || d > 1, isTrue, reason: 'level $level');
          }
        }
        // The stored solution follows every rule.
        final board = IsleLinkBoard(p);
        for (var e = 0; e < p.edges.length; e++) {
          expect(p.solution[e], inInclusiveRange(0, 2));
          board.setBridges(e, p.solution[e]);
          if (p.solution[e] > 0) {
            for (final f in p.crossings[e]) {
              expect(p.solution[f], 0, reason: 'level $level crossing');
            }
          }
        }
        expect(board.solved, isTrue, reason: 'level $level');
        expect(solveIsleLink(p, limit: 3), [p.solution], reason: '$level');
      }
      watch.stop();
      // ignore: avoid_print
      print('Generated levels 1-30 in ${watch.elapsedMilliseconds} ms');
    });

    test('the solver finds the one solution of a known puzzle', () {
      final p = _chain();
      expect(solveIsleLink(p, limit: 5), [p.solution]);
    });

    test('the solver finds every solution of a square of four', () {
      // Four 2s on a square: either side pairs get the double bridges
      // (not connected) or a ring of single bridges (connected): one.
      // Four 3s: a ring with doubles on one pair of opposite sides, two
      // ways round.
      final ring = IsleLinkPuzzle(
        size: 5,
        islands: const [
          IsleLinkIsland(0, 0, 2),
          IsleLinkIsland(0, 2, 2),
          IsleLinkIsland(2, 0, 2),
          IsleLinkIsland(2, 2, 2),
        ],
      );
      expect(solveIsleLink(ring, limit: 5).length, 1);
      final two = IsleLinkPuzzle(
        size: 5,
        islands: const [
          IsleLinkIsland(0, 0, 3),
          IsleLinkIsland(0, 2, 3),
          IsleLinkIsland(2, 0, 3),
          IsleLinkIsland(2, 2, 3),
        ],
      );
      expect(solveIsleLink(two, limit: 5).length, 2);
      expect(solveIsleLink(two, limit: 1).length, 1);
    });

    test('the solver never crosses bridges', () {
      // 1-4 and 2-3 cross, so island 3 (needs 1) must use 2-3 and the
      // vertical edge 1-4 stays empty: island 4 cannot be served.
      expect(solveIsleLink(_cross(), limit: 5), isEmpty);
    });
  });

  group('Isle Link rules', () {
    test('a cycle goes 0, 1, 2, 0 without mistakes', () {
      final p = _chain();
      final board = IsleLinkBoard(p);
      final e = _edge(p, 1, 2);
      expect(board.cycle(e), IsleLinkOutcome.added);
      expect(board.bridgesOn(e), 1);
      expect(board.cycle(e), IsleLinkOutcome.added);
      expect(board.bridgesOn(e), 2);
      expect(board.cycle(e), IsleLinkOutcome.removed);
      expect(board.bridgesOn(e), 0);
      expect(board.mistakes, 0);
      expect(board.cycle(-1), IsleLinkOutcome.ignored);
    });

    test('a second bridge that does not fit clears the pair instead', () {
      final p = _chain();
      final board = IsleLinkBoard(p);
      final e = _edge(p, 0, 1); // island 0 needs 1
      expect(board.cycle(e), IsleLinkOutcome.added);
      expect(board.isSatisfied(0), isTrue);
      expect(board.cycle(e), IsleLinkOutcome.removed);
      expect(board.bridgesOn(e), 0);
      expect(board.mistakes, 0);
    });

    test('over and crossing both count as mistakes', () {
      final p = _cross();
      final board = IsleLinkBoard(p);
      final down = _edge(p, 1, 4);
      final middle = _edge(p, 2, 3);
      expect(board.cycle(middle), IsleLinkOutcome.added);
      expect(board.isSatisfied(3), isTrue);
      expect(board.isBlocked(down), isTrue);
      expect(board.cycle(down), IsleLinkOutcome.crossed);
      expect(board.bridgesOn(down), 0);
      expect(board.mistakes, 1);

      // Island 0 needs 2: fill it, then a first bridge on it is over.
      final top = _edge(p, 0, 1);
      final left = _edge(p, 0, 2);
      board.setBridges(top, 2);
      expect(board.isSatisfied(0), isTrue);
      expect(board.cycle(left), IsleLinkOutcome.over);
      expect(board.isOver(0), isTrue);
      expect(isleLinkIslandState(board, 0), IsleLinkIslandState.over);
      expect(board.mistakes, 2);
      // Stepping on clears it without a new mistake.
      expect(board.cycle(left), IsleLinkOutcome.removed);
      expect(board.isOver(0), isFalse);
      expect(board.mistakes, 2);
    });

    test('all numbers met but split is not solved', () {
      final p = _split();
      final board = IsleLinkBoard(p);
      board.setBridges(_edge(p, 0, 1), 1);
      board.setBridges(_edge(p, 2, 3), 1);
      expect(board.allSatisfied, isTrue);
      expect(board.groups, 2);
      expect(board.solved, isFalse);
    });

    test('stars come from the mistakes', () {
      expect(isleLinkStars(0), 3);
      expect(isleLinkStars(1), 2);
      expect(isleLinkStars(2), 2);
      expect(isleLinkStars(3), 1);
      expect(isleLinkStars(40), 1);
    });
  });

  group('IsleLinkGame', () {
    test('a tap on an island lights the water a bridge can use', () {
      final game = IsleLinkGame(_setup(1))..onGameResize(Vector2(400, 700));
      game.showWays(0);
      expect(game.ways, unorderedEquals(game.puzzle.edgesOf[0]));
      expect(game.isMoving, isTrue);
      expect(game.moves, isEmpty);
      for (var i = 0; i < 20; i++) {
        game.update(0.1);
      }
      expect(game.isMoving, isFalse);
    });

    test('a full island and crossed water take no bridge', () {
      final board = IsleLinkBoard(_cross());
      expect(board.canAdd(2), isTrue);
      board.cycle(3);
      expect(board.canAdd(2), isFalse, reason: 'crossed');
      expect(board.canAdd(3), isFalse, reason: 'island 3 is full');
    });

    test('status, progress and mistakes', () {
      final game = IsleLinkGame(_setup(1));
      final n = game.puzzle.islands.length;
      expect(game.status.value, 'Isles 0/$n · Mistakes 0');
      expect(game.hasProgress, isFalse);
      final e = game.puzzle.solution.indexWhere((b) => b > 0);
      expect(game.cycleEdge(e), IsleLinkOutcome.added);
      expect(game.hasProgress, isTrue);
      expect(game.status.value, startsWith('Isles '));
      expect(game.status.value, endsWith('Mistakes 0'));
      expect(game.result.value, isNull);
    });

    test('a solve with mistakes gives fewer stars', () {
      // The first level whose solution has a bridge that others cross.
      var level = 1;
      late IsleLinkPuzzle p;
      late int built, blocked;
      while (true) {
        p = generateIsleLinkPuzzle(level);
        built =
            [
              for (var e = 0; e < p.edges.length; e++)
                if (p.solution[e] > 0 && p.crossings[e].isNotEmpty) e,
            ].firstOrNull ??
            -1;
        if (built >= 0) break;
        level++;
      }
      blocked = p.crossings[built].first;
      final game = IsleLinkGame(_setup(level));
      for (var k = 0; k < p.solution[built]; k++) {
        expect(game.cycleEdge(built), IsleLinkOutcome.added);
      }
      for (var k = 0; k < 3; k++) {
        expect(game.cycleEdge(blocked), IsleLinkOutcome.crossed);
      }
      expect(game.flashEdge, blocked);
      expect(game.status.value, endsWith('Mistakes 3'));
      for (var e = 0; e < p.edges.length; e++) {
        if (e == built) continue;
        for (var k = 0; k < p.solution[e]; k++) {
          expect(game.cycleEdge(e), IsleLinkOutcome.added);
        }
      }
      expect(game.result.value?.won, isTrue);
      expect(game.result.value?.stars, 1);
    });

    test('the status explains a split when all numbers are met', () {
      final p = _split();
      final game = IsleLinkGame.withPuzzle(_setup(1), p);
      game.cycleEdge(_edge(p, 0, 1));
      expect(game.status.value, 'Isles 2/4 · Mistakes 0');
      game.cycleEdge(_edge(p, 2, 3));
      expect(
        game.status.value,
        'Numbers met, but 2 groups: link them · Mistakes 0',
      );
      expect(game.result.value, isNull);
    });

    testWithGame<IsleLinkGame>(
      'taps and drags find the right edge; the solution wins with 3 stars',
      () => IsleLinkGame(_setup(6)),
      (game) async {
        game.update(0.016);
        expect(game.cell, greaterThan(1));
        final p = game.puzzle;
        for (var e = 0; e < p.edges.length; e++) {
          final edge = p.edges[e];
          // A drag from either island toward the other picks the edge.
          final a = game.islandCenter(edge.a), b = game.islandCenter(edge.b);
          expect(game.edgeToward(edge.a, b), e);
          expect(game.edgeToward(edge.b, a), e);
          // A tap on water only this edge runs over picks it too.
          for (final (row, col) in p.cellsOf(e)) {
            final crossed = p.crossings[e].any(
              (f) => p.cellsOf(f).contains((row, col)),
            );
            if (!crossed) expect(game.edgeAt(game.cellCenter(row, col)), e);
          }
        }
        expect(game.edgeAt(game.islandCenter(0)), -1);
        expect(game.edgeToward(0, game.islandCenter(0)), -1);
        expect(game.islandNear(game.islandCenter(0)), 0);
        expect(game.islandNear(const Offset(-500, -500)), isNull);
        for (var e = 0; e < p.edges.length; e++) {
          for (var k = 0; k < p.solution[e]; k++) {
            expect(game.cycleEdge(e), IsleLinkOutcome.added);
          }
        }
        expect(game.result.value?.won, isTrue);
        expect(game.result.value?.stars, 3);
        expect(game.cycleEdge(0), IsleLinkOutcome.ignored);
      },
    );
  });
}
