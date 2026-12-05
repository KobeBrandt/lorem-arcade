import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/star_stitch/star_stitch_board.dart';
import 'package:lorem_arcade/games/star_stitch/star_stitch_game.dart';
import 'package:lorem_arcade/games/star_stitch/star_stitch_level.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// A 3x2 sky with every cell a star, start top left:
///
///     0 1 2
///     3 4 5
StitchLevel _small({int? end, List<int> numbered = const []}) => StitchLevel(
  cols: 3,
  rows: 2,
  stars: const {0, 1, 2, 3, 4, 5},
  start: 0,
  end: end,
  numbered: numbered,
  solution: const [0, 3, 4, 1, 2, 5],
);

void main() {
  group('Levels', () {
    test('the same level number always builds the same sky', () {
      final a = buildStitchLevel(12), b = buildStitchLevel(12);
      expect(a.stars, b.stars);
      expect(a.solution, b.solution);
      expect(a.start, b.start);
    });

    test('grids grow from 4x4 to 7x7', () {
      expect(stitchSizeForLevel(1), (4, 4));
      expect(stitchSizeForLevel(5), (4, 5));
      expect(stitchSizeForLevel(9), (5, 5));
      expect(stitchSizeForLevel(200), (7, 7));
    });

    test('rules join at their levels', () {
      expect(buildStitchLevel(stitchEndFromLevel - 1).end, isNull);
      expect(buildStitchLevel(stitchEndFromLevel).end, isNotNull);
      expect(buildStitchLevel(stitchOrderFromLevel - 1).numbered, isEmpty);
      expect(buildStitchLevel(stitchOrderFromLevel).numbered.length, 2);
      expect(buildStitchLevel(stitchThreeNumbersFromLevel).numbered.length, 3);
    });

    test('levels 1 to 60 are winnable: replaying the solution wins', () {
      for (var n = 1; n <= 60; n++) {
        final level = buildStitchLevel(n);
        final path = level.solution;
        expect(path.first, level.start, reason: 'level $n start');
        expect(path.toSet(), level.stars, reason: 'level $n stars');
        expect(path.length, level.stars.length, reason: 'level $n repeats');
        expect(level.stars.length, greaterThanOrEqualTo(4));
        if (level.end != null) expect(path.last, level.end);
        final board = StitchBoard(level);
        for (final cell in path.skip(1)) {
          expect(board.tap(cell), StitchMove.linked, reason: 'level $n');
        }
        expect(board.solved, isTrue, reason: 'level $n');
        expect(stitchStars(board.stepBacks), 3);
      }
    });

    test('levels get bigger skies', () {
      final first = buildStitchLevel(1).stars.length;
      final later = buildStitchLevel(40).stars.length;
      expect(later, greaterThan(first));
    });
  });

  group('StitchBoard', () {
    test('only a star next to the line end links', () {
      final board = StitchBoard(_small());
      expect(board.tap(2), StitchMove.ignored); // too far
      expect(board.tap(1), StitchMove.linked);
      expect(board.head, 1);
      expect(board.tap(1), StitchMove.ignored); // already the end
    });

    test('tapping a linked star steps back to it', () {
      final board = StitchBoard(_small());
      board
        ..tap(1)
        ..tap(2)
        ..tap(5);
      expect(board.tap(1), StitchMove.steppedBack);
      expect(board.path, [0, 1]);
      expect(board.stepBacks, 1);
    });

    test('a drag goes back one star at most', () {
      final board = StitchBoard(_small());
      board
        ..dragOver(1)
        ..dragOver(2);
      expect(board.dragOver(0), StitchMove.ignored); // would cut the line
      expect(board.dragOver(1), StitchMove.steppedBack);
      expect(board.path, [0, 1]);
    });

    test('the end star links only last', () {
      final board = StitchBoard(_small(end: 5));
      board
        ..tap(1)
        ..tap(2);
      expect(board.tap(5), StitchMove.blocked);
      board.tap(0); // back to the start
      for (final cell in [3, 4, 1, 2]) {
        expect(board.tap(cell), StitchMove.linked);
      }
      expect(board.tap(5), StitchMove.linked);
      expect(board.solved, isTrue);
    });

    test('numbered stars link in order', () {
      final board = StitchBoard(_small(numbered: [4, 2]));
      expect(board.tap(1), StitchMove.linked);
      expect(board.tap(2), StitchMove.blocked); // 2 is number 2
      expect(board.tap(4), StitchMove.linked);
      expect(board.nextNumber, 2);
    });

    test('a won board ignores taps; stars come from step backs', () {
      final board = StitchBoard(_small());
      for (final cell in [3, 4, 1, 2, 5]) {
        board.tap(cell);
      }
      expect(board.solved, isTrue);
      expect(board.tap(0), StitchMove.ignored);
      expect(stitchStars(0), 3);
      expect(stitchStars(stitchTwoStarSteps), 2);
      expect(stitchStars(stitchTwoStarSteps + 1), 1);
    });
  });

  group('StarStitchGame', () {
    testWithGame<StarStitchGame>(
      'playing the solution wins with 3 stars',
      () => StarStitchGame(_setup(stitchOrderFromLevel)),
      (game) async {
        game.update(0.016);
        expect(game.cell, greaterThan(1));
        expect(game.hasProgress, isFalse);
        for (final cell in game.level.solution.skip(1)) {
          expect(game.tapCell(cell), StitchMove.linked);
        }
        expect(game.result.value?.won, isTrue);
        expect(game.result.value?.stars, 3);
        expect(game.tapCell(game.level.start), StitchMove.ignored);
      },
    );

    testWithGame<StarStitchGame>(
      'step backs lower the stars',
      () => StarStitchGame(_setup(1)),
      (game) async {
        game.update(0.016);
        final path = game.level.solution;
        for (var i = 0; i < stitchTwoStarSteps + 1; i++) {
          game
            ..tapCell(path[1])
            ..tapCell(path.first);
        }
        expect(game.board.stepBacks, stitchTwoStarSteps + 1);
        expect(game.hasProgress, isTrue);
        for (final cell in path.skip(1)) {
          game.tapCell(cell);
        }
        expect(game.result.value?.stars, 1);
      },
    );

    testWithGame<StarStitchGame>(
      'screen reader nodes name every star and play it',
      () => StarStitchGame(_setup(stitchThreeNumbersFromLevel)),
      (game) async {
        game.update(0.016);
        final level = game.level;
        final nodes = game.semanticsNodes;
        expect(nodes.length, level.stars.length);
        expect(
          nodes.where((n) => n.label.contains('start star, line end')),
          hasLength(1),
        );
        expect(nodes.where((n) => n.label.contains('end star')), hasLength(1));
        expect(nodes.where((n) => n.label.contains('star 3')), hasLength(1));
        expect(game.semanticsSummary, contains('next numbered star is 1'));
        final next = level.solution[1];
        nodes
            .firstWhere(
              (n) => n.label.startsWith(
                cellName(level.rowOf(next), level.colOf(next)),
              ),
            )
            .onTap!();
        expect(game.board.path, [level.start, next]);
        expect(game.semanticsSummary, startsWith('2 of '));
        final canvas = Canvas(PictureRecorder());
        game.render(canvas); // draws without throwing
      },
    );
  });
}
