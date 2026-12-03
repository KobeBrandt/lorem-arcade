import 'dart:math';

/// Width of the arena in arena units. The game scales them to the screen.
const double arenaWidth = 100;

/// Height of the arena in arena units.
const double arenaHeight = 160;

/// Radius of the ball.
const double ballRadius = 2.6;

/// Seconds per physics step. Every shot runs in these steps, so the game
/// and the level solver see the same result.
const double stepTime = 1 / 120;

/// Ball speed of a full-power shot, in arena units per second.
const double maxShotSpeed = 240;

/// The ball never goes faster, even after a bumper.
const double speedCap = 260;

/// Below this speed the ball stops.
const double stopSpeed = 3;

/// Longest a shot may roll, in steps (about 15 seconds).
const int maxShotSteps = 1800;

/// Weakest shot; a softer pull does not shoot.
const double minPower = 0.12;

/// Speed lost per second, as a share of the speed.
const double drag = 0.6;

/// Speed lost per second, in arena units per second.
const double rollFriction = 22;

/// Extra drag and friction inside sand.
const double sandDrag = 3.2;
const double sandFriction = 60;

/// Share of the speed into a wall that comes back out.
const double wallBounce = 0.78;

/// Share of the speed along a wall that the ball keeps on a bounce.
const double wallGrip = 0.97;

/// Speed a bumper adds on top of a full bounce.
const double bumperKick = 70;

/// A straight wall from (ax, ay) to (bx, by).
class BankWall {
  const BankWall(this.ax, this.ay, this.bx, this.by);

  final double ax;
  final double ay;
  final double bx;
  final double by;

  /// True for walls that are neither flat nor upright.
  bool get angled => (ax - bx).abs() > 0.01 && (ay - by).abs() > 0.01;
}

/// A round bumper that kicks the ball away faster than it came.
class BankBumper {
  const BankBumper(this.x, this.y, this.r);

  final double x;
  final double y;
  final double r;
}

/// A target orb. [hp] 1 pops when the ball touches it; [hp] 2 is solid,
/// cracks on the first hit and pops on the second.
class BankTarget {
  const BankTarget(this.x, this.y, this.hp);

  final double x;
  final double y;
  final int hp;

  double get r => hp > 1 ? 3.8 : 3.2;
}

/// Two linked rings. The ball that rolls into one comes out of the other
/// with the same speed and heading.
class BankPortals {
  const BankPortals(this.ax, this.ay, this.bx, this.by);

  final double ax;
  final double ay;
  final double bx;
  final double by;

  static const double r = 4.2;
}

/// A patch of sand that slows the ball down hard.
class BankSand {
  const BankSand(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  bool contains(double x, double y) =>
      x >= left && x <= right && y >= top && y <= bottom;
}

/// A hole. The ball that drops in costs an extra shot and goes back to
/// where it was shot from.
class BankPit {
  const BankPit(this.x, this.y, this.r);

  final double x;
  final double y;
  final double r;
}

/// A flat bar that slides left and right while the ball rolls. It stands
/// still between shots.
class BankBlocker {
  const BankBlocker(this.cx, this.y, this.halfLength, this.amplitude);

  final double cx;
  final double y;
  final double halfLength;
  final double amplitude;

  /// Radians per second of the slide.
  static const double pace = 1.1;

  /// Center x after [time] seconds of rolling.
  double centerAt(double time) => cx + amplitude * sin(time * pace);

  /// Sideways speed after [time] seconds of rolling.
  double speedAt(double time) => amplitude * pace * cos(time * pace);
}

/// The fixed layout of a level: everything but the ball and the hits.
class BankLayout {
  BankLayout({
    required this.startX,
    required this.startY,
    required this.targets,
    this.walls = const [],
    this.bumpers = const [],
    this.portals,
    this.sands = const [],
    this.pits = const [],
    this.blocker,
  }) : allWalls = [..._border, ...walls];

  final double startX;
  final double startY;
  final List<BankTarget> targets;

  /// Walls inside the arena; [allWalls] adds the border.
  final List<BankWall> walls;
  final List<BankWall> allWalls;
  final List<BankBumper> bumpers;
  final BankPortals? portals;
  final List<BankSand> sands;
  final List<BankPit> pits;
  final BankBlocker? blocker;

  static const List<BankWall> _border = [
    BankWall(0, 0, arenaWidth, 0),
    BankWall(arenaWidth, 0, arenaWidth, arenaHeight),
    BankWall(arenaWidth, arenaHeight, 0, arenaHeight),
    BankWall(0, arenaHeight, 0, 0),
  ];

