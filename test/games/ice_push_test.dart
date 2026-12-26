import 'dart:math';

import 'package:flame/components.dart' show Vector2;
import 'package:flame/game.dart' show GameWidget;
import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_board.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_game.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_generator.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_solver.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/finders.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// Builds a puzzle from rows of text: `.` ice, `~` rough, `#` rock,
/// `O` hole, `P` skater, `C` crate (color 0), `D` crate (color 1),
/// `g` goal (color 0) on ice, `h` goal (color 1) on ice.
IcePushPuzzle _parse(List<String> lines, {int par = 0}) {
  final cols = lines.first.length;
  final tiles = <IceTile>[];
  final crates = <IceCrate>[];
  final goals = <int, int>{};
  var player = -1;
  for (var r = 0; r < lines.length; r++) {
    for (var c = 0; c < cols; c++) {
      final i = r * cols + c;
      final ch = lines[r][c];
      tiles.add(switch (ch) {
        '~' => IceTile.rough,
        '#' => IceTile.rock,
        'O' => IceTile.hole,
        _ => IceTile.ice,
      });
      if (ch == 'P') player = i;
      if (ch == 'C') crates.add(IceCrate(i, 0));
      if (ch == 'D') crates.add(IceCrate(i, 1));
      if (ch == 'g') goals[i] = 0;
      if (ch == 'h') goals[i] = 1;
    }
  }
  return IcePushPuzzle(
    terrain: IceTerrain(cols: cols, rows: lines.length, tiles: tiles),
    start: IceState(player, crates, 0),
    goals: goals,
    par: par,
    colors: goals.values.toSet().length,
  );
}

/// [p] with a lock on the crates starting on [crates], opened by a crate
/// of the key ring's color on [ring].
IcePushPuzzle _withLock(IcePushPuzzle p, int ring, Set<int> crates) =>
    IcePushPuzzle(
      terrain: IceTerrain(
        cols: p.cols,
        rows: p.rows,
        tiles: p.terrain.tiles,
        lock: IceLock(ring: ring, ringColor: p.goals[ring]!, crates: crates),
      ),
      start: p.start,
      goals: p.goals,
      par: p.par,
      colors: p.colors,
    );

/// Breadth-first search that knows a board by its full text.
int _fewestMoves(IcePushPuzzle puzzle) {
  String text(IceState s) =>
      '${s.player} ${[for (final c in s.crates) '${c.cell}/${c.color}']} '
      '${s.filled} ${s.open}';
  var front = [puzzle.start];
  final seen = {text(puzzle.start)};
  for (var moves = 0; front.isNotEmpty; moves++) {
    if (front.any(puzzle.isWon)) return moves;
    front = [
      for (final state in front)
        for (final slide in Slide.values)
          if (puzzle.terrain.move(state, slide)?.after case final after?
              when seen.add(text(after)))
            after,
    ];
  }
  return -1;
}

IcePushGame _open(int level) =>
    IcePushGame(_setup(level))..onGameResize(Vector2(400, 700));

void _settle(IcePushGame game) {
  for (var i = 0; i < 100 && game.isMoving; i++) {
    game.update(0.1);
  }
}

const int _stuckLevel = 12;

/// A game of level [_stuckLevel] with a crate stuck for good, after moves a
/// player could make.
IcePushGame _stuckGame() {
  for (var seed = 0; seed < 100; seed++) {
    final random = Random(seed);
    final game = _open(_stuckLevel);
    for (var i = 0; i < 30 && game.result.value == null; i++) {
      game.playNow(Slide.values[random.nextInt(Slide.values.length)]);
      final board = game.board;
      if (solveIcePush(board.puzzle, from: board.state) == null) return game;
    }
  }
  throw StateError('no stuck board found');
}

