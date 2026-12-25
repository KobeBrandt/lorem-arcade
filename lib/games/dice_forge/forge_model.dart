import 'dart:math';

/// Dice a round rolls.
const int forgeDiceCount = 5;

/// Most parts a machine can hold (a 2 by 4 grid).
const int forgeMaxSlots = 8;

/// Block a filled Bulwark gives.
const int bulwarkBlock = 9;

/// Damage a filled Spike deals.
const int spikeDamage = 6;

/// Health a filled Ladder gives back.
const int ladderHeal = 6;

/// The kinds of part a forge machine is built from. Each takes
/// [capacity] dice that must meet its rule and only works when full.
enum SlotKind {
  /// Any die: deal its value.
  hammer('Hammer', 'Any die', 'Deal its value', 1),

  /// Any die: block its value.
  plate('Plate', 'Any die', 'Block its value', 1),

  /// Two equal dice: deal their sum twice.
  twin('Twin Press', 'A pair', 'Deal sum ×2', 2),

  /// A 5 or a 6: block a fixed amount.
  bulwark('Bulwark', '5 or 6', 'Block $bulwarkBlock', 1),

  /// An odd die: doubles the next part.
  bellows('Bellows', 'Odd die', 'Double next part', 1),

  /// A 1, 2 or 3: one more reroll right away. The die stays in.
  tinker('Tinker', '1, 2 or 3', '+1 reroll now', 1),

  /// Three dice in a row, like 2 3 4: heal.
  ladder('Ladder', 'Run of 3', 'Heal $ladderHeal', 3),

  /// A 1 or a 2: deal a fixed amount.
  spike('Spike', '1 or 2', 'Deal $spikeDamage', 1);

  const SlotKind(this.title, this.rule, this.effect, this.capacity);

  final String title;

  /// Which dice fit, for example 'A pair'.
  final String rule;

  /// What the part does when full, for example 'Deal sum ×2'.
  final String effect;

  /// Dice the part needs.
  final int capacity;

  /// True when one die of [value] may go in this kind of part at all.
  bool acceptsValue(int value) => switch (this) {
    SlotKind.bulwark => value >= 5,
    SlotKind.bellows => value.isOdd,
    SlotKind.tinker => value <= 3,
    SlotKind.spike => value <= 2,
    _ => true,
  };

  /// True when [values] (no more than [capacity]) can still become a
  /// full, working set.
  bool acceptsSet(List<int> values) {
    if (values.length > capacity) return false;
    if (!values.every(acceptsValue)) return false;
    switch (this) {
      case SlotKind.twin:
        return values.toSet().length <= 1;
      case SlotKind.ladder:
        if (values.toSet().length != values.length) return false;
        if (values.isEmpty) return true;
        return values.reduce(max) - values.reduce(min) <= capacity - 1;
      default:
        return true;
    }
  }
}

/// One part of the machine with the dice placed in it, by die index.
class ForgeSlot {
  ForgeSlot(this.kind);

  final SlotKind kind;

  /// Indexes into [ForgeBattle.dice].
  final List<int> dice = [];

  /// True once a Tinker gave its reroll: its die can no longer leave.
  bool locked = false;

  bool get isFull => dice.length == kind.capacity;
}

/// What a foe does in one round. A charging foe does nothing now and
/// hits for [attack] in the round after.
class ForgeIntent {
  const ForgeIntent({
    this.attack = 0,
    this.guard = 0,
    this.heal = 0,
    this.charging = false,
  });

  const ForgeIntent.charge(int hit) : this(attack: hit, charging: true);

  /// Damage at the end of the round (or next round when [charging]).
  final int attack;

  /// Damage of yours this foe soaks up this round.
  final int guard;

  /// Health the foe gets back after your machine fires.
  final int heal;

  final bool charging;

  /// Damage this round.
  int get hit => charging ? 0 : attack;

  /// Short text for the intent badge, for example 'Attack 6 · Guard 4'.
  String get label {
    if (charging) return 'Charging: $attack next';
    final parts = [
      if (attack > 0) 'Attack $attack',
      if (guard > 0) 'Guard $guard',
      if (heal > 0) 'Heal $heal',
    ];
    return parts.isEmpty ? 'Waiting' : parts.join(' · ');
  }
}

/// A foe of a level: its name, health and the intents it cycles through.
class ForgeFoe {
  const ForgeFoe(this.name, this.hp, this.pattern);

  final String name;
  final int hp;
  final List<ForgeIntent> pattern;
}

/// One level: the starting machine and the foes to beat in a row.
class ForgeLevel {
  const ForgeLevel({
    required this.number,
    required this.machine,
    required this.foes,
    required this.hp,
    required this.rerolls,
    this.rewards = const [],
    this.variant = 0,
  });

