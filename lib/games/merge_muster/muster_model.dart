import 'dart:math';

/// What a unit does in battle.
enum UnitKind {
  /// Walks to the nearest foe and hits it.
  brawler('Brawler', price: 3, hp: 100, power: 20, cooldown: 1.0, reach: 0.15),

  /// Shoots the nearest foe from range.
  archer('Archer', price: 4, hp: 55, power: 15, cooldown: 1.2, reach: 2.6),

  /// Tough; foes close to a shield have to hit it first.
  shield('Shield', price: 5, hp: 240, power: 9, cooldown: 1.2, reach: 0.15),

  /// Mends the most hurt ally in reach; pokes foes when nobody is hurt.
  healer('Healer', price: 5, hp: 65, power: 6, cooldown: 1.3, reach: 2.2);

  const UnitKind(
    this.title, {
    required this.price,
    required this.hp,
    required this.power,
    required this.cooldown,
    required this.reach,
  });

  final String title;

  /// Coins for a tier 1 unit.
  final int price;

  /// Hit points of a tier 1 unit.
  final double hp;

  /// Damage (or healing, for a healer) of one tier 1 action.
  final double power;

  /// Seconds between actions.
  final double cooldown;

  /// Gap between the two bodies at which the unit can act, in cells.
  final double reach;

  /// Healing of one tier 1 action.
  static const double healPower = 15;

  /// Cells per second.
  double get speed => switch (this) {
    UnitKind.brawler => 1.3,
    UnitKind.shield => 0.9,
    _ => 1.0,
  };

  bool get isRanged => this == archer || this == healer;

  /// Fights in the front rows.
  bool get isFront => this == brawler || this == shield;
}

/// One unit on a grid. Two equal units merge into the next tier.
class Unit {
  const Unit(this.kind, [this.tier = 1]);

  final UnitKind kind;
  final int tier;

  static const int maxTier = 5;

  /// Stats grow by this factor per tier, so a merge is a little stronger
  /// than the two units it eats.
  static const double tierGrowth = 2.2;

  double get _scale => pow(tierGrowth, tier - 1).toDouble();

  double get maxHp => kind.hp * _scale;

  /// Damage of one action, or healing for a healer.
  double get power => kind.power * _scale;

  double get heal => UnitKind.healPower * _scale;

  /// Body radius in cells: higher tiers are bigger.
  double get radius => 0.27 + 0.035 * (tier - 1);

  /// Coins this unit is worth: two merged units are worth both.
  int get value => kind.price << (tier - 1);

  bool canMergeWith(Unit other) =>
      other.kind == kind && other.tier == tier && tier < maxTier;

  Unit get merged => Unit(kind, tier + 1);

  @override
  bool operator ==(Object other) =>
      other is Unit && other.kind == kind && other.tier == tier;

  @override
  int get hashCode => Object.hash(kind, tier);

  @override
  String toString() => '${kind.name}$tier';
}

/// What a move on the grid did.
enum GridMove { none, moved, swapped, merged }

/// One side's half of the field: [cols] lanes and [rows] rows. Cells are
/// numbered `row * cols + col`; row 0 is the front row, next to the gap.
class MusterGrid {
  MusterGrid([List<Unit?>? cells])
    : _cells = cells == null ? List.filled(cellCount, null) : List.of(cells);

  static const int cols = 5;
  static const int rows = 3;
  static const int cellCount = cols * rows;

  final List<Unit?> _cells;

  static int cell(int col, int row) => row * cols + col;
  static int colOf(int cell) => cell % cols;
  static int rowOf(int cell) => cell ~/ cols;

  Unit? operator [](int cell) => _cells[cell];

  List<Unit?> get cells => List.unmodifiable(_cells);

  MusterGrid copy() => MusterGrid(_cells);

  bool isEmpty(int cell) => _cells[cell] == null;

  bool get isFull => !_cells.contains(null);

  int get unitCount => _cells.where((u) => u != null).length;

  /// Coins the units on the grid are worth.
  int get value => _cells.fold(0, (sum, u) => sum + (u?.value ?? 0));

  void put(int cell, Unit? unit) => _cells[cell] = unit;

  Unit? remove(int cell) {
    final unit = _cells[cell];
    _cells[cell] = null;
    return unit;
  }

  /// Moves the unit in [from] to [to]: into an empty cell, onto an equal
  /// unit (merge), or swaps with a different one.
  GridMove move(int from, int to) {
    final unit = _cells[from];
    if (unit == null || from == to) return GridMove.none;
    final there = _cells[to];
    if (there == null) {
      _cells[to] = unit;
      _cells[from] = null;
      return GridMove.moved;
    }
    if (there.canMergeWith(unit)) {
      _cells[to] = unit.merged;
      _cells[from] = null;
      return GridMove.merged;
    }
    _cells[to] = unit;
    _cells[from] = there;
    return GridMove.swapped;
  }

