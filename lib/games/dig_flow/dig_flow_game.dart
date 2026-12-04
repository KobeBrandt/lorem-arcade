import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import 'dig_flow_levels.dart';
import 'dig_flow_model.dart';
import 'dig_flow_painter.dart';

/// Dig Flow: drag through packed sand to dig tunnels, then tap the tank
/// to open its valve and let the water run down to the dry cups.
///
/// Every dug cell costs one from the dig meter. Rock, stone, metal and
/// sponges can not be dug; loose sand slumps into tunnels below it. Water
/// resting on dry sand slowly soaks in, sponges drink it and lava turns
/// it to stone. Lava in a cup loses the level.
///
/// Once the valve is open and the flow settles, the level is won when
/// every cup holds the water it needs. Stars: one for winning, one for
/// digging at most [DigFlowLevel.par] cells, one for at least
/// [DigFlowLevel.great] water in the cups.
class DigFlowGame extends ArcadeLevelGame with DragCallbacks, TapCallbacks {
  DigFlowGame(super.setup) : level = buildDigFlowLevel(setup.level) {
    grid = level.grid.copy();
    _updateStatus();
  }

  /// Simulation steps per second.
  static const double stepsPerSecond = 36;

  final DigFlowLevel level;
  late final FlowGrid grid;
  final DigFlowPainter _painter = DigFlowPainter();

  /// Cells dug so far.
  int dug = 0;

  /// Field rectangle on screen and the size of one cell.
  Rect fieldRect = Rect.zero;
  double cell = 0;

  /// Real time since the start, for shimmer and pulses.
  double clock = 0;

  /// Brush position in cell units while a finger is down.
  Point<double>? brush;

  double _accumulator = 0;
  double _lastDigSound = -1;
  bool _blockedThisStroke = false;
  int _milestone = 0;

  int get digLeft => max(0, level.budget - dug);

  bool get opened => grid.opened;

  @override
  bool get isRealTime => true;

  @override
  bool get hasProgress => dug > 0 || opened;

  @override
  Color backgroundColor() => const Color(0x00000000);

  bool get _met {
    for (var g = 0; g < level.need.length; g++) {
      if (grid.goalTotals[g] < level.need[g]) return false;
    }
    return true;
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 10.0;
    cell = max(
      1.0,
      min(
        (size.x - pad * 2) / FlowGrid.cols,
        (size.y - pad * 2) / FlowGrid.rows,
      ),
    );
    final w = cell * FlowGrid.cols;
    final h = cell * FlowGrid.rows;
    fieldRect = Rect.fromLTWH((size.x - w) / 2, (size.y - h) / 2, w, h);
  }

  Point<double> _toCell(Vector2 p) =>
      Point((p.x - fieldRect.left) / cell, (p.y - fieldRect.top) / cell);

  /// True when [p] in cell units is on the tank.
  bool onTank(Point<double> p) =>
      p.x >= level.tankLeft - 1 &&
      p.x <= level.tankRight + 2 &&
      p.y <= level.tankBottom + 2;

  @override
  void onTapUp(TapUpEvent event) {
    if (cell <= 1) return;
    if (onTank(_toCell(event.canvasPosition))) openValve();
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (cell <= 1) return;
    _blockedThisStroke = false;
    final p = _toCell(event.canvasPosition);
    brush = p;
    digStroke(p, p);
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    final from = brush;
    if (from == null || cell <= 1) return;
    final to = _toCell(event.canvasEndPosition);
    brush = to;
    digStroke(from, to);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    brush = null;
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    brush = null;
  }

  /// Digs from [a] to [b] in cell units. Public for tests.
  void digStroke(Point<double> a, Point<double> b) {
    if (result.value != null) return;
    final out = grid.digLine(a, b, limit: digLeft);
    dug += out.dug;
    if (out.dug > 0) {
      if (clock - _lastDigSound > 0.12) {
        _lastDigSound = clock;
        setup.sounds.tap();
        if (setup.haptics) HapticFeedback.selectionClick();
      }
      _updateStatus();
    }
    final stuck = out.hitHard || (out.dug == 0 && digLeft == 0);
    if (stuck && !_blockedThisStroke) {
      _blockedThisStroke = true;
      setup.sounds.blocked();
    }
  }

  /// Opens the tank. Public for tests.
  void openValve() {
    if (opened || result.value != null) return;
    grid.openValves();
    setup.sounds.whoosh();
    if (setup.haptics) HapticFeedback.mediumImpact();
    _updateStatus();
  }

  @override
  void update(double dt) {
    super.update(dt);
    final frame = min(dt, 0.1);
    clock += frame;
    if (result.value != null) return;
    _accumulator += frame;
    const stepTime = 1 / stepsPerSecond;
    while (_accumulator >= stepTime && result.value == null) {
      _accumulator -= stepTime;
      tick();
    }
  }

  /// One fixed simulation step and the checks after it. Public for tests.
  @visibleForTesting
  void tick() {
    if (result.value != null) return;
    final before = grid.collected;
    grid.step();
    if (grid.collected != before) {
      _cheer();
      _updateStatus();
    }
    if (grid.lavaInGoal) {
      if (setup.haptics) HapticFeedback.heavyImpact();
      finish(const ArcadeResult.lost('Lava reached the cup'));
      return;
    }
    if (!opened) return;
    if (!grid.settled && grid.count(Tile.water) > 0) return;
    if (_met) {
      if (setup.haptics) HapticFeedback.heavyImpact();
      finish(
        ArcadeResult.won(
          digFlowStars(
            dug: dug,
            par: level.par,
            collected: grid.collected,
            great: level.great,
          ),
        ),
      );
    } else {
      finish(const ArcadeResult.lost('Not enough water reached the cup'));
    }
  }

  void _cheer() {
    final share = grid.collected / max(1, level.needTotal);
    final step = min(4, (share * 4).floor());
    if (step <= _milestone) return;
    _milestone = step;
    setup.sounds.complete(step);
    if (setup.haptics) HapticFeedback.lightImpact();
  }

  void _updateStatus() {
    final water = [
      for (var g = 0; g < level.need.length; g++)
        '${min(grid.goalTotals[g], level.need[g])}/${level.need[g]}',
    ].join(' + ');
    final hint = opened
        ? ''
        : (dug == 0 ? ' · Drag to dig' : ' · Tap the tank');
    status.value = 'Dig $digLeft · Water $water$hint';
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
