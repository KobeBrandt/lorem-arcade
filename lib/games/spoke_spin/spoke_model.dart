import 'dart:math';

// World units: the core's rim has radius 1 and sits at the origin. The y
// axis points down, as on screen, so angles grow clockwise and the
// launcher sits straight below the core.

/// Radius of the core's rim, where spokes stick.
const double coreRadius = 1;

/// How far a stuck spoke sticks out of the rim.
const double spokeLength = 0.9;

/// Smallest angle (radians) between two spokes. A spoke that lands closer
/// to another one clashes and bounces off.
const double minGap = 0.14;

/// A spoke that lands this close (radians) to a spark collects it.
const double sparkReach = 0.13;

/// World y where a fired spoke's tip starts, below the core.
const double launchY = 3.2;

/// World units per second a fired spoke flies.
const double flightSpeed = 10;

/// Radius of the path the moons orbit on, outside the spokes.
const double moonOrbit = 2.35;

/// Radius of a moon.
const double moonRadius = 0.22;

/// Half the width of a spoke, for the moon test.
const double spokeHalfWidth = 0.05;

/// Lives of a level or an endless run.
const int startLives = 3;

/// Seconds between two cores of an endless run.
const double coreBreak = 0.9;

/// World angle straight below the core, where every spoke lands.
const double impactAngle = pi / 2;

/// A full turn in radians.
const double fullTurn = 2 * pi;

/// [angle] in radians wrapped to 0 up to (not including) a full turn.
double wrapAngle(double angle) =>
    angle - fullTurn * (angle / fullTurn).floorToDouble();

/// Shortest angle between [a] and [b], from 0 to pi.
double angleBetween(double a, double b) {
  final d = wrapAngle(a - b);
  return min(d, fullTurn - d);
}

/// A stretch of armored rim: spokes that land on it bounce off.
class RimArc {
  const RimArc(this.start, this.width);

  /// Local angle where the arc starts, going clockwise.
  final double start;

  /// Angle the arc covers, in radians.
  final double width;

  /// Whether local angle [angle] lies on the arc.
  bool contains(double angle) => wrapAngle(angle - start) < width;

  /// Whether [angle] lies on the arc or within [margin] of its ends.
  bool near(double angle, double margin) =>
      wrapAngle(angle - start + margin) < width + 2 * margin;
}

/// How the core turns over time. The speed follows
/// `speed * (base + swing * cos(2 pi t / period + phase))`, so one plan
/// covers a steady spin (no swing), a pulse (a small swing), a surge that
/// briefly stops (swing equal to base) and a sway that turns back for a
/// moment (swing above base). The angle has a closed form, so the
/// rotation at any time is exact and the same on every device.
class SpinPlan {
  const SpinPlan({
    required this.speed,
    this.base = 1,
    this.swing = 0,
    this.period = 4,
    this.phase = 0,
  });

  /// Radians per second; negative turns the other way.
  final double speed;
  final double base;
  final double swing;

  /// Seconds of one speed cycle.
  final double period;
  final double phase;

  double get _omega => fullTurn / period;

  /// Rotation in radians after [t] seconds.
  double angleAt(double t) {
    if (swing == 0) return speed * base * t;
    final w = _omega;
    return speed * (base * t + swing / w * (sin(w * t + phase) - sin(phase)));
  }

  /// Radians per second at [t] seconds.
  double velocityAt(double t) =>
      speed * (base + swing * cos(_omega * t + phase));

  /// True when the core turns back for a moment in every cycle.
  bool get sways => swing > base;
}

/// A moon that circles the core and blocks shots that meet it.
class Moon {
  const Moon({required this.phase, required this.speed});

  /// World angle at time 0.
  final double phase;

  /// Radians per second, negative for the other way.
  final double speed;

  /// World angle after [t] seconds.
  double angleAt(double t) => phase + speed * t;
}

/// One core to fill: how it spins, how many spokes the player has, and
/// what is on the rim from the start. Angles are local to the core.
class SpokeLevel {
  const SpokeLevel({
    required this.spin,
    required this.quiver,
    this.pinned = const [],
    this.sparks = const [],
    this.armor = const [],
    this.moons = const [],
  });

  final SpinPlan spin;

  /// Spokes to place.
  final int quiver;

  /// Spokes stuck in the rim from the start.
  final List<double> pinned;

  /// Sparks on the rim; collect them all for full stars.
  final List<double> sparks;

  /// Armored stretches of the rim.
  final List<RimArc> armor;
  final List<Moon> moons;
}

/// What a shot fired at some moment does.
enum ShotKind {
  /// Sticks in the rim.
  stuck,

