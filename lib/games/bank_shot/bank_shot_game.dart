import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../arcade/finger_drags.dart';
import '../../ui/app_theme.dart';
import 'bank_shot_levels.dart';
import 'bank_shot_model.dart';
import 'bank_shot_painter.dart';

/// A short-lived effect in arena units: a ring (a pop or a bump) or a
/// floating text.
class BankFx {
  BankFx.ring(this.x, this.y, this.color, this.size, this.life) : text = '';

  BankFx.text(this.x, this.y, this.text, this.color) : size = 6, life = 0.9;

  final double x;
  final double y;
  final Color color;
  final double size;
  final double life;
  final String text;
  double age = 0;
}

/// A spark of a pop, in arena units.
class BankSpark {
  BankSpark(this.x, this.y, this.vx, this.vy, this.color);

  double x;
  double y;
  final double vx;
  final double vy;
  final Color color;
  double age = 0;
}

/// Bank Shot: ricochet the ball off the walls to pop every orb.
///
/// Drag back from anywhere (like a slingshot) to aim and set the power,
/// and let go to shoot. The dotted guide shows the path only up to the
/// first bounce. The ball bounces off walls and bumpers, slows down, and
/// pops every orb it touches; where it stops is where the next shot
/// starts. Clear all orbs within the shot budget; the stars come from the
/// shots used against par, see [bankStars].
///
/// In Zen ([ArcadeSetup.zen]) shots never run out.
class BankShotGame extends ArcadeLevelGame with DragCallbacks, FingerDrags {
  BankShotGame(super.setup)
    : level = buildBankLevel(setup.level),
      shotX = 0,
      shotY = 0 {
    table = BankTable(level.layout)..record = true;
    shotX = table.x;
    shotY = table.y;
    _updateStatus();
  }

  final BankLevel level;
  late final BankTable table;

  /// Shots taken, pits included (a pit costs one more).
  int shotsUsed = 0;

  /// Where the current (or last) shot started.
  double shotX;
  double shotY;

  /// True while the finger pulls back.
  bool aiming = false;

  /// Heading of the shot being aimed (radians, y down).
  double aimAngle = -pi / 2;

  /// Power of the shot being aimed, 0 to 1. Below [minPower] the shot is
  /// cancelled.
  double aimPower = 0;

  /// End of the aim guide: the first bounce.
  ({double x, double y})? guide;

  /// Recent ball spots, newest last.
  final List<Offset> trail = [];

  final List<BankFx> fx = [];
  final List<BankSpark> sparks = [];

  /// Glow of each bumper after a hit, 1 down to 0.
  late final List<double> bumperGlow = List.filled(
    level.layout.bumpers.length,
    0,
  );

  /// Real time since the start, for animations.
  double clock = 0;

  /// Screen shake, from 0 (still) to 1 (strong). It fades out.
  double shake = 0;

  /// Orbs popped by the current shot, for the rising pop sound.
  int combo = 0;

  // Screen layout, set in onGameResize.
  Rect arenaRect = Rect.zero;
  double scale = 0;

  static const int maxTrail = 18;
  static const int maxSparks = 90;
  static const int maxFx = 30;
  static const double sparkLife = 0.5;

  /// Widest layout on tablets, in logical pixels.
  static const double maxWidth = 480;

  final BankShotPainter _painter = BankShotPainter();
  final Random _fxRandom = Random(7);
  double _steps = 0;
  int? _pointer;
  Offset _dragStart = Offset.zero;
  double _lastHaptic = -10;
  double _lastTap = -10;

  @override
  bool get isRealTime => true;

  /// The table waits for the next shot.
  @override
  bool get isMoving => table.moving;

  @override
  bool get hasProgress => shotsUsed > 0;

  @override
  Color backgroundColor() => const Color(0x00000000);

  int get shotsLeft => max(0, level.shots - shotsUsed);

  /// True when the shot budget is spent; never in Zen.
  bool get outOfShots => !setup.zen && shotsUsed >= level.shots;

  /// True when the player may aim: the ball rests and the level runs.
  bool get canShoot => result.value == null && !table.moving && !outOfShots;

  Offset toScreen(double x, double y) =>
      Offset(arenaRect.left + x * scale, arenaRect.top + y * scale);

  /// Pull in pixels that gives a full-power shot. Short, so a full pull
  /// fits on screen even when the drag starts near an edge.
  double get fullPull => max(70.0, arenaRect.width * 0.25);

