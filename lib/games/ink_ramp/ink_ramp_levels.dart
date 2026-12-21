import 'dart:math';
import 'dart:ui';

import '../../arcade/level_cache.dart';
import 'ink_ramp_model.dart';

/// What goes into a level.
class _Plan {
  _Plan({
    required this.ramps,
    this.twin = false,
    this.need = 3,
    this.spare = 1,
    this.noDraw = 0,
    this.solids = 0,
    this.spikes = 0,
    this.pads = 0,
    this.fans = 0,
    this.gates = 0,
    this.pickups = 0,
    this.factor = 1.8,
    this.hint = '',
  });

  /// Ramps in the winning path of each spout.
  final int ramps;

  /// Two spouts with their own color and cup.
  final bool twin;

  /// Balls each cup needs, and extra balls each spout drops.
  final int need;
  final int spare;
  final int noDraw;
  final int solids;
  final int spikes;
  final int pads;
  final int fans;
  final int gates;
  final int pickups;

  /// Ink budget against the ink of the winning lines.
  final double factor;
  final String hint;
}

/// The first levels bring in one rule each; later ones mix them.
_Plan _planFor(int level, Random rng) {
  switch (level) {
    case 1:
      return _Plan(
        ramps: 1,
        need: 1,
        spare: 2,
        factor: 2.4,
        hint: 'Draw a ramp to the cup, then tap Go',
      );
    case 2:
      return _Plan(
        ramps: 2,
        need: 3,
        spare: 1,
        factor: 2.2,
        hint: 'Less ink gives more stars',
      );
    case 3:
      return _Plan(
        ramps: 1 + rng.nextInt(2),
        noDraw: 2,
        factor: 2.1,
        hint: 'Ink will not go in striped zones',
      );
    case 4:
      return _Plan(
        ramps: 2,
        solids: 2,
        factor: 2.0,
        hint: 'Lines cannot cross solid blocks',
      );
    case 5:
      return _Plan(ramps: 2, spikes: 3, factor: 2.0, hint: 'Spikes pop balls');
    case 6:
      return _Plan(
        ramps: 1 + rng.nextInt(2),
        pads: 2,
        factor: 2.0,
        hint: 'Pads bounce balls hard',
      );
    case 7:
      return _Plan(
        ramps: 2,
        fans: 1,
        factor: 2.0,
        hint: 'Fans blow balls sideways',
      );
    case 8:
      return _Plan(
        ramps: 2,
        gates: 1,
        spare: 2,
        factor: 2.0,
        hint: 'Gates slide back and forth',
      );
    case 9:
      return _Plan(
        ramps: 1,
        twin: true,
        need: 2,
        factor: 2.0,
        hint: 'Each color to its own cup',
      );
    case 10:
      return _Plan(
        ramps: 2,
        pickups: 2,
        factor: 1.9,
        hint: 'Roll through every star for full marks',
      );
  }
  final d = level - 10;
  final twin = rng.nextDouble() < 0.25;
  final maxRamps = twin ? 1 : min(4, 2 + d ~/ 6);
  int some(double chance, int most) =>
      rng.nextDouble() < chance ? 1 + rng.nextInt(most) : 0;
  final grow = min(1.0, d / 30);
  return _Plan(
    ramps: 1 + rng.nextInt(maxRamps),
    twin: twin,
    need: twin ? 2 + min(1, d ~/ 12) : min(5, 3 + d ~/ 8),
    spare: d < 10 ? 1 + rng.nextInt(2) : rng.nextInt(2),
    noDraw: some(0.5 + grow * 0.3, 1 + d ~/ 10),
    solids: some(0.5 + grow * 0.3, 1 + d ~/ 10),
    spikes: some(0.4 + grow * 0.3, 2 + d ~/ 10),
    pads: some(0.3, 2),
    fans: some(0.25 + grow * 0.2, 1),
    gates: some(0.2 + grow * 0.2, 1),
    pickups: some(0.5, 3),
    factor: max(1.3, 1.8 - d * 0.02),
  );
}

/// Winning lines and the cup for one spout.
class _Chain {
  _Chain(this.strokes, this.cup);

  final List<List<Offset>> strokes;
  final Cup cup;
}

