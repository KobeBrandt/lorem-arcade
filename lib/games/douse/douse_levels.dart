import 'dart:math';

import 'douse_model.dart';

/// Track units between two rows.
const double rowGap = 48;

/// Distance of the first row from the start.
const double firstRowAt = 70;

/// First level with enemy groups between the gates.
const int enemiesFromLevel = 2;

/// First level with rows where both gates hurt: pick the smaller loss.
const int badPairFromLevel = 4;

/// Fewest soldiers the best plan keeps: one to lose and one to win with.
const int smallestSquad = 2;

/// First level with x3 gates.
const int tripleFromLevel = 5;

/// First level with rows of three gates.
const int threeLanesFromLevel = 6;

/// First level with /3 gates.
const int thirdFromLevel = 7;

/// Builds [level] (1-based). The same level always gives the same track.
///
/// Higher levels have more gate rows, a bigger start squad, a faster run,
/// enemy groups after every third gate row (level 2+), rows where both
/// gates hurt, x3 and /3 gates and rows of three gates, see the
/// `...FromLevel` constants.
///
/// Enemy groups and the fort come from the best plan: the builder follows
/// the best gate in every row, and every fight takes a share of that
/// squad. The fort takes 45% at level 1, growing to 80%, so a level can
/// always be won, and wrong gates soon make it out of reach.
RushTrack buildDouseLevel(int level) {
  final l = max(1, level);
  final builder = _TrackBuilder(
    Random(l * 7919),
    l,
    5 + min(10, l),
    firstRowAt,
  );
  final gateRows = min(12, 4 + l ~/ 2);
  for (var r = 1; r <= gateRows; r++) {
    builder.gateRow();
    if (l >= enemiesFromLevel && r % 3 == 0 && r < gateRows) {
      builder.fight(0.25 + 0.02 * min(l, 10));
    }
  }
  builder.fight(min(0.8, 0.45 + 0.04 * (l - 1)), fort: true);
  return RushTrack(
    squad: builder.start,
    rows: builder.rows,
    speed: 22 + min(12, l).toDouble(),
  );
}

/// The rows of wave [wave] (1-based) of an endless run: a few gate rows
/// and an enemy group at the end, from distance [startAt] on. [squad] is
/// the squad when the wave starts; the group takes a share of the best
/// squad, so a wave can always be beaten. The share and the number of
/// rows grow with the wave. [seed] picks the gates.
List<RushRow> buildDouseWave(int wave, int squad, int seed, double startAt) {
  final w = max(1, wave);
  final builder = _TrackBuilder(
    Random(seed * 31 + w),
    min(12, 2 + w),
    squad,
    startAt,
  );
  final gateRows = min(5, 3 + w ~/ 4);
  for (var r = 0; r < gateRows; r++) {
    builder.gateRow();
  }
  builder.fight(min(0.75, 0.35 + 0.04 * w));
  return builder.rows;
}

/// Track units per second of wave [wave] of an endless run.
double douseWaveSpeed(int wave) => min(40, 24 + wave).toDouble();

/// Adds rows one by one and follows the best squad.
class _TrackBuilder {
  _TrackBuilder(this.rng, this.level, this.start, this.at) : squad = start;

  final Random rng;
  final int level;
  final int start;

  /// Squad after the best choice in every row so far.
  int squad;

  /// Distance of the next row.
  double at;

  final List<RushRow> rows = [];

  void _add(RushRow row) {
    rows.add(row);
    squad = row.best(squad);
    at += rowGap;
  }

  void gateRow() {
    final pair = _pair();
    if (level >= threeLanesFromLevel && rng.nextDouble() < 0.4) {
      pair.add(rng.nextBool() ? _goodGate() : _badGate());
    }
    pair.shuffle(rng);
    _add(RushRow.gates(at, pair));
  }

  /// Two gates: one good and one bad, two good ones (a plus against a
  /// times, where the best depends on the squad) or two bad ones.
  List<RushGate> _pair() {
    final roll = rng.nextDouble();
    final badPair = level >= badPairFromLevel ? 0.2 : 0.0;
    if (roll < badPair) {
      final pair = [_subtract(), _divide()];
      // A tiny squad would not survive two bad gates and a fight.
      if (RushRow.gates(at, pair).best(squad) >= smallestSquad) return pair;
      return [_goodGate(), _badGate()];
    }
    if (roll < badPair + 0.35) return [_plus(near: true), _times()];
    return [_goodGate(), _badGate()];
  }

  RushGate _goodGate() => rng.nextBool() ? _plus() : _times();

  RushGate _badGate() => rng.nextBool() ? _subtract() : _divide();

  /// A plus gate. With [near] its value is close to the squad, so it is
  /// about as good as x2.
  RushGate _plus({bool near = false}) {
    final share = near
        ? 0.6 + rng.nextDouble() * 0.8
        : 0.2 + rng.nextDouble() * 0.6;
    final value = (2 + rng.nextInt(4) + squad * share).round();
    return RushGate(GateOp.add, value.clamp(2, 150));
  }

  RushGate _times() {
    // Big squads get plus gates, so the numbers stay readable.
    if (squad > 250) return _plus();
    final triple = level >= tripleFromLevel && rng.nextDouble() < 0.3;
    return RushGate(GateOp.multiply, triple ? 3 : 2);
  }

  RushGate _subtract() {
    final share = 0.2 + rng.nextDouble() * 0.4;
    return RushGate(GateOp.subtract, max(1, (squad * share).round()));
  }

  RushGate _divide() {
    final third = level >= thirdFromLevel && rng.nextDouble() < 0.3;
    return RushGate(GateOp.divide, third ? 3 : 2);
  }

  /// An enemy group (or the fort, with [fort]) that takes [share] of the
  /// best squad, at least 1 and always fewer than the squad.
  void fight(double share, {bool fort = false}) {
    final foes = max(1, min(squad - 1, (squad * share).round()));
    _add(fort ? RushRow.fort(at, foes) : RushRow.enemies(at, foes));
  }
}
