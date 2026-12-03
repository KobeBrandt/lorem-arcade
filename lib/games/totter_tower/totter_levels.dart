import 'dart:math';

import 'totter_physics.dart';

/// The block shapes, in the order they join the levels.
enum PieceKind {
  box,
  plank,
  wedge,
  ell,
  stone;

  /// The convex parts in the piece's own frame, counter-clockwise.
  List<List<V>> get polygons => switch (this) {
    box => [_rect(0, 0, 1, 1)],
    plank => [_rect(0, 0, 2.6, 0.45)],
    wedge => [
      [const V(0, 0), const V(1.3, 0), const V(0, 1.3)],
    ],
    ell => [_rect(0, 0, 0.6, 1.8), _rect(0.6, 0, 1.2, 0.6)],
    stone => [
      [
        for (var i = 0; i < 10; i++)
          V(0.55 * cos(i * pi / 5 + pi / 10), 0.55 * sin(i * pi / 5 + pi / 10)),
      ],
    ],
  };

  /// Quarter turns that give a different look (a box looks the same at
  /// every turn).
  int get distinctTurns => switch (this) {
    box || stone => 1,
    plank => 2,
    wedge || ell => 4,
  };

  double get friction => switch (this) {
    stone => 0.5,
    wedge => 1.1,
    _ => 0.8,
  };

  /// About how much height the piece adds lying flat, for the par.
  double get nominalHeight => switch (this) {
    box => 1,
    plank => 0.45,
    wedge => 0.65,
    ell => 1.2,
    stone => 1.0,
  };

  String get label => switch (this) {
    box => 'Box',
    plank => 'Plank',
    wedge => 'Wedge',
    ell => 'Ell',
    stone => 'Stone',
  };
}

List<V> _rect(double x0, double y0, double x1, double y1) => [
  V(x0, y0),
  V(x1, y0),
  V(x1, y1),
  V(x0, y1),
];

/// What the tower stands on.
enum BaseKind {
  /// A flat slab of [TotterLevel.baseWidth].
  slab,

  /// A narrow flat pillar.
  pillar,

  /// A rock whose top slopes up to the right by [TotterLevel.slope].
  slope,

  /// A plank on a hinge with stops at both ends.
  seesaw,
}

/// One level of Totter Tower.
class TotterLevel {
  const TotterLevel({
    required this.level,
    required this.base,
    required this.baseWidth,
    required this.goal,
    required this.pieces,
    required this.par,
    this.slope = 0,
    this.wind = 0,
    this.windEvery = 6,
    this.seed = 0,
  });

  final int level;
  final BaseKind base;
  final double baseWidth;

  /// Rise of the slope rock from its left to its right edge.
  final double slope;

  /// Height of the goal line above the base.
  final double goal;

  /// The whole queue; its length is the block budget.
  final List<PieceKind> pieces;

  /// Blocks a good tower needs; using more costs a star.
  final int par;

  /// Strongest sideways pull of a gust, in blocks per second squared.
  /// 0 means no wind.
  final double wind;

  /// Seconds from one gust to the next.
  final double windEvery;

  /// Picks the gust directions.
  final int seed;
}

/// Seconds a gust blows.
const double gustTime = 2.2;

/// Seconds the arrows warn before a gust.
const double gustWarning = 1.5;

/// The wind's pull at [time] seconds: negative blows left.
double windAt(double time, double strength, double every, int seed) {
  if (strength <= 0) return 0;
  final k = (time / every).floor();
  if (k < 1) return 0;
  final t = time - k * every;
  if (t > gustTime) return 0;
  final ramp = min(1.0, min(t, gustTime - t) / 0.5);
  return strength * ramp * gustDirection(k, seed);
}

/// +1 (to the right) or -1 for gust number [k].
int gustDirection(int k, int seed) =>
    Random(seed * 131 + k * 7 + 1).nextBool() ? 1 : -1;

/// Seconds until the next gust starts, and its direction, or null when
/// there is no wind.
(double, int)? nextGust(double time, double strength, double every, int seed) {
  if (strength <= 0) return null;
  final k = max(1, (time / every).floor() + 1);
  return (k * every - time, gustDirection(k, seed));
}

/// The kinds each level may use: one new kind every level at first.
List<PieceKind> _kindsFor(int level) => switch (level) {
  1 => [PieceKind.box],
  2 => [PieceKind.box, PieceKind.plank],
  3 => [PieceKind.box, PieceKind.plank, PieceKind.wedge],
  < 10 => [PieceKind.box, PieceKind.plank, PieceKind.wedge, PieceKind.ell],
  _ => _mix,
};

