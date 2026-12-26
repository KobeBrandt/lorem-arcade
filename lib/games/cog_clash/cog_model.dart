import 'dart:math';

/// What a gear on the board does.
enum GearKind { number, multiplier }

/// One gear the player can buy and place.
class Gear {
  const Gear.number(this.value) : kind = GearKind.number;
  const Gear.multiplier(this.value) : kind = GearKind.multiplier;

  final GearKind kind;

  /// Points added (number gear) or the factor (multiplier gear).
  final int value;

  bool get isNumber => kind == GearKind.number;

  /// Text drawn on the gear, for example '+3' or '2x'.
  String get label => isNumber ? '+$value' : '×$value';

  /// Coin price in the shop: a number gear costs its value, a 2x gear
  /// costs 6 and a 3x gear costs 10.
  int get price => isNumber ? value : (value == 2 ? 6 : 10);

  /// Coins back when the gear is sold: half its price, rounded down.
  /// A merged number gear sells by its value.
  int get sellPrice => price ~/ 2;

  @override
  bool operator ==(Object other) =>
      other is Gear && other.kind == kind && other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);

  @override
  String toString() => label;
}

/// Where a placed gear ended up.
class Placement {
  const Placement(this.socket, {this.merged = false});

  /// Socket that holds the new (or merged) gear.
  final int socket;

  /// True when the gear merged into an equal neighbor.
  final bool merged;
}

/// Grid of gear sockets with fixed weapon gears on the edges.
/// Sockets are numbered row by row: `row * cols + col`.
class CogBoard {
  CogBoard({this.cols = 5, this.rows = 4, required List<int> weapons})
    : weapons = List.unmodifiable(weapons),
      _gears = List.filled(cols * rows, null);

  CogBoard._copy(CogBoard other)
    : cols = other.cols,
      rows = other.rows,
      weapons = other.weapons,
      _gears = List.of(other._gears);

  final int cols;
  final int rows;

  /// Sockets that hold a weapon gear.
  final List<int> weapons;

  final List<Gear?> _gears;

  int get socketCount => cols * rows;

  int socket(int col, int row) => row * cols + col;

  int colOf(int socket) => socket % cols;

  int rowOf(int socket) => socket ~/ cols;

  Gear? gearAt(int socket) => _gears[socket];

  bool isWeapon(int socket) => weapons.contains(socket);

  /// True when the socket has no gear and no weapon.
  bool isEmpty(int socket) => !isWeapon(socket) && _gears[socket] == null;

  bool get hasGears => _gears.any((g) => g != null);

  /// Orthogonal neighbors in the order left, right, up, down.
  List<int> neighbors(int socket) {
    final c = colOf(socket);
    final r = rowOf(socket);
    return [
      if (c > 0) socket - 1,
      if (c < cols - 1) socket + 1,
      if (r > 0) socket - cols,
      if (r < rows - 1) socket + cols,
    ];
  }

  /// Puts [gear] in an empty [socket]. Returns null when the socket is
  /// taken. A number gear next to a number gear of the same value merges
  /// into that neighbor (which then holds the sum) and [socket] stays
  /// empty. The merged gear keeps merging while it has an equal number
  /// neighbor, so 2 + 2 next to a 4 ends as one 8.
  Placement? place(int socket, Gear gear) {
    if (!isEmpty(socket)) return null;
    if (!gear.isNumber) {
      _gears[socket] = gear;
      return Placement(socket);
    }
    var at = socket;
    var current = gear;
    var merged = false;
    while (true) {
      final into = _equalNeighbor(at, current);
      if (into == null) break;
      _gears[at] = null;
      current = Gear.number(current.value * 2);
      _gears[into] = current;
      at = into;
      merged = true;
    }
    _gears[at] = current;
    return Placement(at, merged: merged);
  }

  /// First neighbor of [socket] that holds a gear equal to [gear].
  int? _equalNeighbor(int socket, Gear gear) {
    for (final n in neighbors(socket)) {
      if (_gears[n] == gear) return n;
    }
    return null;
  }