  /// First free cell that suits [kind]: front rows for fighters, back
  /// rows for archers and healers, middle lanes first. Null when full.
  int? freeCellFor(UnitKind kind) {
    final rowOrder = kind.isFront ? const [0, 1, 2] : const [2, 1, 0];
    for (final row in rowOrder) {
      for (final col in laneOrder) {
        final c = cell(col, row);
        if (_cells[c] == null) return c;
      }
    }
    return null;
  }

  /// Lanes from the middle out.
  static const List<int> laneOrder = [2, 1, 3, 0, 4];
}

/// How the enemy of a procedural battle is laid out.
enum _Pattern { line, shieldWall, rush, nest, healers }

/// One level: the shop, the coins and the enemy armies of its battles.
class MusterLevel {
  MusterLevel({
    required this.level,
    required this.kinds,
    required this.startCoins,
    required this.reward,
    required this.enemies,
    this.hint,
  });

  /// Level [level] (1-based). Each level unlocks or practices one rule
  /// first, then the armies grow.
  factory MusterLevel.forLevel(int level) {
    final l = max(1, level);
    final hand = _handMade(l);
    if (hand != null) return hand;
    return _procedural(l);
  }

  final int level;

  /// Units in the shop.
  final List<UnitKind> kinds;

  final int startCoins;

  /// Coins added after each won battle but the last.
  final int reward;

  /// Enemy grid of every battle, in order.
  final List<MusterGrid> enemies;

  /// Line shown while planning the first battle, or null.
  final String? hint;

  int get battleCount => enemies.length;

  /// All coins the player can get in this level.
  int get totalCoins => startCoins + reward * (battleCount - 1);

  static List<UnitKind> kindsFor(int level) => [
    UnitKind.brawler,
    if (level >= 3) UnitKind.archer,
    if (level >= 5) UnitKind.shield,
    if (level >= 7) UnitKind.healer,
  ];

  static MusterGrid _grid(List<(UnitKind, int, int, int)> units) {
    final g = MusterGrid();
    for (final (kind, tier, col, row) in units) {
      g.put(MusterGrid.cell(col, row), Unit(kind, tier));
    }
    return g;
  }

  static const _b = UnitKind.brawler;
  static const _a = UnitKind.archer;
  static const _s = UnitKind.shield;
  static const _h = UnitKind.healer;

  static MusterLevel? _handMade(int level) {
    MusterLevel make(
      int coins,
      List<List<(UnitKind, int, int, int)>> battles, {
      int reward = 0,
      String? hint,
    }) => MusterLevel(
      level: level,
      kinds: kindsFor(level),
      startCoins: coins,
      reward: reward,
      enemies: [for (final b in battles) _grid(b)],
      hint: hint,
    );
    return switch (level) {
      1 => make(9, [
        [(_b, 1, 1, 0), (_b, 1, 3, 0)],
      ], hint: 'Tap Brawler to buy one, then tap Fight'),
      2 => make(12, [
        [(_b, 2, 2, 0), (_b, 1, 1, 1), (_b, 1, 3, 1)],
      ], hint: 'Drag a brawler onto an equal one to merge them'),
      3 => make(14, [
        [(_b, 1, 1, 0), (_b, 1, 3, 0), (_a, 1, 2, 2)],
      ], hint: 'Archers shoot from the back row'),
      4 => make(
        14,
        [
          [(_b, 1, 2, 0), (_a, 1, 1, 2), (_a, 1, 3, 2)],
          [(_b, 2, 2, 0), (_b, 1, 1, 0), (_a, 1, 2, 2)],
        ],
        reward: 9,
        hint: 'Two battles: survivors fight on, and you earn coins',
      ),
      5 => make(22, [
        [(_s, 1, 2, 0), (_b, 1, 1, 0), (_a, 1, 2, 2), (_a, 1, 3, 2)],
      ], hint: 'Shields pull the foes next to them onto themselves'),
      6 => make(
        22,
        [
          [(_s, 1, 1, 0), (_s, 1, 2, 0), (_a, 1, 1, 2), (_a, 1, 2, 2)],
          [(_s, 1, 2, 0), (_b, 2, 1, 0), (_a, 1, 0, 2), (_a, 2, 4, 2)],
        ],
        reward: 10,
        hint: 'Shields guard their lanes: try the open flank',
      ),
      7 => make(26, [
        [(_b, 2, 2, 0), (_b, 1, 1, 0), (_h, 1, 2, 1), (_a, 1, 3, 2)],
      ], hint: 'Healers mend hurt allies: take them out first'),
      _ => null,
    };
  }

  /// Coins to start a procedural level with.
  static int startCoinsFor(int level) => 12 + level * 3;

  static int rewardFor(int level) => 8 + (level * 1.5).round();

  static int battlesFor(int level) => level < 14 ? 2 : 3;

  /// Enemy value per coin the player has had so far: grows with the
  /// level so later levels ask for merges and a good layout.
  static double strengthFor(int level) => min(0.72, 0.5 + (level - 8) * 0.011);