  @override
  Size get fullSize => const Size(
    maxWidth,
    (maxWidth - 2 * 12) / arenaWidth * arenaHeight + 2 * 12,
  );

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 12.0;
    final width = min(size.x, maxWidth) - pad * 2;
    final height = size.y - pad * 2;
    scale = max(0.1, min(width / arenaWidth, height / arenaHeight));
    final w = arenaWidth * scale;
    final h = arenaHeight * scale;
    arenaRect = Rect.fromLTWH((size.x - w) / 2, (size.y - h) / 2, w, h);
  }

  /// Sets the aim while the finger pulls back.
  @visibleForTesting
  void aim(double angle, double power) {
    aimAngle = angle;
    aimPower = power.clamp(0.0, 1.0);
    guide = aimPower >= minPower ? table.firstBounce(angle, aimPower) : null;
  }

  /// Shoots the resting ball. Ignored while it rolls or when the level
  /// is over.
  @visibleForTesting
  void shoot(double angle, double power) {
    if (!canShoot || power < minPower) return;
    shotsUsed++;
    shotX = table.x;
    shotY = table.y;
    combo = 0;
    _steps = 0;
    table.shoot(angle, power);
    trail.clear();
    setup.sounds.whoosh();
    _updateStatus();
  }

  @override
  void pauseEngine() {
    super.pauseEngine();
    _endAim(fire: false);
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null || !canShoot) return;
    _pointer = event.pointerId;
    _dragStart = event.localPosition.toOffset();
    aiming = true;
    aim(aimAngle, 0);
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (event.pointerId != _pointer) return;
    final pull = _dragStart - fingerOf(event);
    if (pull.distance < 1) return;
    aim(atan2(pull.dy, pull.dx), pull.distance / fullPull);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId == _pointer) _endAim(fire: true);
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    // First, as Flame ends the drag on a cancel, and that would play it.
    if (event.pointerId == _pointer) _endAim(fire: false);
    super.onDragCancel(event);
  }

  void _endAim({required bool fire}) {
    _pointer = null;
    if (!aiming) return;
    aiming = false;
    guide = null;
    if (fire) shoot(aimAngle, aimPower);
  }

  @override
  void update(double dt) {
    super.update(dt);
    tick(dt);
  }

  /// Plays [dt] seconds in fixed physics steps. Frames longer than 50 ms
  /// count as 50 ms.
  @visibleForTesting
  void tick(double dt) {
    final frame = setup.frame(dt, 0.05);
    clock += frame;
    _updateEffects(frame);
    if (!table.moving) return;
    _steps += frame / stepTime;
    while (_steps >= 1 && table.moving) {
      _steps -= 1;
      table.step();
      _handleEvents();
    }
    if (table.moving) {
      if (trail.length >= maxTrail) trail.removeAt(0);
      trail.add(Offset(table.x, table.y));
    } else {
      _shotEnded();
    }
  }

  /// Runs the rolling ball to rest at once (for tests).
  @visibleForTesting
  void settle() {
    while (table.moving) {
      tick(1 / 60);
    }
  }

  void _handleEvents() {
    for (final e in table.events) {
      switch (e.kind) {
        case BankEventKind.wall:
          if (e.strength > 40) {
            _tap();
            shake = max(shake, min(0.35, e.strength / 600));
          }
        case BankEventKind.bumper:
          final i = level.layout.bumpers.indexWhere(
            (b) => b.x == e.x && b.y == e.y,
          );
          if (i >= 0) bumperGlow[i] = 1;
          _ring(e.x, e.y, AppColors.accentMint, 9, 0.35);
          _tap();
          _buzz();
          shake = max(shake, 0.3);
        case BankEventKind.crack:
          _ring(e.x, e.y, BankShotPainter.gold, 7, 0.35);
          _burst(e.x, e.y, BankShotPainter.gold, 6);
          setup.sounds.tap();
          shake = max(shake, 0.25);
        case BankEventKind.pop:
          combo++;
          final color = targetColor(e.index ?? 0);
          _ring(e.x, e.y, color, 11, 0.45);
          _burst(e.x, e.y, color, 14);
          if (combo > 1) _text(e.x, e.y - 5, '×$combo', color);
          setup.sounds.complete(combo);
          _buzz();
          shake = max(shake, 0.35);
        case BankEventKind.portal:
          _ring(e.x, e.y, BankShotPainter.portalB, 8, 0.4);
          trail.clear();
        case BankEventKind.pit:
          _ring(e.x, e.y, AppColors.danger, 10, 0.5);
          _text(e.x, e.y - 7, '-1 shot', AppColors.danger);
          setup.sounds.blocked();
          shake = max(shake, 0.6);
          _buzz();
        case BankEventKind.clear:
          finish(ArcadeResult.won(bankStars(shotsUsed, level.par)));
        case BankEventKind.stop:
          break;
      }
    }
    table.events.clear();
    _updateStatus();
  }

  void _shotEnded() {
    trail.clear();
    if (result.value != null) return;
    if (table.fell) {
      // The pit costs one more shot; the ball goes back.
      shotsUsed = setup.zen ? shotsUsed + 1 : min(level.shots, shotsUsed + 1);
      table
        ..x = shotX
        ..y = shotY
        ..fell = false;
    }
    _updateStatus();
    if (outOfShots) {
      finish(const ArcadeResult.lost('Out of shots'));
    }
  }

  /// Color of target [index], from the theme's palette.
  Color targetColor(int index) {
    final palette = setup.style.palette;
    return palette[index % palette.length];
  }

  void _updateEffects(double frame) {
    shake = max(0, shake - frame * 3);
    for (var i = 0; i < bumperGlow.length; i++) {
      bumperGlow[i] = max(0, bumperGlow[i] - frame * 4);
    }
    for (final f in fx) {
      f.age += frame;
    }
    fx.removeWhere((f) => f.age > f.life);
    for (final s in sparks) {
      s.age += frame;
      s.x += s.vx * frame;
      s.y += s.vy * frame;
    }
    sparks.removeWhere((s) => s.age > sparkLife);
  }

  void _ring(double x, double y, Color color, double size, double life) {
    if (fx.length >= maxFx) fx.removeAt(0);
    fx.add(BankFx.ring(x, y, color, size, life));
  }

  void _text(double x, double y, String text, Color color) {
    if (fx.length >= maxFx) fx.removeAt(0);
    fx.add(BankFx.text(x, y, text, color));
  }

  void _burst(double x, double y, Color color, int count) {
    for (var k = 0; k < count; k++) {
      if (sparks.length >= maxSparks) sparks.removeAt(0);
      final angle = _fxRandom.nextDouble() * pi * 2;
      final push = 15 + _fxRandom.nextDouble() * 35;
      sparks.add(BankSpark(x, y, cos(angle) * push, sin(angle) * push, color));
    }
  }

  void _tap() {
    if (clock - _lastTap < 0.08) return;
    _lastTap = clock;
    setup.sounds.tap();
  }

  void _buzz() {
    if (setup.haptics && clock - _lastHaptic >= 0.12) {
      _lastHaptic = clock;
      unawaited(HapticFeedback.lightImpact());
    }
  }

  void _updateStatus() {
    status.value = setup.zen
        ? 'Shots $shotsUsed · Orbs ${table.targetsLeft}'
        : 'Shots $shotsLeft · Orbs ${table.targetsLeft} · Par ${level.par}';
  }

  // ------------------------------------------------------- screen reader

  /// Power of a screen reader shot, set with its power button.
  double readerPower = 0.5;

  /// Turn of the aim buttons: a tap and a long press, in degrees.
  static const double coarseTurn = 15;
  static const double fineTurn = 3;

  /// 'top left' or 'middle' for arena point ([x], [y]).
  static String placeOf(double x, double y) {
    final v = y < arenaHeight / 3
        ? 'top'
        : (y < arenaHeight * 2 / 3 ? 'middle' : 'bottom');
    final h = x < arenaWidth / 3
        ? 'left'
        : (x < arenaWidth * 2 / 3 ? 'middle' : 'right');
    return v == h ? v : '$v $h';
  }

  /// Aim [angle] in degrees clockwise from straight up, 0 to 359.
  static int aimDegrees(double angle) =>
      ((angle + pi / 2) * 180 / pi).round() % 360;

  /// Aims straight at arena point ([x], [y]) from the ball.
  void aimAt(double x, double y) {
    if (!canShoot) return;
    aim(atan2(y - table.y, x - table.x), readerPower);
    _tap();
  }

  /// Turns the aim clockwise by [degrees] (counter-clockwise when
  /// negative).
  void turnAim(double degrees) {
    if (!canShoot) return;
    aim(aimAngle + degrees * pi / 180, readerPower);
    _tap();
  }

  /// Steps [readerPower] through 25, 50, 75 and 100 percent.
  void cyclePower() {
    readerPower = readerPower >= 0.99 ? 0.25 : readerPower + 0.25;
    aim(aimAngle, readerPower);
    _tap();
  }

  String get _aimWords {
    final bounce = table.firstBounce(aimAngle, max(minPower, readerPower));
    return 'aim ${aimDegrees(aimAngle)} degrees from up, power '
        '${(readerPower * 100).round()} percent, first bounce '
        '${placeOf(bounce.x, bounce.y)}';
  }

  @override
  String get semanticsSummary {
    final orbs = [
      for (var i = 0; i < level.layout.targets.length; i++)
        if (table.hp[i] > 0) _orbWords(i),
    ];
    final l = level.layout;
    return [
      if (setup.zen)
        '${plural(shotsUsed, 'shot')} taken'
      else
        'Shots $shotsLeft, par ${level.par}',
      if (table.moving) 'ball rolling' else 'ball ${placeOf(table.x, table.y)}',
      '${plural(orbs.length, 'orb')} left: ${orbs.join('; ')}',
      if (l.bumpers.isNotEmpty) plural(l.bumpers.length, 'bumper'),
      if (l.pits.isNotEmpty) plural(l.pits.length, 'pit'),
      if (l.sands.isNotEmpty) 'sand slows the ball',
      if (l.portals != null) 'two portals',
      if (l.blocker != null) 'a sliding bar',
      if (canShoot) _aimWords,
    ].join(', ');
  }

  String _orbWords(int i) {
    final t = level.layout.targets[i];
    final angle = atan2(t.y - table.y, t.x - table.x);
    return '${placeOf(t.x, t.y)}${table.hp[i] > 1 ? ', ${table.hp[i]} hits' : ''}'
        ', at ${aimDegrees(angle)} degrees';
  }

  /// The ball, each orb (a tap aims straight at it), and buttons to turn
  /// the aim, set the power and shoot. Dragging stays the finger way.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (scale <= 0) return const [];
    final ball = toScreen(table.x, table.y);
    final targets = level.layout.targets;
    const size = 52.0;
    final w = arenaRect.width / 4;
    Rect button(int k) =>
        Rect.fromLTWH(arenaRect.left + k * w, arenaRect.bottom - size, w, size);
    return [
      ArcadeSemanticsNode(
        rect: Rect.fromCenter(center: ball, width: 40, height: 40),
        label: table.moving
            ? 'Ball, rolling'
            : 'Ball ${placeOf(table.x, table.y)}, $_aimWords',
      ),
      for (var i = 0; i < targets.length; i++)
        if (table.hp[i] > 0)
          ArcadeSemanticsNode(
            rect: Rect.fromCenter(
              center: toScreen(targets[i].x, targets[i].y),
              width: 40,
              height: 40,
            ),
            label: 'Orb ${_orbWords(i)}, tap to aim at it',
            onTap: () => aimAt(targets[i].x, targets[i].y),
          ),
      ArcadeSemanticsNode(
        rect: button(0),
        label:
            'Turn aim left ${coarseTurn.round()} degrees, '
            'long press for ${fineTurn.round()}',
        onTap: () => turnAim(-coarseTurn),
        onLongPress: () => turnAim(-fineTurn),
      ),
      ArcadeSemanticsNode(
        rect: button(1),
        label: 'Power ${(readerPower * 100).round()} percent, tap to change',
        onTap: cyclePower,
      ),
      ArcadeSemanticsNode(
        rect: button(2),
        label: canShoot ? 'Shoot' : 'Shoot, wait for the ball to stop',
        onTap: () => shoot(aimAngle, readerPower),
      ),
      ArcadeSemanticsNode(
        rect: button(3),
        label:
            'Turn aim right ${coarseTurn.round()} degrees, '
            'long press for ${fineTurn.round()}',
        onTap: () => turnAim(coarseTurn),
        onLongPress: () => turnAim(fineTurn),
      ),
    ];
  }

  @override
  void render(Canvas canvas) {
    if (scale > 0) {
      if (shake > 0 && !setup.reduceMotion) {
        canvas.save();
        final amount = shake * shake * 7;
        canvas.translate(sin(clock * 91) * amount, cos(clock * 77) * amount);
        _painter.render(canvas, this);
        canvas.restore();
      } else {
        _painter.render(canvas, this);
      }
    }
    super.render(canvas);
  }
}