  /// Hits all targets need together.
  int get totalHp => targets.fold(0, (sum, t) => sum + t.hp);
}

/// What happened during a step, for sounds and effects.
enum BankEventKind { wall, bumper, crack, pop, portal, pit, stop, clear }

class BankEvent {
  const BankEvent(this.kind, this.x, this.y, [this.strength = 0, this.index]);

  final BankEventKind kind;
  final double x;
  final double y;

  /// Speed into the thing that was hit.
  final double strength;

  /// Index of the target, for [BankEventKind.crack] and [BankEventKind.pop].
  final int? index;
}

/// The moving state of a level: the ball, the hits left on each target
/// and the blocker clock. [step] advances it by [stepTime].
class BankTable {
  BankTable(this.layout)
    : x = layout.startX,
      y = layout.startY,
      hp = [for (final t in layout.targets) t.hp];

  BankTable._copy(BankTable o)
    : layout = o.layout,
      x = o.x,
      y = o.y,
      vx = o.vx,
      vy = o.vy,
      hp = List.of(o.hp),
      blockerTime = o.blockerTime,
      portalReady = o.portalReady,
      fell = o.fell,
      steps = o.steps;

  final BankLayout layout;
  double x;
  double y;
  double vx = 0;
  double vy = 0;

  /// Hits left per target; 0 is popped.
  final List<int> hp;

  /// Seconds the blocker has slid so far.
  double blockerTime = 0;

  /// False after a teleport until the ball leaves both portals.
  bool portalReady = true;

  /// True when the last shot ended in a pit.
  bool fell = false;

  /// Steps of the current shot.
  int steps = 0;

  /// Events of the steps so far, when [record] is on.
  final List<BankEvent> events = [];
  bool record = false;

  BankTable copy() => BankTable._copy(this);

  bool get moving => vx != 0 || vy != 0;

  double get speed => sqrt(vx * vx + vy * vy);

  int get hpLeft => hp.fold(0, (a, b) => a + b);

  int get targetsLeft => hp.where((h) => h > 0).length;

  bool get cleared => hpLeft == 0;

  /// Shoots the resting ball toward [angle] (radians, 0 is right, y
  /// points down) with [power] from [minPower] to 1.
  void shoot(double angle, double power) {
    final p = power.clamp(minPower, 1.0);
    vx = cos(angle) * maxShotSpeed * p;
    vy = sin(angle) * maxShotSpeed * p;
    steps = 0;
    fell = false;
    portalReady = !_onPortal();
  }

  /// Runs the shot until the ball stops; returns the steps it took.
  int settle() {
    while (moving) {
      step();
    }
    return steps;
  }

  void _emit(BankEventKind kind, double ex, double ey, [double s = 0, int? i]) {
    if (record) events.add(BankEvent(kind, ex, ey, s, i));
  }

  /// One physics step.
  void step() {
    if (!moving) return;
    steps++;
    final sandy = layout.sands.any((s) => s.contains(x, y));
    final k = drag + (sandy ? sandDrag : 0);
    final f = rollFriction + (sandy ? sandFriction : 0);
    final s = speed * (1 - k * stepTime) - f * stepTime;
    if (s < stopSpeed || steps >= maxShotSteps) {
      _stop();
      return;
    }
    final scale = s / speed;
    vx *= scale;
    vy *= scale;
    x += vx * stepTime;
    y += vy * stepTime;
    final blocker = layout.blocker;
    if (blocker != null) blockerTime += stepTime;
    for (final w in layout.allWalls) {
      _hitWall(w.ax, w.ay, w.bx, w.by, 0);
    }
    if (blocker != null) {
      final c = blocker.centerAt(blockerTime);
      final h = blocker.halfLength;
      _hitWall(
        c - h,
        blocker.y,
        c + h,
        blocker.y,
        blocker.speedAt(blockerTime),
      );
    }
    for (final b in layout.bumpers) {
      _hitBumper(b);
    }
    _hitTargets();
    _portal();
    _pits();
    if (speed > speedCap) {
      final c = speedCap / speed;
      vx *= c;
      vy *= c;
    }
  }

  void _stop() {
    vx = 0;
    vy = 0;
    _emit(BankEventKind.stop, x, y);
  }

