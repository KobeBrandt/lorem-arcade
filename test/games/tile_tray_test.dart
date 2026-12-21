import 'dart:math';
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/tile_tray/tile_tray_game.dart';
import 'package:lorem_arcade/games/tile_tray/tile_tray_generator.dart';
import 'package:lorem_arcade/games/tile_tray/tile_tray_model.dart';
import 'package:lorem_arcade/games/tile_tray/tile_tray_solver.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level, [GameSounds sounds = const SilentSounds()]) =>
    ArcadeSetup(
      level: level,
      style: const BlockStyle(palette: AppColors.blocks),
      sounds: sounds,
      haptics: false,
    );

/// Two stacked tiles of kind 0 on top of three loose kinds:
///
///     z1:  A(0) at (1,0)
///     z0:  B(0) at (0,0), C(0) at (2,0), D(1) (4,0), E(1) (6,0), F(1) (8,0)
const _small = TileTrayLevel(
  tiles: [
    TrayTile(kind: 0, x: 1, y: 0, z: 1),
    TrayTile(kind: 0, x: 0, y: 0, z: 0),
    TrayTile(kind: 0, x: 2, y: 0, z: 0),
    TrayTile(kind: 1, x: 4, y: 0, z: 0),
    TrayTile(kind: 1, x: 6, y: 0, z: 0),
    TrayTile(kind: 1, x: 8, y: 0, z: 0),
  ],
  plan: [0, 1, 2, 3, 4, 5],
  width: 10,
  height: 2,
);

/// Plays [level] by tapping a random free tile until it ends; true on a
/// win. This is the player who does not plan.
bool _naiveWins(TileTrayLevel level, int seed) {
  final rng = Random(seed);
  final board = TileTrayBoard(level);
  while (!board.won && !board.stuck) {
    final free = board.freeTiles;
    board.pick(free[rng.nextInt(free.length)]);
  }
  return board.won;
}

