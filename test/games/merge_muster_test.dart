import 'dart:math';
import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/merge_muster/merge_muster_game.dart';
import 'package:lorem_arcade/games/merge_muster/muster_battle.dart';
import 'package:lorem_arcade/games/merge_muster/muster_model.dart';
import 'package:lorem_arcade/games/merge_muster/muster_run.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import 'muster_players.dart';
import '../support/zen.dart';

class _FakeSounds implements GameSounds {
  final List<String> events = [];

  @override
  void tap() => events.add('tap');

  @override
  void whoosh() => events.add('whoosh');

  @override
  void blocked() => events.add('blocked');

  @override
  void complete(int combo) => events.add('complete');

  @override
  void win() => events.add('win');

  @override
  void fail() => events.add('fail');
}

MergeMusterGame _game(int level, [GameSounds? sounds]) {
  final game = MergeMusterGame(
    ArcadeSetup(
      level: level,
      style: const BlockStyle(palette: AppColors.blocks),
      sounds: sounds ?? const SilentSounds(),
      haptics: false,
    ),
  );
  // Phone portrait area under the shell's top bar.
  game.onGameResize(Vector2(411, 700));
  return game;
}

/// Runs frames until the level ends.
void _play(MergeMusterGame game, {double seconds = 300}) {
  for (var i = 0; i < 60 * seconds && game.result.value == null; i++) {
    game.update(1 / 60);
    if (game.run.isPlanning) {
      smartPlan(game.run);
      game.fight();
    }
  }
}

const _b = UnitKind.brawler;
const _a = UnitKind.archer;

