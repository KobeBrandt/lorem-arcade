import 'dart:math';

import '../../arcade/level_cache.dart';
import 'bank_shot_model.dart';

/// The rules a level can use. Each one first shows up alone in its own
/// level (see [BankRule.from]); later levels mix them.
enum BankRule {
  innerWalls(2, 'Walls in the way: bank around them'),
  angledWalls(3, 'Slanted walls send the ball off at an angle'),
  bumpers(4, 'Bumpers kick the ball away faster'),
  tough(5, 'Ringed orbs need two hits'),
  portals(6, 'Roll into one portal, come out of the other'),
  sand(7, 'Sand slows the ball down hard'),
  blocker(8, 'The bar slides while the ball rolls'),
  pits(9, 'Pits cost a shot and send the ball back');

  const BankRule(this.from, this.hint);

  /// The level that introduces the rule.
  final int from;

  /// One line shown in that level before the first shot.
  final String hint;
}

/// First level that mixes rules.
const int mixFromLevel = 10;

/// One aimed shot: [angle] in radians (0 is right, y points down) and
/// [power] from [minPower] to 1.
class BankShot {
  const BankShot(this.angle, this.power);

  final double angle;
  final double power;
}

/// A built level: the layout, the shot budget, par and a plan that
/// clears it within par.
class BankLevel {
  const BankLevel({
    required this.level,
    required this.layout,
    required this.plan,
    required this.shots,
    required this.hint,
  });

  final int level;
  final BankLayout layout;

  /// Shots the solver needed. It is par.
  final List<BankShot> plan;

  /// Shots the player has.
  final int shots;

  /// Line shown before the first shot.
  final String hint;

  int get par => plan.length;
}

/// 3 stars at par or better, 2 at one over, 1 otherwise.
int bankStars(int used, int par) {
  if (used <= par) return 3;
  if (used <= par + 1) return 2;
  return 1;
}

final LevelCache<int, BankLevel> bankLevels = LevelCache(_build);

/// Builds [level] (1-based). The same level always gives the same layout.
///
/// Level 1 is an open box. Levels 2 to 9 each add one rule alone (see
/// [BankRule]); from [mixFromLevel] on levels mix two to five rules and
/// get more targets. Each candidate layout is played by [solveBank] over a
/// grid of aims and powers; it is kept only when a plan clears it, and
/// the plan's length is par. The player gets par + 2 shots (par + 3
/// while the rules are new).
BankLevel buildBankLevel(int level) => bankLevels.of(max(1, level));

BankLevel _build(int l) {
  for (var attempt = 0; ; attempt++) {
    final rng = Random(l * 7919 + attempt * 104729);
    // Rare unlucky streaks get fewer targets, so the loop always ends.
    final easier = attempt ~/ 12;
    final (layout, hint) = _LayoutBuilder(l, rng, easier).build();
    if (layout.targets.length < 2) continue;
    final plan = solveBank(layout, maxShots: min(8, 2 + layout.targets.length));
    if (plan == null) continue;
    final wantTwo = l >= BankRule.bumpers.from && attempt < 20;
    if (wantTwo && plan.length < 2) continue;
    return BankLevel(
      level: l,
      layout: layout,
      plan: plan,
      shots: plan.length + (l < mixFromLevel ? 3 : 2),
      hint: hint,
    );
  }
}

/// Aims the solver tries: every 7.5 degrees.
const int aimSteps = 48;

/// Powers the solver tries.
const List<double> aimPowers = [0.3, 0.55, 0.8, 1.0];

/// Finds shots that clear [layout] in at most [maxShots], or null.
///
/// A beam search: from each kept table it plays every aim of the grid
/// with every power, drops shots that end in a pit or hit nothing, and
/// keeps the [beam] tables with the fewest hits left (closest ball to a
/// target breaks ties).
List<BankShot>? solveBank(BankLayout layout, {int maxShots = 6, int beam = 3}) {
  var frontier = [(table: BankTable(layout), plan: const <BankShot>[])];
  for (var depth = 0; depth < maxShots; depth++) {
    final next = <({BankTable table, List<BankShot> plan, double score})>[];
    final seen = <String>{};
    for (final node in frontier) {
      final before = node.table.hpLeft;
      for (var a = 0; a < aimSteps; a++) {
        final angle = a * 2 * pi / aimSteps;
        for (final power in aimPowers) {
          final table = node.table.copy()..shoot(angle, power);
          table.settle();
          if (table.fell || table.hpLeft >= before) continue;
          final plan = [...node.plan, BankShot(angle, power)];
          if (table.cleared) return plan;
          final key = '${table.hp.join()}|${table.x ~/ 4}|${table.y ~/ 4}';
          if (!seen.add(key)) continue;
          next.add((table: table, plan: plan, score: _score(table)));
        }
      }
    }
    if (next.isEmpty) return null;
    next.sort((a, b) => a.score.compareTo(b.score));
    frontier = [
      for (final n in next.take(beam)) (table: n.table, plan: n.plan),
    ];
  }
  return null;
}

