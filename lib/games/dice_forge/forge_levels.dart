import 'dart:math';

import 'forge_model.dart';

/// Foe names, picked by level and fight.
const List<String> forgeFoeNames = [
  'Rust Mite',
  'Slag Toad',
  'Cinder Crab',
  'Bolt Beetle',
  'Ash Golem',
  'Clinker',
  'Soot Wyrm',
  'Brass Hound',
  'Magma Moth',
  'Iron Grub',
  'Ember Ogre',
  'Scrap Knight',
];

/// What a level's foes may do besides a plain attack.
class _Moves {
  const _Moves({this.guard = false, this.charge = false, this.heal = false});

  final bool guard;
  final bool charge;
  final bool heal;
}

/// First level where foes guard, charge and heal, and where you get
/// rerolls, Bellows, Bulwark, Tinker, two fights with picks, Ladder and
/// Spike. Levels before 13 add one rule at a time.
const int guardFrom = 5;
const int chargeFrom = 7;
const int healFrom = 13;

/// From this level on foes get no stronger: your health, dice and
/// machine stop growing here too.
const int toughestFoeLevel = 30;

/// The [ForgeLevel.variant] of levels whose first version was no good: a
/// careful player lost, or nobody could get 3 stars. The test checks this
/// up to level 150.
const Map<int, int> forgeVariants = {
  29: 1,
  32: 1,
  42: 1,
  44: 1,
  53: 1,
  55: 2,
  59: 1,
  61: 1,
  65: 1,
  69: 1,
  71: 2,
  83: 2,
  93: 1,
  101: 1,
  102: 2,
  117: 2,
  129: 1,
  135: 1,
  140: 1,
  148: 1,
  149: 3,
};

/// Builds level [number] (1-based). The same number always gives the
/// same level. [variant] is only given to look for a better one.
ForgeLevel buildForgeLevel(int number, {int? variant}) {
  final n = max(1, number);
  final pick = variant ?? forgeVariants[n] ?? 0;
  final rng = Random(number * 4931 + 77 + pick * 999983);
  final moves = _Moves(
    guard: n >= guardFrom,
    charge: n >= chargeFrom,
    heal: n >= healFrom,
  );
  final machine = _machine(n, rng);
  final fights = n < 10 ? 1 : (n < 20 ? 2 : 3);
  final foes = [
    for (var f = 0; f < fights; f++) _foe(n, f, fights, moves, rng),
  ];
  return ForgeLevel(
    number: n,
    machine: machine,
    foes: foes,
    hp: 24 + min(n, 30) ~/ 2 + (fights - 1) * 6,
    rerolls: n < 4 ? 0 : (n < 22 ? 1 : 2),
    rewards: fights > 1 ? _rewards(n) : const [],
    variant: pick,
  );
}

List<SlotKind> _machine(int n, Random rng) {
  const h = SlotKind.hammer, p = SlotKind.plate, t = SlotKind.twin;
  switch (n) {
    case 1:
      return [h, h, h];
    case 2:
      return [h, h, p];
    case 3 || 4 || 5:
      return [h, t, p];
    case 6 || 7:
      return [SlotKind.bellows, h, t, p];
    case 8:
      return [SlotKind.bellows, h, t, SlotKind.bulwark];
    case 9:
      return [SlotKind.tinker, h, t, p, SlotKind.bulwark];
    case 10:
      return [h, t, p];
    case 11:
      return [h, t, p, SlotKind.ladder];
    case 12:
      return [SlotKind.spike, h, t, p];
  }
  // From level 13 on: a core of three and one or two random extras.
  final extras = [...SlotKind.values]..shuffle(rng);
  final count = n < 25 ? 1 : 2;
  final machine = [h, t, p];
  for (final k in extras.take(count)) {
    // A Bellows works best in front of the Twin Press.
    if (k == SlotKind.bellows) {
      machine.insert(1, k);
    } else {
      machine.add(k);
    }
  }
  return machine;
}

List<SlotKind> _rewards(int n) => [
  SlotKind.hammer,
  SlotKind.plate,
  SlotKind.twin,
  SlotKind.bulwark,
  SlotKind.bellows,
  if (n >= 11) SlotKind.ladder,
  if (n >= 12) SlotKind.spike,
  SlotKind.tinker,
];

ForgeFoe _foe(int n, int fight, int fights, _Moves moves, Random rng) {
  // Later fights of a level are tougher; the last is the boss.
  final strength = min(n, toughestFoeLevel);
  final d = strength + fight * 2;
  final boss = fights > 1 && fight == fights - 1;
  final early = min(d, 12), late = max(0, d - 12);
  var hp = 22 + early * 3 + late * 3 ~/ 2 + rng.nextInt(6);
  if (boss) hp += 6 + strength ~/ 3;
  final attack = 4 + early * 2 ~/ 5 + late ~/ 5 + (boss ? 1 : 0);
  final name = forgeFoeNames[(n * 5 + fight * 3) % forgeFoeNames.length];
  return ForgeFoe(name, hp, _pattern(d, attack, moves, rng));
}

List<ForgeIntent> _pattern(int d, int attack, _Moves moves, Random rng) {
  int around(int value) => max(1, value - 1 + rng.nextInt(3));
  final pattern = <ForgeIntent>[ForgeIntent(attack: around(attack))];
  void charge() {
    final hit = attack * 2 + 2 + d ~/ 6;
    pattern
      ..add(ForgeIntent.charge(hit))
      ..add(ForgeIntent(attack: hit));
  }

  void guard() {
    final guard = 4 + d ~/ 3;
    pattern.add(
      rng.nextBool()
          ? ForgeIntent(guard: guard + 3)
          : ForgeIntent(attack: max(1, attack - 2), guard: guard),
    );
  }

  void heal() =>
      pattern.add(ForgeIntent(attack: attack ~/ 2, heal: 4 + d ~/ 4));

  // The newest move of the level always shows up at least once.
  if (moves.heal) {
    heal();
  } else if (moves.charge) {
    charge();
  } else if (moves.guard) {
    guard();
  }
  final length = 4 + rng.nextInt(3);
  while (pattern.length < length) {
    final roll = rng.nextInt(10);
    if (moves.charge && roll < 2 && pattern.length <= length - 2) {
      charge();
    } else if (moves.guard && roll < 5) {
      guard();
    } else if (moves.heal && roll < 6) {
      heal();
    } else {
      pattern.add(ForgeIntent(attack: around(attack)));
    }
  }
  return pattern;
}