  /// Lands too close to another spoke and bounces off.
  clash,

  /// Lands on armor and bounces off.
  armor,

  /// Meets a moon on the way.
  moon;

  bool get hits => this == ShotKind.stuck;
}

/// The result of a shot, known the moment it is fired.
class ShotOutcome {
  const ShotOutcome(this.kind, this.angle, this.hitTime, [this.spark]);

  final ShotKind kind;

  /// Local rim angle where it lands (for a moon: where it would have).
  final double angle;

  /// Core time when it lands or meets the moon.
  final double hitTime;

  /// Index of the spark it collects, or null.
  final int? spark;
}

/// A spoke in the air.
class SpokeFlight {
  const SpokeFlight(this.fireTime, this.outcome);

  final double fireTime;
  final ShotOutcome outcome;

  /// World y of the tip at core time [t].
  double tipAt(double t) {
    final stop = launchY - (outcome.hitTime - fireTime) * flightSpeed;
    return max(stop, launchY - (t - fireTime) * flightSpeed);
  }
}

/// Things that happened during a tick, for sounds and effects.
enum SpokeEventKind { fire, stick, spark, bounce, cleared, nextCore, lost }

class SpokeEvent {
  const SpokeEvent(this.kind, [this.angle = 0, this.shot]);

  final SpokeEventKind kind;

  /// Local angle of a stick, or world angle of a bounce.
  final double angle;

  /// For a bounce: what was hit.
  final ShotKind? shot;
}

/// How a level or run ended.
class SpokeOutcome {
  const SpokeOutcome.won(this.stars) : won = true, score = 0, reason = '';
  const SpokeOutcome.lost(this.reason) : won = false, stars = 0, score = 0;
  const SpokeOutcome.ended(this.score, this.reason) : won = false, stars = 0;

  final bool won;
  final int stars;
  final int score;
  final String reason;
}

/// Spokes in a duel quiver: more than the rim can ever hold (spokes
/// stick at least [minGap] apart), so a duel core always ends in a
/// bounce, never in a clear.
final int duelQuiver = (fullTurn / minGap).ceil() + 1;

/// Stars of a won level: 3, minus one per bounced spoke, minus one when a
/// spark is left on the rim. At least 1.
int spokeStars(int misses, int sparksLeft) =>
    (3 - misses - (sparksLeft > 0 ? 1 : 0)).clamp(1, 3);

/// Builds core [round] (1-based) of an endless run with [seed].
typedef SpokeRoundBuilder = SpokeLevel Function(int round, int seed);

/// The rules of Spoke Spin, without Flutter: a spinning core, a quiver of
/// spokes and the shot in the air. [tick] moves time on, [fire] shoots.
///
/// A shot's result is known when it is fired (see [previewShot]), because
/// the spin and the moons follow closed forms in time. So the outcome
/// does not depend on the frame rate, only on when the player fired.
///
/// In Zen ([zen]) a bounced spoke costs no life; it stays in the quiver,
/// so a level never ends in a loss.
class SpokePlay {
  /// One level.
  SpokePlay.level(SpokeLevel level, {this.zen = false})
    : endless = false,
      duel = false,
      seed = 0,
      _nextRound = null {
    _load(level);
  }

  /// One core of a two-player duel: a single life, so the first bounce
  /// ends it. Give [level] a quiver the rim can never take, see
  /// [duelQuiver], so someone always bounces.
  SpokePlay.duel(SpokeLevel level)
    : endless = false,
      zen = false,
      duel = true,
      seed = 0,
      _nextRound = null {
    lives = 1;
    _load(level);
  }

  /// An endless run: core after core from [nextRound], [seed] picks them.
  SpokePlay.endless(this.seed, SpokeRoundBuilder nextRound)
    : endless = true,
      zen = false,
      duel = false,
      _nextRound = nextRound {
    _load(nextRound(1, seed));
  }

  final bool endless;

  /// Zen (`ArcadeSetup.zen`): bounces cost no life.
  final bool zen;

  /// A two-player core, see [SpokePlay.duel].
  final bool duel;
  final int seed;
  final SpokeRoundBuilder? _nextRound;

  /// The core being filled.
  late SpokeLevel core;

  /// Seconds since this core appeared.
  double time = 0;

  /// Local angles of every stuck spoke, the pinned ones first.
  final List<double> spokes = [];

  /// How many of [spokes] were pinned from the start.
  int pinnedCount = 0;

  /// Local angles of the sparks still on the rim.
  final List<double> sparks = [];
  int sparksTaken = 0;

  /// Spokes still to place on this core.
  int quiver = 0;
  int lives = startLives;