/// Lower is better: hits left first, then distance to the nearest target.
double _score(BankTable t) {
  var nearest = 1000.0;
  for (var i = 0; i < t.hp.length; i++) {
    if (t.hp[i] == 0) continue;
    final target = t.layout.targets[i];
    nearest = min(
      nearest,
      sqrt(pow(target.x - t.x, 2) + pow(target.y - t.y, 2)),
    );
  }
  return t.hpLeft * 1000 + nearest;
}

/// Places the parts of one layout without overlaps.
class _LayoutBuilder {
  _LayoutBuilder(this.level, this.rng, this.easier);

  final int level;
  final Random rng;
  final int easier;

  /// Spots taken so far, as circles.
  final List<(double, double, double)> _taken = [];

  late double startX;
  late double startY;
  final List<BankWall> walls = [];
  final List<BankBumper> bumpers = [];
  final List<BankSand> sands = [];
  final List<BankPit> pits = [];
  BankPortals? portals;
  BankBlocker? blocker;

  double _between(double a, double b) => a + rng.nextDouble() * (b - a);

  bool _free(double x, double y, double r) {
    for (final (tx, ty, tr) in _taken) {
      final dx = x - tx;
      final dy = y - ty;
      if (dx * dx + dy * dy < (r + tr) * (r + tr)) return false;
    }
    return true;
  }

  void _take(double x, double y, double r) => _taken.add((x, y, r));

  void _takeLine(double ax, double ay, double bx, double by, double r) {
    final len = sqrt(pow(bx - ax, 2) + pow(by - ay, 2));
    final n = max(1, (len / 3).ceil());
    for (var i = 0; i <= n; i++) {
      _take(ax + (bx - ax) * i / n, ay + (by - ay) * i / n, r);
    }
  }

  /// A free spot of radius [r] in the box, or null after many tries.
  (double, double)? _spot(
    double r, {
    double left = 10,
    double right = arenaWidth - 10,
    double top = 10,
    double bottom = arenaHeight - 10,
  }) {
    for (var tries = 0; tries < 60; tries++) {
      final x = _between(left, right);
      final y = _between(top, bottom);
      if (_free(x, y, r)) return (x, y);
    }
    return null;
  }

  /// Which rules this level uses, and the hint line.
  (Set<BankRule>, String) _rules() {
    if (level == 1) {
      return (<BankRule>{}, 'Drag back anywhere and let go to shoot');
    }
    if (level < mixFromLevel) {
      final rule = BankRule.values.firstWhere((r) => r.from == level);
      return ({rule}, rule.hint);
    }
    final count = min(5, 2 + (level - mixFromLevel) ~/ 6);
    final pool = List.of(BankRule.values)..shuffle(rng);
    return (pool.take(count).toSet(), 'Clear every orb');
  }

  int _targetCount() {
    final int base = level == 1
        ? 3
        : level < mixFromLevel
        ? 4
        : 4 + min(5, (level - mixFromLevel) ~/ 4);
    return max(2, base - easier);
  }

  (BankLayout, String) build() {
    final (rules, hint) = _rules();
    startX = level < mixFromLevel ? 50 : _between(25, 75);
    startY = 142;
    _take(startX, startY, 12);
    if (rules.contains(BankRule.blocker)) _addBlocker();
    if (rules.contains(BankRule.innerWalls)) _addInnerWalls();
    if (rules.contains(BankRule.angledWalls)) _addAngledWalls();
    if (rules.contains(BankRule.portals)) _addPortals();
    if (rules.contains(BankRule.bumpers)) _addBumpers();
    if (rules.contains(BankRule.pits)) _addPits();
    if (rules.contains(BankRule.sand)) _addSand();
    final targets = _addTargets(_targetCount(), rules);
    final layout = BankLayout(
      startX: startX,
      startY: startY,
      targets: targets,
      walls: walls,
      bumpers: bumpers,
      portals: portals,
      sands: sands,
      pits: pits,
      blocker: blocker,
    );
    return (layout, hint);
  }

