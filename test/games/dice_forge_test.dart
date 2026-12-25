import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/dice_forge/dice_forge_game.dart';
import 'package:lorem_arcade/games/dice_forge/forge_levels.dart';
import 'package:lorem_arcade/games/dice_forge/forge_model.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level, [GameSounds sounds = const SilentSounds()]) =>
    ArcadeSetup(
      level: level,
      style: const BlockStyle(palette: AppColors.blocks),
      sounds: sounds,
      haptics: false,
    );

/// A one-fight level with a fixed machine and foe, for rule tests.
ForgeBattle _battle(
  List<SlotKind> machine,
  List<ForgeIntent> pattern, {
  int foeHp = 100,
  int hp = 30,
  int rerolls = 0,
}) => ForgeBattle(
  ForgeLevel(
    number: 1,
    machine: machine,
    foes: [ForgeFoe('Dummy', foeHp, pattern)],
    hp: hp,
    rerolls: rerolls,
  ),
);

/// Sets the dice of [b] to [values].
void _roll(ForgeBattle b, List<int> values) => b.dice
  ..clear()
  ..addAll(values);

/// Order a reasonable player picks new parts in.
const List<SlotKind> _pickOrder = [
  SlotKind.twin,
  SlotKind.bellows,
  SlotKind.hammer,
  SlotKind.bulwark,
  SlotKind.plate,
  SlotKind.ladder,
  SlotKind.spike,
  SlotKind.tinker,
];

double _score(ForgeBattle b) {
  final out = b.output;
  final intent = b.intent;
  final dealt = (out.damage - intent.guard).clamp(0, 999);
  if (dealt >= b.foeHp) return 10000.0 + out.heal;
  return dealt +
      1.2 * (out.block < intent.hit ? out.block : intent.hit) +
      (out.heal < b.maxHp - b.hp ? out.heal : b.maxHp - b.hp);
}

/// Tries every way to put the tray dice into the open parts and keeps
/// the best by [_score].
void _placeBest(ForgeBattle b) {
  final free = [
    for (var d = 0; d < b.dice.length; d++)
      if (b.inTray(d)) d,
  ];
  var best = -1.0;
  List<(int, int)> bestPlan = const [];
  final plan = <(int, int)>[];
  void search(int i) {
    if (i == free.length) {
      final s = _score(b);
      if (s > best) {
        best = s;
        bestPlan = [...plan];
      }
      return;
    }
    search(i + 1);
    for (var slot = 0; slot < b.machine.length; slot++) {
      if (b.machine[slot].kind == SlotKind.tinker) continue;
      if (!b.place(free[i], slot)) continue;
      plan.add((free[i], slot));
      search(i + 1);
      plan.removeLast();
      b.unplace(free[i]);
    }
  }

  search(0);
  for (final (die, slot) in bestPlan) {
    b.place(die, slot);
  }
}

/// Plays one round like a careful player: feed a Tinker a low die,
/// reroll low dice, then place for the best result and fire.
void _playRound(ForgeBattle b) {
  for (var slot = 0; slot < b.machine.length; slot++) {
    if (b.machine[slot].kind != SlotKind.tinker) continue;
    for (var d = 0; d < b.dice.length; d++) {
      if (b.place(d, slot)) break;
    }
  }
  while (b.rerollsLeft > 0) {
    var low = -1;
    for (var d = 0; d < b.dice.length; d++) {
      if (!b.inTray(d)) continue;
      if (low < 0 || b.dice[d] < b.dice[low]) low = d;
    }
    if (low < 0 || b.dice[low] > 3) break;
    b.reroll(low);
  }
  _placeBest(b);
  b.fire();
}

/// Plays one round like a hasty player: highest dice first, each into
/// the first part it fits, no rerolls, no thought for the foe.
void _hastyRound(ForgeBattle b) {
  final order = [for (var d = 0; d < b.dice.length; d++) d]
    ..sort((x, y) => b.dice[y] - b.dice[x]);
  for (final d in order) {
    for (var slot = 0; slot < b.machine.length; slot++) {
      if (b.place(d, slot)) break;
    }
  }
  b.fire();
}

