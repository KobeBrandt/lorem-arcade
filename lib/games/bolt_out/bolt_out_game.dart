import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../ui/color_symbol.dart';
import 'bolt_out_generator.dart';
import 'bolt_out_model.dart';
import 'bolt_out_painter.dart';

/// A bolt in the air, from the board or the tray to a box or the tray.
class BoltFlight {
  BoltFlight(this.bolt, this.from, this.to, this.start, this.onLand);

  final int bolt;
  final Offset Function() from;
  final Offset Function() to;

  /// Clock time it lifts off.
  final double start;
  final void Function() onLand;
}

/// A toolbox as it shows on screen. It lags behind the rules a little,
/// so bolts can fly into it before it leaves.
class BoxView {
  BoxView(this.color, this.born);

  final int color;

  /// Clock time it started to slide in.
  final double born;

  /// Bolt ids that landed in it.
  final List<int> shown = [];

  /// Clock time it started to leave, or null.
  double? leftAt;
}

/// A pivot plate swinging down on its last bolt.
class PlateSwingView {
  PlateSwingView(this.bolt, this.target);

  final int bolt;

  /// Angle it hangs at, in radians.
  final double target;
  double angle = 0;
  double speed = 0;
}

/// Bolt Out: tap bolts to unscrew them. A bolt only comes out when no
/// plate above covers it. It flies into the open toolbox of its color,
/// or into the spare tray when none is open. A box with 3 bolts leaves and
/// the next one comes in, taking matching bolts from the tray. A plate
/// without bolts falls away. Clear every plate; a full tray loses.
///
/// Stars come from the most bolts the tray held at once, see
/// [boltOutStars]. Levels come from [buildBoltOutLevel].
class BoltOutGame extends ArcadeLevelGame with TapCallbacks {
  BoltOutGame(ArcadeSetup setup)
    : this._(setup, buildBoltOutLevel(setup.level));

  BoltOutGame._(super.setup, this.level) : board = BoltOutBoard(level) {
    for (var s = 0; s < boxSlots; s++) {
      final box = board.rack.open[s];
      boxViews[s] = box == null ? null : BoxView(box.color, -1);
    }
    previewIndex = board.rack.next;
    _updateStatus();
  }

  /// Seconds a bolt flies.
  static const double flyTime = 0.28;

  /// Seconds a box takes to leave and to slide in.
  static const double leaveTime = 0.3;
  static const double arriveTime = 0.25;

  /// Seconds a plate takes to fall away.
  static const double fallTime = 0.9;

  /// Seconds for the small effects after the last bolt landed.
  static const double _settleTime = 1;

  /// Widest layout on tablets, in logical pixels.
  static const double maxWidth = 480;

  final BoltOutLevel level;
  final BoltOutBoard board;
  final BoltOutPainter _painter = BoltOutPainter();

  final List<BoxView?> boxViews = List.filled(boxSlots, null);

  /// Bolt id shown in each tray slot.
  final List<int?> trayView = List.filled(traySlots, null);

  /// Index in the box queue of the box shown as next.
  int previewIndex = 0;

  final List<BoltFlight> flights = [];

  /// Plates falling away, with the clock time they started.
  final Map<int, double> falling = {};
  final Map<int, PlateSwingView> swings = {};

  /// Bolt that shook on a blocked tap and when.
  int shakeBolt = -1;
  double shakeAt = -10;

  /// Clock time the locks opened.
  double unlockedAt = -10;

  /// Real time since the start, for animations.
  double clock = 0;

  final List<(double, void Function())> _timers = [];
  final List<double> _slotReady = List.filled(boxSlots, 0);
  final List<double> _slotLastLand = List.filled(boxSlots, 0);
  final List<double> _trayReady = List.filled(traySlots, 0);
  final List<double> _trayLand = List.filled(traySlots, 0);
  double _busyUntil = 0;

