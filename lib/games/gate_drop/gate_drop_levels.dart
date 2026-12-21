import 'dart:math';

import '../../arcade/level_cache.dart';
import 'gate_drop_layout.dart';
import 'gate_drop_shaft.dart';

/// First level with three lanes and two gate rows.
const int threeLanesFromLevel = 2;

/// First level with a lock on one lane.
const int lockFromLevel = 3;

/// First level with trap gates (/2) in the lanes.
const int trapFromLevel = 4;

/// First level with two tiers: the upper lanes funnel into lower lanes.
const int tiersFromLevel = 6;

/// First level with a lower lane that ends in a refill gate.
const int refillFromLevel = 8;

/// First level with a locked x10 jackpot lane.
const int jackpotFromLevel = 9;

/// First level with four upper lanes over three lower lanes.
const int wideFromLevel = 10;

/// First level with a second lock.
const int secondLockFromLevel = 12;

/// Every 5th level is a boss level.
const int bossEvery = 5;

/// Every 7th level is a bonus level, unless it is also a boss level.
const int bonusEvery = 7;

/// Top of the lane walls, a little under the cup.
const double laneTop = 16;

/// Bottom of the lane walls, above the floor.
const double laneBottom = 124;

/// Gate rows of a one-tier shaft, by the number of rows.
const List<List<double>> _singleRows = [
  [70],
  [46, 90],
];

/// Gate rows of the upper and lower tier.
const List<double> _upperRows = [28, 44];
const List<double> _lowerRows = [94, 110];

/// Upper tier walls end here; its funnels run from [_funnelTop] down
/// into chutes that end below the top of the lower walls.
const double _upperBottom = 68;
const double _funnelTop = 54;
const double _chuteTop = 66;
const double _chuteBottom = 84;
const double _lowerTop = 78;

/// Half the gap of a chute.
const double _chuteHalf = 3.5;

/// Least room between a chute center and a wall of its lanes.
const double _chuteRoom = 6;

/// Generated boards tried before the strongest one is taken anyway.
const int _maxTries = 20;

/// The best path of a board multiplies the cup at least this much (less
/// on the first levels).
const int _leastGrowth = 4;

/// The kind of level [level] in the level list.
LevelKind gateDropLevelKind(int level) {
  if (level % bossEvery == 0) return LevelKind.boss;
  if (level % bonusEvery == 0) return LevelKind.bonus;
  return LevelKind.normal;
}

/// Share of the best plan's damage the horde gets as hit points on a
/// normal level: from 40% at level 1 to 60% at level 9 and later.
double gateDropHordeShare(int level) =>
    min(0.6, 0.4 + 0.025 * (max(1, level) - 1));

/// Builds the layout of [level] (1-based). The same level always gives
/// the same layout.
///
/// Walls section the shaft into lanes, and every gate fills its lane, so
/// each ball poured into a lane meets the same gates. Level 1 has two
/// lanes, later levels three, then four ([wideFromLevel]). From
/// [tiersFromLevel] on the upper lanes end in funnels that drop into
/// lower lanes, so a path is an upper lane plus the lower lane it feeds.
/// Locks, traps, refill lanes and a locked x10 jackpot come in as the
/// levels grow, see the `...FromLevel` constants.
///
/// Boards are drawn until the best path is strong enough and the lanes
/// differ enough to make the choice matter: the best path beats the second best by 20%, and from
/// [trapFromLevel] on the worst path alone cannot win.
///
/// Horde hit points come from a test run of the best plan
/// ([GateDropLayout.plan], see [pourDamage]); the horde gets
/// [gateDropHordeShare] of that damage plus [extraShare] (endless
/// waves), so a level can always be won and 3 stars need a good plan.
///
/// [kind] is [gateDropLevelKind] by default. A boss level has a shield
/// lock on its own lane: the plan pays it first, then pours on the best
/// other lane. A bonus level has no refill lane, and its horde hit points
/// are the full test run damage, the target for the stars. [seed] changes
/// the random parts (endless runs).
GateDropLayout buildGateDropLevel(
  int level, {
  LevelKind? kind,
  int? seed,
  double extraShare = 0,
}) {
  final l = max(1, level);
  final levelKind = kind ?? gateDropLevelKind(l);
  final rng = Random(seed ?? l);
  final balls = min(100, 40 + (l - 1) * 4);
  final share = gateDropHordeShare(l);

  // The first tactical board wins; else the strongest one drawn.
  var board = _Board.generate(l, levelKind, balls, rng);
  for (var t = 1; t < _maxTries && !board.isTactical(l, share); t++) {
    final next = _Board.generate(l, levelKind, balls, rng);
    if (next.isTactical(l, share) || next.best > board.best) board = next;
  }

  final draft = board.toLayout(
    balls: balls,
    hordeHp: 1,
    hordeSeconds: max(35.0, 75.0 - 3 * (l - 1)),
    kind: levelKind,
  );
  final damage = pourDamage(draft);
  final hpShare = levelKind == LevelKind.bonus ? 1.0 : share + extraShare;
  return draft.copyWith(
    hordeHp: max(20, (damage * hpShare).round()),
    hordeSeconds: levelKind == LevelKind.boss
        ? draft.hordeSeconds * 1.25
        : draft.hordeSeconds,
  );
}

