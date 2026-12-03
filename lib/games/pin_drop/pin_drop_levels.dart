import 'dart:math';

import 'pin_drop_model.dart';

/// Vault size in cells, the same for every level.
const int vaultCols = 14;

/// Row of the shaft exits. The funnel lies under it.
const int vaultShaftBottom = 14;
const int vaultRows = vaultShaftBottom + 13;

/// First and last column of the cart (before mirroring).
const int cartLeft = 10;
const int cartRight = 12;

/// Columns where the ramp can have a gap.
const List<int> gapColumns = [6, 7, 8];

/// Cells deep a gap is.
const int gapDepth = 2;

/// Left column of each shaft slot (before mirroring); shafts are 3 wide.
const List<int> _slotLeft = [1, 5, 10];
const int _shaftWidth = 3;

/// One playable level: a fresh [Vault] per [build] plus a pin order that
/// wins it.
class PinDropLevel {
  PinDropLevel({
    required this.number,
    required this.tiles,
    required this.pins,
    required this.grains,
    required this.need,
    required this.solution,
    required this.wrong,
    required this.hint,
    required this.mirrored,
  });

  final int number;
  final List<Tile> tiles;

  /// Row, first and last column and handle side of every pin, by id.
  final List<(int, int, int, bool)> pins;
  final List<(int, int, Grain)> grains;

  /// Gold needed in the cart.
  final int need;

  /// Pin ids in an order that wins with 3 stars.
  final List<int> solution;

  /// Pin ids in an obviously wrong order that loses, or null.
  final List<int>? wrong;

  /// A rule shown on the levels that bring one in, else empty.
  final String hint;
  final bool mirrored;

  int get totalGold => grains.where((g) => g.$3 == Grain.gold).length;

  Vault build() => Vault(
    cols: vaultCols,
    rows: vaultRows,
    tiles: tiles,
    pins: [
      for (var i = 0; i < pins.length; i++)
        Pin(i, pins[i].$1, pins[i].$2, pins[i].$3, handleRight: pins[i].$4),
    ],
    grains: grains,
    shaftBottom: vaultShaftBottom,
    need: need,
  );
}

/// What a played pin order led to.
class PinDropRun {
  const PinDropRun(this.end, this.collected, this.stars);

  final VaultEnd end;
  final int collected;
  final int stars;

  bool get won => end == VaultEnd.won;
}

/// Most steps one pull may take to settle.
const int _settleCap = 900;

/// Pulls [order] in [level], letting everything settle after each pull.
PinDropRun simulatePinDrop(PinDropLevel level, List<int> order) {
  final vault = level.build();
  void settle() {
    var n = 0;
    while (n++ < _settleCap && vault.end == VaultEnd.none && !vault.settled) {
      vault.step();
    }
  }

  settle();
  for (final id in order) {
    if (vault.end != VaultEnd.none) break;
    vault.pull(id);
    settle();
  }
  return PinDropRun(vault.end, vault.collected, vault.stars);
}

enum _Sep { pin, crack }

class _Room {
  const _Room(this.fill, this.h, {this.bomb = false});

  final Grain? fill;
  final int h;
  final bool bomb;
}

/// A shaft: rooms top to bottom, a separator under each, a winning order
/// of its separators and maybe a losing one.
class _Shaft {
  const _Shaft(
    this.rooms,
    this.seps,
    this.order, {
    this.wrong,
    this.sand = false,
  });

  final List<_Room> rooms;
  final List<_Sep> seps;
  final List<int> order;
  final List<int>? wrong;
  final bool sand;

  int get height => rooms.fold(0, (s, r) => s + r.h) + seps.length;

  bool get hasGold => rooms.any((r) => r.fill == Grain.gold);
}

_Shaft _gold(int h) => _Shaft([_Room(Grain.gold, h)], [_Sep.pin], [0]);

_Shaft _goldPair(int h) => _Shaft(
  [_Room(Grain.gold, h), _Room(Grain.gold, h)],
  [_Sep.pin, _Sep.pin],
  [1, 0],
);