  // Screen layout, set in onGameResize.
  Rect boxRow = Rect.zero;
  Rect trayRow = Rect.zero;
  Rect boardRect = Rect.zero;
  double unit = 0;

  @override
  bool get hasProgress => board.boltsOut > 0;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) => tapBolt(int.parse(move));

  @override
  Color backgroundColor() => const Color(0x00000000);

  /// Boxes, tray and gaps around the largest board.
  static const double _fullChrome = 2 * 12 + 96 + 10 + 64 + 16;

  @override
  Size get fullSize => Size(
    maxWidth,
    min(90.0, (maxWidth - 2 * 12) / level.cols) * level.rows + _fullChrome,
  );

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 12.0;
    final width = min(size.x, maxWidth) - pad * 2;
    final left = (size.x - width) / 2;
    final boxH = (size.y * 0.11).clamp(64.0, 96.0);
    final trayH = (size.y * 0.07).clamp(44.0, 64.0);
    boxRow = Rect.fromLTWH(left, pad, width, boxH);
    trayRow = Rect.fromLTWH(left, boxRow.bottom + 10, width, trayH);
    final top = trayRow.bottom + 16;
    final space = Rect.fromLTRB(left, top, left + width, size.y - pad);
    unit = max(
      1.0,
      min(
        90.0,
        min(space.width / level.cols, space.height / max(1, level.rows)),
      ),
    );
    final w = unit * level.cols;
    final h = unit * level.rows;
    boardRect = Rect.fromLTWH(
      space.left + (space.width - w) / 2,
      space.top + max(0.0, (space.height - h) / 2),
      w,
      h,
    );
  }

  /// Screen spot of bolt point ([x], [y]).
  Offset pointAt(int x, int y) => Offset(
    boardRect.left + (x + 0.5) * unit,
    boardRect.top + (y + 0.5) * unit,
  );

  /// Screen rectangle of box [slot] (without the slide).
  Rect boxRect(int slot) {
    final w = boxRow.width * 0.36;
    final gap = boxRow.width * 0.03;
    return Rect.fromLTWH(
      boxRow.left + slot * (w + gap),
      boxRow.top,
      w,
      boxRow.height,
    );
  }

  /// Screen rectangle of the next-box preview.
  Rect get previewRect {
    final r = boxRect(boxSlots - 1);
    final left = r.right + boxRow.width * 0.05;
    final w = boxRow.right - left;
    return Rect.fromLTWH(
      left,
      boxRow.top + boxRow.height * 0.3,
      w,
      boxRow.height * 0.7,
    );
  }

  /// Vertical slide of box [slot] now: up when leaving, down when coming.
  double boxOffset(int slot) {
    final view = boxViews[slot];
    if (view == null) return 0;
    final left = view.leftAt;
    if (left != null) {
      final t = ((clock - left) / leaveTime).clamp(0.0, 1.0);
      return -t * t * (boxRow.height + 20);
    }
    final t = ((clock - view.born) / arriveTime).clamp(0.0, 1.0);
    return (1 - t) * (1 - t) * -(boxRow.height + 20);
  }

  /// Spot of bolt [index] in box [slot].
  Offset boxSpot(int slot, int index) {
    final r = boxRect(slot).shift(Offset(0, boxOffset(slot)));
    final step = r.width / (boltsPerBox + 1);
    return Offset(r.left + step * (index + 1), r.top + r.height * 0.6);
  }

  /// Spot of tray slot [index].
  Offset traySpot(int index) {
    final step = trayRow.width / traySlots;
    return Offset(trayRow.left + step * (index + 0.5), trayRow.center.dy);
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (unit <= 1) return;
    final p = event.canvasPosition.toOffset();
    final x = ((p.dx - boardRect.left) / unit - 0.5).round();
    final y = ((p.dy - boardRect.top) / unit - 0.5).round();
    if (x < 0 || y < 0 || x >= level.cols || y >= level.rows) return;
    if ((pointAt(x, y) - p).distance > unit * 0.6) return;
    final id = board.boltAt(x, y);
    if (id != null) tapBolt(id);
  }

  /// A tap on bolt [id]. Public for tests.
  BoltTap tapBolt(int id) {
    if (result.value != null) return BoltTap.ignored;
    final events = <BoltEvent>[];
    final outcome = board.tap(id, events);
    switch (outcome) {
      case BoltTap.ignored:
        return outcome;
      case BoltTap.blocked:
      case BoltTap.locked:
        shakeBolt = id;
        shakeAt = clock;
        setup.sounds.blocked();
        if (setup.haptics) unawaited(HapticFeedback.selectionClick());
        return outcome;
      case BoltTap.out:
        setup.sounds.tap();
        if (setup.haptics) unawaited(HapticFeedback.lightImpact());
    }
    logMove('$id');
    _play(events);
    _updateStatus();
    if (board.over) {
      if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
      final outcome = board.won
          ? ArcadeResult.won(boltOutStars(board.rack.trayPeak))
          : const ArcadeResult.lost('The spare tray is full');
      _after(max(_busyUntil, clock) + 0.4, () => finish(outcome));
    }
    return outcome;
  }

  /// Turns the events of one tap into timed animations.
  void _play(List<BoltEvent> events) {
    final now = clock;
    for (final e in events) {
      switch (e) {
        case PlateFell(:final plate):
          falling[plate] = now;
          swings.remove(plate);
          setup.sounds.whoosh();
        case PlateSwing(:final plate, :final bolt):
          swings[plate] = PlateSwingView(bolt, _hangAngle(plate, bolt));
        case LocksOpened():
          unlockedAt = now;
        case BoltToBox(:final bolt, :final slot, :final index):
          final b = level.bolts[bolt];
          final start = max(now, _slotReady[slot] - flyTime * 0.5);
          _fly(bolt, () => pointAt(b.x, b.y), slot, index, start);
        case BoltToTray(:final bolt, :final tray):
          final b = level.bolts[bolt];
          final start = max(now, _trayReady[tray]);
          final land = start + flyTime;
          _trayLand[tray] = land;
          _busyUntil = max(_busyUntil, land);
          flights.add(
            BoltFlight(
              bolt,
              () => pointAt(b.x, b.y),
              () => traySpot(tray),
              start,
              () => trayView[tray] = bolt,
            ),
          );
        case TrayToBox(:final bolt, :final tray, :final slot, :final index):
          final start = max(
            max(now, _trayLand[tray]),
            _slotReady[slot] - flyTime * 0.5,
          );
          _trayReady[tray] = start;
          _after(start, () {
            if (trayView[tray] == bolt) trayView[tray] = null;
          });
          _fly(bolt, () => traySpot(tray), slot, index, start);
        case BoxDone(:final slot):
          final at = max(now, _slotLastLand[slot]);
          _after(at, () {
            boxViews[slot]?.leftAt = clock;
            setup.sounds.complete(1);
            if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
          });
          _slotReady[slot] = at + leaveTime;
          _busyUntil = max(_busyUntil, _slotReady[slot]);
        case BoxArrive(:final slot, :final color):
          final at = max(now, _slotReady[slot]);
          _after(at, () {
            boxViews[slot] = BoxView(color, clock);
            previewIndex++;
          });
          _slotReady[slot] = at + arriveTime;
          _busyUntil = max(_busyUntil, _slotReady[slot]);
      }
    }
  }

  void _fly(
    int bolt,
    Offset Function() from,
    int slot,
    int index,
    double start,
  ) {
    final land = start + flyTime;
    _slotLastLand[slot] = max(_slotLastLand[slot], land);
    _busyUntil = max(_busyUntil, land);
    flights.add(
      BoltFlight(
        bolt,
        from,
        () => boxSpot(slot, index),
        start,
        () => boxViews[slot]?.shown.add(bolt),
      ),
    );
  }

  /// Angle that puts the middle of [plate] straight under bolt [bolt].
  double _hangAngle(int plate, int bolt) {
    final p = level.plates[plate];
    final b = level.bolts[bolt];
    final cx = (p.x0 + p.x1) / 2 - b.x;
    final cy = (p.y0 + p.y1) / 2 - b.y;
    if (cx.abs() < 0.01 && cy.abs() < 0.01) return 0.6;
    final now = atan2(cy, cx);
    var turn = pi / 2 - now;
    while (turn > pi) {
      turn -= 2 * pi;
    }
    while (turn < -pi) {
      turn += 2 * pi;
    }
    return turn;
  }

  void _after(double at, void Function() action) => _timers.add((at, action));

  @override
  String get semanticsSummary {
    final rack = board.rack;
    final next = rack.nextColor;
    return [
      '${board.boltsOut} of ${level.bolts.length} bolts out',
      'tray ${rack.trayCount} of $traySlots',
      for (final box in rack.open)
        if (box != null)
          '${colorSymbolName(box.color)} box ${box.bolts.length} of '
              '$boltsPerBox',
      if (next != null) 'next box ${colorSymbolName(next)}',
    ].join(', ');
  }

  /// One node per bolt still in: 'Circle bolt, row 2, column 3, free'.
  /// A tap unscrews it.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (unit <= 1) return const [];
    return [
      for (var id = 0; id < level.bolts.length; id++)
        if (!board.removed[id]) _boltNode(id),
    ];
  }

  ArcadeSemanticsNode _boltNode(int id) {
    final b = level.bolts[id];
    final name = colorSymbolName(b.color);
    return ArcadeSemanticsNode(
      rect: Rect.fromCenter(
        center: pointAt(b.x, b.y),
        width: unit,
        height: unit,
      ),
      label: [
        '${name[0].toUpperCase()}${name.substring(1)} bolt',
        cellName(b.y, b.x),
        if (b.key) 'key bolt',
        if (board.isLocked(id))
          'locked'
        else if (board.covered(id))
          'covered'
        else
          'free',
      ].join(', '),
      onTap: () => tapBolt(id),
    );
  }

  void _updateStatus() {
    status.value =
        'Bolts ${board.boltsOut}/${level.bolts.length} · '
        'Tray ${board.rack.trayCount}/$traySlots';
  }

  @override
  bool get isMoving =>
      flights.isNotEmpty ||
      falling.isNotEmpty ||
      _timers.isNotEmpty ||
      clock < _busyUntil + _settleTime;

  @override
  bool get hasGlow => board.rack.trayCount >= traySlots - 1;

  @override
  void update(double dt) {
    super.update(dt);
    tick(min(dt, 0.1));
  }

  /// Moves the animations on by [dt] seconds. Public for tests.
  void tick(double dt) {
    clock += dt;
    for (final f in flights.where((f) => clock >= f.start + flyTime)) {
      f.onLand();
    }
    flights.removeWhere((f) => clock >= f.start + flyTime);
    if (_timers.isNotEmpty) {
      _timers.sort((a, b) => a.$1.compareTo(b.$1));
      while (_timers.isNotEmpty && _timers.first.$1 <= clock) {
        _timers.removeAt(0).$2();
      }
    }
    falling.removeWhere((_, t) => clock - t > fallTime);
    for (final s in swings.values) {
      // A damped spring toward the hanging angle.
      s.speed += ((s.target - s.angle) * 60 - s.speed * 7) * dt;
      s.angle += s.speed * dt;
    }
    for (var s = 0; s < boxSlots; s++) {
      final v = boxViews[s];
      final left = v?.leftAt;
      if (left != null && clock - left >= leaveTime) {
        boxViews[s] = null;
      }
    }
  }

  @override
  void render(Canvas canvas) {
    if (unit > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
