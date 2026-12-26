import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../ui/app_theme.dart';
import 'power_climb_levels.dart';
import 'power_climb_model.dart';
import 'power_climb_painter.dart';

/// A floating text over the hero, in screen pixels.
class ClimbPop {
  ClimbPop(this.at, this.text, this.color);

  final Offset at;
  final String text;
  final Color color;
  double age = 0;
}

/// A spark of an absorb burst, in screen pixels.
class ClimbSpark {
  ClimbSpark(this.at, this.velocity, this.color);

  Offset at;
  final Offset velocity;
  final Color color;
  double age = 0;
}

/// Power Climb: a small hero climbs towers of rooms and grows stronger.
///
/// Every ground floor is in reach from the start; after that a room is in
/// reach when a cleared room is next to it (above, below or over a
/// bridge). A tap on a room in reach sends the hero there. A foe with less
/// power than the hero is beaten and its power is added; a foe with as
/// much or more wins and the level is lost. Potions add, scrolls multiply,
/// traps subtract (you need more power than the trap), curses halve, keys
/// open locked doors. Beat the boss at the top of the last tower to win.
///
/// Stars come from the power right before the boss against the best plan,
/// see [climbStars]. Levels come from [buildClimbLevel].
class PowerClimbGame extends ArcadeLevelGame with TapCallbacks {
  PowerClimbGame(super.setup)
    : level = buildClimbLevel(setup.level),
      hints = setup.level <= hintsUntilLevel {
    run = ClimbRun(level);
    best = solveClimb(level).power;
    shownPower = run.power;
    _updateStatus();
  }

  /// Widest layout on tablets, in logical pixels.
  static const double maxWidth = 520;

  /// Seconds of a hop from room to room.
  static const double hopTime = 0.3;

  /// Seconds the beaten foe or item takes to fly into the hero.
  static const double absorbTime = 0.45;

  /// Seconds between the last hop and the result card.
  static const double endDelay = 0.8;

  static const double popLife = 0.9;
  static const double sparkLife = 0.5;

  final ClimbLevel level;
  late final ClimbRun run;

  /// The most power the hero can have when the boss is in reach.
  late final int best;

  /// True in the first levels: foes in reach show green or red.
  final bool hints;

  /// Power the hero shows; it counts toward [ClimbRun.power].
  int shownPower = 0;
  int _countFrom = 0;
  double _count = 1;

  /// Room the hero stands in, or null on the ground at the start.
  int? heroRoom;

  /// Hop progress from 0 to 1, and its ends on screen.
  double hop = 1;
  Offset hopFrom = Offset.zero;
  Offset hopTo = Offset.zero;
  ClimbOutcome _hopOutcome = ClimbOutcome.ignored;
  int _hopPower = 0;

  /// Power the hop in flight wins or costs.
  int _hopChange = 0;

  /// Room whose content flies into the hero, and the progress (0 to 1).
  int? absorbRoom;
  double absorb = 1;

  /// Hero grows a bit for a moment after an absorb, 1 down to 0.
  double pulse = 0;

  /// Red flash of the hero after a loss or a hurt, 1 down to 0.
  double hurt = 0;

  /// Room that wiggles after a tap it refused, and how long.
  int? wiggleRoom;
  double wiggle = 0;

  double shake = 0;

  /// Real time since the start, for animations.
  double clock = 0;

  final List<ClimbPop> pops = [];
  final List<ClimbSpark> sparks = [];
  final Random _fxRandom = Random(5);

  ArcadeResult? _pending;
  double _pendingIn = 0;
  bool _touched = false;

  // Layout, set in onGameResize.
  double roomW = 0;
  double roomH = 0;
  double towerGap = 0;
  double left = 0;
  double groundY = 0;
  Offset startSpot = Offset.zero;

  final PowerClimbPainter _painter = PowerClimbPainter();

