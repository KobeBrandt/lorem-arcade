import 'dart:math';

import 'totter_levels.dart';
import 'totter_physics.dart';

/// Something the game should play a sound or effect for.
enum TotterEvent { rotate, drop, land, thud, lost, gust, goal }

/// Tag of base bodies; pieces use their [PieceKind.index].
const int baseTag = -1;

/// The rules of Totter Tower, in pure Dart: the physics world, the queue,
/// the hanging block, lives, the goal hold and the endless score.
///
/// [tick] runs the world in fixed steps of [stepTime], so the same moves
/// always give the same tower.
///
/// In Zen ([zen]) a fallen block costs no life and the level's queue
/// starts over when it runs out, so a level never ends in a loss.
class TotterPlay {
  /// A level.
  TotterPlay.level(TotterLevel setup, {this.zen = false})
    : level = setup,
      endless = false,
      seed = setup.seed,
      world = PhysicsWorld() {
    _buildBase(setup.base, setup.baseWidth, setup.slope);
    _nextPiece();
  }

  /// An endless run on a medium slab; [seed] picks the pieces and gusts.
  TotterPlay.endless(this.seed)
    : endless = true,
      zen = false,
      level = null,
      world = PhysicsWorld() {
    _buildBase(BaseKind.slab, endlessWidth, 0);
    _nextPiece();
  }

  TotterPlay._copy(TotterPlay o)
    : level = o.level,
      endless = o.endless,
      zen = o.zen,
      seed = o.seed,
      world = o.world.copy() {
    final map = {
      for (var i = 0; i < o.world.bodies.length; i++)
        o.world.bodies[i]: world.bodies[i],
    };
    pieces.addAll(o.pieces.map((b) => map[b]!));
    falling = o.falling == null ? null : map[o.falling];
    hanging = o.hanging;
    turns = o.turns;
    hangX = o.hangX;
    hangBottom = o.hangBottom;
    nextIndex = o.nextIndex;
    lives = o.lives;
    used = o.used;
    hold = o.hold;
    time = o.time;
    height = o.height;
    bestHeight = o.bestHeight;
    outcome = o.outcome;
    _fallTime = o._fallTime;
    _accumulator = o._accumulator;
    _stuck = o._stuck;
    _wasGust = o._wasGust;
    baseTop = o.baseTop;
  }

  static const double stepTime = 1 / 60;

  /// Half the width of the play area, in blocks.
  static const double halfWidth = 4.5;

  /// A piece whose centre falls below this is gone.
  static const double lostBelow = -5;

  /// Seconds the tower must stand above the goal line.
  static const double holdTime = 3;

  static const int startLives = 3;
  static const double endlessWidth = 3.2;

  /// Gap between the tower top and a new hanging block.
  static const double hangGap = 1.2;

  final TotterLevel? level;
  final bool endless;

  /// Zen (`ArcadeSetup.zen`): no lives and no end to the blocks.
  final bool zen;
  final int seed;
  final PhysicsWorld world;

  /// Dropped pieces still in play, oldest first.
  final List<Body> pieces = [];

  /// The seesaw plank, if any.
  Body? seesaw;

  /// The last dropped piece while it is still on its way down.
  Body? falling;

  /// The block waiting at the top, or null while one falls.
  PieceKind? hanging;

  /// Quarter turns of the hanging block.
  int turns = 0;

  /// x of the hanging block's middle.
  double hangX = 0;

  /// y of the hanging block's lowest point.
  double hangBottom = 0;

  /// Index of the next piece in the queue.
  int nextIndex = 0;

  int lives = startLives;

  /// Pieces dropped.
  int used = 0;

  /// Seconds the tower has stood above the goal line.
  double hold = 0;

  /// Simulated seconds.
  double time = 0;

  /// Top of the standing tower (resting pieces only).
  double height = 0;

  /// Best [height] that stood still (the endless score).
  double bestHeight = 0;

  /// Highest point of the base.
  double baseTop = 0;

  /// Set once the run ends.
  TotterOutcome? outcome;

  /// Events since the game last drained them.
  final List<TotterEvent> events = [];

  double _fallTime = 0;
  double _accumulator = 0;
  double _stuck = 0;
  bool _wasGust = false;

  TotterPlay copy() => TotterPlay._copy(this);

  double get goal => level?.goal ?? double.infinity;
  int get livesLost => startLives - lives;

  /// Piece at queue [index], or null past the end of a level's queue.
  PieceKind? pieceAt(int index) {
    final l = level;
    if (l == null) return endlessPiece(index, seed);
    if (zen) return l.pieces[index % l.pieces.length];
    return index < l.pieces.length ? l.pieces[index] : null;
  }

