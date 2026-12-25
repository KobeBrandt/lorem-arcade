import 'dart:math';

import 'package:lorem_arcade/games/dice_forge/forge_model.dart';

/// One step of a line of play, applied to a battle.
typedef _Step = void Function(ForgeBattle battle);

/// A line of play, newest step first, so lines share their beginning.
class _Line {
  const _Line(this.before, this.step);

  final _Line? before;
  final _Step step;

  void applyTo(ForgeBattle battle) {
    final steps = <_Step>[];
    for (_Line? at = this; at != null; at = at.before) {
      steps.add(at.step);
    }
    for (final step in steps.reversed) {
      step(battle);
    }
  }
}

/// What one round can do: damage, block and healing, and how.
class _Outcome {
  const _Outcome(this.out, this.play);

  final ForgeOutput out;
  final _Step play;

  bool beats(_Outcome other) =>
      out.damage >= other.out.damage &&
      out.block >= other.out.block &&
      out.heal >= other.out.heal;
}

/// Health left on both sides after some rounds.
class _State {
  const _State(this.hp, this.foeHp, this.line);

  final int hp;
  final int foeHp;
  final _Line? line;
}

/// Looks for the play that keeps the most health on a Dice Forge level,
/// as if the player knew every die to come. It tries all rerolls, all
/// placements and all new parts.
class ForgeSearch {
  ForgeSearch(this.level);

  static const int _maxRounds = 14;

  final ForgeLevel level;

  /// The battle after the best play found, or null when no play wins.
  /// Played with the real rules, so it proves the line. A play that keeps
  /// [enough] health ends the search.
  ForgeBattle? best({int? enough}) {
    final battle = ForgeBattle(level);
    final line = _bestLine(battle, enough ?? level.hp);
    if (line == null) return null;
    line.applyTo(battle);
    return battle;
  }

  _Line? _bestLine(ForgeBattle start, int enough) {
    var entries = [(start.hp, null as _Line?, level.machine)];
    for (var fight = 0; fight < level.foes.length; fight++) {
      final last = fight == level.foes.length - 1;
      final goal = last ? enough : level.hp;
      final wins = <(int, _Line?, List<SlotKind>)>[];
      for (final (hp, line, machine) in entries) {
        final win = _fight(fight, machine, hp, line, goal);
        if (win != null) wins.add((win.hp, win.line, machine));
        if (win != null && win.hp >= goal && last) break;
      }
      if (wins.isEmpty) return null;
      if (last) {
        return wins.reduce((a, b) => b.$1 > a.$1 ? b : a).$2;
      }
      entries = [for (final win in wins) ..._withNewParts(win)];
    }
    return null;
  }

  /// [win] with each of the parts on offer after it.
  List<(int, _Line?, List<SlotKind>)> _withNewParts(
    (int, _Line?, List<SlotKind>) win,
  ) {
    final (hp, line, machine) = win;
    final battle = ForgeBattle(level);
    line!.applyTo(battle);
    if (battle.phase != ForgePhase.choosing) return [win];
    return [
      for (var i = 0; i < battle.offers.length; i++)
        (hp, _Line(line, (b) => b.choose(i)), [...machine, battle.offers[i]]),
    ];
  }

  /// The win of fight [fight] with the most health left, or the first one
  /// with [enough], or null.
  _State? _fight(
    int fight,
    List<SlotKind> machine,
    int hp,
    _Line? line,
    int enough,
  ) {
    final foe = level.foes[fight];
    _State? win;
    var front = [_State(hp, foe.hp, line)];
    for (var round = 1; round <= _maxRounds && front.isNotEmpty; round++) {
      final intent = foe.pattern[(round - 1) % foe.pattern.length];
      final outcomes = _roundOutcomes(fight, round, machine);
      final next = <_State>[];
      for (final state in front) {
        for (final outcome in outcomes) {
          final after = _after(state, outcome, intent, foe);
          if (after.foeHp > 0) {
            if (after.hp > (win?.hp ?? 0)) next.add(after);
          } else if (after.hp > (win?.hp ?? 0)) {
            win = after;
          }
        }
      }
      if (win != null && win.hp >= enough) return win;
      front = _bestStates(next);
    }
    return win;
  }

  _State _after(
    _State state,
    _Outcome outcome,
    ForgeIntent intent,
    ForgeFoe foe,
  ) {
    final line = _Line(state.line, outcome.play);
    final out = outcome.out;
    final hp = min(level.hp, state.hp + out.heal);
    final int foeHp = state.foeHp - max(0, out.damage - intent.guard);
    if (foeHp <= 0) return _State(hp, 0, line);
    return _State(
      hp - max(0, intent.hit - out.block),
      min(foe.hp, foeHp + intent.heal).toInt(),
      line,
    );
  }