  /// Bounces off the segment (ax, ay)-(bx, by), which slides sideways at
  /// [wallVx].
  void _hitWall(double ax, double ay, double bx, double by, double wallVx) {
    final dx = bx - ax;
    final dy = by - ay;
    final len2 = dx * dx + dy * dy;
    var t = len2 == 0 ? 0.0 : ((x - ax) * dx + (y - ay) * dy) / len2;
    t = t.clamp(0.0, 1.0);
    final cx = ax + dx * t;
    final cy = ay + dy * t;
    var nx = x - cx;
    var ny = y - cy;
    final d = sqrt(nx * nx + ny * ny);
    if (d >= ballRadius) return;
    if (d < 1e-9) {
      // Exactly on the line: push out to the left of it.
      final l = sqrt(len2);
      nx = -dy / l;
      ny = dx / l;
    } else {
      nx /= d;
      ny /= d;
    }
    x = cx + nx * ballRadius;
    y = cy + ny * ballRadius;
    final rx = vx - wallVx;
    final vn = rx * nx + vy * ny;
    if (vn >= 0) return;
    final tx = rx - vn * nx;
    final ty = vy - vn * ny;
    vx = tx * wallGrip - wallBounce * vn * nx + wallVx;
    vy = ty * wallGrip - wallBounce * vn * ny;
    _emit(BankEventKind.wall, cx, cy, -vn);
  }

  /// Bounces off a solid circle; returns the speed into it, or 0 when the
  /// ball does not touch it or moves away.
  double _hitCircle(
    double cx,
    double cy,
    double r,
    double bounce,
    double kick,
  ) {
    var nx = x - cx;
    var ny = y - cy;
    final d = sqrt(nx * nx + ny * ny);
    final reach = r + ballRadius;
    if (d >= reach || d < 1e-9) return 0;
    nx /= d;
    ny /= d;
    x = cx + nx * reach;
    y = cy + ny * reach;
    final vn = vx * nx + vy * ny;
    if (vn >= 0) return 0;
    vx += -(1 + bounce) * vn * nx + kick * nx;
    vy += -(1 + bounce) * vn * ny + kick * ny;
    return -vn;
  }

  void _hitBumper(BankBumper b) {
    final hit = _hitCircle(b.x, b.y, b.r, 1, bumperKick);
    if (hit > 0) _emit(BankEventKind.bumper, b.x, b.y, hit);
  }

  void _hitTargets() {
    final targets = layout.targets;
    for (var i = 0; i < targets.length; i++) {
      if (hp[i] == 0) continue;
      final t = targets[i];
      if (t.hp > 1) {
        final hit = _hitCircle(t.x, t.y, t.r, wallBounce, 0);
        if (hit == 0) continue;
        hp[i]--;
        _emit(
          hp[i] == 0 ? BankEventKind.pop : BankEventKind.crack,
          t.x,
          t.y,
          hit,
          i,
        );
      } else {
        final dx = x - t.x;
        final dy = y - t.y;
        final reach = t.r + ballRadius;
        if (dx * dx + dy * dy >= reach * reach) continue;
        hp[i] = 0;
        _emit(BankEventKind.pop, t.x, t.y, speed, i);
      }
      if (cleared) _emit(BankEventKind.clear, x, y);
    }
  }

  bool _near(double px, double py, double r) {
    final dx = x - px;
    final dy = y - py;
    return dx * dx + dy * dy < r * r;
  }

  bool _onPortal() {
    final p = layout.portals;
    if (p == null) return false;
    const r = BankPortals.r + ballRadius;
    return _near(p.ax, p.ay, r) || _near(p.bx, p.by, r);
  }

  void _portal() {
    final p = layout.portals;
    if (p == null) return;
    if (!portalReady) {
      portalReady = !_onPortal();
      return;
    }
    const r = BankPortals.r;
    if (_near(p.ax, p.ay, r)) {
      _emit(BankEventKind.portal, p.ax, p.ay);
      x = p.bx;
      y = p.by;
    } else if (_near(p.bx, p.by, r)) {
      _emit(BankEventKind.portal, p.bx, p.by);
      x = p.ax;
      y = p.ay;
    } else {
      return;
    }
    portalReady = false;
    _emit(BankEventKind.portal, x, y);
  }

  void _pits() {
    for (final pit in layout.pits) {
      if (!_near(pit.x, pit.y, pit.r - ballRadius * 0.4)) continue;
      fell = true;
      vx = 0;
      vy = 0;
      _emit(BankEventKind.pit, pit.x, pit.y);
      return;
    }
  }

  /// The straight path of a shot up to its first bounce (or where it
  /// stops): the aim guide. It plays the shot on a copy.
  ({double x, double y}) firstBounce(double angle, double power) {
    final probe = copy()..record = true;
    probe.shoot(angle, power);
    while (probe.moving) {
      probe.step();
      for (final e in probe.events) {
        if (e.kind == BankEventKind.portal || e.kind == BankEventKind.pit) {
          return (x: e.x, y: e.y);
        }
        if (e.kind != BankEventKind.pop) return (x: probe.x, y: probe.y);
      }
    }
    return (x: probe.x, y: probe.y);
  }
}