/// Layout of wave [wave] (1-based) of an endless run. Waves never have a
/// boss or a bonus; they get harder like the levels, and after wave 9 the
/// horde keeps growing by 2% of the test run damage per wave.
GateDropLayout buildGateDropWave(int wave, int runSeed) => buildGateDropLevel(
  wave,
  kind: LevelKind.normal,
  seed: runSeed * 1009 + wave,
  extraShare: min(0.35, max(0, wave - 9) * 0.02),
);

/// Damage of pouring the cup by [plan] (the layout's plan by default, or
/// the whole cup at [GateDropLayout.bestX]) at the game's pour rate, run
/// until the shaft is empty. Refilled balls are not poured again, so the
/// number stays on the safe side. [seed] only moves balls by the small
/// drop jitter.
int pourDamage(
  GateDropLayout layout, {
  int pourRate = 12,
  List<PourStep>? plan,
  int? seed,
}) {
  final steps = plan ?? layout.plan;
  final route = steps.isEmpty ? [PourStep(layout.bestX, 0)] : steps;
  final shaft = GateDropShaft(layout, seed: seed ?? layout.balls);
  final stepsPerBall = (1 / GateDropShaft.step / pourRate).round();
  var left = layout.balls;
  var stepIndex = 0;
  var inStep = 0;
  // Safety limit: one minute of shaft time.
  for (var tick = 0; tick < 120 * 60; tick++) {
    if (left > 0 && tick % stepsPerBall == 0) {
      final step = route[stepIndex];
      if (shaft.drop(step.x)) {
        left--;
        inStep++;
        final last = stepIndex == route.length - 1;
        if (!last && step.balls > 0 && inStep >= step.balls) {
          stepIndex++;
          inStep = 0;
        }
      }
    }
    shaft.tick();
    if (left == 0 && shaft.count == 0) break;
  }
  return shaft.damageWeight;
}

/// A gate in a lane, before it becomes a [GateSpec].
class _Slot {
  _Slot(this.y, this.kind, this.mult);

  final double y;
  GateKind kind;
  int mult;

  /// Lock fraction of the weight that reaches it; 0 means no lock.
  double lockShare = 0;

  /// Balls the lock needs, set by [_Board._priceLocks].
  int lock = 0;
  bool shield = false;
}

/// A lane between two walls (or a wall and the side of the shaft).
class _Lane {
  _Lane(this.left, this.right);

  final double left;
  final double right;
  final List<_Slot> slots = [];

  /// Lower lane this upper lane funnels into, or -1 in a one-tier shaft.
  int target = -1;

  /// Shaft x of the chute under this lane.
  double exit = 0;

  double get center => (left + right) / 2;

  /// Half width of a gate that fills the lane.
  double get gateHalf => (right - left) / 2 - SolidSpec.wallRadius - 0.3;
}

/// One candidate board: its lanes, their gates and the best plan.
class _Board {
  _Board(this.upper, this.lower, this.balls);

  /// Draws a new board for level [l].
  factory _Board.generate(int l, LevelKind kind, int balls, Random rng) {
    final tiers = l >= tiersFromLevel;
    final wide = l >= wideFromLevel;
    final upperCount = l < threeLanesFromLevel ? 2 : (wide ? 4 : 3);
    final lowerCount = !tiers ? 0 : (wide ? 3 : 2);
    final up = _lanes(upperCount, rng);
    var board = _Board(up, const [], balls);
    // Lower walls are drawn again until every upper lane has a chute.
    for (var t = 0; tiers && t < 50; t++) {
      board = _Board(up, _lanes(lowerCount, rng), balls);
      if (board._route(rng)) break;
    }
    board._fill(l, kind, rng);
    board._priceLocks(l);
    return board;
  }

  final List<_Lane> upper;
  final List<_Lane> lower;
  final int balls;

  /// Upper lane with the boss shield lock, or -1.
  int shieldLane = -1;

  /// Splits the shaft into [count] lanes with walls a little off even.
  static List<_Lane> _lanes(int count, Random rng) {
    final walls = [
      0.0,
      for (var k = 1; k < count; k++)
        shaftWidth * k / count + (rng.nextDouble() - 0.5) * 6,
      shaftWidth,
    ];
    return [for (var k = 0; k < count; k++) _Lane(walls[k], walls[k + 1])];
  }