  /// The piece after the hanging one.
  PieceKind? get preview => pieceAt(nextIndex);

  /// Pieces left in a level's queue, the hanging one included.
  int get piecesLeft {
    final l = level;
    if (l == null) return 0;
    return l.pieces.length - nextIndex + (hanging == null ? 0 : 1);
  }

  /// The gust pull now (negative to the left).
  double get wind => windAt(time, _windStrength, _windEvery, seed);

  double get _windStrength =>
      level?.wind ?? endlessWind(max(height, bestHeight));
  double get _windEvery => level?.windEvery ?? 6;

  /// Seconds to the next gust and its direction, or null without wind.
  (double, int)? get upcomingGust =>
      nextGust(time, _windStrength, _windEvery, seed);

  bool get hasWind => _windStrength > 0;

  /// Fastest a piece may creep in a tower at rest, in units a second.
  static const double _restSpeed = 0.05;

  /// True when no piece falls or slides and the goal line is not held.
  bool get isStill =>
      falling == null &&
      hold == 0 &&
      pieces.every((piece) => piece.speed < _restSpeed);

  void _buildBase(BaseKind kind, double width, double slope) {
    final half = width / 2;
    switch (kind) {
      case BaseKind.slab || BaseKind.pillar:
        world.add(
          Body(
            [_box(-half, -8, half, 0)],
            position: const V(0, 0),
            isStatic: true,
            tag: baseTag,
          ),
        );
        baseTop = 0;
      case BaseKind.slope:
        world.add(
          Body(
            [
              [
                V(-half, -8),
                V(half, -8),
                V(half, slope / 2),
                V(-half, -slope / 2),
              ],
            ],
            position: const V(0, 0),
            isStatic: true,
            tag: baseTag,
          ),
        );
        baseTop = slope / 2;
      case BaseKind.seesaw:
        // A narrow post with a hinge on top, two stops and the plank.
        world.add(
          Body(
            [
              _box(-0.3, -8, 0.3, -0.75),
              [const V(-0.5, -0.75), const V(0.5, -0.75), const V(0, -0.36)],
            ],
            position: const V(0, 0),
            isStatic: true,
            tag: baseTag,
          ),
        );
        for (final side in [-1.0, 1.0]) {
          final x = side * (half - 0.3);
          world.add(
            Body(
              [_box(x - 0.2, -8, x + 0.2, -0.55)],
              position: const V(0, 0),
              isStatic: true,
              tag: baseTag,
            ),
          );
        }
        final plank = Body(
          [_box(-half, -0.3, half, 0)],
          position: const V(0, 0),
          density: 1.5,
          tag: baseTag,
        );
        world.add(plank);
        world.pins.add(Pin(plank, const V(0, -0.2)));
        seesaw = plank;
        baseTop = 0;
    }
  }

  static List<V> _box(double x0, double y0, double x1, double y1) => [
    V(x0, y0),
    V(x1, y0),
    V(x1, y1),
    V(x0, y1),
  ];

  /// The hanging block's corners in world coordinates.
  List<List<V>> hangingShape() {
    final kind = hanging;
    if (kind == null) return const [];
    return _placed(kind, turns, hangX, hangBottom).worldParts();
  }

  /// Width of [kind] turned [turns] quarter turns.
  static double widthOf(PieceKind kind, int turns) {
    final b = _placed(kind, turns, 0, 0);
    final parts = b.worldParts();
    var x0 = double.infinity, x1 = -double.infinity;
    for (final part in parts) {
      for (final p in part) {
        x0 = min(x0, p.x);
        x1 = max(x1, p.x);
      }
    }
    return x1 - x0;
  }

  /// [kind] turned [turns] quarter turns, its box centred on [x] and its
  /// lowest point at [bottom].
  static Body _placed(PieceKind kind, int turns, double x, double bottom) {
    final angle = turns * pi / 2;
    final probe = Body(kind.polygons, position: const V(0, 0), angle: angle);
    var x0 = double.infinity, x1 = -double.infinity, y0 = double.infinity;
    for (final part in probe.worldParts()) {
      for (final p in part) {
        x0 = min(x0, p.x);
        x1 = max(x1, p.x);
        y0 = min(y0, p.y);
      }
    }
    return Body(
      kind.polygons,
      position: V(x - (x0 + x1) / 2, bottom - y0),
      angle: angle,
      friction: kind.friction,
      tag: kind.index,
    );
  }