  static MusterLevel _procedural(int level) {
    final rng = Random(level * 7919 + 13);
    final kinds = kindsFor(level);
    final start = startCoinsFor(level);
    final reward = rewardFor(level);
    final battles = battlesFor(level);
    final strength = strengthFor(level);
    final enemies = <MusterGrid>[];
    var coins = start.toDouble();
    for (var b = 0; b < battles; b++) {
      final budget = (coins * strength * (1 + 0.05 * b)).round();
      final pattern = _Pattern.values[rng.nextInt(_Pattern.values.length)];
      enemies.add(_build(pattern, budget, level, rng));
      coins += reward;
    }
    return MusterLevel(
      level: level,
      kinds: kinds,
      startCoins: start,
      reward: reward,
      enemies: enemies,
    );
  }

  /// Slots (kind, col, row) a pattern fills, in order.
  static List<(UnitKind, int, int)> _slots(_Pattern p) => switch (p) {
    _Pattern.line => [
      (_b, 2, 0),
      (_a, 2, 2),
      (_b, 1, 0),
      (_b, 3, 0),
      (_a, 1, 2),
      (_a, 3, 2),
      (_s, 2, 1),
      (_b, 0, 0),
      (_b, 4, 0),
      (_h, 2, 2),
      (_a, 0, 2),
      (_a, 4, 2),
    ],
    _Pattern.shieldWall => [
      (_s, 2, 0),
      (_a, 2, 2),
      (_s, 1, 0),
      (_s, 3, 0),
      (_a, 1, 2),
      (_a, 3, 2),
      (_h, 2, 1),
      (_b, 0, 0),
      (_b, 4, 0),
      (_a, 0, 2),
      (_a, 4, 2),
    ],
    _Pattern.rush => [
      (_b, 1, 0),
      (_b, 3, 0),
      (_b, 2, 0),
      (_b, 0, 0),
      (_b, 4, 0),
      (_a, 2, 2),
      (_s, 2, 1),
      (_b, 1, 1),
      (_b, 3, 1),
      (_h, 2, 2),
    ],
    _Pattern.nest => [
      (_s, 2, 0),
      (_a, 0, 2),
      (_a, 4, 2),
      (_b, 1, 0),
      (_b, 3, 0),
      (_a, 2, 2),
      (_h, 1, 2),
      (_s, 0, 0),
      (_s, 4, 0),
      (_a, 3, 2),
    ],
    _Pattern.healers => [
      (_b, 2, 0),
      (_h, 2, 1),
      (_s, 1, 0),
      (_b, 3, 0),
      (_a, 2, 2),
      (_h, 1, 2),
      (_b, 0, 0),
      (_b, 4, 0),
      (_a, 3, 2),
      (_a, 1, 1),
    ],
  };

  /// Fills the slots of [pattern] (with kinds the player knows) until
  /// [budget] is spent: new units first, up to a count that grows with
  /// the level, then upgrades of the weakest unit.
  static MusterGrid _build(
    _Pattern pattern,
    int budget,
    int level,
    Random rng,
  ) {
    final known = kindsFor(level);
    final slots = [
      for (final (kind, col, row) in _slots(pattern))
        (known.contains(kind) ? kind : UnitKind.brawler, col, row),
    ];
    final maxUnits = min(slots.length, 4 + level ~/ 4);
    final grid = MusterGrid();
    final placed = <int>[];
    var left = budget;
    for (final (kind, col, row) in slots) {
      if (placed.length >= maxUnits || left < kind.price) break;
      final c = MusterGrid.cell(col, row);
      grid.put(c, Unit(kind));
      placed.add(c);
      left -= kind.price;
    }
    // Upgrade: the cheapest unit to raise, ties broken by slot order.
    while (true) {
      int? pick;
      for (final c in placed) {
        final u = grid[c]!;
        if (u.tier >= Unit.maxTier || u.value > left) continue;
        if (pick == null || u.value < grid[pick]!.value) pick = c;
      }
      if (pick == null) break;
      final u = grid[pick]!;
      left -= u.value;
      grid.put(pick, u.merged);
    }
    // A little variety: sometimes mirror the army left to right.
    if (rng.nextBool()) {
      final mirrored = MusterGrid();
      for (var c = 0; c < MusterGrid.cellCount; c++) {
        final col = MusterGrid.colOf(c);
        final row = MusterGrid.rowOf(c);
        mirrored.put(MusterGrid.cell(MusterGrid.cols - 1 - col, row), grid[c]);
      }
      return mirrored;
    }
    return grid;
  }
}

/// Stars by what is left at the end: the army's value plus unspent
/// coins, against all coins the level gave. 3 at 70%, 2 at 40%.
int musterStars(int armyValue, int coinsLeft, int totalCoins) {
  if (totalCoins <= 0) return 3;
  final kept = (armyValue + coinsLeft) / totalCoins;
  if (kept >= 0.7) return 3;
  if (kept >= 0.4) return 2;
  return 1;
}