  /// Picks the lower lane and chute of every upper lane, so that every
  /// lower lane is fed when it can be. Returns false when an upper lane
  /// fits no chute.
  bool _route(Random rng) {
    for (var attempt = 0; attempt < 30; attempt++) {
      final fed = List.filled(lower.length, false);
      for (final up in upper) {
        final options = <int>[];
        for (var d = 0; d < lower.length; d++) {
          if (_chuteRange(up, lower[d]) != null) options.add(d);
        }
        if (options.isEmpty) return false;
        up.target = options[rng.nextInt(options.length)];
        final range = _chuteRange(up, lower[up.target])!;
        up.exit = range.$1 + rng.nextDouble() * (range.$2 - range.$1);
        fed[up.target] = true;
      }
      if (fed.every((f) => f)) return true;
    }
    return true;
  }

  /// Shaft x range where a chute from [up] into [down] fits, or null.
  static (double, double)? _chuteRange(_Lane up, _Lane down) {
    final from = max(up.left, down.left) + _chuteRoom;
    final to = min(up.right, down.right) - _chuteRoom;
    return from <= to ? (from, to) : null;
  }

  /// Puts gates in the lanes: multipliers, traps, locks, the boss
  /// shield, the refill lane and the jackpot.
  void _fill(int l, LevelKind kind, Random rng) {
    final tiers = lower.isNotEmpty;
    final upperRows = tiers
        ? _upperRows
        : _singleRows[l < threeLanesFromLevel ? 0 : 1];
    for (final lane in upper) {
      _fillLane(lane, upperRows, l, rng, big: !tiers);
    }
    for (final lane in lower) {
      _fillLane(lane, _lowerRows, l, rng, big: false);
    }

    final all = [...upper, ...lower];
    final taken = <_Lane>{};
    if (kind == LevelKind.boss) {
      shieldLane = rng.nextInt(upper.length);
      final first = upper[shieldLane].slots.first
        ..kind = GateKind.multiply
        ..mult = 2
        ..shield = true;
      first.lockShare = _lockShare(l);
      taken.add(upper[shieldLane]);
    }
    if (tiers && l >= refillFromLevel && kind != LevelKind.bonus) {
      final lane = lower[rng.nextInt(lower.length)];
      lane.slots.last
        ..kind = GateKind.refill
        ..mult = 1;
      taken.add(lane);
    }
    if (tiers && l >= jackpotFromLevel) {
      final free = lower.where((lane) => !taken.contains(lane)).toList();
      if (free.isNotEmpty) {
        final lane = free[rng.nextInt(free.length)];
        lane.slots.first
          ..kind = GateKind.multiply
          ..mult = 10
          ..lockShare = 0.6;
        // A trap after the jackpot takes the edge off.
        lane.slots.last
          ..kind = GateKind.halve
          ..mult = 1;
        taken.add(lane);
      }
    }
    final locks = l >= secondLockFromLevel ? 2 : (l >= lockFromLevel ? 1 : 0);
    for (var n = 0; n < locks; n++) {
      final free = all.where((lane) => !taken.contains(lane)).toList();
      if (free.isEmpty) break;
      final lane = free[rng.nextInt(free.length)];
      final slot = lane.slots.firstWhere(
        (s) => s.kind == GateKind.multiply,
        orElse: () => lane.slots.first,
      );
      // A lock guards a stronger gate.
      slot
        ..kind = GateKind.multiply
        ..mult = slot.mult >= 3 ? 5 : 3
        ..lockShare = _lockShare(l);
      taken.add(lane);
    }
  }

  static double _lockShare(int l) => 0.2 + 0.01 * min(l, 20);

  /// Fills [lane] with one gate per row. [big] lanes (one-tier shafts)
  /// get stronger multipliers.
  static void _fillLane(
    _Lane lane,
    List<double> rows,
    int l,
    Random rng, {
    required bool big,
  }) {
    for (final y in rows) {
      final trap =
          l >= trapFromLevel && lane.slots.isNotEmpty && rng.nextDouble() < 0.3;
      if (trap) {
        lane.slots.add(_Slot(y, GateKind.halve, 1));
        continue;
      }
      final pool = l < threeLanesFromLevel
          ? const [2, 3]
          : (big && l >= 4 ? const [2, 3, 3, 5] : const [2, 2, 3]);
      lane.slots.add(
        _Slot(y, GateKind.multiply, pool[rng.nextInt(pool.length)]),
      );
    }
  }

  /// Gates a ball poured into upper lane [u] meets, top to bottom.
  List<_Slot> _path(int u) => [
    ...upper[u].slots,
    if (upper[u].target >= 0) ...lower[upper[u].target].slots,
  ];