  /// Takes the gear out of [socket] and returns it. Null when the socket
  /// holds no gear (weapons cannot be removed).
  Gear? remove(int socket) {
    if (isWeapon(socket)) return null;
    final gear = _gears[socket];
    _gears[socket] = null;
    return gear;
  }

  /// Gear sockets linked to [weapon] through orthogonally adjacent gears.
  Set<int> chainOf(int weapon) {
    final seen = <int>{};
    final queue = [weapon];
    while (queue.isNotEmpty) {
      final s = queue.removeLast();
      for (final n in neighbors(s)) {
        if (_gears[n] != null && seen.add(n)) queue.add(n);
      }
    }
    return seen;
  }

  /// Gear sockets that turn (linked to any weapon).
  Set<int> get powered => {for (final w in weapons) ...chainOf(w)};

  /// Gear sockets that turn: linked to a weapon whose chain is not
  /// jammed.
  Set<int> get turning => {
    for (final w in weapons)
      if (!isJammed(w)) ...chainOf(w),
  };

  /// True when the chain of [weapon] also touches another weapon. Two
  /// weapons pulling on one chain jam it: neither gets power from it.
  bool isJammed(int weapon) {
    final chain = chainOf(weapon);
    for (final other in weapons) {
      if (other == weapon) continue;
      if (neighbors(other).any(chain.contains)) return true;
    }
    return false;
  }

  /// Weapon power: each linked number gear adds its value times the
  /// multipliers right next to it (orthogonally). A multiplier only boosts
  /// its neighbors, not the whole chain. 0 when the chain is jammed, see
  /// [isJammed].
  int powerOf(int weapon) {
    if (isJammed(weapon)) return 0;
    var total = 0;
    for (final s in chainOf(weapon)) {
      final g = _gears[s]!;
      if (g.isNumber) total += g.value * boostAt(s);
    }
    return total;
  }

  /// Product of the multiplier gears next to [socket]; 1 without any.
  int boostAt(int socket) {
    var factor = 1;
    for (final n in neighbors(socket)) {
      final g = _gears[n];
      if (g != null && !g.isNumber) factor *= g.value;
    }
    return factor;
  }

  /// Power of each weapon, in the order of [weapons].
  List<int> get powers => [for (final w in weapons) powerOf(w)];

  int get totalPower => powers.fold(0, (a, b) => a + b);

  /// Empty sockets that would be linked to a weapon right away.
  Set<int> get linkedEmptySockets {
    final sources = {...weapons, ...powered};
    return {
      for (final s in sources)
        for (final n in neighbors(s))
          if (isEmpty(n)) n,
    };
  }

  CogBoard copy() => CogBoard._copy(this);
}

/// What kind of enemies a wave holds. Each kind calls for another
/// build, so the player rebuilds between waves.
enum CogTrait {
  /// Nothing special.
  plain('Plain', ''),

  /// Half the enemies, and every hit loses [CogWave.armor] damage per
  /// enemy (at least 1 stays), so a few big Front hits beat many small
  /// Burst hits.
  armored('Armored', 'Big Front hits beat armor'),

  /// Twice the enemies with half the HP each, so the Burst weapon (one
  /// shot hits them all) does double work.
  swarm('Swarm', 'Burst hits them all'),

  /// Fast walkers with a bit less HP: they reach the fighter early, so
  /// the power has to be there early.
  runners('Runners', 'Fast! Build power early');

  const CogTrait(this.label, this.hint);

  /// Name shown in the arena, for example 'Swarm'.
  final String label;

  /// Short tip on how to beat the trait; empty for [plain].
  final String hint;
}

/// One wave of enemies. They share [hp]; each defeated enemy pays
/// [coinsPerKill] coins.
class CogWave {
  const CogWave({
    required this.hp,
    required this.enemyCount,
    required this.speed,
    required this.dps,
    required this.coinsPerKill,
    this.trait = CogTrait.plain,
    this.armor = 0,
  });

  /// Shared HP of the whole wave.
  final int hp;
  final int enemyCount;

  /// Arena units per second (the arena is [CogBattle.arenaLength] long).
  final double speed;