  final int number;
  final List<SlotKind> machine;
  final List<ForgeFoe> foes;

  /// Your health at the start; it carries over between fights.
  final int hp;

  /// Picks other foes and dice for a level that cannot be won well with
  /// its own; 0 for most levels.
  final int variant;

  /// Rerolls every round.
  final int rerolls;

  /// Parts offered between fights. Empty means no picks.
  final List<SlotKind> rewards;
}

/// What the machine does with the dice now in it.
class ForgeOutput {
  const ForgeOutput(this.damage, this.block, this.heal);

  final int damage;
  final int block;
  final int heal;
}

/// What happened when the machine last fired.
class ForgeReport {
  const ForgeReport({
    required this.dealt,
    required this.soaked,
    required this.taken,
    required this.blocked,
    required this.healed,
    required this.foeHealed,
    required this.killed,
  });

  final int dealt;
  final int soaked;
  final int taken;
  final int blocked;
  final int healed;
  final int foeHealed;
  final bool killed;
}

enum ForgePhase { placing, choosing, won, lost }

/// Stars for a won level: 3 with at least 60% health left, 2 with at
/// least 30%, else 1.
int forgeStars(int hp, int maxHp) {
  if (hp * 10 >= maxHp * 6) return 3;
  if (hp * 10 >= maxHp * 3) return 2;
  return 1;
}

/// Seed of the dice of one round; [salt] tells rerolls apart and
/// [variant] is that of the level.
int forgeSeed(int level, int fight, int round, int salt, [int variant = 0]) =>
    level * 1000003 +
    fight * 92821 +
    round * 7919 +
    salt * 131 +
    variant * 500009 +
    17;

/// One level of Dice Forge, without any screen: the machine, the dice,
/// your health and the foes. [ForgeBattle] knows every rule; the game
/// only shows it and passes taps on.
///
/// Every round rolls [forgeDiceCount] dice from a seed of the level,
/// fight and round, so a level always deals the same first rolls.
/// Rerolls are seeded too.
class ForgeBattle {
  ForgeBattle(this.level)
    : hp = level.hp,
      maxHp = level.hp,
      machine = [for (final k in level.machine) ForgeSlot(k)] {
    _startFight();
  }

  final ForgeLevel level;
  final List<ForgeSlot> machine;
  int hp;
  final int maxHp;

  int fight = 0;
  int round = 0;
  int foeHp = 0;
  int _step = 0;
  int _rerollsDone = 0;
  int rerollsLeft = 0;

  /// The dice of this round. A die is in the tray unless a slot holds it.
  final List<int> dice = [];

  ForgePhase phase = ForgePhase.placing;

  /// Parts to pick from while [phase] is [ForgePhase.choosing].
  List<SlotKind> offers = const [];

  ForgeReport? lastReport;

  ForgeFoe get foe => level.foes[fight];

  ForgeIntent get intent => foe.pattern[_step % foe.pattern.length];

  /// The intent after this one, for a peek.
  ForgeIntent get nextIntent => foe.pattern[(_step + 1) % foe.pattern.length];

  bool get over => phase == ForgePhase.won || phase == ForgePhase.lost;

  /// Slot holding die [die], or -1 when it is in the tray.
  int slotOf(int die) {
    for (var i = 0; i < machine.length; i++) {
      if (machine[i].dice.contains(die)) return i;
    }
    return -1;
  }

  bool inTray(int die) => slotOf(die) < 0;

  /// True when die [die] may go into slot [slot] now.
  bool canPlace(int die, int slot) {
    if (phase != ForgePhase.placing) return false;
    if (die < 0 || die >= dice.length || slot < 0 || slot >= machine.length) {
      return false;
    }
    if (!inTray(die)) return false;
    final s = machine[slot];
    return s.kind.acceptsSet([for (final d in s.dice) dice[d], dice[die]]);
  }

  /// Puts die [die] into slot [slot]. A Tinker that fills up gives its
  /// reroll at once. Returns false when the die does not fit.
  bool place(int die, int slot) {
    if (!canPlace(die, slot)) return false;
    final s = machine[slot]..dice.add(die);
    if (s.kind == SlotKind.tinker && s.isFull) {
      s.locked = true;
      rerollsLeft++;
    }
    return true;
  }

  /// Takes die [die] back to the tray. Returns false when it is in the
  /// tray already or locked in a Tinker.
  bool unplace(int die) {
    final slot = slotOf(die);
    if (slot < 0 || machine[slot].locked) return false;
    machine[slot].dice.remove(die);
    return true;
  }

  /// Rolls die [die] in the tray again. Returns false without rerolls.
  bool reroll(int die) {
    if (phase != ForgePhase.placing || rerollsLeft <= 0) return false;
    if (die < 0 || die >= dice.length || !inTray(die)) return false;
    final rng = Random(_seed(50 + _rerollsDone));
    _rerollsDone++;
    rerollsLeft--;
    dice[die] = rng.nextInt(6) + 1;
    return true;
  }

