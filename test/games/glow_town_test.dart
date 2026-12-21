import 'dart:math';
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/pass_and_play.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/glow_town/glow_town_game.dart';
import 'package:lorem_arcade/games/glow_town/town_levels.dart';
import 'package:lorem_arcade/games/glow_town/town_model.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

const _o = TownGround.open;
const _r = TownGround.rock;
const _w = TownGround.water;
const _g = TownGround.glow;

/// A 3x3 town with [ground] (9 lots) and a tray of [tray] by kind.
TownState _town(List<TownGround> ground, Map<TownPiece, int> tray) => TownState(
  TownLayout(size: 3, ground: ground),
  [for (final p in TownPiece.values) tray[p] ?? 0],
);

List<TownGround> _open() => List.filled(9, _o);

/// A hasty player: always the placement that scores most right now.
TownState _greedy(TownState s) {
  while (!s.done) {
    var best = (TownPiece.home, -1, -1 << 20);
    for (final p in s.trayKinds) {
      for (final c in s.freeCells) {
        final v = s.pointsFor(p, c);
        if (v > best.$3) best = (p, c, v);
      }
    }
    s.place(best.$1, best.$2);
  }
  return s;
}

/// A careless player: any building on any free lot.
TownState _careless(TownState s, Random rng) {
  while (!s.done) {
    final kinds = s.trayKinds, free = s.freeCells;
    s.place(kinds[rng.nextInt(kinds.length)], free[rng.nextInt(free.length)]);
  }
  return s;
}

