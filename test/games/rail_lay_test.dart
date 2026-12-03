import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/games/rail_lay/rail_lay_board.dart';
import 'package:lorem_arcade/games/rail_lay/rail_lay_game.dart';
import 'package:lorem_arcade/games/rail_lay/rail_lay_generator.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// A 3x3 grid with stations of color 0 at the left and right of the
/// middle row:
///
///     . . .
///     A . A
///     . . .
RailPuzzle _row({List<RailKind>? queue}) {
  final terrain = List<int>.filled(9, railOpen);
  terrain[3] = 0;
  terrain[5] = 0;
  final q = queue ?? [RailKind.straight, RailKind.curve, RailKind.straight];
  return RailPuzzle(
    size: 3,
    terrain: terrain,
    colors: 1,
    queue: q,
    plan: List.filled(q.length, null),
    spares: 2,
  );
}

/// Plays the known solution of [puzzle] and returns the board.
RailBoard _playPlan(RailPuzzle puzzle) {
  final board = RailBoard(puzzle);
  for (var i = 0; i < puzzle.queue.length && !board.over; i++) {
    final step = puzzle.plan[i];
    if (step == null) break;
    while (board.turns != step.turns % puzzle.queue[i].rotations) {
      board.rotate();
    }
    final outcome = board.place(step.cell);
    expect(outcome, isNot(RailPlaceOutcome.ignored));
    expect(outcome, isNot(RailPlaceOutcome.clash));
  }
  return board;
}

