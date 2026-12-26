/// What waits in a room of a tower.
enum RoomKind {
  /// A foe with a power. Beat it with more power and add its power.
  foe,

  /// Adds its value to your power.
  potion,

  /// Multiplies your power by its value.
  scroll,

  /// Takes its value from your power. You need more power than the trap.
  trap,

  /// Halves your power (rounded down).
  curse,

  /// Opens one locked door.
  key,

  /// A locked door. It needs a key and holds nothing else.
  door,

  /// The boss at the top of the last tower. Beat it to win.
  boss,
}

/// One room: what it holds and where it is.
class ClimbRoom {
  const ClimbRoom(this.kind, this.value);

  final RoomKind kind;

  /// Power of a foe, trap or boss; amount of a potion; factor of a scroll.
  final int value;

  bool get isFoe => kind == RoomKind.foe || kind == RoomKind.boss;

  /// True for rooms that never lower your power.
  bool get friendly =>
      kind == RoomKind.potion ||
      kind == RoomKind.scroll ||
      kind == RoomKind.key ||
      kind == RoomKind.door;

  /// The text on the room.
  String get label => switch (kind) {
    RoomKind.foe || RoomKind.boss => '$value',
    RoomKind.potion => '+$value',
    RoomKind.scroll => '×$value',
    RoomKind.trap => '-$value',
    RoomKind.curse => '÷2',
    RoomKind.key || RoomKind.door => '',
  };

  /// The number a "take the smallest" player sorts by.
  int get number => switch (kind) {
    RoomKind.foe || RoomKind.boss || RoomKind.trap => value,
    RoomKind.potion || RoomKind.scroll => value,
    RoomKind.curse => 2,
    RoomKind.key || RoomKind.door => 0,
  };

  /// Your power after entering with [power], or null when you lose.
  int? apply(int power) => switch (kind) {
    RoomKind.foe || RoomKind.boss => power > value ? power + value : null,
    RoomKind.potion => power + value,
    RoomKind.scroll => power * value,
    RoomKind.trap => power > value ? power - value : null,
    RoomKind.curse => power ~/ 2 < 1 ? 1 : power ~/ 2,
    RoomKind.key || RoomKind.door => power,
  };
}

/// One level: [towers] side by side, [floors] rooms high. Room
/// `tower * floors + floor` sits in [tower] at [floor] (0 is the ground).
///
/// Rooms on top of each other are linked by ladders; [bridges] link
/// neighbor towers. Every ground floor can be reached from the start. The
/// boss sits on the top floor of the last tower.
class ClimbLevel {
  ClimbLevel({
    required this.towers,
    required this.floors,
    required this.rooms,
    required this.bridges,
    required this.startPower,
  }) : neighbors = _links(towers, floors, bridges);

  final int towers;
  final int floors;
  final List<ClimbRoom> rooms;

  /// `bridges[t]` lists the floors where tower t and t + 1 are linked.
  final List<List<int>> bridges;

  final int startPower;

  /// Linked rooms of each room.
  final List<List<int>> neighbors;

  int get size => rooms.length;

  int get boss => towers * floors - 1;

  int towerOf(int room) => room ~/ floors;

  int floorOf(int room) => room % floors;

  int indexOf(int tower, int floor) => tower * floors + floor;

  static List<List<int>> _links(
    int towers,
    int floors,
    List<List<int>> bridges,
  ) {
    final links = [for (var i = 0; i < towers * floors; i++) <int>[]];
    void link(int a, int b) {
      links[a].add(b);
      links[b].add(a);
    }

    for (var t = 0; t < towers; t++) {
      for (var f = 0; f + 1 < floors; f++) {
        link(t * floors + f, t * floors + f + 1);
      }
    }
    for (var t = 0; t < bridges.length; t++) {
      for (final f in bridges[t]) {
        link(t * floors + f, (t + 1) * floors + f);
      }
    }
    return links;
  }
}

/// What a tap did.
enum ClimbOutcome {
  /// Not reachable, already cleared or the level is over.
  ignored,

  /// A locked door and no key.
  locked,

  /// Beat a foe.
  beat,

  /// A potion or scroll.
  gained,

  /// A trap or curse.
  hurt,

  /// Picked up a key.
  key,

  /// Opened a door.
  opened,

  /// Lost the level.
  lost,

  /// Beat the boss.
  won,
}

/// One level being played: power, keys and cleared rooms.
class ClimbRun {
  ClimbRun(this.level)
    : power = level.startPower,
      cleared = List.filled(level.size, false);

  final ClimbLevel level;
  final List<bool> cleared;
  int power;
  int keys = 0;

  /// Power right before the boss fight, or 0 while it has not happened.
  int powerAtBoss = 0;

  /// The room that ended the level, if any.
  int? endedAt;

  bool get over => endedAt != null;

  bool get won =>
      over && level.rooms[endedAt!].kind == RoomKind.boss && cleared[endedAt!];

  /// True when [room] is not cleared and touches the ground or a cleared
  /// room.
  bool reachable(int room) {
    if (cleared[room]) return false;
    if (level.floorOf(room) == 0) return true;
    for (final n in level.neighbors[room]) {
      if (cleared[n]) return true;
    }
    return false;
  }

  /// True when a tap on [room] would go in (a door also needs a key).
  bool canEnter(int room) =>
      !over &&
      reachable(room) &&
      (level.rooms[room].kind != RoomKind.door || keys > 0);

  /// True when some room can be entered and survived.
  bool get canGoOn => [
    for (var room = 0; room < level.size; room++)
      if (canEnter(room)) level.rooms[room].apply(power),
  ].any((left) => left != null);

