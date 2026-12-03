import 'dart:math';
import 'dart:ui';

/// Board size in world units. y grows downward.
const double worldWidth = 100;
const double worldHeight = 160;

/// Radius of a ball.
const double ballRadius = 2.2;

/// Half the thickness of a drawn ink line.
const double inkRadius = 1.0;

/// Half the thickness of cup walls, spikes and pads.
const double wallRadius = 1.0;

/// Downward pull in units per second squared.
const double gravity = 140;

/// Fixed physics step in seconds. Every run is played in these steps, so
/// the same lines always give the same run.
const double simStep = 1 / 240;

/// Seconds between two balls of one spout.
const double spoutInterval = 0.5;

/// Seconds a ball may sit almost still before it is popped as stuck.
const double stuckTime = 1.2;

/// Speed under which a ball counts as still.
const double stuckSpeed = 3;

/// Seconds a ball may live at most.
const double maxBallAge = 25;

/// Speed a bouncy pad gives at least, away from its face.
const double padKick = 100;

/// A ball counts a star when it passes this close to its middle.
const double pickupReach = ballRadius + 2.6;

/// Color of a ball or cup that takes any ball.
const int anyColor = -1;

/// Where balls come from. Each ball in [colors] drops in turn.
class Spout {
  const Spout(this.at, this.colors);

  final Offset at;

  /// Color id of each ball, in drop order.
  final List<int> colors;

  int get count => colors.length;

  /// Area no ink may cover.
  Rect get area => Rect.fromCenter(center: at, width: 12, height: 10);
}

/// A cup that wants [need] balls of [color] ([anyColor] takes all).
class Cup {
  const Cup(this.inner, this.color, this.need);

  /// The inside of the cup; its walls stand just outside it.
  final Rect inner;
  final int color;
  final int need;

  /// The cup with its walls; no ink may cover it.
  Rect get area => inner.inflate(wallRadius * 2 + 0.5);

  /// The two side walls and the bottom.
  List<(Offset, Offset)> get walls {
    const w = wallRadius;
    final l = inner.left - w;
    final r = inner.right + w;
    final b = inner.bottom + w;
    return [
      (Offset(l, inner.top), Offset(l, b)),
      (Offset(l, b), Offset(r, b)),
      (Offset(r, b), Offset(r, inner.top)),
    ];
  }
}

/// A straight piece of the board: spikes pop balls, pads bounce them.
class Strip {
  const Strip(this.a, this.b);

  final Offset a;
  final Offset b;

  Rect get area => Rect.fromPoints(a, b).inflate(wallRadius + 1.5);
}

/// A fan that pushes balls in [area] sideways by [push] units/s².
class Fan {
  const Fan(this.area, this.push);

  final Rect area;
  final double push;
}

/// A bar that slides left and right.
class Gate {
  const Gate(this.rest, this.swing, this.period, this.phase);

  /// The bar in the middle of its slide.
  final Rect rest;

  /// How far it slides to each side.
  final double swing;

  /// Seconds for one slide back and forth.
  final double period;
  final double phase;

  double offsetAt(double t) => swing * sin(2 * pi * t / period + phase);

  double speedAt(double t) =>
      swing * 2 * pi / period * cos(2 * pi * t / period + phase);

  Rect at(double t) => rest.shift(Offset(offsetAt(t), 0));

  /// Every spot the bar covers while it slides.
  Rect get sweep => Rect.fromLTRB(
    rest.left - swing,
    rest.top,
    rest.right + swing,
    rest.bottom,
  );
}

/// One level: the board, the known winning lines and the ink.
class InkLevel {
  InkLevel({
    required this.level,
    required this.spouts,
    required this.cups,
    this.solids = const [],
    this.noDraw = const [],
    this.spikes = const [],
    this.pads = const [],
    this.fans = const [],
    this.gates = const [],
    this.pickups = const [],
    this.solution = const [],
    this.budget = 0,
    this.par = 0,
    this.hint = '',
  });

  final int level;
  final List<Spout> spouts;
  final List<Cup> cups;
  final List<Rect> solids;

