import 'dart:math';

import 'package:lorem_arcade/games/dice_forge/forge_levels.dart';
import 'package:lorem_arcade/games/dice_forge/forge_model.dart';

/// Plays Dice Forge like a careful player: feeds a Tinker a low die,
/// rerolls low dice, then places for the best result and fires.
///
/// With a [seed] its judgement varies a little, so many seeds together
/// search for a better line.
class CarefulForgeBot {
  CarefulForgeBot({int? seed}) : _random = seed == null ? null : Random(seed);

  static const int _longestFight = 200;

  /// Order a reasonable player picks new parts in.
  static const List<SlotKind> _pickOrder = [
    SlotKind.twin,
    SlotKind.bellows,
    SlotKind.hammer,
    SlotKind.bulwark,
    SlotKind.plate,
    SlotKind.ladder,
    SlotKind.spike,
    SlotKind.tinker,
  ];

  final Random? _random;

  /// How much a blocked hit is worth against a dealt one, this round.
  double _caution = 1.2;

  ForgeBattle play(int level) =>
      playBattle(ForgeBattle(buildForgeLevel(level)));

  /// Plays [b] to its end, or until less than [giveUpBelow] of the health
  /// is left.
  ForgeBattle playBattle(ForgeBattle b, {double giveUpBelow = 0}) {
    for (var turn = 0; turn < _longestFight && !b.over; turn++) {
      if (b.hp < b.maxHp * giveUpBelow) break;
      if (b.phase == ForgePhase.choosing) {
        choose(b);
      } else {
        playRound(b);
      }
    }
    return b;
  }

  void choose(ForgeBattle b) {
    final random = _random;
    if (random != null && random.nextInt(3) == 0) {
      b.choose(random.nextInt(b.offers.length));
      return;
    }
    b.choose(b.offers.indexOf(_pickOrder.firstWhere(b.offers.contains)));
  }

  void playRound(ForgeBattle b) {
    final random = _random;
    if (random != null) _caution = 0.4 + random.nextDouble() * 1.6;
    for (var slot = 0; slot < b.machine.length; slot++) {
      if (b.machine[slot].kind != SlotKind.tinker) continue;
      for (var d = 0; d < b.dice.length; d++) {
        if (b.place(d, slot)) break;
      }
    }
    _reroll(b, keepFrom: random == null ? 4 : 2 + random.nextInt(4));
    placeBest(b);
    b.fire();
  }

  void _reroll(ForgeBattle b, {required int keepFrom}) {
    while (b.rerollsLeft > 0) {
      final tray = [
        for (var d = 0; d < b.dice.length; d++)
          if (b.inTray(d)) d,
      ];
      if (tray.isEmpty) return;
      final low = tray.reduce((x, y) => b.dice[y] < b.dice[x] ? y : x);
      if (b.dice[low] >= keepFrom) return;
      b.reroll(low);
    }
  }

  double _score(ForgeBattle b) {
    final out = b.output;
    final intent = b.intent;
    final dealt = max(0, out.damage - intent.guard);
    if (dealt >= b.foeHp) return 10000.0 + out.heal;
    return dealt +
        _caution * min(out.block, intent.hit) +
        min(out.heal, b.maxHp - b.hp);
  }

  /// Tries every way to put the tray dice into the open parts and keeps
  /// the best by [_score].
  void placeBest(ForgeBattle b) {
    final free = [
      for (var d = 0; d < b.dice.length; d++)
        if (b.inTray(d)) d,
    ]..sort((x, y) => b.dice[x].compareTo(b.dice[y]));
    var best = -1.0;
    List<(int, int)> bestPlan = const [];
    final plan = <(int, int)>[];
    void search(int i) {
      if (i == free.length) {
        final score = _score(b);
        if (score <= best) return;
        best = score;
        bestPlan = [...plan];
        return;
      }
      search(i + 1);
      // Of equal dice only the first ones need to be placed.
      final twinLeft =
          i > 0 &&
          b.dice[free[i]] == b.dice[free[i - 1]] &&
          b.inTray(free[i - 1]);
      if (twinLeft) return;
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
}