  /// What each part multiplies its effect by: 2 behind a full Bellows,
  /// 4 behind two full Bellows in a row, else 1.
  List<int> get boosts {
    final result = <int>[];
    var boost = 1;
    for (final s in machine) {
      result.add(boost);
      boost = s.kind == SlotKind.bellows && s.isFull ? boost * 2 : 1;
    }
    return result;
  }

  /// What part [slot] adds with the dice in it now; nothing unless full.
  ForgeOutput slotOutput(int slot, [int? boost]) {
    final s = machine[slot];
    if (!s.isFull) return const ForgeOutput(0, 0, 0);
    final m = boost ?? boosts[slot];
    final values = [for (final d in s.dice) dice[d]];
    return switch (s.kind) {
      SlotKind.hammer => ForgeOutput(values[0] * m, 0, 0),
      SlotKind.plate => ForgeOutput(0, values[0] * m, 0),
      SlotKind.twin => ForgeOutput((values[0] + values[1]) * 2 * m, 0, 0),
      SlotKind.bulwark => ForgeOutput(0, bulwarkBlock * m, 0),
      SlotKind.ladder => ForgeOutput(0, 0, ladderHeal * m),
      SlotKind.spike => ForgeOutput(spikeDamage * m, 0, 0),
      SlotKind.bellows || SlotKind.tinker => const ForgeOutput(0, 0, 0),
    };
  }

  /// The output of the machine with the dice in it now.
  ForgeOutput get output {
    final b = boosts;
    var damage = 0, block = 0, heal = 0;
    for (var i = 0; i < machine.length; i++) {
      final o = slotOutput(i, b[i]);
      damage += o.damage;
      block += o.block;
      heal += o.heal;
    }
    return ForgeOutput(damage, block, heal);
  }

  /// Fires the machine, then the foe acts. Dice left in the tray are
  /// lost. Returns the report, or null when not placing.
  ForgeReport? fire() {
    if (phase != ForgePhase.placing) return null;
    final out = output;
    final now = intent;
    final soaked = min(out.damage, now.guard);
    final dealt = out.damage - soaked;
    foeHp = max(0, foeHp - dealt);
    final before = hp;
    hp = min(maxHp, hp + out.heal);
    final healed = hp - before;
    var taken = 0, blocked = 0, foeHealed = 0;
    final killed = foeHp == 0;
    if (!killed) {
      blocked = min(out.block, now.hit);
      taken = now.hit - blocked;
      hp = max(0, hp - taken);
      final h = min(now.heal, foe.hp - foeHp);
      foeHp += h;
      foeHealed = h;
    }
    final report = ForgeReport(
      dealt: dealt,
      soaked: soaked,
      taken: taken,
      blocked: blocked,
      healed: healed,
      foeHealed: foeHealed,
      killed: killed,
    );
    lastReport = report;
    if (killed) {
      _foeDown();
    } else if (hp == 0) {
      _clear();
      phase = ForgePhase.lost;
    } else {
      _step++;
      _nextRound();
    }
    return report;
  }

  /// Adds offer [index] to the machine and starts the next fight.
  bool choose(int index) {
    if (phase != ForgePhase.choosing) return false;
    if (index < 0 || index >= offers.length) return false;
    machine.add(ForgeSlot(offers[index]));
    offers = const [];
    phase = ForgePhase.placing;
    fight++;
    _startFight();
    return true;
  }

  void _foeDown() {
    _clear();
    if (fight + 1 >= level.foes.length) {
      phase = ForgePhase.won;
      return;
    }
    final room = machine.length < forgeMaxSlots;
    if (level.rewards.isNotEmpty && room) {
      offers = _offers();
      phase = ForgePhase.choosing;
      return;
    }
    fight++;
    _startFight();
  }

  List<SlotKind> _offers() {
    final pool = [...level.rewards];
    final rng = Random(forgeSeed(level.number, fight, 99, 7));
    pool.shuffle(rng);
    return pool.take(3).toList();
  }

  void _startFight() {
    foeHp = foe.hp;
    round = 0;
    _step = 0;
    _nextRound();
  }

  void _clear() {
    for (final s in machine) {
      s.dice.clear();
      s.locked = false;
    }
  }

  int _seed(int salt) =>
      forgeSeed(level.number, fight, round, salt, level.variant);

  void _nextRound() {
    _clear();
    round++;
    _rerollsDone = 0;
    rerollsLeft = level.rerolls;
    final rng = Random(_seed(0));
    dice
      ..clear()
      ..addAll([for (var i = 0; i < forgeDiceCount; i++) rng.nextInt(6) + 1]);
  }
}
