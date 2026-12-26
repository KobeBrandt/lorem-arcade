import 'dart:ui' show Canvas, PictureRecorder;

import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/arcade/canvas_kit.dart';
import 'package:lorem_arcade/games/cog_clash/cog_battle.dart';
import 'package:lorem_arcade/games/cog_clash/cog_clash_game.dart';
import 'package:lorem_arcade/games/cog_clash/cog_model.dart';
import 'package:lorem_arcade/games/cog_clash/cog_painter.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:flame/events.dart' show TapDownEvent;
import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, TapDownDetails;
import 'package:flutter_test/flutter_test.dart';

import '../support/cog_bot.dart';
import '../support/zen.dart';

/// Records every sound the game asks for.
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

ArcadeSetup _setup(int level, GameSounds? sounds) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  sounds: sounds ?? const SilentSounds(),
  haptics: false,
);

CogClashGame Function() _game(int level, {GameSounds? sounds}) =>
    () => CogClashGame(_setup(level, sounds));

CogClashGame Function() _endless() =>
    () => CogClashGame.endless(_setup(1, null));

/// Phone portrait area under the shell's top bar.
void _prepare(CogClashGame game) => game.onGameResize(Vector2(411, 700));

/// Buys the offer with the most power gained per coin and places it,
/// while that helps. Rerolls a few times when nothing helps.
void _buyWhatHelps(CogClashGame game, {int maxRerolls = 2}) {
  var rerolls = 0;
  while (true) {
    var best = 0.0;
    int? bestOffer;
    int? bestSocket;
    for (var i = 0; i < CogShop.offerCount; i++) {
      if (!game.shop.canAfford(i)) continue;
      final gear = game.shop.offers[i];
      for (var socket = 0; socket < game.board.socketCount; socket++) {
        if (!game.board.isEmpty(socket)) continue;
        final copy = game.board.copy()..place(socket, gear);
        final gain = (copy.totalPower - game.board.totalPower) / gear.price;
        if (gain > best) {
          best = gain;
          bestOffer = i;
          bestSocket = socket;
        }
      }
    }
    if (bestOffer == null) {
      if (game.shop.coins >= 4 && rerolls < maxRerolls) {
        game.reroll();
        rerolls++;
        continue;
      }
      return;
    }
    expect(game.selectOffer(bestOffer), isTrue);
    expect(game.tapSocket(bestSocket!), isTrue);
  }
}

/// Plays the run live: buys what helps every half second, until the
/// run ends or [seconds] pass.
void _autoPlay(CogClashGame game, {double seconds = 400}) {
  for (var i = 0; i < 60 * seconds && game.result.value == null; i++) {
    if (i % 30 == 0) _buyWhatHelps(game);
    game.update(1 / 60);
  }
}