  /// [states] without those that are no better than another in both.
  List<_State> _bestStates(List<_State> states) {
    states.sort((a, b) => a.foeHp != b.foeHp ? a.foeHp - b.foeHp : b.hp - a.hp);
    final kept = <_State>[];
    for (final state in states) {
      if (kept.isEmpty || state.hp > kept.last.hp) kept.add(state);
    }
    return kept;
  }

  /// Everything the machine can do in one round, over all rerolls.
  List<_Outcome> _roundOutcomes(int fight, int round, List<SlotKind> machine) {
    final found = <_Outcome>[];
    final seen = <String>{};
    int roll(int salt, int index) {
      final seed = forgeSeed(level.number, fight, round, salt, level.variant);
      final random = Random(seed);
      for (var i = 0; i < index; i++) {
        random.nextInt(6);
      }
      return random.nextInt(6) + 1;
    }

    void explore(
      List<int?> tray,
      int rerolls,
      int done,
      Set<int> tinkers,
      List<_Step> steps,
    ) {
      final values = tray.nonNulls.toList()..sort();
      if (!seen.add('$values $rerolls $done $tinkers')) return;
      _place(machine, tray, steps, found);
      for (var die = 0; die < tray.length; die++) {
        final value = tray[die];
        if (value == null) continue;
        if (rerolls > 0) {
          final next = [...tray]..[die] = roll(50 + done, 0);
          explore(next, rerolls - 1, done + 1, tinkers, [
            ...steps,
            (b) => b.reroll(die),
          ]);
        }
        for (var slot = 0; slot < machine.length; slot++) {
          if (machine[slot] != SlotKind.tinker || tinkers.contains(slot)) {
            continue;
          }
          if (!SlotKind.tinker.acceptsValue(value)) continue;
          explore(
            [...tray]..[die] = null,
            rerolls + 1,
            done,
            {...tinkers, slot},
            [...steps, (b) => b.place(die, slot)],
          );
        }
      }
    }

    explore(
      [for (var i = 0; i < forgeDiceCount; i++) roll(0, i)],
      level.rerolls,
      0,
      const {},
      const [],
    );
    return found;
  }

  /// Adds every useful way to put the dice of [tray] into [machine].
  void _place(
    List<SlotKind> machine,
    List<int?> tray,
    List<_Step> steps,
    List<_Outcome> found,
  ) {
    final left = [...tray];
    final placed = <(int, int)>[];

    void add(int damage, int block, int heal) {
      final plan = [...placed];
      final outcome = _Outcome(ForgeOutput(damage, block, heal), (b) {
        for (final step in steps) {
          step(b);
        }
        for (final (die, slot) in plan) {
          b.place(die, slot);
        }
        b.fire();
      });
      if (found.any((other) => other.beats(outcome))) return;
      found
        ..removeWhere(outcome.beats)
        ..add(outcome);
    }

    void fill(int slot, int boost, int damage, int block, int heal) {
      if (slot == machine.length) return add(damage, block, heal);
      fill(slot + 1, 1, damage, block, heal);
      final kind = machine[slot];
      if (kind == SlotKind.tinker) return;
      for (final dice in _sets(kind, left)) {
        final values = [for (final die in dice) left[die]!];
        for (final die in dice) {
          left[die] = null;
          placed.add((die, slot));
        }
        final sum = values.fold(0, (a, b) => a + b) * boost;
        switch (kind) {
          case SlotKind.hammer:
            fill(slot + 1, 1, damage + sum, block, heal);
          case SlotKind.plate:
            fill(slot + 1, 1, damage, block + sum, heal);
          case SlotKind.twin:
            fill(slot + 1, 1, damage + sum * 2, block, heal);
          case SlotKind.bulwark:
            fill(slot + 1, 1, damage, block + bulwarkBlock * boost, heal);
          case SlotKind.ladder:
            fill(slot + 1, 1, damage, block, heal + ladderHeal * boost);
          case SlotKind.spike:
            fill(slot + 1, 1, damage + spikeDamage * boost, block, heal);
          case SlotKind.bellows:
            fill(slot + 1, boost * 2, damage, block, heal);
          case SlotKind.tinker:
            break;
        }
        for (final (i, die) in dice.indexed) {
          left[die] = values[i];
          placed.removeLast();
        }
      }
    }

    fill(0, 1, 0, 0, 0);
  }

  /// The different full sets of dice in [tray] that fit [kind].
  Iterable<List<int>> _sets(SlotKind kind, List<int?> tray) sync* {
    final seen = <String>{};
    final picked = <int>[];
    Iterable<List<int>> pick(int from) sync* {
      final values = [for (final die in picked) tray[die]!];
      if (!kind.acceptsSet(values)) return;
      if (picked.length == kind.capacity) {
        if (seen.add('${values..sort()}')) yield [...picked];
        return;
      }
      for (var die = from; die < tray.length; die++) {
        if (tray[die] == null) continue;
        picked.add(die);
        yield* pick(die + 1);
        picked.removeLast();
      }
    }

    yield* pick(0);
  }
}