/// Gold over water over lava: cool the lava first.
_Shaft _cooled(int h) => _Shaft(
  [_Room(Grain.gold, h), _Room(Grain.water, h), _Room(Grain.lava, h)],
  [_Sep.pin, _Sep.pin, _Sep.pin],
  [1, 2, 0],
  wrong: [2, 1, 0],
);

/// Water over lava over gold: cool the lava before it drops on the gold.
_Shaft _shielded(int h) => _Shaft(
  [_Room(Grain.water, h), _Room(Grain.lava, h), _Room(Grain.gold, h)],
  [_Sep.pin, _Sep.pin, _Sep.pin],
  [0, 1, 2],
  wrong: [1, 2, 0],
);

/// Gold over lava over a bomb on a cracked floor: blow the floor first.
_Shaft _blastDoor(int h) => _Shaft(
  [
    _Room(Grain.gold, h),
    const _Room(Grain.lava, 1),
    const _Room(null, 2, bomb: true),
  ],
  [_Sep.pin, _Sep.pin, _Sep.crack],
  [1, 0],
  wrong: [0, 1],
);

_Shaft _sand(int h) =>
    _Shaft([_Room(Grain.sand, h)], [_Sep.pin], [0], sand: true);

/// Lava with nothing to cool it: leave it in.
_Shaft _decoy(int h) =>
    _Shaft([_Room(Grain.lava, h)], [_Sep.pin], const [], wrong: [0]);

/// A level plan before it is laid out.
class _Plan {
  _Plan(this.slots, {this.gaps = const [], this.hint = ''});

  /// Shaft per slot, or null.
  final List<_Shaft?> slots;
  final List<int> gaps;
  final String hint;
}

/// Level [level] (1-based). The same number gives the same vault.
PinDropLevel buildPinDropLevel(int level) {
  final n = max(1, level);
  for (var attempt = 0; attempt < 40; attempt++) {
    final plan = _plan(n, Random(n * 7919 + attempt * 104729));
    final candidate = _layout(n, plan, mirror: n.isEven);
    if (_checks(candidate)) return candidate;
  }
  return _layout(n, _plan(2, Random(0)), mirror: n.isEven);
}

bool _checks(PinDropLevel level) {
  final best = simulatePinDrop(level, level.solution);
  if (!best.won || best.stars < 3) return false;
  final wrong = level.wrong;
  return wrong == null || !simulatePinDrop(level, wrong).won;
}

/// Share of the gold needed: 50% at first, up to 75%.
double needShare(int level) => min(0.75, 0.5 + (level - 1) * 0.01);

_Plan _plan(int level, Random rng) {
  switch (level) {
    case 1:
      return _Plan([null, _gold(2), null], hint: 'Tap a pin to pull it');
    case 2:
      return _Plan([
        _goldPair(2),
        null,
        _gold(2),
      ], hint: 'Gold rolls to the cart');
    case 3:
      return _Plan([
        null,
        _cooled(2),
        null,
      ], hint: 'Lava burns the cart. Water cools it to stone');
    case 4:
      return _Plan([
        _shielded(2),
        null,
        _gold(2),
      ], hint: 'Lava melts gold. Cool it first');
    case 5:
      return _Plan(
        [_sand(2), _gold(2), null],
        gaps: const [7, 8],
        hint: 'Gaps trap gold. Fill them with sand first',
      );
    case 6:
      return _Plan([
        null,
        _blastDoor(2),
        null,
      ], hint: 'Bombs blow up in lava and break cracked floors');
  }
  return _randomPlan(level, rng);
}

_Plan _randomPlan(int level, Random rng) {
  final h = level < 15 ? 2 : (level < 25 ? 2 + rng.nextInt(2) : 3);
  final hazards = <_Shaft Function(int)>[
    _cooled,
    _shielded,
    _blastDoor,
    if (level >= 9) _decoy,
  ];
  final plain = <_Shaft Function(int)>[_gold, _goldPair];
  final slots = List<_Shaft?>.filled(3, null);
  final count = level < 12 ? 2 : 3;
  final useSand = level >= 8 && rng.nextInt(3) == 0;
  var gaps = const <int>[];
  final free = [0, 1, 2];
  if (useSand) {
    final gapCount = 2 + rng.nextInt(2);
    gaps = gapColumns.sublist(gapColumns.length - gapCount);
    slots[0] = _sand(gapCount == 3 ? 3 : 2);
    slots[1] = hazards[rng.nextInt(min(3, hazards.length))](2);
    free.removeRange(0, 2);
  } else {
    final slot = free.removeAt(rng.nextInt(free.length));
    slots[slot] = hazards[rng.nextInt(hazards.length)](h);
  }
  while (3 - free.length < count) {
    final slot = free.removeAt(rng.nextInt(free.length));
    final pool = rng.nextInt(3) == 0 ? hazards : plain;
    slots[slot] = pool[rng.nextInt(pool.length)](h);
  }
  return _Plan(slots, gaps: gaps);
}