  /// Spokes that bounced off on this core.
  int misses = 0;

  /// Spokes fired in all, for [hasProgress].
  int fired = 0;

  /// Cores cleared in an endless run.
  int score = 0;

  SpokeFlight? flight;

  /// Seconds left of the break between two endless cores.
  double pause = 0;

  SpokeOutcome? outcome;
  final List<SpokeEvent> events = [];

  void _load(SpokeLevel level) {
    core = level;
    time = 0;
    spokes
      ..clear()
      ..addAll(level.pinned);
    pinnedCount = level.pinned.length;
    sparks
      ..clear()
      ..addAll(level.sparks);
    sparksTaken = 0;
    quiver = level.quiver;
    misses = 0;
    flight = null;
  }

  /// Rotation of the core now.
  double get rotation => core.spin.angleAt(time);

  /// Spokes placed by the player on this core.
  int get placed => spokes.length - pinnedCount;

  /// True when a shot can be fired right now.
  bool get canFire =>
      outcome == null && flight == null && pause <= 0 && quiver > 0;

  /// What a shot fired at core time [at] (default now) would do.
  ShotOutcome previewShot([double? at]) {
    final t = at ?? time;
    final moonTime = t + (launchY - moonOrbit) / flightSpeed;
    final arrive = t + (launchY - coreRadius) / flightSpeed;
    final local = wrapAngle(impactAngle - core.spin.angleAt(arrive));
    const moonReach = (moonRadius + spokeHalfWidth) / moonOrbit;
    for (final moon in core.moons) {
      if (angleBetween(moon.angleAt(moonTime), impactAngle) < moonReach) {
        return ShotOutcome(ShotKind.moon, local, moonTime);
      }
    }
    if (core.armor.any((arc) => arc.contains(local))) {
      return ShotOutcome(ShotKind.armor, local, arrive);
    }
    if (spokes.any((s) => angleBetween(s, local) < minGap)) {
      return ShotOutcome(ShotKind.clash, local, arrive);
    }
    return ShotOutcome(ShotKind.stuck, local, arrive, _sparkAt(local));
  }

  int? _sparkAt(double local) {
    for (var i = 0; i < sparks.length; i++) {
      if (angleBetween(sparks[i], local) < sparkReach) return i;
    }
    return null;
  }

  /// Fires a spoke. Returns false when none can go now.
  bool fire() {
    if (!canFire) return false;
    flight = SpokeFlight(time, previewShot());
    fired++;
    events.add(const SpokeEvent(SpokeEventKind.fire));
    return true;
  }

  /// Plays [dt] seconds.
  void tick(double dt) {
    if (outcome != null) return;
    time += dt;
    if (pause > 0) {
      pause -= dt;
      if (pause <= 0) _startNextCore();
      return;
    }
    final shot = flight;
    if (shot != null && time >= shot.outcome.hitTime) {
      flight = null;
      _resolve(shot.outcome);
    }
  }

  void _resolve(ShotOutcome shot) {
    if (shot.kind.hits) {
      _stick(shot);
    } else {
      _bounce(shot);
    }
  }

  void _stick(ShotOutcome shot) {
    spokes.add(shot.angle);
    quiver--;
    events.add(SpokeEvent(SpokeEventKind.stick, shot.angle));
    final spark = shot.spark;
    if (spark != null) {
      sparks.removeAt(spark);
      sparksTaken++;
      events.add(SpokeEvent(SpokeEventKind.spark, shot.angle));
    }
    if (quiver == 0) _clearCore();
  }

  void _bounce(ShotOutcome shot) {
    if (!zen) lives--;
    misses++;
    events.add(SpokeEvent(SpokeEventKind.bounce, impactAngle, shot.kind));
    if (lives > 0) return;
    events.add(const SpokeEvent(SpokeEventKind.lost));
    outcome = switch (this) {
      SpokePlay(duel: true) => const SpokeOutcome.lost('A spoke bounced off'),
      SpokePlay(endless: true) => SpokeOutcome.ended(
        score,
        'Three spokes bounced off',
      ),
      _ => const SpokeOutcome.lost('Three spokes bounced off'),
    };
  }

  void _clearCore() {
    events.add(const SpokeEvent(SpokeEventKind.cleared));
    if (!endless) {
      outcome = SpokeOutcome.won(spokeStars(misses, sparks.length));
      return;
    }
    score++;
    pause = coreBreak;
  }

  void _startNextCore() {
    pause = 0;
    _load(_nextRound!(score + 1, seed));
    events.add(const SpokeEvent(SpokeEventKind.nextCore));
  }
}