  /// Damage per second the front enemy deals while it touches the fighter.
  final double dps;

  final int coinsPerKill;

  /// What kind of enemies the wave holds.
  final CogTrait trait;

  /// Damage each hit loses per enemy; 0 unless [CogTrait.armored].
  final int armor;

  /// Most enemies in a swarm wave.
  static const int maxSwarm = 12;

  /// Wave with strength [s]: 0 is the first wave of level 1, and every
  /// step up is a little harder. [trait] changes the numbers:
  ///
  /// * armored: half the enemies (at least 2) with 0.8x HP in all, twice
  ///   the coins per kill and an armor of 1.2% of the plain wave HP (at
  ///   least 2).
  /// * swarm: twice the enemies (at most [maxSwarm]), the same total HP,
  ///   1.3x damage per second and about half the coins per kill.
  /// * runners: 0.8x HP and 1.7x speed.
  factory CogWave.ofStrength(
    double s,
    int enemyCount, [
    CogTrait trait = CogTrait.plain,
  ]) {
    final capped = min(s, 24.0);
    final hp = 24 * pow(1.32, s) + 6 * s;
    final speed = 6 + 0.45 * capped;
    final dps = 8 + 0.7 * capped;
    final coins = 1 + (s ~/ 4);
    return switch (trait) {
      CogTrait.plain => CogWave(
        hp: hp.round(),
        enemyCount: enemyCount,
        speed: speed,
        dps: dps,
        coinsPerKill: coins,
      ),
      CogTrait.armored => CogWave(
        hp: (hp * 0.8).round(),
        enemyCount: max(2, (enemyCount + 1) ~/ 2),
        speed: speed,
        dps: dps,
        coinsPerKill: coins * 2,
        trait: trait,
        armor: max(2, (hp * 0.01).round()),
      ),
      CogTrait.swarm => CogWave(
        hp: hp.round(),
        enemyCount: min(maxSwarm, enemyCount * 2),
        speed: speed,
        dps: dps * 1.3,
        coinsPerKill: (coins + 1) ~/ 2,
        trait: trait,
      ),
      CogTrait.runners => CogWave(
        hp: (hp * 0.8).round(),
        enemyCount: enemyCount,
        speed: speed * 1.7,
        dps: dps,
        coinsPerKill: coins,
        trait: trait,
      ),
    };
  }

  /// Damage one hit of [damage] deals to one enemy: [armor] less, but at
  /// least 1.
  int hitOf(int damage) => armor == 0 ? damage : max(1, damage - armor);

  @override
  String toString() => '${trait.label}(hp $hp, x$enemyCount)';
}

/// Numbers for one level, or for the endless run. Enemies come in waves
/// while the player builds; everything grows with the level number and
/// with each wave.
class CogLevel {
  CogLevel._({
    required this.level,
    required this.coins,
    required this.waveCount,
    required this.weapons,
    required this.maxNumber,
    required this.multiplierChance,
    required this.hintSocket,
    required this.strength,
    required this.strengthPerWave,
    required this.enemyCount,
  });

  /// Level [level] (1-based) on a 5 x 4 board.
  factory CogLevel.forLevel(int level) {
    final l = max(1, level);
    // Difficulty stops growing after level 20.
    final n = min(l, 20) - 1;
    return CogLevel._(
      level: l,
      coins: 6 + n,
      waveCount: l <= 3
          ? 2
          : l <= 9
          ? 3
          : 4,
      weapons: l >= 4 ? const [weaponA, weaponB] : const [weaponA],
      maxNumber: min(8, 3 + n ~/ 2),
      multiplierChance: l < 3 ? 0 : min(0.25, 0.12 + 0.02 * n),
      hintSocket: l == 1 ? weaponA + 1 : null,
      strength: _strengthOf(n),
      strengthPerWave: 1.5,
      enemyCount: min(6, 3 + l ~/ 3),
    );
  }

  /// Strength of the first wave [n] levels after the first. HP grows by a
  /// third per point but coins only by one per level, so from level 11 on
  /// it grows slower. The bot in test/support/cog_bot.dart checks this.
  static double _strengthOf(int n) =>
      min(n, _steepLevels) * 0.8 + max(0, n - _steepLevels) * 0.3;