  /// Moves the hanging block to [x], kept inside the play area.
  void moveTo(double x) {
    final kind = hanging;
    if (kind == null || outcome != null) return;
    final half = widthOf(kind, turns) / 2;
    hangX = x.clamp(-halfWidth + half, halfWidth - half);
  }

  /// Turns the hanging block a quarter turn clockwise.
  void rotate() {
    if (hanging == null || outcome != null) return;
    turns = (turns + 3) % 4;
    moveTo(hangX);
    events.add(TotterEvent.rotate);
  }

  /// Lets the hanging block go.
  bool drop() {
    final kind = hanging;
    if (kind == null || outcome != null) return false;
    final body = _placed(kind, turns, hangX, hangBottom);
    world.add(body);
    pieces.add(body);
    falling = body;
    hanging = null;
    used++;
    _fallTime = 0;
    events.add(TotterEvent.drop);
    return true;
  }

  void _nextPiece() {
    final kind = pieceAt(nextIndex);
    if (kind == null) return;
    nextIndex++;
    hanging = kind;
    turns = 0;
    var top = baseTop;
    for (final body in pieces) {
      top = max(top, body.top);
    }
    hangBottom = top + hangGap;
    moveTo(hangX);
  }

  /// Plays [dt] seconds in fixed steps.
  void tick(double dt) {
    _accumulator += min(dt, 0.1);
    while (_accumulator >= stepTime) {
      _accumulator -= stepTime;
      step();
    }
  }

  /// One fixed step of [stepTime].
  void step() {
    if (outcome != null) {
      world.step(stepTime);
      return;
    }
    time += stepTime;
    final pull = wind;
    final gust = pull != 0;
    if (gust && !_wasGust) events.add(TotterEvent.gust);
    _wasGust = gust;
    if (gust) {
      for (final body in pieces) {
        body.push = V(pull, 0);
      }
    }
    world.step(stepTime);
    _dropLost();
    _updateFalling();
    _measure();
    _checkEnd();
  }

  void _dropLost() {
    for (final body in List.of(pieces)) {
      if (body.position.y > lostBelow && body.position.x.abs() < 12) continue;
      world.remove(body);
      pieces.remove(body);
      if (falling == body) falling = null;
      if (!zen && lives > 0) lives--;
      events.add(TotterEvent.lost);
    }
  }

  void _updateFalling() {
    final body = falling;
    if (body != null) {
      _fallTime += stepTime;
      final settled = body.touching && body.speed < 0.2 && _fallTime > 0.35;
      if (body.impact > 1.5) {
        events.add(body.impact > 4 ? TotterEvent.thud : TotterEvent.land);
        body.impact = 0;
      }
      if (settled || _fallTime > 3) falling = null;
    }
    if (falling == null && hanging == null && lives > 0) {
      _nextPiece();
    }
  }

  void _measure() {
    var top = baseTop;
    var still = true;
    for (final body in pieces) {
      if (body == falling) continue;
      if (body.speed > 0.25) still = false;
      if (body.touching && body.speed < 0.6) top = max(top, body.top);
    }
    height = top;
    if (still && falling == null) bestHeight = max(bestHeight, height);
    if (!endless && top >= goal) {
      if (hold == 0) events.add(TotterEvent.goal);
      hold += stepTime;
    } else {
      hold = 0;
    }
  }

  void _checkEnd() {
    if (lives <= 0) {
      outcome = endless
          ? TotterOutcome.ended(score, 'The tower toppled')
          : const TotterOutcome.lost('Three blocks fell');
      return;
    }
    if (endless) return;
    final l = level!;
    if (hold >= holdTime) {
      outcome = TotterOutcome.won(
        totterStars(livesLost: livesLost, used: used, par: l.par),
      );
      return;
    }
    final outOfPieces =
        hanging == null && falling == null && pieceAt(nextIndex) == null;
    if (outOfPieces && hold == 0) {
      _stuck += stepTime;
      if (_stuck > 2) outcome = const TotterOutcome.lost('Out of blocks');
    } else {
      _stuck = 0;
    }
  }

  /// Endless score: the best standing height in tenths of a block.
  int get score => (bestHeight * 10).floor();
}

/// How a run ended.
class TotterOutcome {
  const TotterOutcome.won(this.stars) : reason = '', score = 0;
  const TotterOutcome.lost(this.reason) : stars = 0, score = 0;
  const TotterOutcome.ended(this.score, this.reason) : stars = 0;

  final int stars;
  final String reason;
  final int score;

  bool get won => stars > 0;
}