  @override
  bool get hasProgress => _touched;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) => tapRoom(int.parse(move));

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Size get fullSize => Size(
    maxWidth,
    _roomWidth(maxWidth - 2 * 16) * 0.95 * level.floors + 2 * 16 + 76 + 30,
  );

  double _gapFor(double width) =>
      level.towers > 1 ? min(26.0, width * 0.06) : 0;

  /// Width of a room when the towers share [width].
  double _roomWidth(double width) =>
      min(130.0, (width - _gapFor(width) * (level.towers - 1)) / level.towers);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 16.0;
    final width = min(size.x, maxWidth) - pad * 2;
    final towers = level.towers;
    towerGap = _gapFor(width);
    roomW = _roomWidth(width);
    const groundH = 76.0;
    final tall = (size.y - pad * 2 - groundH - 30) / level.floors;
    roomH = max(1.0, min(roomW * 0.95, tall));
    final used = roomW * towers + towerGap * (towers - 1);
    left = (size.x - used) / 2;
    final towersH = roomH * level.floors;
    groundY = min(
      size.y - pad - groundH,
      (size.y + towersH - groundH) / 2 + 10,
    );
    startSpot = Offset(size.x / 2, groundY + groundH * 0.5);
    if (hop >= 1) hopTo = heroSpot;
  }

  /// Screen rectangle of [room].
  Rect roomRect(int room) {
    final t = level.towerOf(room);
    final f = level.floorOf(room);
    return Rect.fromLTWH(
      left + t * (roomW + towerGap),
      groundY - (f + 1) * roomH,
      roomW,
      roomH,
    );
  }

  /// Where the hero stands in [room].
  Offset spotIn(int room) {
    final r = roomRect(room);
    return Offset(r.center.dx, r.top + r.height * 0.62);
  }

  /// Where the hero stands when it does not hop.
  Offset get heroSpot => heroRoom == null ? startSpot : spotIn(heroRoom!);

  /// The hero on screen, along its hop arc.
  Offset get heroAt {
    if (hop >= 1) return hopTo;
    final t = Curves.easeInOut.transform(hop);
    final p = Offset.lerp(hopFrom, hopTo, t)!;
    final lift = max(roomH * 0.5, (hopTo - hopFrom).distance * 0.35);
    return p - Offset(0, sin(t * pi) * lift);
  }

  /// The room under [point], or null.
  int? roomAt(Offset point) {
    if (roomW <= 1) return null;
    for (var i = 0; i < level.size; i++) {
      if (roomRect(i).inflate(towerGap / 2).contains(point)) return i;
    }
    return null;
  }

  @override
  void onTapDown(TapDownEvent event) {
    final room = roomAt(event.canvasPosition.toOffset());
    if (room != null) tapRoom(room);
  }

  /// A tap on [room]. Public for tests.
  ClimbOutcome tapRoom(int room) {
    if (result.value != null || _pending != null) return ClimbOutcome.ignored;
    final before = run.power;
    final outcome = run.enter(room);
    switch (outcome) {
      case ClimbOutcome.ignored:
        if (run.cleared[room]) return outcome;
        continue refused;
      refused:
      case ClimbOutcome.locked:
        wiggleRoom = room;
        wiggle = 1;
        setup.sounds.blocked();
        if (setup.haptics) unawaited(HapticFeedback.selectionClick());
        return outcome;
      default:
        break;
    }
    _touched = true;
    logMove('$room');
    _land();
    hopFrom = heroAt;
    hopTo = spotIn(room);
    hop = 0;
    heroRoom = room;
    _hopOutcome = outcome;
    _hopPower = before;
    _hopChange = run.power - before;
    setup.sounds.whoosh();
    _updateStatus();
    if (outcome == ClimbOutcome.lost) {
      final r = level.rooms[room];
      _pending = ArcadeResult.lost(switch (r.kind) {
        RoomKind.boss => 'The boss was too strong',
        RoomKind.trap => 'The trap drained your power',
        _ => 'That foe was too strong',
      });
      _pendingIn = hopTime + endDelay;
    } else if (outcome == ClimbOutcome.won) {
      _pending = ArcadeResult.won(climbStars(run.powerAtBoss, _boss, best));
      _pendingIn = hopTime + absorbTime + endDelay;
    } else if (!run.canGoOn) {
      _pending = const ArcadeResult.lost('No room left you can beat');
      _pendingIn = hopTime + absorbTime + endDelay;
    }
    return outcome;
  }

  int get _boss => level.rooms[level.boss].value;

  /// Finishes the hop in flight: the absorb, the sound and the pop.
  void _land() {
    if (hop >= 1) return;
    hop = 1;
    final room = heroRoom!;
    final r = level.rooms[room];
    final at = spotIn(room);
    hopTo = at;
    if (_hopOutcome == ClimbOutcome.lost) {
      hurt = 1;
      shake = 1;
      setup.sounds.blocked();
      if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
      _pop(at, r.isFoe ? 'Too strong!' : 'Drained!', AppColors.danger);
      return;
    }
    absorbRoom = room;
    absorb = 0;
    _countFrom = _hopPower;
    _count = 0;
    final change = _hopChange;
    final good = change >= 0;
    if (r.kind != RoomKind.key && r.kind != RoomKind.door) {
      _pop(
        at,
        change >= 0 ? '+$change' : '$change',
        good ? AppColors.accentMint : AppColors.danger,
      );
    }
    switch (r.kind) {
      case RoomKind.foe || RoomKind.boss:
        setup.sounds.complete(1 + min(3, r.value * 4 ~/ max(1, _hopPower)));
        pulse = 1;
        _burst(at, PowerClimbPainter.foeColor(setup.style.palette, r), 10);
      case RoomKind.potion || RoomKind.scroll:
        setup.sounds.complete(r.kind == RoomKind.scroll ? 4 : 2);
        pulse = 1;
        _burst(at, AppColors.accentMint, 8);
      case RoomKind.trap || RoomKind.curse:
        setup.sounds.blocked();
        hurt = 1;
        shake = 0.5;
      case RoomKind.key || RoomKind.door:
        setup.sounds.tap();
        _burst(at, PowerClimbPainter.gold, 6);
    }
    if (setup.haptics) {
      unawaited(
        good ? HapticFeedback.lightImpact() : HapticFeedback.mediumImpact(),
      );
    }
  }

  void _pop(Offset at, String text, Color color) {
    if (pops.length > 8) pops.removeAt(0);
    pops.add(ClimbPop(at - Offset(0, roomH * 0.45), text, color));
  }

  void _burst(Offset at, Color color, int count) {
    for (var k = 0; k < count; k++) {
      if (sparks.length > 60) sparks.removeAt(0);
      final angle = _fxRandom.nextDouble() * pi * 2;
      final speed = 60 + _fxRandom.nextDouble() * 90;
      sparks.add(ClimbSpark(at, Offset(cos(angle), sin(angle)) * speed, color));
    }
  }

  @override
  String get semanticsSummary => [
    'Power ${run.power}',
    if (run.keys > 0) plural(run.keys, 'key'),
    'boss $_boss',
  ].join(', ');

  /// One node per room: 'Tower 1, floor 2, foe 5, in reach'. A tap
  /// hops there.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (roomW <= 1) return const [];
    return [
      for (var room = 0; room < level.size; room++)
        ArcadeSemanticsNode(
          rect: roomRect(room),
          label: _roomLabel(room),
          onTap: () => tapRoom(room),
        ),
    ];
  }

  String _roomLabel(int room) {
    final r = level.rooms[room];
    final what = switch (r.kind) {
      RoomKind.foe => 'foe ${r.value}',
      RoomKind.boss => 'boss ${r.value}',
      RoomKind.potion => 'potion plus ${r.value}',
      RoomKind.scroll => 'scroll times ${r.value}',
      RoomKind.trap => 'trap minus ${r.value}',
      RoomKind.curse => 'curse, halves power',
      RoomKind.key => 'key',
      RoomKind.door => 'locked door',
    };
    return [
      'Tower ${level.towerOf(room) + 1}, floor ${level.floorOf(room) + 1}',
      if (run.cleared[room]) 'cleared' else what,
      if (heroRoom == room) 'you are here',
      if (run.reachable(room)) 'in reach',
    ].join(', ');
  }

  void _updateStatus() {
    final keys = run.keys > 0 ? ' · Keys ${run.keys}' : '';
    status.value = 'Power ${run.power}$keys · Boss $_boss';
  }

  @override
  bool get isMoving =>
      hop < 1 ||
      absorb < 1 ||
      _count < 1 ||
      _pending != null ||
      [pulse, hurt, shake, wiggle].any((v) => v > 0) ||
      pops.isNotEmpty ||
      sparks.isNotEmpty;

  @override
  void update(double dt) {
    super.update(dt);
    final frame = min(dt, 0.1);
    clock += frame;
    if (hop < 1) {
      if (hop + frame / hopTime >= 1) {
        _land();
      } else {
        hop += frame / hopTime;
      }
    }
    if (absorb < 1) absorb = min(1, absorb + frame / absorbTime);
    if (_count < 1) {
      _count = min(1, _count + frame / absorbTime);
    }
    shownPower = _count >= 1
        ? run.power
        : (_countFrom + (run.power - _countFrom) * _count).round();
    pulse = max(0, pulse - frame * 2.5);
    hurt = max(0, hurt - frame * 1.5);
    shake = max(0, shake - frame * 3);
    wiggle = max(0, wiggle - frame * 2.5);
    for (final pop in pops) {
      pop.age += frame;
    }
    pops.removeWhere((pop) => pop.age > popLife);
    for (final spark in sparks) {
      spark.age += frame;
      spark.at += spark.velocity * frame;
    }
    sparks.removeWhere((spark) => spark.age > sparkLife);
    final pending = _pending;
    if (pending != null && result.value == null) {
      _pendingIn -= frame;
      if (_pendingIn <= 0) finish(pending);
    }
  }

  @override
  void render(Canvas canvas) {
    if (roomW > 1) {
      if (shake > 0 && !setup.reduceMotion) {
        canvas.save();
        final amount = shake * shake * 6;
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