double _between(Random rng, double low, double high) =>
    low + rng.nextDouble() * (high - low);

/// Builds a zigzag of ramps from [spout] down to a new cup, inside
/// [xMin]..[xMax]. Each ramp after the first has a lip at its high end
/// that stops the ball flying off the ramp above, and a backboard over
/// the cup stops it flying past the cup. Null when it does not fit.
_Chain? _chain(
  Random rng,
  Offset spout,
  int ramps,
  double xMin,
  double xMax,
  int color,
  int need,
) {
  const yLimit = worldHeight - 6;
  final strokes = <List<Offset>>[];
  final leftRoom = spout.dx - xMin;
  final rightRoom = xMax - spout.dx;
  var dir = leftRoom > 34 && rightRoom > 34
      ? (rng.nextBool() ? 1.0 : -1.0)
      : (rightRoom > leftRoom ? 1.0 : -1.0);
  var endX = 0.0;
  var endY = 0.0;
  for (var i = 0; i < ramps; i++) {
    final slope = _between(rng, 0.22, 0.4);
    double hx;
    double hy;
    double minLen;
    double lipTop = 0;
    if (i == 0) {
      hx = spout.dx - dir * 5;
      hy = spout.dy + 11;
      minLen = 16;
    } else {
      final over = _between(rng, 11, 15);
      final gap = _between(rng, 9, 12);
      hx = endX + dir * over;
      hy = endY + gap - slope * over;
      lipTop = endY - 5;
      dir = -dir;
      minLen = over + 12;
    }
    if (hx < xMin + 2 || hx > xMax - 2) return null;
    final room = dir > 0 ? xMax - 4 - hx : hx - (xMin + 4);
    final left = ramps - i;
    final drop = (yLimit - 30 - hy) / left - 12;
    final maxLen = min(min(room, 58.0), drop / slope);
    if (maxLen < minLen) return null;
    final len = _between(rng, minLen, maxLen);
    endX = hx + dir * len;
    endY = hy + slope * len;
    strokes.add([
      if (i > 0) Offset(hx, lipTop),
      Offset(hx, hy),
      Offset(endX, endY),
    ]);
  }
  final overCup = _between(rng, 11, 15);
  final farX = endX + dir * overCup;
  final nearX = endX - dir * 4;
  if (min(farX, nearX) < xMin + 3 || max(farX, nearX) > xMax - 3) {
    return null;
  }
  final top = endY + _between(rng, 9, 16);
  if (top + 10 > yLimit) return null;
  final cup = Cup(
    Rect.fromLTRB(min(farX, nearX), top, max(farX, nearX), top + 10),
    color,
    need,
  );
  final boardX = farX + dir * (wallRadius + inkRadius);
  strokes.add([Offset(boardX, endY - 6), Offset(boardX, top - 3)]);
  return _Chain(strokes, cup);
}

/// The spot where a new obstacle goes: mostly on the straight way from a
/// spout to its cup, where a first try would draw.
Offset _spot(Random rng, InkLevel level) {
  if (rng.nextDouble() < 0.7) {
    final i = rng.nextInt(level.spouts.length);
    final from = level.spouts[i].at;
    final to = level.cups[min(i, level.cups.length - 1)].inner.center;
    final t = _between(rng, 0.2, 0.85);
    return Offset.lerp(from, to, t)! +
        Offset(_between(rng, -12, 12), _between(rng, -8, 8));
  }
  return Offset(_between(rng, 10, 90), _between(rng, 28, 140));
}

/// True when [area] keeps clear of the lines, cups, spouts and [taken].
bool _clear(InkLevel level, Rect area, List<Rect> taken) {
  if (area.left < 2 || area.right > worldWidth - 2) return false;
  if (area.top < 18 || area.bottom > worldHeight - 3) return false;
  final wide = area.inflate(inkRadius + 1);
  for (final stroke in level.solution) {
    for (var i = 1; i < stroke.length; i++) {
      if (segmentHitsRect(stroke[i - 1], stroke[i], wide)) return false;
    }
  }
  for (final c in level.cups) {
    if (c.area.inflate(3).overlaps(area)) return false;
  }
  for (final s in level.spouts) {
    if (s.area.inflate(3).overlaps(area)) return false;
  }
  for (final t in taken) {
    if (t.inflate(2).overlaps(area)) return false;
  }
  return true;
}