  void _addInnerWalls() {
    final intro = level == BankRule.innerWalls.from;
    final count = intro ? 1 : 1 + rng.nextInt(2);
    for (var i = 0; i < count; i++) {
      final len = intro ? 44.0 : _between(18, 36);
      final cx = intro ? 50.0 : _between(10 + len / 2, 90 - len / 2);
      final y = intro ? 92.0 : _between(40, 112);
      if (!_free(cx, y, len / 2 + 2)) continue;
      walls.add(BankWall(cx - len / 2, y, cx + len / 2, y));
      _takeLine(cx - len / 2, y, cx + len / 2, y, 5);
    }
  }

  void _addAngledWalls() {
    final count = level == BankRule.angledWalls.from ? 2 : 1 + rng.nextInt(2);
    for (var i = 0; i < count; i++) {
      final spot = _spot(14, top: 25, bottom: 118, left: 18, right: 82);
      if (spot == null) continue;
      final (cx, cy) = spot;
      final len = _between(18, 28);
      final tilt = _between(0.45, 1.1) * (rng.nextBool() ? 1 : -1);
      final dx = cos(tilt) * len / 2;
      final dy = sin(tilt) * len / 2;
      walls.add(BankWall(cx - dx, cy - dy, cx + dx, cy + dy));
      _takeLine(cx - dx, cy - dy, cx + dx, cy + dy, 5);
    }
  }

  void _addBumpers() {
    final count = level == BankRule.bumpers.from ? 3 : 1 + rng.nextInt(2);
    for (var i = 0; i < count; i++) {
      final spot = _spot(10, top: 25, bottom: 120, left: 15, right: 85);
      if (spot == null) continue;
      bumpers.add(BankBumper(spot.$1, spot.$2, 5));
      _take(spot.$1, spot.$2, 8);
    }
  }

  void _addPortals() {
    final a = _spot(10, top: 95, bottom: 125, left: 12, right: 88);
    if (a == null) return;
    _take(a.$1, a.$2, 9);
    final b = _spot(10, top: 14, bottom: 50, left: 12, right: 88);
    if (b == null) return;
    _take(b.$1, b.$2, 9);
    portals = BankPortals(a.$1, a.$2, b.$1, b.$2);
  }

  void _addSand() {
    final count = level == BankRule.sand.from ? 2 : 1;
    for (var i = 0; i < count; i++) {
      final w = _between(22, 36);
      final h = _between(12, 20);
      final left = _between(4, arenaWidth - 4 - w);
      final top = _between(30, 112 - h);
      sands.add(BankSand(left, top, left + w, top + h));
    }
  }

  void _addBlocker() {
    final y = _between(62, 84);
    final half = _between(9, 13);
    final amp = _between(16, 24);
    blocker = BankBlocker(50, y, half, amp);
    _takeLine(50 - amp - half, y, 50 + amp + half, y, 6);
  }

  void _addPits() {
    final count = level == BankRule.pits.from ? 2 : 1 + rng.nextInt(2);
    for (var i = 0; i < count; i++) {
      final spot = _spot(11, top: 25, bottom: 122, left: 12, right: 88);
      if (spot == null) continue;
      pits.add(BankPit(spot.$1, spot.$2, 5));
      _take(spot.$1, spot.$2, 9);
    }
  }

  List<BankTarget> _addTargets(int count, Set<BankRule> rules) {
    final toughIntro = level == BankRule.tough.from;
    final toughShare = rules.contains(BankRule.tough) ? 0.35 : 0.0;
    // Targets sit above the inner wall of its intro level.
    final bottom = level == BankRule.innerWalls.from ? 82.0 : 118.0;
    final targets = <BankTarget>[];
    for (var i = 0; i < count; i++) {
      final spot = _spot(9, top: 12, bottom: bottom, left: 8, right: 92);
      if (spot == null) continue;
      final tough = toughIntro ? i < 2 : rng.nextDouble() < toughShare;
      targets.add(BankTarget(spot.$1, spot.$2, tough ? 2 : 1));
      _take(spot.$1, spot.$2, 6);
    }
    return targets;
  }
}