void main() {
  group('Tile Tray rules', () {
    test('only uncovered tiles are free', () {
      final board = TileTrayBoard(_small);
      expect(board.covered(1), isTrue);
      expect(board.covered(2), isTrue);
      expect(board.free(0), isTrue);
      expect(board.free(3), isTrue);
      expect(board.pick(1), PickOutcome.blocked);
      expect(board.pick(0), PickOutcome.placed);
      expect(board.free(1), isTrue);
      expect(board.free(2), isTrue);
    });

    test('three alike clear and the tray keeps alike tiles together', () {
      final board = TileTrayBoard(_small);
      board.pick(0);
      board.pick(3);
      board.pick(1);
      expect(board.tray, [0, 1, 3]);
      expect(board.pick(2), PickOutcome.cleared);
      expect(board.tray, [3]);
      expect(board.clears, 1);
      board.pick(4);
      board.pick(5);
      expect(board.won, isTrue);
      expect(board.pick(5), PickOutcome.ignored);
    });

    test('a full tray without a triple is stuck', () {
      final tiles = [
        for (var k = 0; k < 7; k++) TrayTile(kind: k, x: k * 2, y: 0, z: 0),
      ];
      final board = TileTrayBoard(
        TileTrayLevel(tiles: tiles, plan: const [], width: 14, height: 2),
      );
      for (var k = 0; k < 6; k++) {
        board.pick(k);
      }
      expect(board.stuck, isFalse);
      board.pick(6);
      expect(board.trayFull, isTrue);
      expect(board.stuck, isTrue);
      expect(board.hasTools, isFalse);
    });

    test('frozen tiles thaw after enough clears', () {
      const level = TileTrayLevel(
        tiles: [
          TrayTile(kind: 0, x: 0, y: 0, z: 0),
          TrayTile(kind: 0, x: 2, y: 0, z: 0),
          TrayTile(kind: 0, x: 4, y: 0, z: 0),
          TrayTile(kind: 1, x: 6, y: 0, z: 0, thawAt: 1),
          TrayTile(kind: 1, x: 8, y: 0, z: 0),
          TrayTile(kind: 1, x: 10, y: 0, z: 0),
        ],
        plan: [0, 1, 2, 3, 4, 5],
        width: 12,
        height: 2,
      );
      final board = TileTrayBoard(level);
      expect(board.frozenFor(3), 1);
      expect(board.pick(3), PickOutcome.blocked);
      board.pick(0);
      board.pick(1);
      board.pick(2);
      expect(board.frozenFor(3), 0);
      expect(board.pick(3), PickOutcome.placed);
    });

    test('side piles show their top tile only', () {
      const level = TileTrayLevel(
        tiles: [
          TrayTile(kind: 0, x: 0, y: 0, z: 0, pile: 0),
          TrayTile(kind: 0, x: 0, y: 0, z: 1, pile: 0),
          TrayTile(kind: 0, x: 0, y: 0, z: 2, pile: 0),
        ],
        plan: [2, 1, 0],
        width: 6,
        height: 2,
      );
      final board = TileTrayBoard(level);
      expect(board.freeTiles, [2]);
      expect(board.tileAt(1, 1), 2);
      board.pick(2);
      expect(board.freeTiles, [1]);
    });

    test('Undo takes back the last pick once', () {
      final board = TileTrayBoard(
        TileTrayLevel(
          tiles: _small.tiles,
          plan: _small.plan,
          width: 10,
          height: 2,
          undo: true,
        ),
      );
      expect(board.canUndo, isFalse);
      board.pick(0);
      board.pick(1);
      board.pick(2); // clears
      expect(board.canUndo, isTrue);
      expect(board.undo(), isTrue);
      expect(board.clears, 0);
      expect(board.tray, [0, 1]);
      expect(board.spotOf(2), TileSpot.board);
      expect(board.toolsUsed, 1);
      board.pick(3);
      expect(board.undo(), isFalse);
    });

    test('send back puts three tray tiles on the shelf, free', () {
      final board = TileTrayBoard(
        TileTrayLevel(
          tiles: _small.tiles,
          plan: _small.plan,
          width: 10,
          height: 5,
          sendBack: true,
          shelfY: 3,
        ),
      );
      board.pick(0);
      board.pick(3);
      board.pick(4);
      board.pick(1);
      expect(board.tray, [0, 1, 3, 4]);
      expect(board.sendBack(), isTrue);
      expect(board.tray, [4]);
      for (final t in [0, 1, 3]) {
        expect(board.onShelf(t), isTrue);
        expect(board.free(t), isTrue);
        expect(board.posOf(t).$2, 3);
      }
      expect(board.sendBack(), isFalse);
      // Clear everything from here.
      for (final t in [0, 1, 2, 3, 5]) {
        board.pick(t);
      }
      expect(board.won, isTrue);
      expect(tileTrayStars(board.toolsUsed), 2);
    });

    test('stars drop with each tool', () {
      expect(tileTrayStars(0), 3);
      expect(tileTrayStars(1), 2);
      expect(tileTrayStars(2), 1);
    });
  });

  group('Tile Tray levels', () {
    test('the same level always gives the same pile', () {
      for (final level in [1, 9, 25]) {
        final a = generateTileTray(level);
        final b = generateTileTray(level);
        expect(
          [for (final t in a.tiles) (t.kind, t.x, t.y, t.z)],
          [for (final t in b.tiles) (t.kind, t.x, t.y, t.z)],
        );
        expect(a.plan, b.plan);
      }
    });

    test('rules join one at a time', () {
      bool piles(int l) => generateTileTray(l).tiles.any((t) => t.pile >= 0);
      bool frozen(int l) => generateTileTray(l).tiles.any((t) => t.thawAt > 0);
      for (var l = 1; l < pilesFromLevel; l++) {
        expect(piles(l), isFalse);
      }
      expect(piles(pilesFromLevel), isTrue);
      expect(generateTileTray(undoFromLevel - 1).undo, isFalse);
      expect(generateTileTray(undoFromLevel).undo, isTrue);
      expect(frozen(frozenFromLevel - 1), isFalse);
      expect(frozen(frozenFromLevel), isTrue);
      expect(generateTileTray(sendBackFromLevel - 1).sendBack, isFalse);
      expect(generateTileTray(sendBackFromLevel).sendBack, isTrue);
      expect(
        generateTileTray(30).tiles.length,
        greaterThan(generateTileTray(1).tiles.length * 4),
      );
    });

    test('levels 1-30: every symbol comes in triples and the plan wins', () {
      for (var level = 1; level <= 30; level++) {
        final l = generateTileTray(level);
        final counts = <int, int>{};
        for (final t in l.tiles) {
          counts[t.kind] = (counts[t.kind] ?? 0) + 1;
          expect(t.x + 2, lessThanOrEqualTo(l.width));
          expect(t.y + 2, lessThanOrEqualTo(l.height));
        }
        expect(counts.values.every((c) => c % 3 == 0), isTrue);
        final board = TileTrayBoard(l);
        for (final t in l.plan) {
          expect(board.stuck, isFalse, reason: 'level $level');
          expect(board.free(t), isTrue, reason: 'level $level tile $t');
          board.pick(t);
        }
        expect(board.won, isTrue, reason: 'level $level');
        expect(board.toolsUsed, 0);
      }
    });

    test('the solver clears the first levels on its own', () {
      for (var level = 1; level <= 6; level++) {
        final l = generateTileTray(level);
        final plan = solveTileTray(l);
        expect(plan, isNotNull, reason: 'level $level');
        final board = TileTrayBoard(l);
        for (final t in plan!) {
          board.pick(t);
        }
        expect(board.won, isTrue);
      }
      expect(solveTileTray(_small), isNotNull);
    });

    test('tapping any free tile loses mid and late levels', () {
      var wins = 0;
      var runs = 0;
      for (var level = 12; level <= 30; level++) {
        final l = generateTileTray(level);
        for (var seed = 0; seed < 10; seed++) {
          runs++;
          if (_naiveWins(l, seed)) wins++;
        }
      }
      // ignore: avoid_print
      print('naive wins $wins of $runs');
      expect(wins / runs, lessThan(0.1));
    });
  });

  group('Tile Tray game', () {
    testWithGame<TileTrayGame>(
      'plays the stored plan to three stars',
      () => TileTrayGame(_setup(12)),
      (game) async {
        game.onGameResize(Vector2(432, 780));
        expect(game.cell, greaterThanOrEqualTo(48));
        expect(game.status.value, isNotEmpty);
        for (final t in game.board.level.plan) {
          expect(game.tapTile(t), isNot(PickOutcome.blocked));
        }
        expect(game.result.value?.won, isTrue);
        expect(game.result.value?.stars, 3);
        expect(game.hasProgress, isTrue);
      },
    );

    testWithGame<TileTrayGame>(
      'a full tray loses once no tool is left',
      () => TileTrayGame(_setup(20)),
      (game) async {
        final rng = Random(3);
        while (game.result.value == null) {
          if (game.board.stuck) {
            if (!game.useUndo()) game.useSendBack();
            continue;
          }
          final free = game.board.freeTiles;
          game.tapTile(free[rng.nextInt(free.length)]);
        }
        expect(game.result.value!.won, isFalse);
        expect(game.result.value!.reason, isNotEmpty);
        expect(game.board.toolsUsed, 2);
      },
    );

    testWithGame<TileTrayGame>(
      'a tap on screen picks the tile under it',
      () => TileTrayGame(_setup(1)),
      (game) async {
        game.onGameResize(Vector2(432, 780));
        final i = game.board.freeTiles.first;
        final (x, y) = game.board.posOf(i);
        final r = game.halfRect(x, y, 2, 2);
        final hx = (r.center.dx - game.origin.dx) / (game.cell / 2);
        final hy = (r.center.dy - game.origin.dy) / (game.cell / 2);
        expect(game.board.tileAt(hx, hy), i);
      },
    );

    testWithGame<TileTrayGame>(
      'renders without errors',
      () => TileTrayGame(_setup(14)),
      (game) async {
        game.onGameResize(Vector2(432, 780));
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        game.render(canvas);
        final plan = game.board.level.plan;
        for (final t in plan.take(plan.length ~/ 2)) {
          game.tapTile(t);
        }
        game.useSendBack();
        game.render(canvas);
        recorder.endRecording();
      },
    );

    test('plays sounds for picks and clears', () {
      final sounds = _FakeSounds();
      final game = TileTrayGame(_setup(3, sounds));
      for (final t in game.board.level.plan) {
        game.tapTile(t);
      }
      expect(sounds.events, contains('tap'));
      expect(sounds.events.where((e) => e.startsWith('complete')), isNotEmpty);
      // The shell plays the win sound, see ArcadeLevelScreen.
      expect(sounds.events, isNot(contains('win')));
      expect(game.result.value!.won, isTrue);
    });
  });
}

class _FakeSounds implements GameSounds {
  final List<String> events = [];

  @override
  void tap() => events.add('tap');

  @override
  void whoosh() => events.add('whoosh');

  @override
  void blocked() => events.add('blocked');

  @override
  void complete(int combo) => events.add('complete $combo');

  @override
  void win() => events.add('win');

  @override
  void fail() => events.add('fail');
}