ForgeBattle _autoPlay(int level, {bool hasty = false}) {
  final b = ForgeBattle(buildForgeLevel(level));
  for (var turn = 0; turn < 200 && !b.over; turn++) {
    if (b.phase == ForgePhase.choosing) {
      final pick = _pickOrder.firstWhere(b.offers.contains);
      b.choose(b.offers.indexOf(pick));
    } else if (hasty) {
      _hastyRound(b);
    } else {
      _playRound(b);
    }
  }
  return b;
}

void main() {
  group('Parts', () {
    test('rules decide which dice fit', () {
      expect(SlotKind.hammer.acceptsSet([1]), isTrue);
      expect(SlotKind.hammer.acceptsSet([1, 2]), isFalse);
      expect(SlotKind.twin.acceptsSet([4, 4]), isTrue);
      expect(SlotKind.twin.acceptsSet([4, 5]), isFalse);
      expect(SlotKind.bulwark.acceptsSet([4]), isFalse);
      expect(SlotKind.bulwark.acceptsSet([5]), isTrue);
      expect(SlotKind.bellows.acceptsSet([3]), isTrue);
      expect(SlotKind.bellows.acceptsSet([6]), isFalse);
      expect(SlotKind.tinker.acceptsSet([3]), isTrue);
      expect(SlotKind.tinker.acceptsSet([4]), isFalse);
      expect(SlotKind.spike.acceptsSet([2]), isTrue);
      expect(SlotKind.spike.acceptsSet([3]), isFalse);
      expect(SlotKind.ladder.acceptsSet([5, 3, 4]), isTrue);
      expect(SlotKind.ladder.acceptsSet([2, 4]), isTrue);
      expect(SlotKind.ladder.acceptsSet([2, 5]), isFalse);
      expect(SlotKind.ladder.acceptsSet([3, 3]), isFalse);
    });

    test('only full parts work and Bellows doubles the next', () {
      final b = _battle(
        [SlotKind.bellows, SlotKind.twin, SlotKind.plate],
        const [ForgeIntent(attack: 5)],
      );
      _roll(b, [3, 4, 4, 6, 1]);
      expect(b.place(1, 1), isTrue);
      expect(b.output.damage, 0); // a Twin Press needs both dice
      expect(b.place(3, 1), isFalse); // 6 is no pair for 4
      expect(b.place(2, 1), isTrue);
      expect(b.output.damage, 16);
      expect(b.place(3, 0), isFalse); // 6 is even
      expect(b.place(0, 0), isTrue);
      expect(b.output.damage, 32);
      expect(b.boosts, [1, 2, 1]);
      expect(b.place(3, 2), isTrue);
      expect(b.output.block, 6);
      expect(b.unplace(0), isTrue);
      expect(b.output.damage, 16);
    });

    test('a Tinker gives a reroll at once and keeps its die', () {
      final b = _battle(
        [SlotKind.tinker, SlotKind.hammer],
        const [ForgeIntent(attack: 1)],
      );
      _roll(b, [2, 6, 1, 1, 1]);
      expect(b.rerollsLeft, 0);
      expect(b.reroll(2), isFalse);
      expect(b.place(0, 0), isTrue);
      expect(b.rerollsLeft, 1);
      expect(b.unplace(0), isFalse);
      expect(b.reroll(0), isFalse); // not in the tray
      expect(b.reroll(2), isTrue);
      expect(b.rerollsLeft, 0);
    });
  });

  group('Rounds', () {
    test('block soaks the attack, guard soaks your damage', () {
      final b = _battle(
        [SlotKind.hammer, SlotKind.plate],
        const [ForgeIntent(attack: 8, guard: 3), ForgeIntent(attack: 2)],
      );
      _roll(b, [6, 5, 1, 1, 1]);
      b.place(0, 0);
      b.place(1, 1);
      final r = b.fire()!;
      expect(r.dealt, 3);
      expect(r.soaked, 3);
      expect(r.blocked, 5);
      expect(r.taken, 3);
      expect(b.foeHp, 97);
      expect(b.hp, 27);
      expect(b.round, 2);
      expect(b.intent.attack, 2);
      expect(b.machine.every((s) => s.dice.isEmpty), isTrue);
    });

    test('a charging foe waits, then hits hard', () {
      final b = _battle(
        [SlotKind.hammer],
        const [ForgeIntent.charge(15), ForgeIntent(attack: 15)],
      );
      expect(b.intent.label, 'Charging: 15 next');
      expect(b.fire()!.taken, 0);
      expect(b.fire()!.taken, 15);
      expect(b.hp, 15);
    });

    test('healing is capped and a foe heals after you fire', () {
      final b = _battle(
        [SlotKind.hammer, SlotKind.ladder],
        const [ForgeIntent(attack: 4, heal: 5)],
        foeHp: 50,
      );
      _roll(b, [6, 2, 3, 4, 1]);
      b.place(0, 0);
      b.place(1, 1);
      b.place(2, 1);
      b.place(3, 1);
      final r = b.fire()!;
      expect(r.healed, 0); // already full
      expect(r.foeHealed, 5);
      expect(b.foeHp, 49); // 50 - 6 + 5
      expect(b.hp, 26);
    });

    test('the last foe down wins, running out of health loses', () {
      final win = _battle(
        [SlotKind.hammer],
        const [ForgeIntent(attack: 1)],
        foeHp: 3,
      );
      _roll(win, [6, 1, 1, 1, 1]);
      win.place(0, 0);
      expect(win.fire()!.killed, isTrue);
      expect(win.phase, ForgePhase.won);
      expect(win.fire(), isNull);

      final lose = _battle(
        [SlotKind.hammer],
        const [ForgeIntent(attack: 40)],
        hp: 10,
      );
      lose.fire();
      expect(lose.hp, 0);
      expect(lose.phase, ForgePhase.lost);
    });

    test('stars come from the health left', () {
      expect(forgeStars(30, 30), 3);
      expect(forgeStars(18, 30), 3);
      expect(forgeStars(17, 30), 2);
      expect(forgeStars(9, 30), 2);
      expect(forgeStars(8, 30), 1);
      expect(forgeStars(1, 30), 1);
    });
  });

  group('Levels', () {
    test('the same level always rolls the same dice', () {
      for (final level in [1, 9, 23]) {
        final a = ForgeBattle(buildForgeLevel(level));
        final b = ForgeBattle(buildForgeLevel(level));
        expect(a.dice, b.dice);
        expect(a.foe.hp, b.foe.hp);
        a.reroll(0);
        b.reroll(0);
        expect(a.dice, b.dice);
        a.fire();
        b.fire();
        expect(a.dice, b.dice);
      }
      expect(
        ForgeBattle(buildForgeLevel(14)).dice,
        isNot(ForgeBattle(buildForgeLevel(15)).dice),
      );
    });

    test('the first levels bring in one rule at a time', () {
      Set<SlotKind> parts(int n) => buildForgeLevel(n).machine.toSet();
      bool any(int n, bool Function(ForgeIntent) test) =>
          buildForgeLevel(n).foes.any((f) => f.pattern.any(test));
      expect(parts(1), {SlotKind.hammer});
      expect(parts(2), {SlotKind.hammer, SlotKind.plate});
      expect(parts(3), contains(SlotKind.twin));
      expect(buildForgeLevel(3).rerolls, 0);
      expect(buildForgeLevel(4).rerolls, 1);
      for (var n = 1; n < guardFrom; n++) {
        expect(any(n, (i) => i.guard > 0 || i.charging || i.heal > 0), isFalse);
      }
      expect(any(guardFrom, (i) => i.guard > 0), isTrue);
      expect(parts(6), contains(SlotKind.bellows));
      expect(any(chargeFrom, (i) => i.charging), isTrue);
      expect(parts(8), contains(SlotKind.bulwark));
      expect(parts(9), contains(SlotKind.tinker));
      expect(buildForgeLevel(9).foes, hasLength(1));
      expect(buildForgeLevel(10).foes, hasLength(2));
      expect(buildForgeLevel(10).rewards, isNotEmpty);
      expect(parts(11), contains(SlotKind.ladder));
      expect(parts(12), contains(SlotKind.spike));
      for (var n = 1; n < healFrom; n++) {
        expect(any(n, (i) => i.heal > 0), isFalse);
      }
      expect(buildForgeLevel(20).foes, hasLength(3));
    });

    test('foes get tougher as levels go up', () {
      int total(int n) =>
          buildForgeLevel(n).foes.fold(0, (sum, f) => sum + f.hp);
      int hit(int n) => buildForgeLevel(n).foes.first.pattern.first.attack;
      expect(total(30), greaterThan(total(20)));
      expect(total(20), greaterThan(total(10)));
      expect(total(10), greaterThan(total(1)));
      expect(hit(30), greaterThan(hit(1)));
      for (var n = 1; n <= 30; n++) {
        expect(buildForgeLevel(n).machine.length, lessThan(forgeMaxSlots));
      }
    });

    test('after a fight you pick a new part', () {
      final b = ForgeBattle(buildForgeLevel(10));
      final parts = b.machine.length;
      for (var i = 0; i < 100 && b.phase == ForgePhase.placing; i++) {
        _playRound(b);
      }
      expect(b.phase, ForgePhase.choosing);
      expect(b.offers, hasLength(3));
      expect(b.offers.toSet(), hasLength(3));
      final pick = b.offers[1];
      expect(b.choose(5), isFalse);
      expect(b.choose(1), isTrue);
      expect(b.machine.length, parts + 1);
      expect(b.machine.last.kind, pick);
      expect(b.fight, 1);
      expect(b.round, 1);
      expect(b.foeHp, b.foe.hp);
    });

    // Balance: a careful auto-player (feeds a Tinker, rerolls dice of 3
    // or less, then tries every placement for the best damage, block and
    // heal) wins levels 1-20 for sure and most of 21-30, with 3 stars
    // early and mostly 1-2 stars in the twenties. A hasty player
    // (highest dice first into the first part that fits) wins the first
    // levels and drops off later. The test prints both runs.
    test('a careful auto-player wins most of levels 1-30', () {
      final lines = <String>[];
      var wins = 0, hastyWins = 0;
      for (var level = 1; level <= 30; level++) {
        final b = _autoPlay(level);
        final won = b.phase == ForgePhase.won;
        if (won) wins++;
        final stars = won ? forgeStars(b.hp, b.maxHp) : 0;
        if (level <= 20) expect(won, isTrue, reason: 'level $level');
        if (level <= 10) expect(stars, 3, reason: 'level $level');
        final hasty = _autoPlay(level, hasty: true);
        if (hasty.phase == ForgePhase.won) hastyWins++;
        if (level <= 3) {
          expect(hasty.phase, ForgePhase.won, reason: 'hasty $level');
        }
        lines.add(
          'L$level ${won ? 'won' : 'LOST'} hp ${b.hp}/${b.maxHp} '
          'stars $stars · hasty ${hasty.phase.name} hp ${hasty.hp}',
        );
      }
      // ignore: avoid_print
      print('${lines.join('\n')}\ncareful $wins/30 · hasty $hastyWins/30');
      expect(wins, greaterThanOrEqualTo(27));
    });
  });

  group('Game', () {
    testWithGame<DiceForgeGame>(
      'tap a die, tap a part, fire',
      () => DiceForgeGame(_setup(1)),
      (game) async {
        game.onGameResize(Vector2(411, 780));
        final b = game.battle;
        expect(game.status.value, 'HP ${b.hp}/${b.maxHp} · Round 1');
        expect(game.hasProgress, isFalse);
        game.tapAt(game.trayDieRect(0).center);
        expect(game.selected, 0);
        game.tapAt(game.slotRect(0).center);
        expect(b.slotOf(0), 0);
        expect(game.selected, isNull);
        expect(game.hasProgress, isTrue);
        // A tap on the placed die sends it back.
        game.tapAt(game.dieRect(0).center);
        expect(b.inTray(0), isTrue);
        game.dropDie(1, game.slotRect(1).center);
        expect(b.slotOf(1), 1);
        final value = b.dice[1];
        final hp = b.foeHp;
        game.tapAt(game.fireRect.center);
        expect(b.foeHp, hp - value);
        expect(b.round, 2);
        expect(game.log, startsWith('Hit $value'));
      },
    );

    testWithGame<DiceForgeGame>(
      'renders every phase without errors',
      () => DiceForgeGame(_setup(10)),
      (game) async {
        game.onGameResize(Vector2(411, 780));
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        game.render(canvas);
        game.tapAt(game.trayDieRect(2).center);
        game.render(canvas);
        while (game.battle.phase == ForgePhase.placing) {
          _placeBest(game.battle);
          game.fire();
          game.update(0.3);
        }
        game.render(canvas);
        if (game.battle.phase == ForgePhase.choosing) {
          game.tapAt(game.offerRect(0).center);
          expect(game.battle.fight, 1);
        }
        game.render(canvas);
        game.onGameResize(Vector2(1024, 1300));
        game.render(canvas);
        recorder.endRecording();
      },
    );

    test('reports a win with stars and a loss with a reason', () {
      final won = DiceForgeGame(_setup(1));
      for (var i = 0; i < 50 && won.result.value == null; i++) {
        _placeBest(won.battle);
        won.fire();
      }
      expect(won.result.value?.won, isTrue);
      expect(
        won.result.value?.stars,
        forgeStars(won.battle.hp, won.battle.maxHp),
      );

      final lost = DiceForgeGame(_setup(25));
      for (var i = 0; i < 200 && lost.result.value == null; i++) {
        lost.fire(); // never places a die
      }
      expect(lost.result.value?.won, isFalse);
      expect(lost.result.value?.reason, contains('broke your forge'));
    });

    test('plays sounds', () {
      final sounds = _FakeSounds();
      final game = DiceForgeGame(_setup(4, sounds));
      game.tapDie(0);
      game.placeDie(0, 0);
      game.rerollDie(1);
      game.fire();
      expect(sounds.events, containsAll(['tap', 'whoosh']));
      expect(sounds.events.where((e) => e.startsWith('complete')), isNotEmpty);
    });
  });

  group('Taps', () {
    DiceForgeGame open(int level) =>
        DiceForgeGame(_setup(level))..onGameResize(Vector2(412, 800));

    void wait(DiceForgeGame game, double seconds) {
      for (var t = 0.0; t < seconds; t += 0.05) {
        game.update(0.05);
      }
    }

    test('a double tap on Fire plays one round, a later tap the next', () {
      final game = open(1);
      game.tapAt(game.fireRect.center);
      wait(game, 0.2);
      game.tapAt(game.fireRect.center);
      expect(game.battle.round, 2);
      wait(game, 0.4);
      game.tapAt(game.fireRect.center);
      expect(game.battle.round, 3);

      final again = open(1);
      expect(again.replay(game.moves), isTrue);
      expect(again.battle.round, 3);
    });

    test('Reroll without a picked die points at the dice', () {
      final game = open(4);
      final left = game.battle.rerollsLeft;
      final dice = [...game.battle.dice];
      expect(left, greaterThan(0));
      game.tapAt(game.rerollRect.center);
      expect(game.pickHint, 1);
      expect(game.isMoving, isTrue);
      expect(game.battle.rerollsLeft, left);
      expect(game.battle.dice, dice);
      final recorder = PictureRecorder();
      game.render(Canvas(recorder));
      recorder.endRecording();
      wait(game, 1.1);
      expect(game.pickHint, 0);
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
