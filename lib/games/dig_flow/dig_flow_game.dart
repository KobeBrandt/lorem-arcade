import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../arcade/finger_drags.dart';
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
///
/// In Zen ([ArcadeSetup.zen]) a pour that goes wrong (lava in a cup or
/// too little water) is not lost: the field goes back to its start, so
/// the player can dig again.
class DigFlowGame extends ArcadeLevelGame
    with DragCallbacks, FingerDrags, TapCallbacks {
  DigFlowGame(super.setup) : level = buildDigFlowLevel(setup.level) {
    grid = level.grid.copy();
    _updateStatus();
  }

  /// Simulation steps per second.
  static const double stepsPerSecond = 36;

  final DigFlowLevel level;
  late FlowGrid grid;

  /// Times Zen put the field back after a pour went wrong.
  int zenResets = 0;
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

  /// The finger that digs. Others are ignored until it lifts.
  int? _pointer;
  int _milestone = 0;

  int get digLeft => max(0, level.budget - dug);

  bool get opened => grid.opened;

  @override
  bool get isRealTime => true;

  /// Settled sand behind a closed valve waits for a finger.
  @override
  bool get isMoving => opened || !grid.settled;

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

  Point<double> _toCell(Offset p) =>
      Point((p.dx - fieldRect.left) / cell, (p.dy - fieldRect.top) / cell);

  /// True when [p] in cell units is on the tank.
  bool onTank(Point<double> p) =>
      p.x >= level.tankLeft - 1 &&
      p.x <= level.tankRight + 2 &&
      p.y <= level.tankBottom + 2;

  @override
  void onTapUp(TapUpEvent event) {
    if (cell <= 1) return;
    if (onTank(_toCell(event.canvasPosition.toOffset()))) openValve();
  }

  @override
  void pauseEngine() {
    super.pauseEngine();
    _endStroke();
  }

  void _endStroke() {
    _pointer = null;
    brush = null;
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null || cell <= 1) return;
    _pointer = event.pointerId;
    _blockedThisStroke = false;
    final p = _toCell(event.canvasPosition.toOffset());
    brush = p;
    digStroke(p, p);
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    final from = brush;
    if (event.pointerId != _pointer || from == null) return;
    final to = _toCell(fingerOf(event));
    brush = to;
    digStroke(from, to);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId == _pointer) _endStroke();
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    if (event.pointerId == _pointer) _endStroke();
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
        if (setup.haptics) unawaited(HapticFeedback.selectionClick());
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
    if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
    _updateStatus();
  }

  @override
  void update(double dt) {
    super.update(dt);
    final frame = setup.frame(dt, 0.1);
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
      if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
      _lose('Lava reached the cup');
      return;
    }
    if (!opened) return;
    if (!grid.settled && grid.count(Tile.water) > 0) return;
    if (_met) {
      if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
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
      _lose('Not enough water reached the cup');
    }
  }

  /// Loses the level, or in Zen puts the field back to its start.
  void _lose(String reason) {
    if (!setup.zen) {
      finish(ArcadeResult.lost(reason));
      return;
    }
    zenResets++;
    grid = level.grid.copy();
    digger = null;
    dug = 0;
    _milestone = 0;
    _accumulator = 0;
    setup.sounds.whoosh();
    _updateStatus();
  }

  void _cheer() {
    final share = grid.collected / max(1, level.needTotal);
    final step = min(4, (share * 4).floor());
    if (step <= _milestone) return;
    _milestone = step;
    setup.sounds.complete(step);
    if (setup.haptics) unawaited(HapticFeedback.lightImpact());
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

  // ------------------------------------------------------- screen reader

  /// 'left', 'middle' or 'right' for column [x].
  static String sideOf(num x) => x < FlowGrid.cols / 3
      ? 'left'
      : (x < FlowGrid.cols * 2 / 3 ? 'middle' : 'right');

  /// [name] when the field holds [tile], else null.
  String? _hazard(int tile, String name) {
    final n = grid.count(tile);
    return n == 0 ? null : name;
  }

  @override
  String get semanticsSummary {
    final tankX = (level.tankLeft + level.tankRight) / 2;
    final hazards = [
      _hazard(Tile.lava, 'lava'),
      _hazard(Tile.rock, 'rock'),
      _hazard(Tile.loose, 'loose sand'),
      _hazard(Tile.sponge, 'sponges'),
    ].whereType<String>();
    return [
      'Dig $digLeft left',
      'tank top ${sideOf(tankX)}, '
          '${opened ? 'valve open' : 'valve closed'}',
      for (var g = 0; g < level.cups.length; g++) _cupWords(g),
      if (hazards.isNotEmpty) 'in the sand: ${hazards.join(', ')}',
      if (opened && grid.count(Tile.water) > 0) 'water flowing',
    ].join(', ');
  }

  String _cupWords(int g) {
    final cup = level.cups[g];
    final rowsDown = cup.top - level.tankBottom;
    return 'cup${level.cups.length > 1 ? ' ${g + 1}' : ''} '
        '${sideOf(cup.x)}, ${plural(rowsDown, 'row')} below the tank, '
        'water ${min(grid.goalTotals[g], level.need[g])} of ${level.need[g]}';
  }

  Rect _cellsRect(num left, num top, num right, num bottom) => Rect.fromLTRB(
    fieldRect.left + left * cell,
    fieldRect.top + top * cell,
    fieldRect.left + right * cell,
    fieldRect.top + bottom * cell,
  );

  // Digging by taps: the field is split into spots, and a tap digs a
  // straight tunnel from the digger to the spot.
  static const int spotCols = 7;
  static const int spotRows = 10;
  static const int _spotWidth = flowCols ~/ spotCols;
  static const int _spotHeight = flowRows ~/ spotRows;

  /// Where the last tap dug, in cell units, or null before the first.
  Point<double>? digger;

  static Point<double> spotCenter(int row, int col) =>
      Point((col + 0.5) * _spotWidth, (row + 0.5) * _spotHeight);

  /// Digs from the [digger] to [to], or only there on the first tap.
  void digTo(Point<double> to) {
    if (result.value != null) return;
    _blockedThisStroke = false;
    digStroke(digger ?? to, to);
    digger = to;
  }

  /// Moves the digger without digging, to start another tunnel.
  void moveDigger(Point<double> to) {
    digger = to;
    setup.sounds.tap();
  }

  /// What is in the spot, the most important first.
  String _spotWords(int row, int col) {
    final found = <int>{
      for (var y = row * _spotHeight; y < (row + 1) * _spotHeight; y++)
        for (var x = col * _spotWidth; x < (col + 1) * _spotWidth; x++)
          grid.at(x, y),
    };
    final words = [
      for (final (tile, name) in const [
        (Tile.lava, 'lava'),
        (Tile.metal, 'wall'),
        (Tile.rock, 'rock'),
        (Tile.stone, 'stone'),
        (Tile.sponge, 'sponge'),
        (Tile.soaked, 'full sponge'),
        (Tile.water, 'water'),
        (Tile.empty, 'tunnel'),
        (Tile.loose, 'loose sand'),
      ])
        if (found.contains(tile)) name,
    ];
    final here = digger == spotCenter(row, col) ? ', digger here' : '';
    return '${cellName(row, col)}, '
        '${words.isEmpty ? 'sand' : words.join(' and ')}$here';
  }

  bool _isFree(Point<double> spot) =>
      !onTank(spot) &&
      !level.cups.any((c) => (spot.x - c.x).abs() <= 3 && spot.y >= c.top);

  List<ArcadeSemanticsNode> get _spotNodes => [
    for (var row = 0; row < spotRows; row++)
      for (var col = 0; col < spotCols; col++)
        if (_isFree(spotCenter(row, col)))
          ArcadeSemanticsNode(
            rect: _cellsRect(
              col * _spotWidth,
              row * _spotHeight,
              (col + 1) * _spotWidth,
              (row + 1) * _spotHeight,
            ),
            label: _spotWords(row, col),
            onTap: () => digTo(spotCenter(row, col)),
            onLongPress: () => moveDigger(spotCenter(row, col)),
          ),
  ];

  /// Spots of sand (a tap digs a tunnel there from the last spot, a long
  /// press starts a new one), the tank (a tap opens the valve) and the
  /// cups (a tap digs to the opening).
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    return [
      ..._spotNodes,
      ArcadeSemanticsNode(
        rect: _cellsRect(
          level.tankLeft,
          0,
          level.tankRight + 1,
          level.tankBottom + 1,
        ),
        label: opened
            ? 'Tank, valve open'
            : 'Tank, valve closed, tap to open. First tap spots from here to '
                  'the cup to dig a tunnel',
        onTap: opened ? null : openValve,
      ),
      for (var g = 0; g < level.cups.length; g++)
        ArcadeSemanticsNode(
          rect: _cellsRect(
            level.cups[g].x - 2,
            level.cups[g].top,
            level.cups[g].x + 3,
            FlowGrid.rows - 1,
          ),
          label:
              'Cup${level.cups.length > 1 ? ' ${g + 1}' : ''}, water '
              '${min(grid.goalTotals[g], level.need[g])} of ${level.need[g]}'
              '${opened ? '' : ', tap to dig to it'}',
          onTap: opened ? null : () => digTo(level.cups[g].mouth),
        ),
    ];
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