/// True when no ball of the winning run passed through [area].
bool _offPath(Rect area, List<Offset> path) {
  final wide = area.inflate(ballRadius + 2.5);
  for (final p in path) {
    if (wide.contains(p)) return false;
  }
  return true;
}

Rect? _placeRect(
  Random rng,
  InkLevel level,
  List<Rect> taken,
  List<Offset>? path,
  Size min,
  Size max,
) {
  for (var k = 0; k < 60; k++) {
    final c = _spot(rng, level);
    final r = Rect.fromCenter(
      center: c,
      width: _between(rng, min.width, max.width),
      height: _between(rng, min.height, max.height),
    );
    if (!_clear(level, r, taken)) continue;
    if (path != null && !_offPath(r, path)) continue;
    return r;
  }
  return null;
}

Strip? _placeStrip(
  Random rng,
  InkLevel level,
  List<Rect> taken,
  List<Offset> path,
  double tilt,
) {
  for (var k = 0; k < 60; k++) {
    final c = _spot(rng, level);
    final half = _between(rng, 5, 9);
    final angle = _between(rng, -tilt, tilt);
    final along = Offset(cos(angle), sin(angle)) * half;
    final strip = Strip(c - along, c + along);
    if (!_clear(level, strip.area, taken)) continue;
    if (!_offPath(strip.area, path)) continue;
    return strip;
  }
  return null;
}

/// Plays [level] with [strokes] to the end.
InkSim _run(InkLevel level, List<List<Offset>> strokes, [List<Offset>? path]) {
  final sim = InkSim(level, strokes);
  if (path != null) {
    var n = 0;
    sim.onStep = (ball) {
      if (n++ % 6 == 0) path.add(ball.pos);
    };
  }
  sim.runToEnd();
  return sim;
}