  static const int _steepLevels = 9;

  /// The endless run: waves never stop and keep getting stronger.
  factory CogLevel.endless() => CogLevel._(
    level: 0,
    coins: 8,
    waveCount: null,
    weapons: const [weaponA, weaponB],
    maxNumber: 6,
    multiplierChance: 0.2,
    hintSocket: null,
    strength: 0,
    strengthPerWave: 1.2,
    enemyCount: 4,
  );

  static const int cols = 5;
  static const int rows = 4;

  /// Weapon A sits on the left edge, weapon B on the right edge.
  static const int weaponA = 1 * cols + 0;
  static const int weaponB = 2 * cols + (cols - 1);

  /// 1-based level, 0 for the endless run.
  final int level;

  /// Coins at the start. Defeated enemies pay more.
  final int coins;

  /// Waves to defeat to win, or null for the endless run.
  final int? waveCount;

  /// Weapon sockets on the board edges.
  final List<int> weapons;

  /// Biggest number gear the shop offers.
  final int maxNumber;

  /// Chance that a shop offer is a multiplier gear.
  final double multiplierChance;

  /// Socket highlighted to teach the first placement, or null.
  final int? hintSocket;

  /// Strength of the first wave, see [CogWave.ofStrength].
  final double strength;

  /// Strength added by each later wave.
  final double strengthPerWave;

  /// Enemies per wave (the endless run adds more over time).
  final int enemyCount;

  bool get isEndless => waveCount == null;

  /// Wave [index] (0-based).
  CogWave wave(int index) => CogWave.ofStrength(
    strength + strengthPerWave * index,
    isEndless ? min(8, enemyCount + index ~/ 3) : enemyCount,
    traitOf(index),
  );

  /// Traits of levels 4 to 9, one list per level. Each level brings in
  /// at most one new trait: swarm at 4 (with the Burst weapon), runners
  /// at 6, armored at 8.
  static const List<List<CogTrait>> _introTraits = [
    [CogTrait.plain, CogTrait.swarm, CogTrait.plain],
    [CogTrait.swarm, CogTrait.plain, CogTrait.swarm],
    [CogTrait.plain, CogTrait.runners, CogTrait.swarm],
    [CogTrait.runners, CogTrait.swarm, CogTrait.runners],
    [CogTrait.plain, CogTrait.armored, CogTrait.swarm],
    [CogTrait.runners, CogTrait.armored, CogTrait.swarm],
  ];

  /// From level 10 every level has each trait once, in one of these
  /// orders (by the level). Armored and runners never open a level: the
  /// player needs a few kills first to afford the counter.
  static const List<List<CogTrait>> _mixTraits = [
    [CogTrait.swarm, CogTrait.armored, CogTrait.runners, CogTrait.plain],
    [CogTrait.plain, CogTrait.swarm, CogTrait.armored, CogTrait.runners],
    [CogTrait.swarm, CogTrait.plain, CogTrait.runners, CogTrait.armored],
    [CogTrait.plain, CogTrait.runners, CogTrait.armored, CogTrait.swarm],
  ];

  /// Endless traits after the first two plain waves, repeating.
  static const List<CogTrait> _endlessTraits = [
    CogTrait.swarm,
    CogTrait.runners,
    CogTrait.armored,
    CogTrait.plain,
    CogTrait.armored,
    CogTrait.swarm,
    CogTrait.runners,
  ];

  /// Trait of wave [index] (0-based). Fixed by the level and the index:
  /// levels 1 to 3 are plain, levels 4 to 9 bring in one trait at a time,
  /// later levels and the endless run mix all of them.
  CogTrait traitOf(int index) {
    if (isEndless) {
      if (index < 2) return CogTrait.plain;
      return _endlessTraits[(index - 2) % _endlessTraits.length];
    }
    if (level <= 3) return CogTrait.plain;
    if (level <= 9) {
      final traits = _introTraits[level - 4];
      return traits[index % traits.length];
    }
    final traits = _mixTraits[level % _mixTraits.length];
    return traits[index % traits.length];
  }