/// Later levels: stones are rare, boxes common.
const List<PieceKind> _mix = [
  PieceKind.box,
  PieceKind.box,
  PieceKind.box,
  PieceKind.plank,
  PieceKind.plank,
  PieceKind.wedge,
  PieceKind.wedge,
  PieceKind.ell,
  PieceKind.ell,
  PieceKind.stone,
];

/// The kind introduced at [level], or null.
PieceKind? _newKind(int level) => switch (level) {
  2 => PieceKind.plank,
  3 => PieceKind.wedge,
  4 => PieceKind.ell,
  10 => PieceKind.stone,
  _ => null,
};

/// Builds level [level] (1-based). The same level always gives the same
/// base, goal, queue and wind.
///
/// Levels 1-10 bring one new thing each: dropping boxes, planks (turning
/// matters), wedges, ells, a narrower slab, a narrow pillar, wind, a
/// sloped rock, a seesaw and round stones. Later levels mix them, with
/// higher goals, smaller bases and stronger gusts.
TotterLevel buildTotterLevel(int level) {
  final l = max(1, level);
  final rng = Random(l * 4241 + 17);
  var base = BaseKind.slab;
  var width = 5.0;
  var slope = 0.0;
  var wind = 0.0;
  var goal = 2.5 + 0.5 * min(l - 1, 4);
  switch (l) {
    case 1 || 2 || 3 || 4:
      width = 5 - (l - 1) * 0.3;
    case 5:
      width = 3;
    case 6:
      base = BaseKind.pillar;
      width = 1.8;
      goal = 4;
    case 7:
      width = 3.5;
      wind = 1.2;
    case 8:
      base = BaseKind.slope;
      width = 3.6;
      slope = 0.5;
    case 9:
      base = BaseKind.seesaw;
      width = 4.4;
    case 10:
      width = 3.2;
    default:
      final hard = min(1.0, (l - 11) / 19);
      base = BaseKind.values[rng.nextInt(BaseKind.values.length)];
      goal = 4.5 + 1.8 * hard;
      width = switch (base) {
        BaseKind.slab => 3.4 - 0.6 * hard,
        BaseKind.pillar => 1.9 - 0.3 * hard,
        BaseKind.slope => 3.6 - 0.5 * hard,
        BaseKind.seesaw => 4.4,
      };
      slope = base == BaseKind.slope ? 0.4 + 0.3 * hard : 0;
      final gusty = rng.nextDouble() < 0.35 + 0.4 * hard;
      // A narrow pillar in the wind is too much; it gets calm air.
      wind = gusty && base != BaseKind.pillar ? 1.0 + 0.5 * hard : 0;
  }
  final kinds = _kindsFor(l);
  final pieces = <PieceKind>[];
  final fresh = _newKind(l);
  var sum = 0.0;
  var par = 0;
  while (sum < goal + 0.3) {
    final kind = pieces.length == 1 && fresh != null
        ? fresh
        : kinds[rng.nextInt(kinds.length)];
    pieces.add(kind);
    sum += kind.nominalHeight;
    par++;
  }
  par += l < 6 ? 1 : 2;
  final extra = 5;
  for (var i = 0; i < extra; i++) {
    pieces.add(kinds[rng.nextInt(kinds.length)]);
  }
  return TotterLevel(
    level: l,
    base: base,
    baseWidth: width,
    slope: slope,
    goal: goal,
    pieces: pieces,
    par: min(par, pieces.length),
    wind: wind,
    windEvery: 6.5 - 1.5 * min(1.0, max(0, l - 7) / 20),
    seed: l * 977 + 3,
  );
}

/// Piece [index] of an endless run with [seed].
PieceKind endlessPiece(int index, int seed) {
  final rng = Random(seed * 7919 + index * 31 + 5);
  final kinds = index < 6
      ? const [PieceKind.box, PieceKind.box, PieceKind.plank]
      : _mix;
  return kinds[rng.nextInt(kinds.length)];
}

/// Gust strength of an endless run whose tower is [height] blocks high.
double endlessWind(double height) =>
    height < 6 ? 0 : min(2.6, 0.8 + (height - 6) * 0.12);

/// Stars of a won level: 3, minus one per lost life and one for going
/// over par.
int totterStars({
  required int livesLost,
  required int used,
  required int par,
}) => (3 - livesLost - (used > par ? 1 : 0)).clamp(1, 3);