  /// Striped zones: balls pass, ink does not.
  final List<Rect> noDraw;
  final List<Strip> spikes;
  final List<Strip> pads;
  final List<Fan> fans;
  final List<Gate> gates;

  /// Stars to collect on the way.
  final List<Offset> pickups;

  /// Lines that win this level.
  final List<List<Offset>> solution;

  /// Ink in world units of line length.
  final double budget;

  /// Ink for three stars.
  final double par;

  /// A tip for the first levels of a new rule, or ''.
  final String hint;

  InkLevel copyWith({
    List<Rect>? solids,
    List<Rect>? noDraw,
    List<Strip>? spikes,
    List<Strip>? pads,
    List<Offset>? pickups,
    double? budget,
    double? par,
    String? hint,
  }) => InkLevel(
    level: level,
    spouts: spouts,
    cups: cups,
    solids: solids ?? this.solids,
    noDraw: noDraw ?? this.noDraw,
    spikes: spikes ?? this.spikes,
    pads: pads ?? this.pads,
    fans: fans,
    gates: gates,
    pickups: pickups ?? this.pickups,
    solution: solution,
    budget: budget ?? this.budget,
    par: par ?? this.par,
    hint: hint ?? this.hint,
  );

  /// Rectangles no ink may cross.
  List<Rect> get blocked => [
    ...noDraw,
    for (final s in solids) s.inflate(inkRadius + 0.5),
    for (final c in cups) c.area,
    for (final s in spouts) s.area,
    for (final g in gates) g.sweep.inflate(inkRadius + 0.5),
    for (final s in spikes) s.area,
    for (final p in pads) p.area,
  ];

  int get ballCount => spouts.fold(0, (sum, s) => sum + s.count);

  /// True when ink may go at [p].
  bool canDrawAt(Offset p) {
    if (p.dx < 1 || p.dx > worldWidth - 1) return false;
    if (p.dy < 1 || p.dy > worldHeight - 1) return false;
    for (final r in blocked) {
      if (r.contains(p)) return false;
    }
    return true;
  }

  /// True when an ink line may go from [a] to [b].
  bool canDrawSegment(Offset a, Offset b) {
    if (!canDrawAt(a) || !canDrawAt(b)) return false;
    for (final r in blocked) {
      if (segmentHitsRect(a, b, r)) return false;
    }
    return true;
  }
}

/// Length of a line through [points].
double strokeLength(List<Offset> points) {
  var sum = 0.0;
  for (var i = 1; i < points.length; i++) {
    sum += (points[i] - points[i - 1]).distance;
  }
  return sum;
}

double inkOf(List<List<Offset>> strokes) =>
    strokes.fold(0.0, (sum, s) => sum + strokeLength(s));

/// 3 stars at [par] ink or less, 2 up to halfway to [budget], else 1.
/// Every star in [missed] costs one more, down to 1.
int inkStars(double used, double par, double budget, {int missed = 0}) {
  final half = (par + budget) / 2;
  final stars = used <= par + 0.01 ? 3 : (used <= half ? 2 : 1);
  return max(1, stars - missed);
}