void main() {
  group('grid', () {
    test('equal units merge into the next tier', () {
      final g = MusterGrid()
        ..put(0, const Unit(_b))
        ..put(1, const Unit(_b));
      expect(g.move(1, 0), GridMove.merged);
      expect(g[0], const Unit(_b, 2));
      expect(g.isEmpty(1), isTrue);
      expect(g.value, 6);
    });

    test('different units swap, empty cells take the unit', () {
      final g = MusterGrid()
        ..put(0, const Unit(_b))
        ..put(1, const Unit(_a));
      expect(g.move(0, 1), GridMove.swapped);
      expect(g[0], const Unit(_a));
      expect(g.move(1, 7), GridMove.moved);
      expect(g[7], const Unit(_b));
      expect(g.move(3, 4), GridMove.none);
    });

    test('top tier units do not merge', () {
      const top = Unit(_b, Unit.maxTier);
      expect(top.canMergeWith(top), isFalse);
    });

    test('a merged unit is stronger than the two it ate', () {
      const one = Unit(_b);
      final two = one.merged;
      expect(two.maxHp, greaterThan(2 * one.maxHp));
      expect(two.power, greaterThan(2 * one.power));
      expect(two.value, 2 * one.value);
    });

    test('fighters go to the front, archers to the back', () {
      final g = MusterGrid();
      expect(MusterGrid.rowOf(g.freeCellFor(_b)!), 0);
      expect(MusterGrid.rowOf(g.freeCellFor(_a)!), 2);
    });
  });

  group('levels', () {
    test('first levels add one rule at a time', () {
      expect(MusterLevel.forLevel(1).kinds, [_b]);
      expect(MusterLevel.forLevel(1).battleCount, 1);
      expect(MusterLevel.forLevel(3).kinds, [_b, _a]);
      expect(MusterLevel.forLevel(4).battleCount, 2);
      expect(MusterLevel.forLevel(5).kinds, contains(UnitKind.shield));
      expect(MusterLevel.forLevel(7).kinds, contains(UnitKind.healer));
      for (var l = 1; l <= 7; l++) {
        expect(MusterLevel.forLevel(l).hint, isNotNull);
      }
    });

    test('enemies only use kinds the player knows', () {
      for (var l = 1; l <= 30; l++) {
        final config = MusterLevel.forLevel(l);
        for (final grid in config.enemies) {
          for (final u in grid.cells) {
            if (u != null) expect(config.kinds, contains(u.kind));
          }
        }
      }
    });

    test('levels are the same every time and grow harder', () {
      final a = MusterLevel.forLevel(20).enemies.first.cells;
      final b = MusterLevel.forLevel(20).enemies.first.cells;
      expect(a, b);
      expect(
        MusterLevel.forLevel(30).enemies.last.value,
        greaterThan(MusterLevel.forLevel(10).enemies.last.value),
      );
      expect(MusterLevel.forLevel(20).battleCount, 3);
    });

    test('stars follow the army and coins kept', () {
      expect(musterStars(80, 0, 100), 3);
      expect(musterStars(30, 20, 100), 2);
      expect(musterStars(10, 5, 100), 1);
    });
  });

  group('battle', () {
    test('is deterministic', () {
      final config = MusterLevel.forLevel(15);
      final player = MusterGrid()
        ..put(2, const Unit(_b, 3))
        ..put(12, const Unit(_a, 2));
      final one = MusterBattle(player, config.enemies.first, seed: 4);
      final two = MusterBattle(player, config.enemies.first, seed: 4);
      expect(one.runToEnd(), two.runToEnd());
      expect(one.time, two.time);
      expect(
        one.fighters.map((f) => f.hp).toList(),
        two.fighters.map((f) => f.hp).toList(),
      );
    });

    test('a bigger army wins', () {
      final strong = MusterGrid()..put(2, const Unit(_b, 3));
      final weak = MusterGrid()..put(2, const Unit(_b));
      expect(MusterBattle(strong, weak).runToEnd(), isTrue);
      expect(MusterBattle(weak, strong).runToEnd(), isFalse);
    });

    test('archers hit from range without walking up', () {
      final archer = MusterGrid()..put(MusterGrid.cell(2, 0), const Unit(_a));
      final dummy = MusterGrid()
        ..put(MusterGrid.cell(2, 0), const Unit(UnitKind.shield));
      final b = MusterBattle(archer, dummy);
      final shooter = b.fighters.first;
      final shield = b.fighters.last;
      while (shield.hp == shield.unit.maxHp && !b.isOver) {
        b.tick();
      }
      // The first arrow lands while the two are still far apart.
      expect(shield.hp, lessThan(shield.unit.maxHp));
      expect(shooter.gapTo(shield), greaterThan(1));
    });

    test('foes next to a shield must hit the shield', () {
      final player = MusterGrid()..put(MusterGrid.cell(2, 0), const Unit(_b));
      final enemy = MusterGrid()
        ..put(MusterGrid.cell(2, 0), const Unit(_a))
        ..put(MusterGrid.cell(3, 0), const Unit(UnitKind.shield));
      final b = MusterBattle(player, enemy);
      final brawler = b.fighters.first;
      for (var i = 0; i < 120; i++) {
        b.tick();
      }
      expect(brawler.target?.kind, UnitKind.shield);
    });

    test('healers mend hurt allies', () {
      final player = MusterGrid()
        ..put(MusterGrid.cell(2, 0), const Unit(UnitKind.shield, 2))
        ..put(MusterGrid.cell(2, 1), const Unit(UnitKind.healer));
      final enemy = MusterGrid()..put(MusterGrid.cell(2, 0), const Unit(_b));
      final b = MusterBattle(player, enemy);
      b.runToEnd();
      expect(b.fx, isNotNull);
      expect(b.playerWon, isTrue);
      final shield = b.fighters.first;
      expect(shield.hp, greaterThan(shield.unit.maxHp * 0.8));
    });
  });

  group('run', () {
    test('buying spends coins and merges on an equal unit', () {
      final run = MusterRun(MusterLevel.forLevel(2));
      final at = run.buy(_b)!;
      expect(run.coins, 9);
      expect(run.buy(_b, at), at);
      expect(run.grid[at], const Unit(_b, 2));
      expect(run.buy(_a), isNull, reason: 'archers are not in level 2');
      expect(run.sell(at), isTrue);
      expect(run.coins, 12);
    });

    test('survivors carry over and the reward is paid', () {
      final run = MusterRun(MusterLevel.forLevel(4));
      smartPlan(run);
      final coins = run.coins;
      expect(run.fight(), isTrue);
      expect(run.buy(_b), isNull, reason: 'no shopping in battle');
      run.battle!.runToEnd();
      run.settle();
      expect(run.phase, MusterPhase.plan);
      expect(run.battleIndex, 1);
      expect(run.coins, coins + run.config.reward);
      expect(run.grid.unitCount, greaterThan(0));
    });

    test('a sensible player wins levels 1 to 30', () {
      for (var l = 1; l <= 30; l++) {
        final run = playLevel(l, smartPlan);
        expect(run.phase, MusterPhase.won, reason: 'level $l');
      }
    });

    test('a careless player loses mid and late levels', () {
      var wins = 0;
      var games = 0;
      for (var l = 14; l <= 30; l++) {
        for (var seed = 0; seed < 3; seed++) {
          final rng = Random(l * 10 + seed);
          final run = playLevel(l, (r) => carelessPlan(r, rng));
          games++;
          if (run.phase == MusterPhase.won) wins++;
        }
      }
      expect(wins, lessThan(games ~/ 5));
    });

    test('an empty army cannot fight', () {
      expect(MusterRun(MusterLevel.forLevel(1)).fight(), isFalse);
    });
  });

  group('game', () {
    test('plays a level to a win with stars and sounds', () {
      final sounds = _FakeSounds();
      final game = _game(4, sounds);
      expect(game.hasProgress, isFalse);
      _play(game);
      expect(game.result.value?.won, isTrue);
      expect(game.result.value!.stars, greaterThan(0));
      expect(sounds.events, contains('whoosh'));
      expect(game.status.value, contains('Coins'));
    });

    test('an army that is too weak loses', () {
      final game = _game(25);
      game.buy(_b);
      expect(game.hasProgress, isTrue);
      expect(game.fight(), isTrue);
      for (var i = 0; i < 60 * 120 && game.result.value == null; i++) {
        game.update(1 / 60);
      }
      expect(game.result.value?.won, isFalse);
    });

    test('moving equal units merges them with a sound', () {
      final sounds = _FakeSounds();
      final game = _game(2, sounds);
      final a = game.buy(_b, 0)!;
      final b = game.buy(_b, 1)!;
      expect(game.moveUnit(b, a), GridMove.merged);
      expect(sounds.events, contains('complete'));
      expect(game.sellUnit(a), isTrue);
      expect(game.sellUnit(a), isFalse);
      expect(sounds.events, contains('blocked'));
    });

    test('touch targets are phone sized', () {
      final game = _game(10);
      expect(game.cellRect(0).width, greaterThanOrEqualTo(48));
      expect(game.shopRect(_b).height, greaterThanOrEqualTo(48));
      expect(game.fightRect.height, greaterThanOrEqualTo(48));
      expect(game.cellRect(14).bottom, lessThan(game.shopRect(_b).top));
      expect(game.fightRect.bottom, lessThanOrEqualTo(700));
      expect(game.fightRect.contains(game.fightRect.center), isTrue);
      expect(game.cellRect(7).contains(const Offset(0, 0)), isFalse);
    });

    test('renders planning and battle without errors', () {
      final game = _game(9);
      void draw() {
        final recorder = PictureRecorder();
        game.render(Canvas(recorder));
        recorder.endRecording();
      }

      draw();
      smartPlan(game.run);
      game.fight();
      for (var i = 0; i < 120; i++) {
        game.update(1 / 30);
        draw();
      }
    });
  });

  group('Zen', () {
    test('a lost battle goes back to planning with the army kept', () {
      final game = MergeMusterGame(zenSetup(25));
      game.onGameResize(Vector2(411, 700));
      game.buy(_b);
      final coins = game.run.coins;
      expect(game.fight(), isTrue);
      for (var i = 0; i < 60 * 120 && game.run.retries == 0; i++) {
        game.update(1 / 60);
      }
      expect(game.result.value, isNull);
      expect(game.run.retries, 1);
      expect(game.run.isPlanning, isTrue);
      expect(game.run.grid.unitCount, 1);
      expect(game.run.coins, coins);
    });
  });
}
