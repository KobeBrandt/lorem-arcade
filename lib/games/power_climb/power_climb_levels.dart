import 'dart:math';

import 'power_climb_model.dart';

/// First level with potions.
const int potionsFromLevel = 2;

/// First level with a scroll (take it late).
const int scrollsFromLevel = 3;

/// First level with traps.
const int trapsFromLevel = 4;

/// First level with a key and a locked door.
const int doorsFromLevel = 5;

/// First level with a curse (take it early).
const int cursesFromLevel = 6;

/// Last level that colors foes green (beatable) or red (too strong).
const int hintsUntilLevel = 4;

/// First level whose boss is always out of reach of the greedy players,
/// see [greedyClimbPower].
const int trickyFromLevel = 3;

/// Least boss power of [level] as a share of the best plan: 55% at level
/// 1, growing to 80%.
double bossShare(int level) => min(0.8, 0.54 + 0.01 * level);

/// Towers and floors of [level].
({int towers, int floors}) climbShape(int level) {
  if (level <= 1) return (towers: 1, floors: 4);
  if (level == 2) return (towers: 1, floors: 5);
  if (level == 3) return (towers: 2, floors: 3);
  if (level <= 6) return (towers: 2, floors: 4);
  if (level <= 9) return (towers: 3, floors: 4);
  if (level <= 15) return (towers: 3, floors: 5);
  if (level <= 24) return (towers: 4, floors: 4);
  return (towers: 4, floors: 5);
}

/// Builds [level] (1-based). The same level always gives the same towers.
///
/// The builder first picks a random order to clear every room in, then
/// fills the rooms along that order: foes just under the power the hero
/// has at that point, a scroll in a room that waits long before the plan
/// takes it, a curse early in the plan where it blocks the way, a key
/// before the door. The boss gets a power under the best plan the solver
/// finds ([solveClimb]), and from [trickyFromLevel] on at least the power
/// of the greedy players, so the order matters.
ClimbLevel buildClimbLevel(int level) {
  final l = max(1, level);
  ClimbLevel? fallback;
  for (var attempt = 0; attempt < 40; attempt++) {
    final random = Random(l * 7919 + attempt * 104729 + 17);
    final draft = _draft(l, random);
    final best = solveClimb(draft).power;
    final greedy = max(
      greedyClimbPower(draft, GreedyPlan.smallest),
      greedyClimbPower(draft, GreedyPlan.itemsFirst),
    );
    var low = (best * bossShare(l)).ceil();
    final tricky = l >= trickyFromLevel;
    if (tricky) {
      if (greedy >= best) {
        fallback ??= _withBoss(draft, low + random.nextInt(max(1, best - low)));
        continue;
      }
      low = max(low, greedy);
    }
    low = min(low, best - 1);
    final boss = low + random.nextInt(max(1, (best - low + 1) ~/ 2));
    return _withBoss(draft, boss);
  }
  return fallback!;
}

ClimbLevel _withBoss(ClimbLevel draft, int boss) => ClimbLevel(
  towers: draft.towers,
  floors: draft.floors,
  rooms: [
    for (var i = 0; i < draft.size; i++)
      i == draft.boss ? ClimbRoom(RoomKind.boss, boss) : draft.rooms[i],
  ],
  bridges: draft.bridges,
  startPower: draft.startPower,
);

/// A level with every room but the boss filled; the boss has power 0.
ClimbLevel _draft(int l, Random random) {
  final shape = climbShape(l);
  final towers = shape.towers;
  final floors = shape.floors;
  final bridges = [
    for (var t = 0; t + 1 < towers; t++) _bridgeFloors(floors, random),
  ];
  final empty = ClimbLevel(
    towers: towers,
    floors: floors,
    rooms: [
      for (var i = 0; i < towers * floors; i++)
        const ClimbRoom(RoomKind.potion, 0),
    ],
    bridges: bridges,
    startPower: 0,
  );
  final plan = _randomOrder(empty, random);
  final kinds = _pickKinds(empty, plan, l, random);
  final start = 3 + random.nextInt(4) + min(l, 10) ~/ 2;
  final rooms = List<ClimbRoom>.filled(
    empty.size,
    const ClimbRoom(RoomKind.boss, 0),
  );
  var power = start;
  for (final room in plan.order) {
    final made = _fill(kinds[room]!, power, random);
    rooms[room] = made;
    power = made.apply(power)!;
  }
  return ClimbLevel(
    towers: towers,
    floors: floors,
    rooms: rooms,
    bridges: bridges,
    startPower: start,
  );
}

/// One to half of the floors above the ground, sorted.
List<int> _bridgeFloors(int floors, Random random) {
  final choices = [for (var f = 1; f < floors; f++) f]..shuffle(random);
  final count = 1 + random.nextInt(max(1, (floors - 1) ~/ 2));
  return choices.take(count).toList()..sort();
}

/// A random order to clear every room but the boss, and for each room the
/// step at which it came in reach.
class _Plan {
  _Plan(this.order, this.reachedAt);

  final List<int> order;
  final Map<int, int> reachedAt;

  int stepOf(int room) => order.indexOf(room);