/// Runs the game without any input until it ends.
void _idle(CogClashGame game, {double seconds = 400}) {
  for (var i = 0; i < 60 * seconds && game.result.value == null; i++) {
    game.update(1 / 60);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('power', () {
    CogBoard board() => CogBoard(weapons: const [5]);

    test('sums a chain of number gears linked to the weapon', () {
      final b = board()
        ..place(6, const Gear.number(3))
        ..place(7, const Gear.number(4));
      expect(b.powerOf(5), 7);
    });

    test('gears without a link to the weapon add nothing', () {
      final b = board()
        ..place(6, const Gear.number(3))
        ..place(18, const Gear.number(5));
      expect(b.powerOf(5), 3);
    });

    test('multipliers in the chain multiply the sum', () {
      final b = board()
        ..place(6, const Gear.number(3))
        ..place(7, const Gear.multiplier(2));
      expect(b.powerOf(5), 6);
    });

    test('a multiplier alone gives no power', () {
      final b = board()..place(6, const Gear.multiplier(3));
      expect(b.powerOf(5), 0);
    });

    test('a chain that touches both weapons jams', () {
      final b = CogBoard(weapons: const [5, 9])
        ..place(6, const Gear.number(1))
        ..place(7, const Gear.number(2));
      expect(b.powers, [3, 0]);
      expect(b.isJammed(5), isFalse);
      b.place(8, const Gear.number(4));
      expect(b.isJammed(5), isTrue);
      expect(b.isJammed(9), isTrue);
      expect(b.powers, [0, 0]);
      expect(b.turning, isEmpty);
      expect(b.powered, {6, 7, 8});
    });

    test('separate chains feed their own weapon', () {
      final b = CogBoard(weapons: const [5, 9])
        ..place(6, const Gear.number(3))
        ..place(8, const Gear.number(4));
      expect(b.powers, [3, 4]);
    });

    test('a multiplier only boosts the number gears next to it', () {
      // 3 at 6, 2x at 7, 4 at 8, 5 at 13 (under 8, not next to the 2x).
      final b = board()
        ..place(6, const Gear.number(3))
        ..place(7, const Gear.multiplier(2))
        ..place(8, const Gear.number(4))
        ..place(13, const Gear.number(5));
      expect(b.powerOf(5), 3 * 2 + 4 * 2 + 5);
    });

    test('multipliers around one number gear stack', () {
      // 4 at 11 with 2x at 6 above it and 3x at 12 right of it.
      final b = CogBoard(weapons: const [10])
        ..place(11, const Gear.number(4))
        ..place(6, const Gear.multiplier(2))
        ..place(12, const Gear.multiplier(3));
      expect(b.boostAt(11), 6);
      expect(b.powerOf(10), 24);
    });

    test('equal number gears side by side merge into the sum', () {
      final b = board()..place(6, const Gear.number(3));
      final placement = b.place(7, const Gear.number(3))!;
      expect(placement.merged, isTrue);
      expect(placement.socket, 6);
      expect(b.gearAt(6), const Gear.number(6));
      expect(b.isEmpty(7), isTrue);
      expect(b.powerOf(5), 6);
    });

    test('a merged gear keeps merging with an equal neighbor', () {
      // 2 at 7 and 4 at 12 (under 7). A 2 placed at 8 merges into 7 as a
      // 4, which then merges into 12 as an 8.
      final b = board()
        ..place(7, const Gear.number(2))
        ..place(12, const Gear.number(4));
      final placement = b.place(8, const Gear.number(2))!;
      expect(placement.merged, isTrue);
      expect(placement.socket, 12);
      expect(b.gearAt(12), const Gear.number(8));
      expect(b.isEmpty(7), isTrue);
      expect(b.isEmpty(8), isTrue);
    });

    test('multipliers never merge', () {
      final b = board()..place(6, const Gear.multiplier(2));
      final placement = b.place(7, const Gear.multiplier(2))!;
      expect(placement.merged, isFalse);
      expect(b.gearAt(6), const Gear.multiplier(2));
      expect(b.gearAt(7), const Gear.multiplier(2));
    });

    test('a removed gear leaves an empty socket; weapons stay', () {
      final b = board()..place(6, const Gear.number(3));
      expect(b.remove(6), const Gear.number(3));
      expect(b.isEmpty(6), isTrue);
      expect(b.remove(6), isNull);
      expect(b.remove(5), isNull);
      expect(b.isWeapon(5), isTrue);
    });

    test('sell price is half the price, rounded down', () {
      expect(const Gear.number(5).sellPrice, 2);
      expect(const Gear.number(16).sellPrice, 8);
      expect(const Gear.multiplier(2).sellPrice, 3);
      expect(const Gear.multiplier(3).sellPrice, 5);
    });

    test('stars follow the fighter HP left', () {
      expect(starsForHp(100, 100), 3);
      expect(starsForHp(67, 100), 3);
      expect(starsForHp(60, 100), 2);
      expect(starsForHp(30, 100), 1);
    });
  });

  group('levels', () {
    test('wave counts grow with the level', () {
      expect(CogLevel.forLevel(1).waveCount, 2);
      expect(CogLevel.forLevel(3).waveCount, 2);
      expect(CogLevel.forLevel(4).waveCount, 3);
      expect(CogLevel.forLevel(9).waveCount, 3);
      expect(CogLevel.forLevel(10).waveCount, 4);
      expect(CogLevel.forLevel(30).waveCount, 4);
    });

    test('later waves are stronger', () {
      final config = CogLevel.forLevel(6);
      for (var k = 1; k < config.waveCount!; k++) {
        expect(config.wave(k).hp, greaterThan(config.wave(k - 1).hp));
      }
      final endless = CogLevel.endless();
      expect(endless.isEndless, isTrue);
      expect(endless.wave(30).hp, greaterThan(endless.wave(10).hp));
      expect(
        endless.wave(30).enemyCount,
        greaterThan(endless.wave(0).enemyCount),
      );
    });
  });

  group('traits', () {
    List<CogTrait> traits(CogLevel config, [int count = 4]) => [
      for (var k = 0; k < (config.waveCount ?? count); k++) config.traitOf(k),
    ];

    test('levels 1 to 3 are plain', () {
      for (var level = 1; level <= 3; level++) {
        final config = CogLevel.forLevel(level);
        expect(traits(config).toSet(), {CogTrait.plain});
        for (var k = 0; k < config.waveCount!; k++) {
          expect(config.wave(k).armor, 0);
        }
      }
    });

    test('traits come in one at a time, later levels mix them all', () {
      Set<CogTrait> upTo(int level) => {
        for (var l = 1; l <= level; l++) ...traits(CogLevel.forLevel(l)),
      };
      expect(upTo(5), {CogTrait.plain, CogTrait.swarm});
      expect(upTo(7), {CogTrait.plain, CogTrait.swarm, CogTrait.runners});
      expect(upTo(8), CogTrait.values.toSet());
      for (var level = 10; level <= 30; level++) {
        final config = CogLevel.forLevel(level);
        expect(traits(config).toSet(), CogTrait.values.toSet());
        expect(config.traitOf(0), isNot(CogTrait.armored));
        expect(config.traitOf(0), isNot(CogTrait.runners));
      }
      final endless = traits(CogLevel.endless(), 12);
      expect(endless.take(2), [CogTrait.plain, CogTrait.plain]);
      expect(endless.toSet(), CogTrait.values.toSet());
    });

    test('traits and waves are the same every time', () {
      for (final level in [4, 9, 13, 20]) {
        final a = CogLevel.forLevel(level);
        final b = CogLevel.forLevel(level);
        for (var k = 0; k < a.waveCount!; k++) {
          expect(a.traitOf(k), b.traitOf(k));
          expect(a.wave(k).toString(), b.wave(k).toString());
          expect(a.wave(k).armor, b.wave(k).armor);
          expect(a.wave(k).speed, b.wave(k).speed);
        }
      }
      expect(CogLevel.endless().traitOf(9), CogLevel.endless().traitOf(9));
    });

    test('a swarm has more enemies with less HP each', () {
      final plain = CogWave.ofStrength(8, 5);
      final swarm = CogWave.ofStrength(8, 5, CogTrait.swarm);
      expect(swarm.trait, CogTrait.swarm);
      expect(swarm.enemyCount, greaterThan(plain.enemyCount));
      expect(swarm.hp, lessThanOrEqualTo(plain.hp));
      expect(
        swarm.hp / swarm.enemyCount,
        lessThan(plain.hp / plain.enemyCount),
      );
      expect(
        CogWave.ofStrength(8, 8, CogTrait.swarm).enemyCount,
        CogWave.maxSwarm,
      );
    });

    test('runners walk faster with a bit less HP', () {
      final plain = CogWave.ofStrength(8, 5);
      final runners = CogWave.ofStrength(8, 5, CogTrait.runners);
      expect(runners.speed, greaterThan(plain.speed));
      expect(runners.hp, lessThan(plain.hp));
      expect(runners.hp, greaterThan(plain.hp * 0.6));
      expect(runners.armor, 0);
    });

    test('a runner wave reaches the fighter sooner', () {
      double contactTime(CogWave wave) =>
          (CogBattle.arenaLength + 4 - CogBattle.contactX) / wave.speed;
      expect(
        contactTime(CogWave.ofStrength(8, 5, CogTrait.runners)),
        lessThan(contactTime(CogWave.ofStrength(8, 5)) * 0.7),
      );
    });

    test('armor takes damage off every hit, but at least 1 stays', () {
      final plain = CogWave.ofStrength(10, 6);
      final armored = CogWave.ofStrength(10, 6, CogTrait.armored);
      expect(plain.armor, 0);
      expect(plain.hitOf(20), 20);
      expect(armored.armor, greaterThanOrEqualTo(2));
      expect(armored.enemyCount, lessThan(plain.enemyCount));
      expect(armored.hitOf(100), 100 - armored.armor);
      expect(armored.hitOf(armored.armor), 1);
      expect(armored.hitOf(1), 1);
    });

    test('armor costs the front shot once and the burst per enemy', () {
      // Level 9: runners, then armored, then a swarm.
      final config = CogLevel.forLevel(9);
      expect(config.traitOf(1), CogTrait.armored);
      final battle = CogBattle(config, [1 << 20, 0]);
      while (battle.waveIndex < 1) {
        battle.advance(0.1);
      }
      final wave = battle.wave;
      expect(wave.trait, CogTrait.armored);
      final a = wave.armor;
      final share = wave.hp / wave.enemyCount;
      final hit = a + 5;
      expect(hit, lessThan(share));
      expect(battle.damageOf(hit, burst: false), 5);
      expect(battle.damageOf(hit, burst: true), 5 * wave.enemyCount);
      // Below the armor every enemy still loses 1.
      expect(battle.damageOf(1, burst: false), 1);
      expect(battle.damageOf(1, burst: true), wave.enemyCount);
    });

    test('the next wave is known before it walks in', () {
      final config = CogLevel.forLevel(9);
      final battle = CogBattle(config, [1 << 20, 0]);
      expect(battle.nextWave!.trait, config.traitOf(1));
      while (battle.waveIndex < config.waveCount! - 1) {
        battle.advance(0.1);
      }
      expect(battle.isWaiting, isTrue);
      expect(battle.wave.trait, config.traitOf(config.waveCount! - 1));
      expect(battle.nextWave, isNull);
    });
  });

  group('battle', () {
    test('the first wave waits for the countdown', () {
      final battle = CogBattle(CogLevel.forLevel(1), [5]);
      expect(battle.isWaiting, isTrue);
      expect(battle.hasStarted, isFalse);
      final start = List.of(battle.enemyX);
      battle.advance(CogBattle.countdown - 0.1);
      expect(battle.enemyX, start);
      expect(battle.shots, isEmpty);
      battle.advance(0.5);
      expect(battle.isWaiting, isFalse);
      expect(battle.hasStarted, isTrue);
      expect(battle.enemyX.first, lessThan(start.first));
    });

    test('new powers take effect at once', () {
      final battle = CogBattle(CogLevel.forLevel(1), [0]);
      battle.advance(CogBattle.countdown + 4);
      expect(battle.shots, isEmpty);
      battle.setPowers([3]);
      battle.advance(1);
      expect(battle.shots.isNotEmpty || battle.waveHp < battle.wave.hp, isTrue);
    });

    test('a strong fight clears every wave with 3 stars and pays coins', () {
      final config = CogLevel.forLevel(5);
      final battle = CogBattle(config, [500, 500]);
      var hits = 0;
      var kills = 0;
      battle.onHit = (_, _) => hits++;
      battle.onKill = (_, _) => kills++;
      while (!battle.isOver) {
        battle.advance(0.5);
      }
      expect(battle.won, isTrue);
      expect(battle.stars, 3);
      expect(battle.wavesCleared, config.waveCount);
      final enemies = [
        for (var k = 0; k < config.waveCount!; k++) config.wave(k).enemyCount,
      ].reduce((a, b) => a + b);
      expect(battle.kills, enemies);
      expect(kills, enemies);
      expect(hits, greaterThan(0));
      expect(battle.coinsEarned, greaterThanOrEqualTo(enemies));
    });

    for (var level = 1; level <= 12; level++) {
      test('a fight without power loses level $level', () {
        final config = CogLevel.forLevel(level);
        final battle = CogBattle(config, [for (final _ in config.weapons) 0]);
        while (!battle.isOver) {
          battle.advance(0.5);
        }
        expect(battle.won, isFalse);
        expect(battle.fighterHp, 0);
        expect(battle.wavesCleared, 0);
      });
    }

    test('the burst weapon hits every enemy still standing', () {
      final battle = CogBattle(CogLevel.forLevel(6), [0, 0]);
      final wave = battle.wave;
      final share = wave.hp / wave.enemyCount;
      final small = (share / 2).floor();
      expect(battle.damageOf(small, burst: false), small);
      expect(
        battle.damageOf(small, burst: true),
        (small * wave.enemyCount).round(),
      );
      // Each enemy loses at most its share; a front shot only finishes
      // the front enemy.
      expect(battle.damageOf(1 << 20, burst: true), wave.hp);
      expect(battle.damageOf(1 << 20, burst: false), share.ceil());
      expect(CogBattle.isBurst(0), isFalse);
      expect(CogBattle.isBurst(1), isTrue);
      expect(CogBattle.intervalOf(1), greaterThan(CogBattle.intervalOf(0)));
    });

    test('the endless run only ends when the fighter falls', () {
      final battle = CogBattle(CogLevel.endless(), [60, 60]);
      while (!battle.isOver) {
        battle.advance(0.5);
      }
      expect(battle.won, isFalse);
      expect(battle.wavesCleared, greaterThan(0));
    });

    test('big and small frame steps give the same fight', () {
      final c = CogBattle(CogLevel.forLevel(7), [20, 20]);
      final d = CogBattle(CogLevel.forLevel(7), [20, 20]);
      while (!c.isOver) {
        c.advance(0.25);
      }
      while (!d.isOver) {
        d.advance(1 / 144);
      }
      expect(c.won, d.won);
      expect(c.kills, d.kills);
      expect(c.wavesCleared, d.wavesCleared);
      expect(c.fighterHp, closeTo(d.fighterHp, 1));
    });
  });

  group('shop', () {
    testWithGame<CogClashGame>(
      'an offer the coins do not cover is rejected',
      _game(1),
      (game) async {
        _prepare(game);
        // Spend coins until the cheapest offer is out of reach.
        while (true) {
          final i = [
            0,
            1,
            2,
          ].firstWhere((i) => game.shop.canAfford(i), orElse: () => -1);
          if (i < 0) break;
          final socket = game.board.linkedEmptySockets.first;
          expect(game.selectOffer(i), isTrue);
          expect(game.tapSocket(socket), isTrue);
        }
        final coins = game.shop.coins;
        expect(game.selectOffer(0), isFalse);
        expect(game.selectedOffer, isNull);
        expect(game.shop.coins, coins);
      },
    );

    testWithGame<CogClashGame>(
      'placing in a taken socket is rejected',
      _game(2, sounds: _sounds),
      (g) async {
        _prepare(g);
        expect(g.hasProgress, isFalse);
        expect(g.selectOffer(0), isTrue);
        expect(g.tapSocket(6), isTrue);
        expect(g.hasProgress, isTrue);
        final coins = g.shop.coins;
        final gear = g.board.gearAt(6);
        expect(g.selectOffer(1), isTrue);
        _sounds.events.clear();
        expect(g.tapSocket(6), isFalse);
        expect(g.tapSocket(5), isFalse, reason: 'weapon socket');
        expect(g.shop.coins, coins);
        expect(g.board.gearAt(6), gear);
        expect(_sounds.events, ['blocked', 'blocked']);
      },
    );

    testWithGame<CogClashGame>(
      'a tap on a placed gear without a picked offer sells it',
      _game(2, sounds: _sounds),
      (g) async {
        _prepare(g);
        expect(g.selectOffer(0), isTrue);
        expect(g.tapSocket(6), isTrue);
        final gear = g.board.gearAt(6)!;
        final coins = g.shop.coins;
        _sounds.events.clear();
        expect(g.tapSocket(6), isTrue);
        expect(g.board.isEmpty(6), isTrue);
        expect(g.shop.coins, coins + gear.sellPrice);
        expect(g.battle.powers, [0]);
        expect(_sounds.events, ['whoosh']);
        expect(g.tapSocket(5), isFalse, reason: 'weapons cannot be sold');
        expect(g.tapSocket(6), isFalse, reason: 'nothing left to sell');
      },
    );

    testWithGame<CogClashGame>(
      'a picked offer previews the power gain per socket',
      _game(1),
      (game) async {
        _prepare(game);
        final hint = game.config.hintSocket!;
        expect(game.previewGain(hint), 0);
        expect(game.selectOffer(0), isTrue);
        final gear = game.shop.offers[0];
        expect(game.previewGain(hint), gear.value);
        // Far from the weapon nothing links up.
        expect(game.previewGain(19), 0);
        expect(game.tapSocket(hint), isTrue);
        expect(game.previewGain(hint + 1), 0, reason: 'cleared after a buy');
      },
    );

    testWithGame<CogClashGame>('the first reroll costs one coin', _game(3), (
      game,
    ) async {
      _prepare(game);
      final coins = game.shop.coins;
      expect(game.reroll(), isTrue);
      expect(game.shop.coins, coins - 1);
    });

    testWithGame<CogClashGame>(
      'tap on an offer then on a socket places the gear and powers up',
      _game(1),
      (game) async {
        _prepare(game);
        final hint = game.config.hintSocket!;
        expect(game.board.weapons, contains(hint - 1));
        game.onTapDown(_tap(game, game.offerRect(0).center));
        expect(game.selectedOffer, 0);
        game.onTapDown(_tap(game, game.socketRect(hint).center));
        expect(game.board.gearAt(hint), isNotNull);
        expect(game.board.totalPower, greaterThan(0));
        expect(game.battle.powers.first, game.board.totalPower);
      },
    );

    test('tap targets are at least 48 px and the arena fits', () {
      final game = _game(4)();
      for (final size in [Vector2(360, 600), Vector2(411, 700)]) {
        game.onGameResize(size);
        expect(game.socketRect(0).width, greaterThanOrEqualTo(48));
        expect(game.offerRect(0).height, greaterThanOrEqualTo(48));
        expect(game.rerollRect.width, greaterThanOrEqualTo(48));
        for (var i = 0; i < CogShop.offerCount; i++) {
          final lock = game.lockRect(i);
          expect(lock.width, greaterThanOrEqualTo(48));
          expect(lock.height, greaterThanOrEqualTo(48));
          final card = game.offerRect(i);
          expect(card.contains(lock.topLeft), isTrue);
          expect(card.contains(lock.bottomRight - const Offset(1, 1)), isTrue);
        }
        expect(game.rerollRect.bottom, lessThanOrEqualTo(size.y));
        expect(game.arenaRect.height, greaterThanOrEqualTo(120));
        expect(game.arenaRect.bottom, lessThan(game.socketRect(0).top));
      }
      game.onGameResize(Vector2(1024, 1300));
      expect(game.arenaRect.width, lessThanOrEqualTo(460));
      game.disposeNotifiers();
    });
  });

  group('coin timing', () {
    test('the seed of an endless run picks its offers', () {
      List<String> offers(int? seed) => [
        for (final offer in CogClashGame.endless(
          _setup(1, null),
          runSeed: seed,
        ).shop.offers)
          '$offer ${offer.price}',
      ];
      final runs = {for (var seed = 0; seed < 9; seed++) '${offers(seed)}'};
      expect(runs.length, greaterThan(1));
      expect(offers(7), offers(7));
      final game = CogClashGame.endless(_setup(1, null));
      expect(game.runSeed, isNotNull);
    });

    test('interest is 1 coin per 5 kept, at most 3', () {
      expect(CogShop.interestFor(0), 0);
      expect(CogShop.interestFor(4), 0);
      expect(CogShop.interestFor(5), 1);
      expect(CogShop.interestFor(9), 1);
      expect(CogShop.interestFor(10), 2);
      expect(CogShop.interestFor(15), 3);
      expect(CogShop.interestFor(40), 3, reason: 'capped');
      final shop = CogShop(CogLevel.forLevel(4))..coins = 12;
      expect(shop.interest, 2);
      expect(shop.waveCleared(), 2);
      expect(shop.coins, 14);
    });

    test('the reroll price rises in a wave and resets when it falls', () {
      final shop = CogShop(CogLevel.forLevel(4))..coins = 20;
      expect(shop.rerollPrice, 1);
      expect(shop.reroll(), isTrue);
      expect(shop.coins, 19);
      expect(shop.rerollPrice, 2);
      expect(shop.reroll(), isTrue);
      expect(shop.coins, 17);
      expect(shop.reroll(), isTrue);
      expect(shop.coins, 14);
      expect(shop.rerollPrice, 4);
      shop.coins = 3;
      expect(shop.reroll(), isFalse, reason: 'price above the coins');
      expect(shop.coins, 3);
      shop.waveCleared();
      expect(shop.rerollPrice, 1);
    });

    test('a locked offer survives rerolls and clears on buy', () {
      final shop = CogShop(CogLevel.forLevel(6))..coins = 100;
      shop.toggleLock(1);
      final kept = shop.offers[1];
      final seen = <Gear>{};
      for (var i = 0; i < 6; i++) {
        expect(shop.reroll(), isTrue);
        expect(shop.offers[1], kept);
        seen.addAll([shop.offers[0], shop.offers[2]]);
      }
      expect(seen.length, greaterThan(1), reason: 'the others change');
      shop.toggleLock(2);
      expect(shop.lockedOffer, 2, reason: 'one lock at a time');
      shop.toggleLock(2);
      expect(shop.lockedOffer, isNull, reason: 'a second tap frees it');
      shop.toggleLock(0);
      expect(shop.buy(1), isNotNull);
      expect(shop.lockedOffer, 0, reason: 'buying another offer keeps it');
      expect(shop.buy(0), isNotNull);
      expect(shop.lockedOffer, isNull);
    });

    test('shops with the same level and choices deal the same gears', () {
      List<Gear> run() {
        final shop = CogShop(CogLevel.forLevel(7))..coins = 50;
        shop.toggleLock(0);
        shop.reroll();
        shop.buy(2);
        shop.reroll();
        return List.of(shop.offers);
      }

      expect(run(), run());
    });

    testWithGame<CogClashGame>(
      'a wave falling pays interest and resets the reroll price',
      _game(4),
      (game) async {
        _prepare(game);
        game.shop.coins = 20;
        expect(game.reroll(), isTrue);
        expect(game.reroll(), isTrue);
        expect(game.shop.rerollPrice, 3);
        game.battle.setPowers([999, 999]);
        for (var i = 0; i < 60 * 60 && game.battle.wavesCleared == 0; i++) {
          game.update(1 / 60);
        }
        expect(game.battle.wavesCleared, 1);
        expect(game.shop.rerollPrice, 1);
        expect(game.interestPaid, 3);
        expect(game.shop.coins, 17 + game.battle.coinsEarned + 3);
      },
    );

    testWithGame<CogClashGame>(
      'the lock button locks an offer without picking it',
      _game(4),
      (game) async {
        _prepare(game);
        game.onTapDown(_tap(game, game.lockRect(2).center));
        expect(game.shop.lockedOffer, 2);
        expect(game.selectedOffer, isNull);
        final kept = game.shop.offers[2];
        expect(game.reroll(), isTrue);
        expect(game.shop.offers[2], kept);
        game.onTapDown(_tap(game, game.offerRect(2).topLeft + Offset(8, 8)));
        expect(game.selectedOffer, 2);
      },
    );

    testWithGame<CogClashGame>(
      'from level 4 sockets hide the gain but still warn of a jam',
      _game(4),
      (game) async {
        _prepare(game);
        expect(game.showsGains, isFalse);
        // 2 at 6 and 4 at 7 feed weapon 5. A 2 at 11 merges into 6 as a
        // 4, which merges into 7 as an 8: socket 6 empties and the chain
        // jams.
        game.board
          ..place(6, const Gear.number(2))
          ..place(7, const Gear.number(4));
        game.shop.offers[0] = const Gear.number(2);
        game.shop.coins = 10;
        expect(game.selectOffer(0), isTrue);
        expect(game.previewGain(11), lessThan(0));
        expect(game.previewLabel(11), CogClashGame.jamLabel);
        expect(game.previewGain(8), greaterThan(0));
        expect(game.previewLabel(8), isNull, reason: 'numbers hidden');
      },
    );

    testWithGame<CogClashGame>(
      'levels up to 3 show the exact gain and the jam',
      _game(3),
      (game) async {
        _prepare(game);
        expect(game.showsGains, isTrue);
        expect(CogClashGame.showGainsUntilLevel, 3);
        game.board
          ..place(6, const Gear.number(2))
          ..place(7, const Gear.number(4));
        game.shop.offers[0] = const Gear.number(2);
        game.shop.coins = 10;
        expect(game.selectOffer(0), isTrue);
        expect(game.previewLabel(11), '${game.previewGain(11)}');
        expect(game.previewLabel(8), '+${game.previewGain(8)}');
      },
    );

    testWithGame<CogClashGame>(
      'the endless run hides the gain numbers',
      _endless(),
      (game) async {
        _prepare(game);
        expect(game.showsGains, isFalse);
        expect(game.selectOffer(0) || game.selectOffer(1), isTrue);
        for (var s = 0; s < game.board.socketCount; s++) {
          expect(game.previewLabel(s), isNull);
        }
      },
    );
  });

  group('balance', () {
    test('a bot that uses multipliers wins most of levels 1 to 60', () {
      final wins = [
        for (var level = 1; level <= 60; level++)
          if (CogBot(CogLevel.forLevel(level)).play() > 0) level,
      ];
      expect(wins.length, greaterThan(50));
    });

    test('levels 1 to 60 can all be won with 3 stars', () {
      const tries = 60;
      for (var level = 1; level <= 60; level++) {
        final config = CogLevel.forLevel(level);
        final found = Iterable<int>.generate(tries)
            .any((seed) => CogBot(config, seed: seed).play() == 3);
        expect(found, isTrue, reason: 'level $level');
      }
    });
  });

  group('live run', () {
    testWithGame<CogClashGame>(
      'the wave walks after the countdown and gears can still be placed',
      _game(1, sounds: _sounds),
      (game) async {
        _prepare(game);
        _sounds.events.clear();
        expect(game.hasProgress, isFalse);
        for (var i = 0; i < 60 * (CogBattle.countdown + 0.5); i++) {
          game.update(1 / 60);
        }
        expect(game.battle.isWaiting, isFalse);
        expect(game.hasProgress, isTrue);
        expect(_sounds.events, contains('whoosh'));
        expect(game.selectOffer(0), isTrue);
        expect(game.tapSocket(game.config.hintSocket!), isTrue);
        expect(game.battle.powers.first, greaterThan(0));
      },
    );

    testWithGame<CogClashGame>(
      'defeated enemies pay coins into the shop',
      _game(2),
      (game) async {
        _prepare(game);
        _buyWhatHelps(game);
        final coins = game.shop.coins;
        for (var i = 0; i < 60 * 60 && game.battle.kills == 0; i++) {
          game.update(1 / 60);
        }
        expect(game.battle.kills, greaterThan(0));
        expect(game.shop.coins, greaterThan(coins));
        expect(game.killBursts, game.battle.kills);
      },
    );

    for (var level = 1; level <= 10; level++) {
      testWithGame<CogClashGame>(
        'the auto player wins level $level',
        _game(level),
        (game) async {
          _prepare(game);
          _autoPlay(game);
          final result = game.result.value;
          expect(result, isNotNull);
          expect(result!.won, isTrue, reason: game.status.value);
          expect(result.stars, inInclusiveRange(1, 3));
          expect(game.killBursts, game.battle.kills);
        },
      );
    }

    for (final level in [1, 5, 10]) {
      testWithGame<CogClashGame>(
        'doing nothing loses level $level',
        _game(level),
        (game) async {
          _prepare(game);
          _idle(game);
          expect(game.result.value?.won, isFalse);
          expect(game.result.value?.reason, 'Your fighter fell');
        },
      );
    }

    testWithGame<CogClashGame>(
      'the endless run ends with the waves cleared as score',
      _endless(),
      (game) async {
        _prepare(game);
        expect(game.isEndless, isTrue);
        _autoPlay(game, seconds: 1200);
        final result = game.result.value;
        expect(result, isNotNull, reason: game.status.value);
        expect(result!.won, isFalse);
        expect(result.score, game.battle.wavesCleared);
        expect(result.score, greaterThanOrEqualTo(3));
        expect(result.reason, 'Your fighter fell');
      },
    );

    testWithGame<CogClashGame>(
      'the endless run without gears scores 0',
      _endless(),
      (game) async {
        _prepare(game);
        _idle(game);
        expect(game.result.value?.score, 0);
      },
    );
  });

  test('the text cache does not grow without limit', () {
    final cache = TextCache();
    for (var i = 0; i < 1000; i++) {
      cache.get('Wave HP $i', size: 15, color: AppColors.text);
    }
    expect(cache.length, lessThanOrEqualTo(CanvasTexts.maxEntries));
  });

  // Level 5 has swarms, level 9 runners and armored waves.
  for (final level in [5, 9]) {
    testWithGame<CogClashGame>(
      'renders the countdown and the fight of level $level on phone and '
      'tablet sizes',
      _game(level),
      (game) async {
        void paint() {
          final recorder = PictureRecorder();
          game.render(Canvas(recorder));
          recorder.endRecording().dispose();
        }

        for (final size in [Vector2(411, 700), Vector2(1024, 1300)]) {
          game.onGameResize(size);
          paint();
        }
        for (var i = 0; i < 60 * 40 && game.result.value == null; i++) {
          if (i % 30 == 0) {
            _buyWhatHelps(game);
            paint();
          }
          game.update(1 / 60);
        }
        _autoPlay(game);
        paint();
        expect(game.result.value, isNotNull);
      },
    );
  }

  group('Zen', () {
    test('a fighter without power gets back up and never loses', () {
      final config = CogLevel.forLevel(3);
      final battle = CogBattle(config, [
        for (final _ in config.weapons) 0,
      ], zen: true);
      for (var i = 0; i < 2000; i++) {
        battle.advance(0.5);
      }
      expect(battle.won, isNull);
      expect(battle.revives, greaterThan(0));
      expect(battle.fighterHp, greaterThan(0));
    });

    test('the game passes Zen to the battle', () {
      final game = CogClashGame(zenSetup(1));
      expect(game.battle.zen, isTrue);
    });
  });
}

final _sounds = _FakeSounds();

TapDownEvent _tap(FlameGame game, Offset position) => TapDownEvent(
  1,
  game,
  TapDownDetails(
    globalPosition: position,
    localPosition: position,
    kind: PointerDeviceKind.touch,
  ),
);