void main() {
  group('Ice Push rules', () {
    test('the skater slides to the edge or a rock', () {
      final p = _parse(['P...#.', '......']);
      final t = p.terrain;
      expect(t.move(p.start, Slide.right)!.after.player, 3);
      expect(t.move(p.start, Slide.down)!.after.player, 6);
      expect(t.move(p.start, Slide.up), isNull);
      expect(t.move(p.start, Slide.left), isNull);
    });

    test('rough stops the skater on it', () {
      final p = _parse(['P.~...']);
      expect(p.terrain.move(p.start, Slide.right)!.after.player, 2);
    });

    test('a kicked crate slides on its own; the skater stays', () {
      final p = _parse(['P..C..#.']);
      final move = p.terrain.move(p.start, Slide.right)!;
      expect(move.after.player, 2);
      expect(move.crateFrom, 3);
      expect(move.crateTo, 5);
      expect(move.after.crates.single.cell, 5);
    });

    test('a crate against a wall does not move; the skater still slides', () {
      final p = _parse(['P..C#']);
      final move = p.terrain.move(p.start, Slide.right)!;
      expect(move.after.player, 2);
      expect(move.kicked, isFalse);
      expect(p.terrain.move(move.after, Slide.right), isNull);
    });

    test('a crate stops on rough and kicks from rough do not happen', () {
      final p = _parse(['PC..~..']);
      final move = p.terrain.move(p.start, Slide.right)!;
      expect(move.after.crates.single.cell, 4);
      final q = _parse(['P~C...']);
      final stop = q.terrain.move(q.start, Slide.right)!;
      expect(stop.after.player, 1);
      expect(stop.kicked, isFalse);
    });

    test('an open hole blocks the skater and swallows a crate', () {
      final p = _parse(['P.O.', 'C...', '....', 'O...']);
      final t = p.terrain;
      expect(t.move(p.start, Slide.right)!.after.player, 1);
      // Kick the crate down into the hole at the bottom left.
      final kick = t.move(p.start, Slide.down)!;
      expect(kick.fell, isTrue);
      expect(kick.after.crates, isEmpty);
      expect(kick.after.filled, 2); // second hole in cell order
      // The filled hole is ice now: the skater slides over it.
      expect(t.move(kick.after, Slide.down)!.after.player, 12);
    });

    test('colored crates only count on goals of their color', () {
      final p = _parse(['PCD', 'hg.']);
      expect(
        p.isWon(IceState(0, const [IceCrate(3, 1), IceCrate(4, 0)], 0)),
        isTrue,
      );
      expect(
        p.isWon(IceState(0, const [IceCrate(3, 0), IceCrate(4, 1)], 0)),
        isFalse,
      );
    });

    test('the solver finds the fewest moves', () {
      // Up to the corner, then right: the skater stops next to the crate
      // and kicks it onto the goal at the edge.
      final p = _parse(['..C.g', 'P....']);
      expect(solveIcePush(p), [Slide.up, Slide.right]);
      expect(solveIcePush(_parse(['P.C#g'])), isNull);
    });

    test('a crate in the first corner is no filled hole', () {
      const corner = IceCrate(0, 0), other = IceCrate(9, 0);
      final hole = IceState(5, const [other], 1);
      expect(IceState(5, const [corner, other], 0).key, isNot(hole.key));
    });

    test('the largest key is exact in a browser', () {
      final crates = [for (var i = 0; i < 4; i++) IceCrate(80 + i, 3)];
      final key = IceState(80, crates, 3, open: true).key;
      expect(key, lessThan(1 << 53));
    });

    test('par is the fewest moves where two boards once shared a key', () {
      for (final level in [193, 194, 435, 706, 718]) {
        final puzzle = generateIcePush(level);
        expect(puzzle.par, _fewestMoves(puzzle), reason: 'level $level');
      }
    });

    test('stars compare moves with par', () {
      expect(icePushStars(5, 5), 3);
      expect(icePushStars(8, 5), 2);
      expect(icePushStars(9, 5), 1);
      expect(icePushStars(2, 3), 3);
    });

    test('the board counts undone moves', () {
      final board = IcePushBoard(_parse(['P..C..g']));
      expect(board.play(Slide.left), isNull);
      expect(board.moves, 0);
      expect(board.play(Slide.right), isNotNull);
      expect(board.moves, 1);
      expect(board.undo(), isTrue);
      expect(board.state.player, 0);
      expect(board.moves, 1);
      expect(board.undo(), isFalse);
    });
  });

  group('Ice Push levels', () {
    test('rules come one at a time', () {
      for (var l = 1; l < iceRoughFrom; l++) {
        final r = icePushRecipe(l);
        expect((r.crates, r.rough, r.holes, r.colors), (1, 0, 0, 1));
      }
      expect(icePushRecipe(iceRoughFrom).rough, greaterThan(0));
      expect(icePushRecipe(iceRoughFrom).crates, 1);
      expect(icePushRecipe(iceTwoCratesFrom).crates, 2);
      expect(icePushRecipe(iceTwoCratesFrom).holes, 0);
      expect(icePushRecipe(iceHolesFrom).holes, 1);
      expect(icePushRecipe(iceHolesFrom).crates, 1);
      expect(icePushRecipe(iceHolesFrom).colors, 1);
      expect(icePushRecipe(iceColorsFrom).colors, 2);
      for (var l = 1; l < 60; l++) {
        expect(
          icePushRecipe(l + 1).minPar,
          greaterThanOrEqualTo(icePushRecipe(l).minPar),
        );
      }
    });

    test('the same level always gives the same board', () {
      for (final level in [1, 9, 24]) {
        final a = generateIcePush(level);
        final b = generateIcePush(level);
        expect(a.terrain.tiles, b.terrain.tiles);
        expect(a.start.key, b.start.key);
        expect(a.goals, b.goals);
        expect(a.par, b.par);
      }
      expect(
        generateIcePush(5).terrain.tiles,
        isNot(generateIcePush(6).terrain.tiles),
      );
    });

    test('par stays in one range after level 100', () {
      final late = [
        for (var level = 100; level < 130; level++) level,
        for (var level = 199; level < 1000; level += 41) level,
        240,
        863,
      ];
      for (final level in late) {
        final par = generateIcePush(level).par;
        expect(par, inInclusiveRange(16, 30), reason: 'level $level');
      }
    });

    test('levels 1-30 are solvable in exactly par moves and get harder', () {
      final watch = Stopwatch()..start();
      final pars = <int>[];
      for (var level = 1; level <= 30; level++) {
        final p = generateIcePush(level);
        final recipe = icePushRecipe(level);
        expect(p.isWon(p.start), isFalse, reason: 'level $level');
        expect(p.goals.length, recipe.crates, reason: 'level $level');
        expect(p.terrain.holes.length, recipe.holes, reason: 'level $level');
        final path = solveIcePush(p, maxStates: 1000000);
        expect(path, isNotNull, reason: 'level $level');
        expect(path!.length, p.par, reason: 'level $level');
        // Nothing shorter: BFS to depth par - 1 finds no win.
        final shorter = exploreIcePush(
          p.terrain,
          p.start,
          maxDepth: p.par - 1,
          maxStates: 1000000,
          stopAt: p.isWon,
        );
        expect(shorter.any((n) => p.isWon(n.state)), isFalse);
        // Replaying the path wins only at the last move.
        var s = p.start;
        for (var i = 0; i < path.length; i++) {
          s = p.terrain.move(s, path[i])!.after;
          expect(p.isWon(s), i == path.length - 1, reason: 'level $level');
        }
        pars.add(p.par);
      }
      watch.stop();
      // ignore: avoid_print
      print('Ice Push 1-30 pars $pars in ${watch.elapsedMilliseconds} ms');
      expect(pars.take(3).every((par) => par <= 4), isTrue);
      expect(pars.sublist(25).every((par) => par >= 15), isTrue);
      final early = pars.take(10).reduce((a, b) => a + b);
      final late = pars.skip(20).reduce((a, b) => a + b);
      expect(late, greaterThan(early * 2));
    });
  });

  group('Ice Push game', () {
    testWithGame<IcePushGame>(
      'playing the solution wins with 3 stars',
      () => IcePushGame(_setup(8)),
      (game) async {
        game.update(0.016);
        expect(game.cell, greaterThan(1));
        final p = game.board.puzzle;
        expect(game.status.value, 'Moves 0 · Par ${p.par} · Goals 0/2');
        expect(game.hasProgress, isFalse);
        final path = solveIcePush(p)!;
        for (final slide in path) {
          expect(game.playNow(slide), isNotNull);
        }
        expect(game.result.value?.won, isTrue);
        expect(game.result.value?.stars, 3);
        expect(game.status.value, startsWith('Moves ${p.par} · Par ${p.par}'));
      },
    );

    testWithGame<IcePushGame>(
      'slides animate and undo does not refund moves',
      () => IcePushGame(_setup(3)),
      (game) async {
        game.update(0.016);
        final p = game.board.puzzle;
        final path = solveIcePush(p)!;
        game.slide(path.first);
        expect(game.animating, isNotNull);
        expect(game.board.moves, 1);
        for (var i = 0; i < 100 && game.animating != null; i++) {
          game.update(0.016);
        }
        expect(game.animating, isNull);
        expect(game.hasProgress, isTrue);
        game.undo();
        expect(game.board.state.key, p.start.key);
        expect(game.board.moves, 1);
        for (final slide in path) {
          game.playNow(slide);
        }
        expect(game.result.value?.won, isTrue);
        final moves = p.par + 1;
        expect(game.result.value?.stars, icePushStars(moves, p.par));
      },
    );
  });

  group('Ice Push hints', () {
    for (var level = 1; level <= 30; level++) {
      test('hints alone solve level $level in par moves for 2 stars', () async {
        final game = _open(level);
        for (var i = 0; i < 100 && game.result.value == null; i++) {
          expect(await game.hint(), isTrue);
          _settle(game);
        }
        expect(game.board.moves, game.board.puzzle.par);
        expect(game.result.value?.stars, 2);
      });
    }

    test('one hint brings a stuck board back to one that can be won', () async {
      final game = _stuckGame();
      final undone = game.board.path;
      expect(await game.hint(), isTrue);
      final state = game.board.state;
      expect(solveIcePush(game.board.puzzle, from: state), isNotNull);
      expect(game.board.path.length, lessThanOrEqualTo(undone.length));
      expect(game.status.value, startsWith('A crate was stuck · Went back '));
      expect(game.hintWords, startsWith('a crate was stuck, went back '));
      expect(game.hintsUsed, 1);
    });

    test('a saved level opens with the same board and hints', () async {
      final game = _stuckGame();
      await game.hint();
      final again = _open(_stuckLevel);
      expect(again.replay(game.moves), isTrue);
      expect(again.board.state.key, game.board.state.key);
      expect(again.board.moves, game.board.moves);
      expect(again.hintsUsed, 1);
      for (var i = 0; i < 100 && again.result.value == null; i++) {
        await again.hint();
        _settle(again);
      }
      expect(again.result.value!.stars, lessThanOrEqualTo(2));
    });

    test('a hint for a board that changed meanwhile is dropped', () async {
      final game = _open(8);
      final hint = game.hint();
      final way = solveIcePush(game.board.puzzle)!;
      game.playNow(way.first);
      expect(await hint, isFalse);
      expect(game.hintsUsed, 0);
      expect(game.board.moves, 1);
    });

    test('a second tap during the search gives no second hint', () async {
      final game = _open(8);
      final hint = game.hint();
      expect(await game.hint(), isFalse);
      expect(await hint, isTrue);
      expect(game.hintsUsed, 1);
    });

    test('a level closed during the search stays closed', () async {
      final game = _open(8);
      final hint = game.hint();
      game.disposeNotifiers();
      expect(await hint, isFalse);
    });

    testWidgets('the H key and the button give a hint', (tester) async {
      SharedPreferences.setMockInitialValues({
        'hint_seen_${ArcadeGame.icePush.id}': true,
      });
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        MaterialApp(
          home: ArcadeLevelScreen(
            game: ArcadeGame.icePush,
            progress: Progress(prefs),
            settings: Settings(prefs),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      final game =
          tester
                  .widget<GameWidget<ArcadeLevelGame>>(
                    find.byType(GameWidget<ArcadeLevelGame>),
                  )
                  .game!
              as IcePushGame;
      Future<void> waitForHint(int count) async {
        for (var i = 0; i < 100 && game.hintsUsed < count; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(game.hintsUsed, count);
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await waitForHint(1);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(byTooltip('Hint, 1 used'));
      await waitForHint(2);
      await tester.pumpWidget(const SizedBox());
    });

    test('a won board has no hint', () {
      final puzzle = _parse(['P.', 'Cg']);
      final won = IceState(0, const [IceCrate(3, 0)], 0);
      expect(findIceHint((puzzle, [won])), isNull);
    });

    test('a board that could never be won has no hint', () {
      final puzzle = _parse(['P#g', '##C']);
      expect(findIceHint((puzzle, [puzzle.start])), isNull);
    });

    for (final code in ['h9 0', 'h', 'hx y', 'h0 9']) {
      test('a broken saved hint "$code" is refused', () {
        expect(_open(8).replay([code]), isFalse);
      });
    }
  });

  group('Ice Push remix (key ring, from Bolt Out)', () {
    // Skater top left, crate C next to it, key ring g at the end of the
    // row. The locked crate D sits under C, its ring h under g.
    final plain = _parse(['PC..g', '.D..h']);
    final p = _withLock(plain, 4, {6});

    test('a locked crate does not budge until the key ring is filled', () {
      final t = p.terrain;
      final down = t.move(p.start, Slide.down)!.after;
      expect(down.player, 5);
      expect(t.isLocked(down, 6), isTrue);
      expect(t.move(down, Slide.right), isNull);

      final key = t.move(p.start, Slide.right)!.after;
      expect(key.crates.map((c) => c.cell), contains(4));
      expect(key.open, isTrue);
      expect(key.layoutKey, isNot(IceState(0, key.crates, 0).layoutKey));
      final at5 = t.move(key, Slide.down)!.after;
      expect(t.isLocked(at5, 6), isFalse);
      final kick = t.move(at5, Slide.right)!;
      expect(kick.crateTo, 9);
      expect(p.isWon(kick.after), isTrue);
      // Without the lock the order would not matter.
      expect(solveIcePush(plain)!.length, 3);
      expect(solveIcePush(p), [Slide.right, Slide.down, Slide.right]);
    });

    test('the lock stays open after the key crate left the ring', () {
      final t = p.terrain;
      // Opened earlier; the key crate has since moved off the ring.
      final open = IceState(
        5,
        const [IceCrate(3, 0), IceCrate(6, 1)],
        0,
        open: true,
      );
      expect(t.isLocked(open, 6), isFalse);
      final kick = t.move(open, Slide.right)!;
      expect(kick.crateTo, 9);
      expect(kick.after.open, isTrue);
      expect(t.isLocked(IceState(5, open.crates, 0), 6), isTrue);
    });

    test('remix levels from 20 on have a lock and are no harder', () {
      expect(isIceRemix(10), isFalse);
      expect(isIceRemix(20), isTrue);
      expect(isIceRemix(25), isFalse);
      for (var level = iceRemixFrom; level <= 150; level += 10) {
        final p = generateIcePush(level);
        final plain = generatePlainIcePush(level);
        final lock = p.terrain.lock;
        final why = 'level $level';
        expect(lock, isNotNull, reason: why);
        expect(p.goals[lock!.ring], lock.ringColor, reason: why);
        expect(p.start.crateAt(lock.ring), -1, reason: why);
        expect(lock.crates.every((c) => p.start.crateAt(c) >= 0), isTrue);
        expect(p.par, lessThanOrEqualTo(plain.par), reason: why);
        final path = solveIcePush(p, maxStates: 1000000);
        expect(path?.length, p.par, reason: why);
        // The lock matters: with a ring that never opens it, no win.
        final stuck = IcePushPuzzle(
          terrain: IceTerrain(
            cols: p.cols,
            rows: p.rows,
            tiles: p.terrain.tiles,
            lock: IceLock(ring: -1, ringColor: 0, crates: lock.crates),
          ),
          start: p.start,
          goals: p.goals,
          par: p.par,
          colors: p.colors,
        );
        expect(solveIcePush(stuck, maxStates: 1000000), isNull, reason: why);
      }
    });

    test('other levels keep their board and have no lock', () {
      for (var level = 1; level <= 45; level++) {
        if (isIceRemix(level)) continue;
        final p = generateIcePush(level);
        final plain = generatePlainIcePush(level);
        expect(p.terrain.lock, isNull, reason: 'level $level');
        expect(p.terrain.tiles, plain.terrain.tiles);
        expect(p.start.key, plain.start.key);
        expect(p.par, plain.par);
      }
    });

    testWithGame<IcePushGame>(
      'playing the solution of level 20 wins with 3 stars',
      () => IcePushGame(_setup(20)),
      (game) async {
        game.update(0.016);
        expect(game.semanticsSummary, endsWith('lock shut'));
        final p = game.board.puzzle;
        final ring = p.terrain.lock!.ring;
        final cell = game.semanticsNodes[ring].label;
        expect(cell, contains('key ring'));
        for (final slide in solveIcePush(p)!) {
          expect(game.playNow(slide), isNotNull);
        }
        expect(game.semanticsSummary, endsWith('lock open'));
        expect(game.result.value?.stars, 3);
      },
    );
  });
}