PinDropLevel _layout(int level, _Plan plan, {required bool mirror}) {
  int mx(int x) => mirror ? vaultCols - 1 - x : x;
  final tiles = List.filled(vaultCols * vaultRows, Tile.wall);
  void set(int x, int y, Tile t) => tiles[y * vaultCols + mx(x)] = t;

  // The funnel: a ramp down to the cart, with gaps.
  for (var x = 1; x < vaultCols - 1; x++) {
    var floor = x < cartLeft ? vaultShaftBottom + 1 + x : vaultRows;
    if (plan.gaps.contains(x)) floor += gapDepth;
    for (var y = vaultShaftBottom + 1; y < floor && y < vaultRows; y++) {
      final cart =
          x >= cartLeft && x <= cartRight && y >= vaultShaftBottom + 11;
      set(x, y, cart ? Tile.cart : Tile.empty);
    }
  }

  final pins = <(int, int, int, bool)>[];
  final grains = <(int, int, Grain)>[];
  final orders = <int, List<int>>{};
  final wrongs = <int, List<int>>{};
  for (var s = 0; s < 3; s++) {
    final shaft = plan.slots[s];
    if (shaft == null) continue;
    final left = _slotLeft[s];
    final right = left + _shaftWidth - 1;
    final handleRight = s != 0;
    var y = vaultShaftBottom - shaft.height + 1;
    final ids = <int>[];
    for (var r = 0; r < shaft.rooms.length; r++) {
      final room = shaft.rooms[r];
      for (var k = 0; k < room.h; k++, y++) {
        for (var x = left; x <= right; x++) {
          set(x, y, Tile.empty);
          if (room.fill != null) grains.add((mx(x), y, room.fill!));
        }
        if (room.bomb && k == room.h - 1) {
          grains.add((mx(left + 1), y, Grain.bomb));
        }
      }
      for (var x = left; x <= right; x++) {
        set(x, y, shaft.seps[r] == _Sep.crack ? Tile.crack : Tile.empty);
      }
      if (shaft.seps[r] == _Sep.pin) {
        ids.add(pins.length);
        pins.add((
          y,
          mx(mirror ? right : left),
          mx(mirror ? left : right),
          handleRight != mirror,
        ));
      } else {
        ids.add(-1);
      }
      y++;
    }
    orders[s] = [for (final i in shaft.order) ids[i]];
    if (shaft.wrong != null) wrongs[s] = [for (final i in shaft.wrong!) ids[i]];
  }

  final sandFirst = [
    for (var s = 0; s < 3; s++)
      if (plan.slots[s]?.sand ?? false) s,
    for (var s = 0; s < 3; s++)
      if (plan.slots[s] != null && !plan.slots[s]!.sand) s,
  ];
  final solution = [for (final s in sandFirst) ...orders[s]!];
  List<int>? wrong;
  if (wrongs.isNotEmpty) {
    final s = wrongs.keys.first;
    wrong = [
      ...wrongs[s]!,
      for (final o in sandFirst)
        if (o != s) ...orders[o]!,
    ];
  } else if (plan.gaps.isNotEmpty) {
    wrong = [for (final s in sandFirst.reversed) ...orders[s]!];
  }
  final total = grains.where((g) => g.$3 == Grain.gold).length;
  return PinDropLevel(
    number: level,
    tiles: tiles,
    pins: pins,
    grains: grains,
    need: max(1, (total * needShare(level)).ceil()),
    solution: solution,
    wrong: wrong,
    hint: plan.hint,
    mirrored: mirror,
  );
}