InkLevel? _tryBuild(int number, Random rng, _Plan plan) {
  final chains = <_Chain>[];
  final spouts = <Spout>[];
  if (plan.twin) {
    final colors = rng.nextBool() ? [0, 2] : [2, 0];
    for (var side = 0; side < 2; side++) {
      final xMin = side == 0 ? 3.0 : 51.0;
      final xMax = side == 0 ? 49.0 : 97.0;
      final at = Offset(_between(rng, xMin + 10, xMax - 10), 8);
      final chain = _chain(
        rng,
        at,
        plan.ramps,
        xMin,
        xMax,
        colors[side],
        plan.need,
      );
      if (chain == null) return null;
      chains.add(chain);
      spouts.add(Spout(at, List.filled(plan.need + plan.spare, colors[side])));
    }
  } else {
    final at = Offset(_between(rng, 14, 86), 8);
    final chain = _chain(rng, at, plan.ramps, 3, 97, anyColor, plan.need);
    if (chain == null) return null;
    chains.add(chain);
    spouts.add(Spout(at, List.filled(plan.need + plan.spare, 0)));
  }
  final solution = [for (final c in chains) ...c.strokes];
  var level = InkLevel(
    level: number,
    spouts: spouts,
    cups: [for (final c in chains) c.cup],
    solution: solution,
  );

  // Fans and gates change the run, so they go in first.
  final taken = <Rect>[];
  final fans = <Fan>[];
  for (var i = 0; i < plan.fans; i++) {
    final area = _placeRect(
      rng,
      level,
      taken,
      null,
      const Size(24, 16),
      const Size(40, 28),
    );
    if (area == null) return null;
    taken.add(area);
    final push = _between(rng, 45, 80) * (rng.nextBool() ? 1 : -1);
    fans.add(Fan(area, push));
  }
  final gates = <Gate>[];
  for (var i = 0; i < plan.gates; i++) {
    final swing = _between(rng, 8, 14);
    Gate? made;
    for (var k = 0; k < 60 && made == null; k++) {
      final c = _spot(rng, level);
      final rest = Rect.fromCenter(
        center: c,
        width: _between(rng, 12, 18),
        height: 3,
      );
      final gate = Gate(
        rest,
        swing,
        _between(rng, 1.6, 2.6),
        _between(rng, 0, 2 * pi),
      );
      if (_clear(level, gate.sweep, taken)) made = gate;
    }
    if (made == null) return null;
    taken.add(made.sweep);
    gates.add(made);
  }
  level = InkLevel(
    level: number,
    spouts: level.spouts,
    cups: level.cups,
    fans: fans,
    gates: gates,
    solution: solution,
  );

  final path = <Offset>[];
  if (!_run(level, solution, path).won) return null;

  final noDraw = <Rect>[];
  for (var i = 0; i < plan.noDraw; i++) {
    final r = _placeRect(
      rng,
      level,
      taken,
      null,
      const Size(14, 10),
      const Size(30, 22),
    );
    if (r == null) return null;
    taken.add(r);
    noDraw.add(r);
  }
  final solids = <Rect>[];
  for (var i = 0; i < plan.solids; i++) {
    final r = _placeRect(
      rng,
      level,
      taken,
      path,
      const Size(8, 6),
      const Size(22, 14),
    );
    if (r == null) return null;
    taken.add(r);
    solids.add(r);
  }
  final spikes = <Strip>[];
  for (var i = 0; i < plan.spikes; i++) {
    final s = _placeStrip(rng, level, taken, path, 0.15);
    if (s == null) return null;
    taken.add(s.area);
    spikes.add(s);
  }
  final pads = <Strip>[];
  for (var i = 0; i < plan.pads; i++) {
    final s = _placeStrip(rng, level, taken, path, 0.6);
    if (s == null) return null;
    taken.add(s.area);
    pads.add(s);
  }
  level = level.copyWith(
    noDraw: noDraw,
    solids: solids,
    spikes: spikes,
    pads: pads,
  );

  // The winning lines must be drawable on the finished board.
  for (final stroke in solution) {
    for (var i = 1; i < stroke.length; i++) {
      if (!level.canDrawSegment(stroke[i - 1], stroke[i])) return null;
    }
  }

  final trails = <int, List<Offset>>{};
  final sim = InkSim(level, solution);
  sim.onStep = (ball) => (trails[ball.id] ??= []).add(ball.pos);
  sim.runToEnd();
  if (!sim.won || sim.landedIds.isEmpty) return null;

  if (plan.pickups > 0) {
    final trail = trails[sim.landedIds.first]!;
    final pickups = <Offset>[];
    for (var i = 0; i < plan.pickups; i++) {
      final t = 0.15 + 0.65 * (i + 0.5) / plan.pickups;
      final p = trail[(trail.length * t).floor()];
      if (pickups.any((q) => (q - p).distance < 10)) continue;
      pickups.add(p);
    }
    level = level.copyWith(pickups: pickups);
    final check = _run(level, solution);
    if (!check.won || check.pickedUp.length != pickups.length) return null;
  }

  // Without lines the balls must miss.
  if (_run(level, const []).won) return null;

  final ink = inkOf(solution);
  return level.copyWith(
    budget: (ink * plan.factor).ceilToDouble(),
    par: (ink * 1.12).ceilToDouble(),
    hint: plan.hint,
  );
}

final Map<int, InkLevel> _cache = {};

/// Level [number] (1-based). The same number always gives the same board.
/// Every level comes with lines that win it, see [InkLevel.solution].
InkLevel buildInkLevel(int number) {
  final level = max(1, number);
  final cached = _cache[level];
  if (cached != null) return cached;
  for (var attempt = 0; attempt < 400; attempt++) {
    final rng = Random(level * 7919 + attempt * 104729 + 17);
    final plan = _planFor(level, rng);
    final made = _tryBuild(level, rng, plan);
    if (made != null) {
      if (_cache.length > 8) _cache.clear();
      return _cache[level] = made;
    }
  }
  // Very unlikely: fall back to a plain board.
  for (var attempt = 0; ; attempt++) {
    final rng = Random(level * 31 + attempt);
    final made = _tryBuild(level, rng, _Plan(ramps: 2, factor: 1.8));
    if (made != null) return _cache[level] = made;
  }
}

/// Built levels, shared by restarts and built ahead in the background.
final LevelCache<int, InkLevel> inkLevels = LevelCache(buildInkLevel);