/// The point of segment [a]-[b] closest to [p].
Offset closestOnSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 < 1e-9) return a;
  var t = ((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2;
  t = t.clamp(0.0, 1.0);
  return Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
}

/// True when segment [a]-[b] touches rectangle [r].
bool segmentHitsRect(Offset a, Offset b, Rect r) {
  if (r.contains(a) || r.contains(b)) return true;
  var t0 = 0.0;
  var t1 = 1.0;
  final dx = b.dx - a.dx;
  final dy = b.dy - a.dy;
  bool clip(double p, double q) {
    if (p.abs() < 1e-12) return q >= 0;
    final t = q / p;
    if (p < 0) {
      if (t > t1) return false;
      if (t > t0) t0 = t;
    } else {
      if (t < t0) return false;
      if (t < t1) t1 = t;
    }
    return true;
  }

  return clip(-dx, a.dx - r.left) &&
      clip(dx, r.right - a.dx) &&
      clip(-dy, a.dy - r.top) &&
      clip(dy, r.bottom - a.dy);
}

/// Distance from [p] to the nearest point of segment [a]-[b].
double distanceToSegment(Offset p, Offset a, Offset b) =>
    (p - closestOnSegment(p, a, b)).distance;

class Ball {
  Ball(this.id, this.pos, this.vel, this.color);

  final int id;
  Offset pos;
  Offset vel;
  final int color;
  double age = 0;
  double still = 0;

  /// Recent spots, oldest first, for the faint trail.
  final List<Offset> trail = [];
}

enum SimEventKind { drop, bounce, landed, wrong, pop, pickup }

class SimEvent {
  const SimEvent(this.kind, this.at, [this.color = anyColor]);

  final SimEventKind kind;
  final Offset at;
  final int color;
}

class _Seg {
  _Seg(this.a, this.b, this.radius)
    : minX = min(a.dx, b.dx) - radius - ballRadius,
      maxX = max(a.dx, b.dx) + radius + ballRadius,
      minY = min(a.dy, b.dy) - radius - ballRadius,
      maxY = max(a.dy, b.dy) + radius + ballRadius;

  final Offset a;
  final Offset b;
  final double radius;
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;

  bool near(Offset p) =>
      p.dx >= minX && p.dx <= maxX && p.dy >= minY && p.dy <= maxY;
}

/// Plays one run of [level] with the ink [strokes]: balls drop from the
/// spouts, roll on the lines and land in cups, on spikes or off the board.
/// Pure Dart in fixed steps, see [simStep].
class InkSim {
  InkSim(this.level, List<List<Offset>> strokes)
    : emitted = List.filled(level.spouts.length, 0),
      caught = List.filled(level.cups.length, 0) {
    for (final stroke in strokes) {
      for (var i = 1; i < stroke.length; i++) {
        _ink.add(_Seg(stroke[i - 1], stroke[i], inkRadius));
      }
      if (stroke.length == 1) _ink.add(_Seg(stroke[0], stroke[0], inkRadius));
    }
    for (final cup in level.cups) {
      for (final (a, b) in cup.walls) {
        _walls.add(_Seg(a, b, wallRadius));
      }
    }
    for (final p in level.pads) {
      _pads.add(_Seg(p.a, p.b, wallRadius));
    }
    for (final s in level.spikes) {
      _spikes.add(_Seg(s.a, s.b, wallRadius));
    }
    var last = 0;
    for (final s in level.spouts) {
      last = max(last, s.count);
    }
    _endTime = last * spoutInterval + maxBallAge;
  }

  final InkLevel level;
  final List<_Seg> _ink = [];
  final List<_Seg> _walls = [];
  final List<_Seg> _pads = [];
  final List<_Seg> _spikes = [];
  late final double _endTime;

  final List<Ball> balls = [];

  /// Balls each spout dropped so far.
  final List<int> emitted;

  /// Right balls each cup caught.
  final List<int> caught;

  /// Indexes of the stars collected.
  final Set<int> pickedUp = {};

  /// Ids of the balls that landed in the right cup, in order.
  final List<int> landedIds = [];

  /// Things that happened since the game last drained them.
  final List<SimEvent> events = [];

  /// Balls lost to spikes, the edge, wrong cups or getting stuck.
  int lost = 0;

  double time = 0;
  double _acc = 0;
  int _steps = 0;
  int _nextId = 0;

  /// When set, every ball spot is passed here once per step.
  void Function(Ball ball)? onStep;

  bool get won {
    for (var i = 0; i < level.cups.length; i++) {
      if (caught[i] < level.cups[i].need) return false;
    }
    return true;
  }

  bool get allDropped {
    for (var i = 0; i < level.spouts.length; i++) {
      if (emitted[i] < level.spouts[i].count) return false;
    }
    return true;
  }

  /// True once the run can change no more.
  bool get done => won || (allDropped && balls.isEmpty) || time >= _endTime;

  int get totalCaught => caught.fold(0, (a, b) => a + b);

  int get totalNeed => level.cups.fold(0, (a, c) => a + c.need);

  /// Plays [dt] seconds in fixed steps.
  void advance(double dt) {
    _acc += dt;
    while (_acc >= simStep && !done) {
      _acc -= simStep;
      step();
    }
  }

  /// Plays until the run is [done] or [seconds] pass.
  void runToEnd({double seconds = 60}) {
    final steps = (seconds / simStep).round();
    for (var i = 0; i < steps && !done; i++) {
      step();
    }
  }

  void step() {
    const h = simStep;
    time += h;
    _steps++;
    _drop();
    for (final b in balls) {
      var ax = 0.0;
      for (final f in level.fans) {
        if (f.area.contains(b.pos)) ax += f.push;
      }
      b.vel = Offset(b.vel.dx + ax * h, b.vel.dy + gravity * h);
      b.pos += b.vel * h;
      b.age += h;
    }
    _ballsTogether();
    final gone = <Ball>[];
    for (final b in balls) {
      if (!_collide(b)) {
        gone.add(b);
        continue;
      }
      if (_settle(b)) gone.add(b);
    }
    balls.removeWhere(gone.contains);
    if (_steps % 4 == 0) {
      for (final b in balls) {
        b.trail.add(b.pos);
        if (b.trail.length > 14) b.trail.removeAt(0);
      }
    }
    final watch = onStep;
    if (watch != null) {
      for (final b in balls) {
        watch(b);
      }
    }
  }

  void _drop() {
    for (var i = 0; i < level.spouts.length; i++) {
      final s = level.spouts[i];
      if (emitted[i] >= s.count) continue;
      if (time < emitted[i] * spoutInterval + 0.2) continue;
      final ball = Ball(
        _nextId++,
        s.at + const Offset(0, 3),
        const Offset(0, 20),
        s.colors[emitted[i]],
      );
      emitted[i]++;
      balls.add(ball);
      events.add(SimEvent(SimEventKind.drop, ball.pos, ball.color));
    }
  }

  void _ballsTogether() {
    const reach = ballRadius * 2;
    for (var i = 0; i < balls.length; i++) {
      for (var j = i + 1; j < balls.length; j++) {
        final a = balls[i];
        final b = balls[j];
        final d = b.pos - a.pos;
        final dist = d.distance;
        if (dist >= reach || dist < 1e-6) continue;
        final n = d / dist;
        final push = n * ((reach - dist) / 2);
        a.pos -= push;
        b.pos += push;
        final rel = (b.vel - a.vel).dx * n.dx + (b.vel - a.vel).dy * n.dy;
        if (rel < 0) {
          final j2 = n * (-(1 + 0.3) * rel / 2);
          a.vel -= j2;
          b.vel += j2;
        }
      }
    }
  }

  /// Pushes [b] out of a surface along [n] and bounces it.
  static void _bounce(
    Ball b,
    Offset n,
    double depth,
    double restitution,
    double keep, [
    Offset surface = Offset.zero,
  ]) {
    b.pos += n * depth;
    final rel = b.vel - surface;
    final vn = rel.dx * n.dx + rel.dy * n.dy;
    if (vn >= 0) return;
    final tangent = rel - n * vn;
    final e = vn > -8 ? 0.0 : restitution;
    b.vel = surface + tangent * keep - n * (vn * e);
  }

  /// Contact of [b] with segment [s], as normal and depth, or null.
  static (Offset, double)? _touch(Ball b, _Seg s) {
    if (!s.near(b.pos)) return null;
    final q = closestOnSegment(b.pos, s.a, s.b);
    final d = b.pos - q;
    final dist = d.distance;
    final reach = ballRadius + s.radius;
    if (dist >= reach) return null;
    if (dist < 1e-6) return (const Offset(0, -1), reach);
    return (d / dist, reach - dist);
  }

  static (Offset, double)? _touchRect(Ball b, Rect r) {
    final q = Offset(
      b.pos.dx.clamp(r.left, r.right),
      b.pos.dy.clamp(r.top, r.bottom),
    );
    final d = b.pos - q;
    final dist = d.distance;
    if (dist >= ballRadius) return null;
    if (dist > 1e-6) return (d / dist, ballRadius - dist);
    final left = b.pos.dx - r.left;
    final right = r.right - b.pos.dx;
    final top = b.pos.dy - r.top;
    final bottom = r.bottom - b.pos.dy;
    final least = [left, right, top, bottom].reduce(min);
    if (least == top) return (const Offset(0, -1), top + ballRadius);
    if (least == bottom) return (const Offset(0, 1), bottom + ballRadius);
    if (least == left) return (const Offset(-1, 0), left + ballRadius);
    return (const Offset(1, 0), right + ballRadius);
  }

  /// Bounces [b] off everything; false when it popped.
  bool _collide(Ball b) {
    for (final s in _spikes) {
      if (_touch(b, s) != null) {
        _lose(b, SimEventKind.pop);
        return false;
      }
    }
    for (final s in _ink) {
      final hit = _touch(b, s);
      if (hit != null) _bounce(b, hit.$1, hit.$2, 0.25, 0.9985);
    }
    for (final s in _walls) {
      final hit = _touch(b, s);
      if (hit != null) _bounce(b, hit.$1, hit.$2, 0.3, 0.995);
    }
    for (final s in _pads) {
      final hit = _touch(b, s);
      if (hit == null) continue;
      final (n, depth) = hit;
      b.pos += n * depth;
      final vn = b.vel.dx * n.dx + b.vel.dy * n.dy;
      if (vn < 0) {
        final tangent = b.vel - n * vn;
        b.vel = tangent + n * max(-vn, padKick);
        events.add(SimEvent(SimEventKind.bounce, b.pos, b.color));
      }
    }
    for (final r in level.solids) {
      final hit = _touchRect(b, r);
      if (hit != null) _bounce(b, hit.$1, hit.$2, 0.3, 0.995);
    }
    for (final g in level.gates) {
      final hit = _touchRect(b, g.at(time));
      if (hit != null) {
        _bounce(b, hit.$1, hit.$2, 0.4, 0.99, Offset(g.speedAt(time), 0));
      }
    }
    if (b.pos.dx < ballRadius) {
      _bounce(b, const Offset(1, 0), ballRadius - b.pos.dx, 0.3, 1);
    } else if (b.pos.dx > worldWidth - ballRadius) {
      _bounce(
        b,
        const Offset(-1, 0),
        b.pos.dx - (worldWidth - ballRadius),
        0.3,
        1,
      );
    }
    return true;
  }

  /// Cups, stars, the edge and stuck balls; true when [b] leaves.
  bool _settle(Ball b) {
    for (var i = 0; i < level.pickups.length; i++) {
      if (pickedUp.contains(i)) continue;
      if ((b.pos - level.pickups[i]).distance <= pickupReach) {
        pickedUp.add(i);
        events.add(SimEvent(SimEventKind.pickup, level.pickups[i]));
      }
    }
    for (var i = 0; i < level.cups.length; i++) {
      final cup = level.cups[i];
      final r = cup.inner;
      if (b.pos.dx > r.left &&
          b.pos.dx < r.right &&
          b.pos.dy > r.top + ballRadius * 0.6 &&
          b.pos.dy < r.bottom + 2) {
        if (cup.color == anyColor || cup.color == b.color) {
          caught[i]++;
          landedIds.add(b.id);
          events.add(SimEvent(SimEventKind.landed, b.pos, b.color));
        } else {
          _lose(b, SimEventKind.wrong);
        }
        return true;
      }
    }
    if (b.pos.dy > worldHeight + 6 || b.pos.dy < -40) {
      lost++;
      return true;
    }
    b.still = b.vel.distance < stuckSpeed ? b.still + simStep : 0;
    if (b.still > stuckTime || b.age > maxBallAge) {
      _lose(b, SimEventKind.pop);
      return true;
    }
    return false;
  }

  void _lose(Ball b, SimEventKind kind) {
    lost++;
    events.add(SimEvent(kind, b.pos, b.color));
  }
}
