import 'dart:math';

import 'spoke_model.dart';

/// First level with spokes already pinned in the rim.
const int pinnedFromLevel = 4;

/// First level with sparks to collect.
const int sparksFromLevel = 7;

/// First level where the core sways back for a moment.
const int swayFromLevel = 10;

/// First level where the core surges: it stops, then speeds up.
const int surgeFromLevel = 13;

/// First level with armored stretches of rim.
const int armorFromLevel = 16;

/// First level with a moon circling the core.
const int moonFromLevel = 20;

/// First level that may have two moons going opposite ways.
const int twinMoonsFromLevel = 27;

/// Levels in the hand-tuned climb. Later levels keep the last settings
/// and only vary by their seed.
const int topLevel = 36;

/// Share of the rim that may be blocked, so even the worst placed spokes
/// leave a real gap for the last one.
const double usableRim = 0.9;

/// Radians per second of the slowest and the fastest spin.
const double slowSpin = 1.3;
const double fastSpin = 2.8;

/// Fewest spokes in a quiver.
const int minQuiver = 3;

/// Most spokes in a quiver.
const int maxQuiver = 14;

/// Tries to place one thing on the rim before giving up on it.
const int _placeTries = 60;

/// Builds [level] (1-based). The same level always gives the same core.
///
/// Each new thing arrives on its own, see the `...FromLevel` constants:
/// pinned spokes, sparks, a swaying spin, a surging spin, armor, a moon
/// and two moons. The spin and the quiver grow with the level. Every core
/// keeps room for its spokes however they are placed, see [rimCapacity].
SpokeLevel buildSpokeLevel(int level) {
  final l = max(1, level);
  return _CoreBuilder(
    min(l, topLevel),
    Random(l * 7919 + 17),
  ).build(clockwise: l == 1 ? true : null);
}

/// Core [round] (1-based) of an endless run with [seed]. Rounds start
/// easy and climb two levels per core up to [topLevel].
SpokeLevel buildSpokeRound(int round, int seed) {
  final r = max(1, round);
  final difficulty = min(topLevel, 2 + 2 * r);
  return _CoreBuilder(difficulty, Random(seed * 31 + r)).build();
}

/// Spokes (pinned and placed) a rim with [armorWidth] of armor always
/// has room for: each spoke rules out at most `2 * minGap` of rim.
int rimCapacity(double armorWidth) =>
    ((fullTurn * usableRim - armorWidth) / (2 * minGap)).floor();

/// Builds one core for a difficulty from 1 to [topLevel].
class _CoreBuilder {
  _CoreBuilder(this.difficulty, this.rng);

  final int difficulty;
  final Random rng;

  bool from(int level) => difficulty >= level;

  SpokeLevel build({bool? clockwise}) {
    final armor = _armor();
    final pinned = _pinned(armor);
    final quiver = _quiver(armor, pinned);
    return SpokeLevel(
      spin: _spin(clockwise ?? rng.nextBool()),
      quiver: quiver,
      pinned: pinned,
      sparks: _sparks(armor, pinned, quiver),
      armor: armor,
      moons: _moons(),
    );
  }

  double get _progress => (difficulty - 1) / (topLevel - 1);

  SpinPlan _spin(bool clockwise) {
    final speed =
        (slowSpin + (fastSpin - slowSpin) * _progress) * (clockwise ? 1 : -1);
    final period = 3.2 + rng.nextDouble() * 1.6;
    final phase = rng.nextDouble() * fullTurn;
    return switch (_spinKind()) {
      _SpinKind.steady => SpinPlan(speed: speed),
      _SpinKind.pulse => SpinPlan(
        speed: speed,
        swing: 0.45,
        period: period,
        phase: phase,
      ),
      _SpinKind.surge => SpinPlan(
        speed: speed,
        swing: 1,
        period: period,
        phase: phase,
      ),
      _SpinKind.sway => SpinPlan(
        speed: speed,
        base: 0.35,
        swing: 1,
        period: period,
        phase: phase,
      ),
    };
  }

  /// The newest spin kind on its first levels, then a mix.
  _SpinKind _spinKind() {
    if (!from(swayFromLevel)) return _SpinKind.steady;
    if (!from(surgeFromLevel)) return _SpinKind.sway;
    if (!from(armorFromLevel)) return _SpinKind.surge;
    return _SpinKind.values[rng.nextInt(_SpinKind.values.length)];
  }

  List<RimArc> _armor() {
    if (!from(armorFromLevel)) return const [];
    final count = from(twinMoonsFromLevel) && rng.nextBool() ? 2 : 1;
    final start = rng.nextDouble() * fullTurn;
    return [
      for (var i = 0; i < count; i++)
        RimArc(
          wrapAngle(start + i * fullTurn / count),
          0.45 + rng.nextDouble() * 0.35,
        ),
    ];
  }

  List<double> _pinned(List<RimArc> armor) {
    if (!from(pinnedFromLevel)) return const [];
    final want = min(8, 1 + (difficulty - pinnedFromLevel) ~/ 3);
    final pinned = <double>[];
    for (var i = 0; i < want; i++) {
      final angle = _freeAngle(armor, pinned, 2.5 * minGap, minGap);
      if (angle != null) pinned.add(angle);
    }
    return pinned;
  }

  int _quiver(List<RimArc> armor, List<double> pinned) {
    final want = min(maxQuiver, 4 + difficulty ~/ 3);
    final room = rimCapacity(armorWidthOf(armor)) - pinned.length;
    return max(minQuiver, min(want, room));
  }

  List<double> _sparks(List<RimArc> armor, List<double> pinned, int quiver) {
    if (!from(sparksFromLevel)) return const [];
    var want = 1;
    if (from(armorFromLevel + 2) && rng.nextBool()) want++;
    if (from(twinMoonsFromLevel + 1)) want++;
    final sparks = <double>[];
    for (var i = 0; i < min(want, quiver); i++) {
      final angle = _freeAngle(
        armor,
        pinned,
        2 * minGap,
        2 * minGap,
        sparks,
        3 * minGap,
      );
      if (angle != null) sparks.add(angle);
    }
    return sparks;
  }

  List<Moon> _moons() {
    if (!from(moonFromLevel)) return const [];
    final twin = from(twinMoonsFromLevel) && rng.nextDouble() < 0.5;
    final speed = 1.1 + rng.nextDouble() * (0.6 + 0.6 * _progress);
    final sign = rng.nextBool() ? 1 : -1;
    final phase = rng.nextDouble() * fullTurn;
    return [
      Moon(phase: phase, speed: speed * sign),
      if (twin) Moon(phase: phase + pi, speed: -speed * sign * 0.8),
    ];
  }

  /// A random rim angle at least [fromSpokes] from every spoke in
  /// [spokes], [fromArmor] clear of the armor and [fromOthers] from every
  /// angle in [others]. Null when none turns up.
  double? _freeAngle(
    List<RimArc> armor,
    List<double> spokes,
    double fromSpokes,
    double fromArmor, [
    List<double> others = const [],
    double fromOthers = 0,
  ]) {
    for (var i = 0; i < _placeTries; i++) {
      final a = rng.nextDouble() * fullTurn;
      if (armor.any((arc) => arc.near(a, fromArmor))) continue;
      if (spokes.any((s) => angleBetween(s, a) < fromSpokes)) continue;
      if (others.any((s) => angleBetween(s, a) < fromOthers)) continue;
      return a;
    }
    return null;
  }
}

/// Total angle of [armor].
double armorWidthOf(List<RimArc> armor) =>
    armor.fold(0.0, (sum, arc) => sum + arc.width);

enum _SpinKind { steady, pulse, surge, sway }