void main() {
  group('Glow Town rules', () {
    test('homes count homes, gardens count homes and ponds', () {
      final s = _town(_open()..[2] = _w, {
        TownPiece.home: 2,
        TownPiece.garden: 1,
      });
      expect(s.place(TownPiece.home, 0), homeBase);
      expect(s.place(TownPiece.home, 4), homeBase); // diagonal, not next
      // Lot 1 touches both homes and the pond at 2.
      expect(s.pointsFor(TownPiece.garden, 1), 2 * gardenPerHome + 1);
      s.place(TownPiece.garden, 1);
      expect(s.score, 2 * homeBase + 2 * gardenPerHome + gardenPerWater);
      expect(s.done, isTrue);
    });

    test('points are fixed when placed: order matters', () {
      final first = _town(_open(), {TownPiece.home: 1, TownPiece.garden: 1});
      first.place(TownPiece.garden, 0);
      first.place(TownPiece.home, 1);
      final last = _town(_open(), {TownPiece.home: 1, TownPiece.garden: 1});
      last.place(TownPiece.home, 1);
      last.place(TownPiece.garden, 0);
      expect(first.score, homeBase);
      expect(last.score, homeBase + gardenPerHome);
    });

    test('lamps count the ring, parks count free lots', () {
      final s = _town(_open()..[1] = _r, {
        TownPiece.home: 2,
        TownPiece.lamp: 1,
        TownPiece.park: 1,
      });
      // Park in the middle: 3 free lots next to it (the rock is not free).
      expect(s.pointsFor(TownPiece.park, 4), 3 * parkPerFree);
      s.place(TownPiece.home, 0);
      s.place(TownPiece.home, 8);
      expect(s.pointsFor(TownPiece.lamp, 4), 2 * lampPerBuilding);
      expect(s.pointsFor(TownPiece.park, 4), 3 * parkPerFree);
      expect(s.canPlace(TownPiece.lamp, 1), isFalse); // rock
    });

    test('markets count kinds, mills like ponds and hate homes', () {
      final s = _town(_open()..[6] = _w, {
        TownPiece.home: 2,
        TownPiece.garden: 1,
        TownPiece.market: 1,
        TownPiece.mill: 1,
      });
      s.place(TownPiece.home, 1);
      s.place(TownPiece.home, 3);
      s.place(TownPiece.garden, 5);
      // Lot 4: two homes and a garden next to it are two kinds.
      expect(s.pointsFor(TownPiece.market, 4), 2 * marketPerKind);
      // Lot 7: next to the pond at 6, no homes.
      expect(s.pointsFor(TownPiece.mill, 7), millBase + millPerWater);
      // Lot 0: two homes next to it.
      expect(s.pointsFor(TownPiece.mill, 0), millBase + 2 * millPerHome);
    });

    test('towers count their row and column, glow lots double', () {
      final s = _town(_open()..[4] = _g, {
        TownPiece.home: 3,
        TownPiece.tower: 1,
      });
      s.place(TownPiece.home, 1);
      s.place(TownPiece.home, 3);
      s.place(TownPiece.home, 8); // corner: not in row 1 or column 1
      expect(
        s.pointsFor(TownPiece.tower, 4),
        2 * towerPerBuilding * glowFactor,
      );
      expect(s.pointsFor(TownPiece.tower, 0), 2 * towerPerBuilding);
    });

    test('stars from the score against the three goals', () {
      const goals = [10, 12, 14];
      expect(townStars(9, goals), 0);
      expect(townStars(10, goals), 1);
      expect(townStars(13, goals), 2);
      expect(townStars(20, goals), 3);
      final g = townGoals(40, 10);
      expect(g.last, 40);
      expect(g[0] < g[1] && g[1] < g[2], isTrue);
      expect(townGoals(1, 1), [1, 2, 3]);
    });
  });

  group('Glow Town levels', () {
    test('the grid and the kinds grow one thing at a time', () {
      expect(townSizeForLevel(1), 3);
      expect(townSizeForLevel(size4From), 4);
      expect(townSizeForLevel(lampFrom), 5);
      expect(townSizeForLevel(size6From), 6);
      expect(townKindsForLevel(1), [TownPiece.home, TownPiece.garden]);
      final starts = [
        rocksFrom,
        lampFrom,
        parkFrom,
        waterFrom,
        marketFrom,
        millFrom,
        towerFrom,
        glowFrom,
      ];
      for (var i = 1; i < starts.length; i++) {
        expect(starts[i], greaterThan(starts[i - 1]));
      }
      expect(townKindsForLevel(30), TownPiece.values);
      for (final level in starts) {
        expect(townHintForLevel(level), isNotNull, reason: 'level $level');
      }
    });

    test('the same level is always the same town', () {
      for (final level in [1, 9, 23]) {
        final a = generateTownLevel(level);
        final b = generateTownLevel(level);
        expect(a.layout.ground, b.layout.ground);
        expect(a.tray, b.tray);
        expect(a.goals, b.goals);
      }
    });

    test('levels 1-30: the tray fits, the best plan earns 3 stars', () {
      for (var level = 1; level <= 30; level++) {
        final l = generateTownLevel(level);
        final s = l.start();
        expect(s.freeCells.length, greaterThanOrEqualTo(s.piecesLeft));
        for (final kind in TownPiece.values) {
          if (!townKindsForLevel(level).contains(kind)) {
            expect(l.tray[kind.index], 0, reason: 'level $level $kind');
          }
        }
        for (final move in l.best) {
          s.place(move.piece, move.cell);
        }
        expect(s.done, isTrue, reason: 'level $level');
        expect(townStars(s.score, l.goals), 3, reason: 'level $level');
      }
    });

    // Balance: a careful player who keeps a few plans in mind (a beam
    // search that keeps the 12 best towns after each building) wins every
    // level 1-30. A hasty player who always takes the most points right
    // now wins only some, and a careless one (any building, any lot)
    // only the odd early level by luck. The test prints all three runs.
    test('a careful player wins levels 1-30, a careless one does not', () {
      final lines = <String>[];
      var careful = 0, hasty = 0, careless = 0, lateLucky = 0;
      for (var level = 1; level <= 30; level++) {
        final l = generateTownLevel(level);
        final plan = searchTown(l.start(), width: 12).score;
        final quick = _greedy(l.start()).score;
        final rng = Random(level);
        final sloppy = [
          for (var i = 0; i < 3; i++) _careless(l.start(), rng).score,
        ];
        if (townStars(plan, l.goals) > 0) careful++;
        if (townStars(quick, l.goals) > 0) hasty++;
        final lucky = sloppy.where((v) => townStars(v, l.goals) > 0).length;
        careless += lucky;
        if (level >= lampFrom) lateLucky += lucky;
        lines.add(
          'L$level goals ${l.goals} careful $plan hasty $quick '
          'careless $sloppy',
        );
      }
      // ignore: avoid_print
      print(
        '${lines.join('\n')}\n'
        'careful $careful/30 · hasty $hasty/30 · careless $careless/90',
      );
      expect(careful, 30);
      expect(hasty, lessThan(25));
      expect(careless, lessThanOrEqualTo(6));
      // Past the first small grids luck is (nearly) never enough.
      expect(lateLucky, lessThanOrEqualTo(1));
    });
  });

  group('GlowTownGame', () {
    test('status, building, undo and progress', () {
      final game = GlowTownGame(_setup(1));
      final l = game.level;
      expect(game.status.value, 'Score 0 · Goal ${l.goal} · Left 9');
      expect(game.hasProgress, isFalse);
      expect(game.tapCell(0), isFalse); // nothing in hand
      game.selectPiece(TownPiece.home);
      expect(game.selected, TownPiece.home);
      expect(game.tapCell(0), isTrue);
      expect(game.hasProgress, isTrue);
      expect(game.tapCell(0), isFalse); // taken
      expect(game.status.value, 'Score 1 · Goal ${l.goal} · Left 8');
      game.undo();
      expect(game.state.score, 0);
      expect(game.hasProgress, isFalse);
      expect(game.canUndo, isFalse);
    });

    test('building the best plan wins with 3 stars', () {
      final game = GlowTownGame(_setup(7));
      for (final move in game.level.best) {
        game.build(move.piece, move.cell);
      }
      expect(game.result.value?.won, isTrue);
      expect(game.result.value?.stars, 3);
    });

    test('a careless town loses', () {
      final game = GlowTownGame(_setup(12));
      final rng = Random(3);
      while (game.result.value == null) {
        final s = game.state;
        final kinds = s.trayKinds, free = s.freeCells;
        game.build(
          kinds[rng.nextInt(kinds.length)],
          free[rng.nextInt(free.length)],
        );
      }
      expect(game.result.value?.won, isFalse);
    });

    testWithGame<GlowTownGame>(
      'tap a tray slot, then a lot',
      () => GlowTownGame(_setup(5)),
      (game) async {
        game.onGameResize(Vector2(411, 780));
        expect(game.cell, greaterThan(1));
        final slot = game.kinds.indexOf(TownPiece.lamp);
        game.tapAt(game.slotRects[slot].center);
        expect(game.selected, TownPiece.lamp);
        expect(game.hintText, startsWith('Lamp:'));
        final lot = game.state.freeCells.first;
        game.tapAt(game.cellRect(lot).center);
        expect(game.state.built[lot], TownPiece.lamp);
        expect(game.semanticsSummary, contains('Score'));
        expect(
          game.semanticsNodes.any((n) => n.label.contains('Lamp')),
          isTrue,
        );
        expect(game.canUndo, isTrue);
        game.undo();
        expect(game.state.built[lot], isNull);
        game.update(1);
        final recorder = PictureRecorder();
        game.render(Canvas(recorder));
        recorder.endRecording();
      },
    );
  });

  group('Two players', () {
    test('the turn score is the town score, win or not', () {
      final game = GlowTownGame(_setup(12));
      final rng = Random(3);
      while (game.result.value == null) {
        final s = game.state;
        final kinds = s.trayKinds, free = s.freeCells;
        game.build(
          kinds[rng.nextInt(kinds.length)],
          free[rng.nextInt(free.length)],
        );
      }
      final score = game.turnScore as PointsScore;
      expect(score.points, game.state.score);
      final best = GlowTownGame(_setup(12));
      for (final move in best.level.best) {
        best.build(move.piece, move.cell);
      }
      expect(best.turnScore.against(score), greaterThan(0));
    });
  });
}