  /// Enters [room] and applies what it holds.
  ClimbOutcome enter(int room) {
    if (over || !reachable(room)) return ClimbOutcome.ignored;
    final r = level.rooms[room];
    if (r.kind == RoomKind.door && keys == 0) return ClimbOutcome.locked;
    if (r.kind == RoomKind.boss) powerAtBoss = power;
    final next = r.apply(power);
    if (next == null) {
      endedAt = room;
      return ClimbOutcome.lost;
    }
    power = next;
    cleared[room] = true;
    switch (r.kind) {
      case RoomKind.boss:
        endedAt = room;
        return ClimbOutcome.won;
      case RoomKind.foe:
        return ClimbOutcome.beat;
      case RoomKind.potion || RoomKind.scroll:
        return ClimbOutcome.gained;
      case RoomKind.trap || RoomKind.curse:
        return ClimbOutcome.hurt;
      case RoomKind.key:
        keys++;
        return ClimbOutcome.key;
      case RoomKind.door:
        keys--;
        return ClimbOutcome.opened;
    }
  }
}

/// The best plan of a level: the most power you can have when the boss
/// is in reach, and an order of rooms that gets it (boss not included).
class ClimbSolution {
  const ClimbSolution(this.power, this.order);

  /// 0 when the boss can never be reached.
  final int power;
  final List<int> order;
}

int _bits(int x) {
  var n = 0;
  while (x != 0) {
    x &= x - 1;
    n++;
  }
  return n;
}

/// Masks of the rooms linked to each room, and of the ground floors.
class _Masks {
  _Masks(ClimbLevel level)
    : links = [
        for (var i = 0; i < level.size; i++)
          level.neighbors[i].fold(0, (m, n) => m | (1 << n)),
      ] {
    for (var i = 0; i < level.size; i++) {
      final kind = level.rooms[i].kind;
      if (kind == RoomKind.key) keyMask |= 1 << i;
      if (kind == RoomKind.door) doorMask |= 1 << i;
    }
  }

  final List<int> links;
  int keyMask = 0;
  int doorMask = 0;

  int keys(int cleared) => _bits(cleared & keyMask) - _bits(cleared & doorMask);
}

bool _reach(ClimbLevel level, _Masks m, int cleared, int room) =>
    cleared & (1 << room) == 0 &&
    (level.floorOf(room) == 0 || cleared & m.links[room] != 0);

/// Finds the most power you can have when the boss is in reach, by a
/// search over every set of cleared rooms. For one set, more power is
/// always at least as good (every room keeps a bigger power at least as
/// big), so only the best power per set is kept.
ClimbSolution solveClimb(ClimbLevel level) {
  final m = _Masks(level);
  final boss = level.boss;
  var layer = <int, int>{0: level.startPower};
  final parent = <int, int>{};
  var bestPower = 0;
  var bestMask = -1;
  while (layer.isNotEmpty) {
    final next = <int, int>{};
    for (final entry in layer.entries) {
      final cleared = entry.key;
      final power = entry.value;
      if (_reach(level, m, cleared, boss) && power > bestPower) {
        bestPower = power;
        bestMask = cleared;
      }
      final keys = m.keys(cleared);
      for (var r = 0; r < level.size; r++) {
        if (r == boss || !_reach(level, m, cleared, r)) continue;
        final room = level.rooms[r];
        if (room.kind == RoomKind.door && keys == 0) continue;
        final after = room.apply(power);
        if (after == null) continue;
        final mask = cleared | (1 << r);
        final seen = next[mask];
        if (seen == null || after > seen) {
          next[mask] = after;
          parent[mask] = r;
        }
      }
    }
    layer = next;
  }
  final order = <int>[];
  if (bestMask > 0) {
    var mask = bestMask;
    while (mask != 0) {
      final r = parent[mask]!;
      order.add(r);
      mask &= ~(1 << r);
    }
  }
  return ClimbSolution(bestPower, order.reversed.toList());
}

/// How a simple player picks the next room, for [greedyClimbPower].
enum GreedyPlan {
  /// Always the room with the smallest number it survives.
  smallest,

  /// Free items first, then the weakest foe, traps and curses last.
  itemsFirst,
}

/// The most power a [plan] player ever has while the boss is in reach.
/// That player beats the boss only when this is above the boss.
int greedyClimbPower(ClimbLevel level, GreedyPlan plan) {
  final run = ClimbRun(level);
  var best = 0;
  while (true) {
    if (run.reachable(level.boss) && run.power > best) best = run.power;
    int? pick;
    var pickRank = 0;
    for (var r = 0; r < level.size; r++) {
      if (r == level.boss || !run.canEnter(r)) continue;
      final room = level.rooms[r];
      if (room.apply(run.power) == null) continue;
      final group = plan == GreedyPlan.smallest
          ? 0
          : (room.friendly ? 0 : (room.kind == RoomKind.foe ? 1 : 2));
      final rank = group * 1000000000 + room.number;
      if (pick == null || rank < pickRank) {
        pick = r;
        pickRank = rank;
      }
    }
    if (pick == null) return best;
    run.enter(pick);
  }
}

/// Stars of a won level from the power right before the boss fight,
/// against the [boss] and the [best] possible power. The spare power
/// above the boss counts: 3 stars for 90% of the best spare, 2 for half.
int climbStars(int power, int boss, int best) {
  final spare = power - boss;
  final bestSpare = best - boss;
  if (bestSpare <= 0 || spare * 10 >= bestSpare * 9) return 3;
  if (spare * 2 >= bestSpare) return 2;
  return 1;
}