  /// Weight left after [w] weight went through [slots].
  static int _through(Iterable<_Slot> slots, int w) {
    var weight = w;
    for (final s in slots) {
      weight = max(0, weight - s.lock);
      switch (s.kind) {
        case GateKind.multiply:
          weight *= s.mult;
        case GateKind.halve:
          weight = (weight + 1) ~/ 2;
        case GateKind.refill:
          weight = 0;
      }
    }
    return weight;
  }

  /// Sets the ball count of every lock from the weight that reaches it
  /// when the whole cup goes down the strongest path to it.
  void _priceLocks(int l) {
    for (var u = 0; u < upper.length; u++) {
      final path = _path(u);
      for (var i = 0; i < path.length; i++) {
        final slot = path[i];
        if (slot.lockShare == 0) continue;
        final reach = _through(path.take(i), balls);
        slot.lock = max(slot.lock, (reach * slot.lockShare).ceil());
      }
    }
  }

  /// Balls the shield lock needs.
  int get _shieldCost => upper[shieldLane].slots.first.lock;

  /// Every plan worth trying with its damage, best first.
  List<(List<PourStep>, int)> get plans {
    final out = <(List<PourStep>, int)>[];
    for (var u = 0; u < upper.length; u++) {
      final x = upper[u].center;
      if (shieldLane < 0 || u == shieldLane) {
        out.add(([PourStep(x, 0)], _through(_path(u), balls)));
      } else {
        final cost = _shieldCost;
        out.add((
          [PourStep(upper[shieldLane].center, cost), PourStep(x, 0)],
          _through(_path(u), max(0, balls - cost)),
        ));
      }
    }
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }

  /// Damage of the best plan by the route math.
  int get best => plans.first.$2;

  /// Whether the best path multiplies the cup at least
  /// [_leastGrowth] times and the paths differ enough to make the choice
  /// matter.
  bool isTactical(int l, double share) {
    final values = [for (final p in plans) p.$2];
    if (values.first < balls * min(l + 1, _leastGrowth)) return false;
    if (values.length > 1 && values.first < values[1] * 1.2) return false;
    return l < trapFromLevel || values.last < values.first * share;
  }

  /// The board as a layout, with the best plan.
  GateDropLayout toLayout({
    required int balls,
    required int hordeHp,
    required double hordeSeconds,
    required LevelKind kind,
  }) {
    final gates = <GateSpec>[];
    final solids = <SolidSpec>[];
    var shieldGate = -1;
    final tiers = lower.isNotEmpty;

    void addGates(_Lane lane) {
      for (final s in lane.slots) {
        if (s.shield) shieldGate = gates.length;
        gates.add(
          GateSpec(
            x: lane.center,
            y: s.y,
            halfWidth: lane.gateHalf,
            multiplier: s.mult,
            kind: s.kind,
            lock: s.lock,
          ),
        );
      }
    }

    for (final lane in upper) {
      addGates(lane);
    }
    for (final lane in lower) {
      addGates(lane);
    }

    final upperBottom = tiers ? _upperBottom : laneBottom;
    for (var k = 1; k < upper.length; k++) {
      final x = upper[k].left;
      solids.add(SolidSpec.wall(x, laneTop, x, upperBottom));
    }
    if (tiers) {
      for (final lane in upper) {
        final a = lane.exit - _chuteHalf, b = lane.exit + _chuteHalf;
        solids
          ..add(SolidSpec.wall(lane.left, _funnelTop, a, _chuteTop))
          ..add(SolidSpec.wall(lane.right, _funnelTop, b, _chuteTop))
          ..add(SolidSpec.wall(a, _chuteTop, a, _chuteBottom))
          ..add(SolidSpec.wall(b, _chuteTop, b, _chuteBottom));
      }
      for (var k = 1; k < lower.length; k++) {
        final x = lower[k].left;
        solids.add(SolidSpec.wall(x, _lowerTop, x, laneBottom));
      }
    }

    final plan = plans.first.$1;
    return GateDropLayout(
      gates: gates,
      solids: solids,
      balls: balls,
      hordeHp: hordeHp,
      hordeSeconds: hordeSeconds,
      bestX: plan.last.x,
      kind: kind,
      shieldGate: shieldGate,
      plan: plan,
    );
  }
}

/// Built levels, shared by restarts and built ahead in the background.
final LevelCache<int, GateDropLayout> gateDropLevels = LevelCache(
  buildGateDropLevel,
);

/// Built endless waves by wave and run seed. The next wave is built ahead,
/// so a beaten wave does not freeze the game.
final LevelCache<(int, int), GateDropLayout> gateDropWaves = LevelCache(
  _buildWave,
);

GateDropLayout _buildWave((int, int) key) => buildGateDropWave(key.$1, key.$2);
