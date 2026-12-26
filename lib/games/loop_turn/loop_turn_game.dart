import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../arcade/puzzle_tools.dart';
import '../../arcade/pass_and_play.dart';
import '../../arcade/play_clock.dart';
import 'loop_turn_board.dart';
import 'loop_turn_generator.dart';
import 'loop_turn_painter.dart';

/// Loop Turn: tap tiles to turn them a quarter clockwise until every line
/// end meets another one and no loose end is left.
///
/// Later levels add locked tiles, a power source every tile must connect
/// to, and pairs of tiles that turn together. Any closed layout wins, not
/// only the generated one. Stars come from the taps against the par, see
/// [loopTurnStars]. There is no way to lose.
class LoopTurnGame extends ArcadeLevelGame
    with TapCallbacks, PuzzleTools, PlayClock
    implements TurnGame {
  LoopTurnGame(super.setup)
    : board = LoopTurnBoard(generateLoopTurnPuzzle(setup.level)) {
    final n = board.masks.length;
    spin = List.filled(n, 0);
    glow = [for (var i = 0; i < n; i++) _glowTarget(i)];
    _updateStatus();
  }

  /// Largest cell on tablets, in logical pixels.
  static const double maxCell = 96;

  /// Seconds the finish wave plays before the result card.
  static const double finishDelay = 1.4;

  final LoopTurnBoard board;
  final LoopTurnPainter _painter = LoopTurnPainter();

  /// Quarter turns per cell still to animate; drawn turned back by it.
  late final List<double> spin;

  /// Glow per cell, 0 to 1, easing toward closed or lit.
  late final List<double> glow;

  /// Real time since the start.
  double clock = 0;

  /// [clock] when the board was solved, or null.
  double? solvedAt;

  /// Cell the finish wave starts from.
  int waveFrom = 0;

  Rect gridRect = Rect.zero;
  double cell = 0;

  @override
  bool get hasProgress => board.taps > 0 && result.value == null;

  @override
  TurnScore get turnScore =>
      SolveRun.timed(slips: board.taps, seconds: playTime, countIn: tapsIn);

  @override
  bool get clockRuns => solvedAt == null;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    if (playToolMove(move)) return;
    final index = int.parse(move);
    tapCell(index ~/ board.cols, index % board.cols);
  }

  int _lastHint = 0;

  @override
  bool get toolsOpen => super.toolsOpen && solvedAt == null;

  @override
  Object takeSnapshot() => board.snapshot();

  @override
  void restoreSnapshot(Object snapshot) {
    board.restore(snapshot as ({List<int> masks, int taps}));
    spin.fillRange(0, spin.length, 0);
  }

  @override
  (int, String)? applyHint() {
    final hint = board.hint();
    if (hint == null) return null;
    _lastHint = hint.index;
    for (final i in board.turnedBy(hint.index)) {
      spin[i] += hint.turns;
    }
    final at = cellName(hint.index ~/ board.cols, hint.index % board.cols);
    return (
      hint.index,
      'tile at ${at.toLowerCase()} turned ${plural(hint.turns, 'time')}',
    );
  }

  @override
  Rect hintRect(int spot) => Rect.fromLTWH(
    gridRect.left + (spot % board.cols) * cell,
    gridRect.top + (spot ~/ board.cols) * cell,
    cell,
    cell,
  );

  @override
  void afterTool() {
    _updateStatus();
    _checkSolved(_lastHint);
  }

  /// Starts the finish wave from [index] when the board is solved.
  void _checkSolved(int index) {
    if (!board.solved) return;
    solvedAt = clock;
    waveFrom = board.puzzle.hasSource ? board.puzzle.source : index;
    toolsTick.value++;
    setup.sounds.whoosh();
    if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Size get fullSize =>
      Size(board.cols * maxCell + 2 * 16, board.rows * maxCell + 2 * 16);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 16.0;
    final c = min(
      maxCell,
      min((size.x - pad * 2) / board.cols, (size.y - pad * 2) / board.rows),
    );
    cell = max(1.0, c);
    final w = cell * board.cols, h = cell * board.rows;
    gridRect = Rect.fromLTWH((size.x - w) / 2, (size.y - h) / 2, w, h);
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (cell <= 1) return;
    final p = event.canvasPosition.toOffset();
    if (!gridRect.contains(p)) return;
    final col = ((p.dx - gridRect.left) / cell).floor();
    final row = ((p.dy - gridRect.top) / cell).floor();
    tapCell(row, col);
  }

  /// A tap on the tile at [row], [col]. Public for tests.
  LoopTapOutcome tapCell(int row, int col) {
    if (solvedAt != null || result.value != null) {
      return LoopTapOutcome.ignored;
    }
    final before = takeSnapshot();
    final outcome = board.tap(row, col);
    switch (outcome) {
      case LoopTapOutcome.ignored:
        return outcome;
      case LoopTapOutcome.blocked:
        setup.sounds.blocked();
        if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
        return outcome;
      case LoopTapOutcome.turned:
        for (final i in board.turnedBy(row * board.cols + col)) {
          spin[i] += 1;
        }
        setup.sounds.tap();
        if (setup.haptics) unawaited(HapticFeedback.selectionClick());
    }
    final index = row * board.cols + col;
    logMove('$index');
    remember(before);
    _updateStatus();
    _checkSolved(index);
    return outcome;
  }

  double _glowTarget(int i) {
    if (board.masks[i] == 0) return 0;
    if (board.puzzle.hasSource) return board.lit[i] ? 1 : 0;
    return board.closed[i] ? 1 : 0;
  }

  void _updateStatus() {
    final b = board;
    final parts = ['Taps ${b.taps}/${b.par}', 'Open ends ${b.openEnds}'];
    if (b.puzzle.hasSource) parts.add('Lit ${b.litCount}/${b.tileCount}');
    status.value = parts.join(' · ');
  }

  static const List<String> _sides = ['up', 'right', 'down', 'left'];

  @override
  String get semanticsSummary {
    final b = board;
    return [
      '${b.taps} taps, par ${b.par}',
      plural(b.openEnds, 'open end'),
      if (b.puzzle.hasSource) '${b.litCount} of ${b.tileCount} tiles lit',
    ].join(', ');
  }

  /// One node per tile: 'Row 1, column 2, curve, up joined, right open'.
  /// A tap turns it a quarter clockwise.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    return [
      for (var i = 0; i < board.masks.length; i++)
        if (board.masks[i] != 0)
          ArcadeSemanticsNode(
            rect: Rect.fromLTWH(
              gridRect.left + (i % board.cols) * cell,
              gridRect.top + (i ~/ board.cols) * cell,
              cell,
              cell,
            ),
            label: _tileLabel(i),
            onTap: () => tapCell(i ~/ board.cols, i % board.cols),
          ),
    ];
  }

  String _tileLabel(int i) {
    final mask = board.masks[i];
    final ends = loopEnds(mask);
    final shape = switch (ends) {
      1 => 'end',
      2 => loopIsCurve(mask) ? 'curve' : 'straight',
      3 => 'T',
      _ => 'cross',
    };
    final puzzle = board.puzzle;
    return [
      cellName(i ~/ board.cols, i % board.cols),
      shape,
      for (var side = 0; side < 4; side++)
        if (mask & (1 << side) != 0)
          '${_sides[side]} ${board.joined(i, side) ? 'joined' : 'open'}',
      if (puzzle.locked.contains(i)) 'locked',
      if (puzzle.source == i) 'power source',
      if (puzzle.hasSource && board.lit[i]) 'lit',
      if (puzzle.pairOf(i) >= 0) 'turns with ${_partnerName(i)}',
    ].join(', ');
  }

  String _partnerName(int i) {
    final (a, b) = board.puzzle.pairs[board.puzzle.pairOf(i)];
    final other = a == i ? b : a;
    return cellName(other ~/ board.cols, other % board.cols).toLowerCase();
  }

  @override
  bool get isMoving =>
      hintGlow > 0 ||
      solvedAt != null ||
      spin.any((s) => s > 0) ||
      [for (var i = 0; i < glow.length; i++) (glow[i] - _glowTarget(i)).abs()]
          .any((gap) => gap > 0.01);

  @override
  bool get hasGlow => board.puzzle.hasSource;

  @override
  void update(double dt) {
    super.update(dt);
    final step = min(dt, 0.1);
    clock += step;
    final ease = 1 - exp(-step * 16);
    final glowEase = 1 - exp(-step * 8);
    for (var i = 0; i < spin.length; i++) {
      spin[i] -= spin[i] * ease;
      if (spin[i] < 0.01) spin[i] = 0;
      glow[i] += (_glowTarget(i) - glow[i]) * glowEase;
    }
    final at = solvedAt;
    if (at != null && clock - at >= finishDelay) {
      finish(ArcadeResult.won(capStars(loopTurnStars(board.taps, board.par))));
    }
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
