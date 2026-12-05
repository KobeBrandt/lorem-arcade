import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/pass_and_play.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/glyph_glow/glyph_glow_game.dart';
import 'package:lorem_arcade/games/glyph_glow/glyph_glow_generator.dart';
import 'package:lorem_arcade/games/glyph_glow/glyph_glow_model.dart';
import 'package:lorem_arcade/games/glyph_glow/glyph_glow_solver.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// A 3x3 plus sign in one ink:
///
///     . # .
///     # # #
///     . # .
GlyphPuzzle _plus() => GlyphPuzzle(
  cols: 3,
  rows: 3,
  inks: 1,
  solution: const [0, 1, 0, 1, 1, 1, 0, 1, 0],
);

List<int> _bits(List<Set<int>> cells) => [
  for (final values in cells) values.fold(0, (mask, v) => mask | (1 << v)),
];

/// Every (row, col) of [puzzle] with the given solution [value].
Iterable<(int, int)> _cellsOf(GlyphPuzzle puzzle, bool Function(int) value) => [
  for (var r = 0; r < puzzle.rows; r++)
    for (var c = 0; c < puzzle.cols; c++)
      if (value(puzzle.valueAt(r, c))) (r, c),
];

void main() {
  group('Clues', () {
    test('runs of one ink need a gap, runs of two inks may touch', () {
      expect(glyphLineClues([0, 1, 1, 0, 1]), const [
        GlyphClue(2, 1),
        GlyphClue(1, 1),
      ]);
      expect(glyphLineClues([1, 1, 2, 0, 2]), const [
        GlyphClue(2, 1),
        GlyphClue(1, 2),
        GlyphClue(1, 2),
      ]);
      expect(glyphLineClues([0, 0, 0]), isEmpty);
    });

    test('a puzzle builds the clues of every row and column', () {
      final p = _plus();
      expect(p.rowClues[1], const [GlyphClue(3, 1)]);
      expect(p.colClues[0], const [GlyphClue(1, 1)]);
      expect(p.litCount, 5);
      expect(p.widestRowClue, 1);
    });
  });

  group('Line solver', () {
    test('overlap fixes the middle of a long run', () {
      final all = _bits(List.filled(5, {0, 1}));
      final out = solveGlyphLine(const [GlyphClue(4, 1)], all)!;
      expect(out.sublist(1, 4), everyElement(1 << 1));
      expect(out.first, (1 << 0) | (1 << 1));
    });

    test('two runs of one ink fill a line of three with a gap', () {
      final all = _bits(List.filled(3, {0, 1}));
      final out = solveGlyphLine(const [
        GlyphClue(1, 1),
        GlyphClue(1, 1),
      ], all)!;
      expect(out, [2, 1, 2]);
    });

    test('runs of two inks may touch, so a line of two is fixed', () {
      final all = _bits(List.filled(2, {0, 1, 2}));
      final out = solveGlyphLine(const [
        GlyphClue(1, 1),
        GlyphClue(1, 2),
      ], all)!;
      expect(out, [1 << 1, 1 << 2]);
    });

    test('a line that cannot fit its runs is a clash', () {
      final all = _bits(List.filled(2, {0, 1}));
      expect(solveGlyphLine(const [GlyphClue(3, 1)], all), isNull);
    });

    test('the grid solver finds a picture with one answer', () {
      final p = _plus();
      expect(
        solveGlyphByLines(
          cols: 3,
          rows: 3,
          inks: 1,
          rowClues: p.rowClues,
          colClues: p.colClues,
        ),
        p.solution,
      );
    });

    test('the grid solver gives up on a picture with two answers', () {
      // A diagonal pair: the other diagonal has the same clues.
      final p = GlyphPuzzle(
        cols: 2,
        rows: 2,
        inks: 1,
        solution: const [1, 0, 0, 1],
      );
      expect(
        solveGlyphByLines(
          cols: 2,
          rows: 2,
          inks: 1,
          rowClues: p.rowClues,
          colClues: p.colClues,
        ),
        isNull,
      );
    });
  });

  group('Levels', () {
    test('the same level is always the same picture', () {
      for (final level in [1, 12, 30, 44]) {
        expect(
          buildGlyphPuzzle(level).solution,
          buildGlyphPuzzle(level).solution,
        );
      }
      expect(buildGlyphPuzzle(2).solution, isNot(buildGlyphPuzzle(3).solution));
    });

    test('levels 1-30 are solved by line logic alone, so one answer', () {
      final watch = Stopwatch()..start();
      for (var level = 1; level <= 30; level++) {
        final p = buildGlyphPuzzle(level);
        final solved = solveGlyphByLines(
          cols: p.cols,
          rows: p.rows,
          inks: p.inks,
          rowClues: p.rowClues,
          colClues: p.colClues,
        );
        expect(solved, p.solution, reason: 'level $level');
        for (final clues in p.rowClues) {
          expect(clues.length, lessThanOrEqualTo(glyphMaxRuns(p.cols)));
        }
        for (final clues in p.colClues) {
          expect(clues.length, lessThanOrEqualTo(glyphMaxRuns(p.rows)));
        }
      }
      watch.stop();
      // ignore: avoid_print
      print('Built and solved levels 1-30 in ${watch.elapsedMilliseconds} ms');
    });

    test('pictures are mirrored glyphs that use every ink', () {
      for (var level = 1; level <= 40; level++) {
        final p = buildGlyphPuzzle(level);
        for (var r = 0; r < p.rows; r++) {
          for (var c = 0; c < p.cols; c++) {
            expect(p.valueAt(r, c), p.valueAt(r, p.cols - 1 - c));
          }
        }
        expect(p.solution.toSet(), {
          for (var ink = 0; ink <= p.inks; ink++) ink,
        }, reason: 'level $level');
      }
    });

    test('grids grow and inks come in at their levels', () {
      expect(glyphParams(1).inks, 1);
      expect(glyphParams(glyphTwoInksFrom - 1).inks, 1);
      expect(glyphParams(glyphTwoInksFrom).inks, 2);
      expect(glyphParams(glyphThreeInksFrom).inks, 3);
      for (var level = 1; level < glyphEndlessFrom; level++) {
        final a = glyphParams(level);
        final b = glyphParams(level + 1);
        expect(b.cols * b.rows, greaterThanOrEqualTo(a.cols * a.rows));
      }
      expect(glyphParams(500).cols, glyphParams(glyphEndlessFrom).cols);
    });
  });

  group('Board', () {
    test('a right guess sticks, a wrong one is a slip with the truth', () {
      final board = GlyphBoard(_plus());
      expect(board.mark(0, 1, 1), GlyphOutcome.right);
      expect(board.at(0, 1), 1);
      expect(board.mark(0, 1, 1), GlyphOutcome.ignored);
      expect(board.at(0, 0), glyphBlank); // row 0 is done, so crossed
      expect(board.mark(2, 0, 1), GlyphOutcome.slip);
      expect(board.at(2, 0), glyphBlank);
      expect(board.slips, 1);
      expect(board.mark(2, 2, glyphBlank), GlyphOutcome.right);
      expect(board.mark(-1, 0, 1), GlyphOutcome.ignored);
      expect(board.mark(0, 3, 1), GlyphOutcome.ignored);
      expect(board.slips, 1);
    });

    test('a finished line crosses out its other cells', () {
      final board = GlyphBoard(_plus());
      board.mark(0, 1, 1);
      expect(board.rowDone(0), isTrue);
      expect(board.at(0, 0), glyphBlank);
      expect(board.at(0, 2), glyphBlank);
      expect(board.at(1, 0), isNull);
    });

    test('the last lit cell solves the board', () {
      final p = _plus();
      final board = GlyphBoard(p);
      final lit = _cellsOf(p, (v) => v != glyphBlank).toList();
      for (final (r, c) in lit.take(lit.length - 1)) {
        expect(board.mark(r, c, 1), GlyphOutcome.right);
      }
      expect(board.solved, isFalse);
      expect(board.mark(lit.last.$1, lit.last.$2, 1), GlyphOutcome.solved);
      expect(board.solved, isTrue);
      expect(board.at(2, 2), glyphBlank);
    });

    test('stars come from the slips', () {
      expect(glyphStars(0), 3);
      expect(glyphStars(1), 2);
      expect(glyphStars(2), 2);
      expect(glyphStars(3), 1);
      expect(glyphStars(30), 1);
    });
  });

  group('GlyphGlowGame', () {
    test('status, tools and progress', () {
      final game = GlyphGlowGame(_setup(1));
      final p = game.puzzle;
      expect(game.status.value, 'Lit 0/${p.litCount} · Slips 0');
      expect(game.hasProgress, isFalse);
      final blank = _cellsOf(p, (v) => v == glyphBlank).first;
      game.markCell(blank.$1, blank.$2); // the light tool on a blank cell
      expect(game.hasProgress, isTrue);
      expect(game.status.value, 'Lit 0/${p.litCount} · Slips 1');
      game.pickTool(glyphBlank);
      expect(game.tool.value, glyphBlank);
      game.pickTool(2); // level 1 has one ink
      expect(game.tool.value, glyphBlank);
      expect(game.semanticsSummary, contains('tool: cross'));
    });

    test('lighting the glyph with three slips wins one star', () {
      final game = GlyphGlowGame(_setup(4));
      final p = game.puzzle;
      for (final (r, c) in _cellsOf(p, (v) => v == glyphBlank).take(3)) {
        game.markCell(r, c);
      }
      for (final (r, c) in _cellsOf(p, (v) => v != glyphBlank)) {
        game.markCell(r, c);
      }
      expect(game.result.value?.won, isTrue);
      expect(game.result.value?.stars, 1);
    });

    test('multi-ink levels need the matching ink', () {
      final game = GlyphGlowGame(_setup(glyphThreeInksFrom));
      final p = game.puzzle;
      expect(p.inks, 3);
      for (final (r, c) in _cellsOf(p, (v) => v != glyphBlank)) {
        game.pickTool(p.valueAt(r, c));
        game.markCell(r, c);
      }
      expect(game.result.value?.stars, 3);
      expect(game.markCell(0, 0), GlyphOutcome.ignored);
    });

    testWithGame<GlyphGlowGame>(
      'a drag lights one straight line and stops at a slip',
      () => GlyphGlowGame(_setup(1)),
      (game) async {
        game.update(0.016);
        expect(game.cell, greaterThan(1));
        // Drag along a fully lit row.
        final p = game.puzzle;
        final row = [
          for (var r = 0; r < p.rows; r++)
            if (p.rowClues[r].length == 1 && p.rowClues[r][0].length == p.cols)
              r,
        ].first;
        final from = game.cellRect(row, 0).center;
        final to = game.cellRect(row, p.cols - 1).center;
        expect(game.beginStroke(from), isTrue);
        // Drifting a little off the row still paints the row.
        game.moveStroke(to.translate(0, game.cell * 0.3));
        game.endStroke();
        expect(game.board.rowDone(row), isTrue);
        expect(game.board.slips, 0);
      },
    );

    testWithGame<GlyphGlowGame>(
      'screen reader nodes read clues and mark cells',
      () => GlyphGlowGame(_setup(glyphTwoInksFrom)),
      (game) async {
        game.update(0.016);
        final nodes = game.semanticsNodes;
        final p = game.puzzle;
        expect(nodes.length, p.rows + p.cols + p.cellCount);
        expect(nodes.first.label, startsWith('Row 1 clues: '));
        final cell = nodes.firstWhere(
          (n) => n.label.startsWith('Row 1, column 1'),
        );
        expect(cell.label, contains('unknown'));
        cell.onTap!();
        expect(game.board.isKnown(0, 0), isTrue);
        expect(game.semanticsNodes.last.label, isNot(contains('slip, slip')));
        final canvas = Canvas(PictureRecorder());
        game.render(canvas); // draws without throwing
      },
    );
  });

  group('Two players', () {
    test('the turn score counts slips and time until the solve', () {
      final game = GlyphGlowGame(_setup(4));
      final p = game.puzzle;
      final blank = _cellsOf(p, (v) => v == glyphBlank).first;
      game.markCell(blank.$1, blank.$2);
      game.update(0.5);
      // A long hitch (the app coming back) counts as one second at most.
      game.update(30);
      for (final (r, c) in _cellsOf(p, (v) => v != glyphBlank)) {
        game.markCell(r, c);
      }
      game.update(5); // after the solve the clock stops
      final run = game.turnScore as SolveRun;
      expect(run.slips, 1);
      expect(run.tenths, 15);
    });

    testWithGame<GlyphGlowGame>(
      'the board sits high on a tall phone, with room below it',
      () => GlyphGlowGame(_setup(4)),
      (game) async {
        game.onGameResize(Vector2(360, 640));
        final above = game.colClueRect(0).top;
        final below = 640 - game.gridRect.bottom;
        expect(above, greaterThanOrEqualTo(GlyphGlowGame.pad));
        expect(above, lessThan(below));
        // One-ink row clues are narrower than a cell each, so the grid
        // gets the width.
        expect(game.rowClueSlot, lessThan(game.clueSlot));
        expect(game.rowClueRect(0).left, greaterThanOrEqualTo(0));
      },
    );
  });
}