void main() {
  group('Rail Lay tiles', () {
    test('turning moves the ports clockwise', () {
      expect(railRotate(1 << railNorth, 1), 1 << railEast);
      expect(railRotate(1 << railWest, 1), 1 << railNorth);
      expect(railRotate(0x5, 1), 0xA);
      expect(railRotate(0x3, 4), 0x3);
      expect(const RailPiece(RailKind.straight, 1).ports, 0xA);
      expect(const RailPiece(RailKind.curve, 2).ports, 0xC); // south, west
      expect(const RailPiece(RailKind.tee).ports, 0xE);
      expect(const RailPiece(RailKind.bridge).segments, [0x5, 0xA]);
      expect(
        const RailPiece(RailKind.straight, 0),
        const RailPiece(RailKind.straight, 2),
      );
    });
  });

  group('Rail Lay rules', () {
    test('a straight between the stations links the line', () {
      final board = RailBoard(_row());
      expect(board.layout.linked, 0);
      expect(board.place(3), RailPlaceOutcome.ignored); // station
      board.rotate(); // east-west
      expect(board.place(4), RailPlaceOutcome.linked);
      expect(board.won, isTrue);
      expect(board.tilesLeft, 2);
      expect(railStars(board.tilesLeft, 0, 2), 3);
      expect(board.place(0), RailPlaceOutcome.ignored);
    });

    test('a wrong turn does not link; the queue running out loses', () {
      final board = RailBoard(_row(queue: [RailKind.straight]));
      expect(board.place(4), RailPlaceOutcome.placed); // north-south
      expect(board.won, isFalse);
      expect(board.lostReason, 'Out of track');
      expect(board.place(0), RailPlaceOutcome.ignored);
    });

    test('two colors on one track clash and lose', () {
      final terrain = List<int>.filled(9, railOpen);
      terrain[3] = 0;
      terrain[5] = 1;
      terrain[0] = 0;
      terrain[2] = 1;
      final board = RailBoard(
        RailPuzzle(
          size: 3,
          terrain: terrain,
          colors: 2,
          queue: const [RailKind.straight, RailKind.straight],
          plan: const [null, null],
          spares: 0,
        ),
      );
      board.rotate();
      expect(board.place(4), RailPlaceOutcome.clash);
      expect(board.layout.clash, isTrue);
      expect(board.lostReason, isNotNull);
    });

    test('a bridge keeps crossing lines apart', () {
      final terrain = List<int>.filled(9, railOpen);
      terrain[3] = 0;
      terrain[5] = 0;
      terrain[1] = 1;
      terrain[7] = 1;
      final board = RailBoard(
        RailPuzzle(
          size: 3,
          terrain: terrain,
          colors: 2,
          queue: const [RailKind.bridge],
          plan: const [null],
          spares: 0,
        ),
      );
      expect(board.place(4), RailPlaceOutcome.linked);
      expect(board.layout.linked, 2);
      expect(board.won, isTrue);
    });

    test('the skip throws one tile away, once', () {
      final board = RailBoard(_row());
      expect(board.current, RailKind.straight);
      expect(board.upcoming, [RailKind.curve, RailKind.straight]);
      expect(board.skip(), isTrue);
      expect(board.current, RailKind.curve);
      expect(board.skip(), isFalse);
      expect(board.tilesLeft, 2);
    });

    test('four bends make a loop', () {
      final terrain = List<int>.filled(9, railOpen);
      terrain[8] = 0;
      final pieces = List<RailPiece?>.filled(9, null);
      pieces[0] = const RailPiece(RailKind.curve, 1); // east, south
      pieces[1] = const RailPiece(RailKind.curve, 2); // south, west
      pieces[3] = const RailPiece(RailKind.curve, 0); // north, east
      pieces[4] = const RailPiece(RailKind.curve, 3); // west, north
      final layout = RailLayout(3, terrain, pieces, 1);
      expect(layout.loops, 1);
      pieces[4] = const RailPiece(RailKind.straight);
      expect(RailLayout(3, terrain, pieces, 1).loops, 0);
    });

    test('stars come from the tiles left and loops', () {
      expect(railStars(2, 0, 2), 3);
      expect(railStars(5, 0, 2), 3);
      expect(railStars(1, 0, 2), 2);
      expect(railStars(1, 1, 2), 3);
      expect(railStars(0, 0, 2), 1);
    });
  });

  group('Rail Lay generator', () {
    test('the grid grows from 5x5 to 7x7 and rules come one at a time', () {
      expect(railParamsFor(1).size, 5);
      expect(railParamsFor(1).straightOnly, isTrue);
      expect(railParamsFor(1).kinds, [RailKind.straight]);
      expect(railParamsFor(2).mustTurn, isTrue);
      expect(railParamsFor(2).lines, 1);
      expect(railParamsFor(3).lines, 2);
      expect(railParamsFor(3).decoys, 0);
      expect(railParamsFor(4).decoys, 1);
      expect(railParamsFor(5).tees, 1);
      expect(railParamsFor(8).crosses, 1);
      expect(railParamsFor(11).bridges, isTrue);
      expect(railParamsFor(7).size, 6);
      expect(railParamsFor(15).size, 7);
      expect(railParamsFor(500).size, railMaxSize);
      for (var level = 1; level < 60; level++) {
        final a = railParamsFor(level), b = railParamsFor(level + 1);
        expect(b.size, greaterThanOrEqualTo(a.size));
        expect(b.lines, greaterThanOrEqualTo(a.lines));
        expect(b.decoys, greaterThanOrEqualTo(a.decoys));
      }
    });

    test('the same level always gives the same puzzle', () {
      for (final level in [1, 6, 13, 27]) {
        final a = generateRailPuzzle(level), b = generateRailPuzzle(level);
        expect(a.terrain, b.terrain);
        expect(a.queue, b.queue);
      }
      expect(
        generateRailPuzzle(4).terrain,
        isNot(generateRailPuzzle(5).terrain),
      );
    });

    test('levels 1-30 are won by their known solution with 3 stars', () {
      final watch = Stopwatch()..start();
      for (var level = 1; level <= 30; level++) {
        final p = generateRailPuzzle(level);
        final params = railParamsFor(level);
        expect(p.size, params.size, reason: 'level $level');
        expect(p.colors, params.lines);
        for (var color = 0; color < p.colors; color++) {
          expect(p.terrain.where((t) => t == color).length, 2);
        }
        expect(p.queue.length, p.plan.length);
        expect(p.plan.skip(p.queue.length - p.spares), everyElement(isNull));
        expect(
          p.queue.where((k) => !params.kinds.contains(k)),
          isEmpty,
          reason: 'level $level uses a tile it has not introduced',
        );
        final board = _playPlan(p);
        expect(board.won, isTrue, reason: 'level $level');
        expect(board.tilesLeft, greaterThanOrEqualTo(p.spares));
        expect(railStars(board.tilesLeft, board.layout.loops, p.spares), 3);
      }
      watch.stop();
      // ignore: avoid_print
      print('Generated levels 1-30 in ${watch.elapsedMilliseconds} ms');
    });

    test('new tiles show up in the queue when they are introduced', () {
      expect(generateRailPuzzle(1).queue.toSet(), {RailKind.straight});
      expect(generateRailPuzzle(2).queue, contains(RailKind.curve));
      expect(generateRailPuzzle(5).queue, contains(RailKind.tee));
      expect(generateRailPuzzle(8).queue, contains(RailKind.cross));
      expect(generateRailPuzzle(11).queue, contains(RailKind.bridge));
      expect(generateRailPuzzle(4).terrain, contains(railRock));
    });
  });

  group('RailLayGame', () {
    test('status and progress', () {
      final game = RailLayGame(_setup(1));
      final p = game.board.puzzle;
      expect(game.status.value, 'Lines 0/1 · Tiles ${p.queue.length}');
      expect(game.hasProgress, isFalse);
      expect(game.skipHand(), isTrue);
      expect(game.hasProgress, isTrue);
      expect(game.status.value, 'Lines 0/1 · Tiles ${p.queue.length - 1}');
      expect(game.result.value, isNull);
    });

    testWithGame<RailLayGame>(
      'laying the known solution wins with 3 stars',
      () => RailLayGame(_setup(6)),
      (game) async {
        game.update(0.016);
        expect(game.cell, greaterThan(1));
        expect(game.handRect.width, greaterThanOrEqualTo(48));
        final p = game.board.puzzle;
        final n = p.size;
        for (var i = 0; i < p.queue.length && game.result.value == null; i++) {
          final step = p.plan[i]!;
          while (game.board.turns != step.turns % p.queue[i].rotations) {
            game.rotateHand();
          }
          game.tapCell(step.cell ~/ n, step.cell % n);
        }
        expect(game.result.value?.won, isTrue);
        expect(game.result.value?.stars, 3);
        expect(game.tapCell(0, 0), RailPlaceOutcome.ignored);
      },
    );

    test('laying everything in one corner runs out of track', () {
      final game = RailLayGame(_setup(3));
      final n = game.board.size;
      var guard = 0;
      while (game.result.value == null && guard++ < 200) {
        // First empty open cell far from any plan: just the first free one.
        final cell = game.board.pieces.indexed
            .firstWhere((e) => game.board.canPlace(e.$1))
            .$1;
        game.tapCell(cell ~/ n, cell % n);
      }
      expect(game.result.value, isNotNull);
    });
  });
}