  CogBoard newBoard() => CogBoard(cols: cols, rows: rows, weapons: weapons);
}

/// The coins and the three offers of the shop.
///
/// Coin timing: a reroll costs [baseRerollPrice] and every further
/// reroll in the same wave costs one coin more (1, 2, 3...). When a wave
/// falls, [waveCleared] pays interest on the unspent coins (see
/// [interestFor]) and resets the reroll price. One offer can be locked
/// ([toggleLock]) so a reroll keeps it. Offers come from a random seeded
/// with the level number or the seed of an endless run, so it always deals the same gears for
/// the same choices.
class CogShop {
  CogShop(this.config, {int? seed})
    : coins = config.coins,
      _random = Random(seed ?? config.level) {
    for (var i = 0; i < offerCount; i++) {
      offers.add(_roll());
    }
  }

  static const int offerCount = 3;

  /// Price of the first reroll in a wave.
  static const int baseRerollPrice = 1;

  /// Unspent coins that earn one coin of interest when a wave falls.
  static const int coinsPerInterest = 5;

  /// Most interest paid for one wave.
  static const int maxInterest = 3;

  final CogLevel config;
  final Random _random;
  int coins;
  final List<Gear> offers = [];

  /// Rerolls bought since the last wave fell.
  int _rerolls = 0;

  /// Offer that a reroll keeps, or null.
  int? lockedOffer;

  /// Interest paid on [coins] unspent coins when a wave falls: one coin
  /// per [coinsPerInterest], at most [maxInterest].
  static int interestFor(int coins) =>
      min(maxInterest, max(0, coins) ~/ coinsPerInterest);

  /// Interest the current coins would earn when the wave falls.
  int get interest => interestFor(coins);

  /// Price of the next reroll: [baseRerollPrice] plus one per reroll
  /// already bought in this wave.
  int get rerollPrice => baseRerollPrice + _rerolls;

  bool canAfford(int offer) => offers[offer].price <= coins;

  bool get canReroll => coins >= rerollPrice;

  /// Pays for offer [offer] and puts a new offer in its place. Buying
  /// the locked offer frees the lock. Returns null when there are not
  /// enough coins.
  Gear? buy(int offer) {
    if (!canAfford(offer)) return null;
    final gear = offers[offer];
    coins -= gear.price;
    offers[offer] = _roll();
    if (lockedOffer == offer) lockedOffer = null;
    return gear;
  }

  /// Adds the sell price of [gear] to the coins.
  void sell(Gear gear) => coins += gear.sellPrice;

  /// Locks [offer] so rerolls keep it, or frees it when it is already
  /// locked. Only one offer is locked at a time: locking another one
  /// moves the lock.
  void toggleLock(int offer) =>
      lockedOffer = lockedOffer == offer ? null : offer;

  /// Replaces every offer but the locked one for [rerollPrice], which
  /// then goes up by one. False without enough coins.
  bool reroll() {
    if (!canReroll) return false;
    coins -= rerollPrice;
    _rerolls++;
    for (var i = 0; i < offerCount; i++) {
      if (i != lockedOffer) offers[i] = _roll();
    }
    return true;
  }

  /// Call when a wave falls: pays [interest] on the unspent coins,
  /// resets the reroll price to [baseRerollPrice] and returns the
  /// interest paid.
  int waveCleared() {
    final paid = interest;
    coins += paid;
    _rerolls = 0;
    return paid;
  }

  Gear _roll() {
    if (_random.nextDouble() < config.multiplierChance) {
      return Gear.multiplier(_random.nextDouble() < 0.7 ? 2 : 3);
    }
    return Gear.number(1 + _random.nextInt(config.maxNumber));
  }
}

/// Stars by the fighter HP left: 3 above 2/3, 2 above 1/3, else 1.
int starsForHp(double hp, double maxHp) {
  final f = hp / maxHp;
  if (f > 2 / 3) return 3;
  if (f > 1 / 3) return 2;
  return 1;
}