  int wait(int room) => stepOf(room) - reachedAt[room]!;
}

_Plan _randomOrder(ClimbLevel level, Random random) {
  final reachedAt = <int, int>{};
  final frontier = <int>[];
  for (var t = 0; t < level.towers; t++) {
    final room = level.indexOf(t, 0);
    if (room == level.boss) continue;
    frontier.add(room);
    reachedAt[room] = 0;
  }
  final order = <int>[];
  while (frontier.isNotEmpty) {
    final room = frontier.removeAt(random.nextInt(frontier.length));
    order.add(room);
    for (final n in level.neighbors[room]) {
      if (n == level.boss || reachedAt.containsKey(n)) continue;
      reachedAt[n] = order.length;
      frontier.add(n);
    }
  }
  return _Plan(order, reachedAt);
}

/// How many rooms (boss left out) can no longer be reached from the
/// ground when [blocked] is never cleared.
int _gated(ClimbLevel level, int blocked) {
  final seen = <int>{};
  final todo = <int>[];
  for (var t = 0; t < level.towers; t++) {
    final room = level.indexOf(t, 0);
    if (room != blocked && room != level.boss) {
      seen.add(room);
      todo.add(room);
    }
  }
  while (todo.isNotEmpty) {
    final room = todo.removeLast();
    for (final n in level.neighbors[room]) {
      if (n == blocked || n == level.boss || !seen.add(n)) continue;
      todo.add(n);
    }
  }
  return level.size - 2 - seen.length;
}

/// Picks the kind of every room of [plan].
Map<int, RoomKind> _pickKinds(
  ClimbLevel level,
  _Plan plan,
  int l,
  Random random,
) {
  final order = plan.order;
  final n = order.length;
  final kinds = <int, RoomKind>{};
  bool free(int room) => !kinds.containsKey(room);

  // The best of the free rooms between plan steps [from] and [to].
  int? pick(int from, int to, int Function(int room) score) {
    int? best;
    var bestScore = 0;
    for (var s = max(0, from); s < min(n, to); s++) {
      final room = order[s];
      if (!free(room)) continue;
      final value = score(room) * 16 + random.nextInt(16);
      if (best == null || value > bestScore) {
        best = room;
        bestScore = value;
      }
    }
    return best;
  }

  if (l >= doorsFromLevel && n >= 5) {
    final door = pick(n ~/ 2, n - 1, (r) => _gated(level, r));
    if (door != null) {
      kinds[door] = RoomKind.door;
      final key = pick(1, plan.stepOf(door), (r) => plan.wait(r));
      if (key != null) {
        kinds[key] = RoomKind.key;
      } else {
        kinds.remove(door);
      }
    }
  }
  if (l >= cursesFromLevel) {
    final curses = l >= 18 ? 2 : 1;
    for (var c = 0; c < curses; c++) {
      final curse = pick(1, n ~/ 2, (r) => _gated(level, r));
      if (curse != null) kinds[curse] = RoomKind.curse;
    }
  }
  if (l >= scrollsFromLevel) {
    final scrolls = l >= 12 ? 2 : 1;
    for (var s = 0; s < scrolls; s++) {
      final scroll = pick(n ~/ 3, n, (r) => plan.wait(r));
      if (scroll != null) kinds[scroll] = RoomKind.scroll;
    }
  }
  if (l >= trapsFromLevel) {
    final traps = 1 + (l >= 10 ? 1 : 0) + (l >= 20 ? 1 : 0);
    for (var t = 0; t < traps; t++) {
      final trap = pick(n ~/ 3, n, (r) => 0);
      if (trap != null) kinds[trap] = RoomKind.trap;
    }
  }
  for (final room in order) {
    if (!free(room)) continue;
    final potion = l >= potionsFromLevel && random.nextInt(100) < 28;
    kinds[room] = potion ? RoomKind.potion : RoomKind.foe;
  }
  // The first room the plan takes is a foe, so a level starts with a fight.
  if (kinds[order.first] == RoomKind.potion) {
    kinds[order.first] = RoomKind.foe;
  }
  return kinds;
}

/// A room of [kind] that the hero, with [power], can take.
ClimbRoom _fill(RoomKind kind, int power, Random random) {
  int between(int low, int high) =>
      low >= high ? low : low + random.nextInt(high - low + 1);
  if (power <= 1 && (kind == RoomKind.foe || kind == RoomKind.trap)) {
    kind = RoomKind.potion;
  }
  return switch (kind) {
    RoomKind.foe => ClimbRoom(
      kind,
      max(1, between((power * 0.45).round(), power - 1)),
    ),
    RoomKind.potion => ClimbRoom(
      kind,
      between(max(2, (power * 0.25).round()), max(3, (power * 0.6).round())),
    ),
    RoomKind.scroll => ClimbRoom(kind, random.nextInt(3) == 0 ? 3 : 2),
    RoomKind.trap => ClimbRoom(
      kind,
      max(1, between((power * 0.3).round(), (power * 0.6).round())),
    ),
    _ => ClimbRoom(kind, kind == RoomKind.curse ? 2 : 0),
  };
}
