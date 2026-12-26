import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../arcade/finger_drags.dart';
import '../../arcade/puzzle_tools.dart';
import '../../arcade/pass_and_play.dart';
import '../../arcade/play_clock.dart';
import 'isle_link_board.dart';
import 'isle_link_generator.dart';
import 'isle_link_painter.dart';

/// Isle Link: link numbered islands with bridges. Every island needs as
/// many bridges as its number, a pair of islands holds at most two
/// bridges, bridges run straight and never cross, and in the end all
/// islands form one group.
///
/// Drag from an island toward a neighbour, or tap the water between two
/// islands, to step their bridges 0 -> 1 -> 2 -> 0. A bridge that would
/// cross another is not built; a bridge onto a full island turns it red.
/// Both count as a mistake, and stars come from the mistakes, see
/// [isleLinkStars]. There is no way to lose.
///
/// Levels are endless; [generateIsleLinkPuzzle] builds each from its
/// level number, so the same level is always the same puzzle.
class IsleLinkGame extends ArcadeLevelGame
    with DragCallbacks, FingerDrags, TapCallbacks, PuzzleTools, PlayClock
    implements TurnGame {
  IsleLinkGame(ArcadeSetup setup)
    : this.withPuzzle(setup, isleLinkPuzzles.of(setup.level));

  /// A game on a given [puzzle] instead of the level's. For tests.
  IsleLinkGame.withPuzzle(super.setup, IsleLinkPuzzle puzzle)
    : board = IsleLinkBoard(puzzle) {
    _mapCells();
    _updateStatus();
  }

  /// Widest grid on tablets, in logical pixels.
  static const double maxGridSize = 520;

  /// A drag must go this far from the island, in cells, to pick an edge.
  static const double dragReach = 0.35;

  final IsleLinkBoard board;
  final IsleLinkPainter _painter = IsleLinkPainter();

  IsleLinkPuzzle get puzzle => board.puzzle;

  bool _touched = false;

  /// Grid rectangle on screen and the size of one cell.
  Rect gridRect = Rect.zero;
  double cell = 0;

  /// Real time since the start, for pulses.
  double clock = 0;

  /// Island the current drag started on, or null.
  int? dragIsland;

  /// Edge the current drag points at, or -1.
  int dragEdge = -1;

  /// Edge of the last refused crossing and a flash that fades 1 to 0.
  int flashEdge = -1;
  double flash = 0;

  int? _pointer;
  Offset _dragFrom = Offset.zero;

  /// Horizontal and vertical edge running over each water cell, or -1.
  late final List<int> _hEdgeAt;
  late final List<int> _vEdgeAt;

  @override
  bool get hasProgress => _touched;

  @override
  TurnScore get turnScore => SolveRun.timed(
    slips: board.mistakes,
    seconds: playTime,
    countIn: mistakesIn,
  );

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    if (!playToolMove(move)) cycleEdge(int.parse(move));
  }

  @override
  Object takeSnapshot() => board.snapshot();

  @override
  void restoreSnapshot(Object snapshot) => board.restore(snapshot as List<int>);

  @override
  (int, String)? applyHint() {
    final e = board.hint();
    if (e == null) return null;
    _touched = true;
    final edge = puzzle.edges[e];
    return (
      e,
      '${plural(board.bridgesOn(e), 'bridge')} between '
          '${_islandName(edge.a)} and ${_islandName(edge.b)}',
    );
  }

  @override
  Rect hintRect(int spot) {
    final edge = puzzle.edges[spot];
    return Rect.fromPoints(
      islandCenter(edge.a),
      islandCenter(edge.b),
    ).inflate(cell / 2);
  }

  @override
  void afterTool() {
    _updateStatus();
    _checkSolved();
  }

  void _checkSolved() {
    if (!board.solved) return;
    setup.sounds.complete(3);
    if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
    finish(ArcadeResult.won(capStars(isleLinkStars(board.mistakes))));
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  void _mapCells() {
    final n = puzzle.size;
    _hEdgeAt = List.filled(n * n, -1);
    _vEdgeAt = List.filled(n * n, -1);
    for (var e = 0; e < puzzle.edges.length; e++) {
      final map = puzzle.edges[e].horizontal ? _hEdgeAt : _vEdgeAt;
      for (final (row, col) in puzzle.cellsOf(e)) {
        map[row * n + col] = e;
      }
    }
  }

  @override
  Size get fullSize => const Size.square(maxGridSize + 2 * 24);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 24.0;
    final side = min(maxGridSize, min(size.x, size.y) - pad * 2);
    cell = max(1.0, side / puzzle.size);
    final w = cell * puzzle.size;
    gridRect = Rect.fromLTWH((size.x - w) / 2, (size.y - w) / 2, w, w);
  }

  /// Screen center of a cell.
  Offset cellCenter(int row, int col) => Offset(
    gridRect.left + (col + 0.5) * cell,
    gridRect.top + (row + 0.5) * cell,
  );

  /// Screen center of an island.
  Offset islandCenter(int island) =>
      cellCenter(puzzle.islands[island].row, puzzle.islands[island].col);

  /// The island whose center is nearest to [point], within 0.75 cell.
  int? islandNear(Offset point) {
    int? best;
    var bestDist = cell * 0.75;
    for (var i = 0; i < puzzle.islands.length; i++) {
      final d = (islandCenter(i) - point).distance;
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    return best;
  }

  // ---------------------------------------------------------------- input

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null || result.value != null || cell <= 1) return;
    final point = event.localPosition.toOffset();
    final island = islandNear(point);
    if (island == null) return;
    _pointer = event.pointerId;
    _dragFrom = point;
    dragIsland = island;
    dragEdge = -1;
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (event.pointerId != _pointer) return;
    final to = fingerOf(event);
    dragEdge = (to - _dragFrom).distance < cell * dragReach
        ? -1
        : edgeToward(dragIsland!, to);
  }

  /// The edge from [island] in the main direction of [point], or -1
  /// when [point] is still on the island or no neighbour lies that way.
  int edgeToward(int island, Offset point) {
    final delta = point - islandCenter(island);
    if (delta.distance < cell * dragReach) return -1;
    return delta.dx.abs() >= delta.dy.abs()
        ? puzzle.edgeFrom(island, 0, delta.dx.sign.toInt())
        : puzzle.edgeFrom(island, delta.dy.sign.toInt(), 0);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId != _pointer) return;
    final edge = dragEdge;
    _endDrag();
    if (edge >= 0) cycleEdge(edge);
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    // First, as Flame ends the drag on a cancel, and that would play it.
    if (event.pointerId == _pointer) {
      _endDrag();
    }
    super.onDragCancel(event);
  }

  void _endDrag() {
    _pointer = null;
    dragIsland = null;
    dragEdge = -1;
  }

  @override
  void onTapUp(TapUpEvent event) {
    final point = event.localPosition.toOffset();
    final edge = edgeAt(point);
    if (edge >= 0) {
      cycleEdge(edge);
      return;
    }
    final island = islandNear(point);
    if (island != null) showWays(island);
  }

  /// Water that lights up after a tap on an island: a bridge can go there.
  List<int> ways = const [];

  /// Strength of that light, 1 down to 0.
  double waysGlow = 0;

  /// Lights up where [island] can take a bridge. Public for tests.
  void showWays(int island) {
    if (result.value != null) return;
    ways = [
      for (final edge in puzzle.edgesOf[island])
        if (board.canAdd(edge)) edge,
    ];
    waysGlow = 1;
    setup.sounds.tap();
  }

  /// The edge whose water is under [point], or -1. Where a row and a
  /// column edge meet, a built one wins, else the one whose line is
  /// nearer to the tap.
  int edgeAt(Offset point) {
    if (cell <= 1 || !gridRect.contains(point)) return -1;
    final col = ((point.dx - gridRect.left) / cell).floor();
    final row = ((point.dy - gridRect.top) / cell).floor();
    final index = row * puzzle.size + col;
    final h = _hEdgeAt[index], v = _vEdgeAt[index];
    if (h < 0 || v < 0) return max(h, v);
    if (board.bridgesOn(h) > 0) return h;
    if (board.bridgesOn(v) > 0) return v;
    final center = cellCenter(row, col);
    return (point.dy - center.dy).abs() <= (point.dx - center.dx).abs() ? h : v;
  }

  /// Steps the bridges of [edge]. Public for tests.
  IsleLinkOutcome cycleEdge(int edge) {
    if (result.value != null) return IsleLinkOutcome.ignored;
    final before = takeSnapshot();
    final outcome = board.cycle(edge);
    switch (outcome) {
      case IsleLinkOutcome.ignored:
        return outcome;
      case IsleLinkOutcome.added:
        setup.sounds.tap();
        if (setup.haptics) unawaited(HapticFeedback.lightImpact());
      case IsleLinkOutcome.removed:
        setup.sounds.whoosh();
        if (setup.haptics) unawaited(HapticFeedback.selectionClick());
      case IsleLinkOutcome.over:
      case IsleLinkOutcome.crossed:
        setup.sounds.blocked();
        if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
    }
    if (outcome == IsleLinkOutcome.crossed) {
      flashEdge = edge;
      flash = 1;
    }
    _touched = true;
    logMove('$edge');
    // A crossing was not built, so there is nothing to undo.
    if (outcome != IsleLinkOutcome.crossed) remember(before);
    _updateStatus();
    _checkSolved();
    return outcome;
  }

  void _updateStatus() {
    final mistakes = 'Mistakes ${board.mistakes}';
    final groups = board.groups;
    if (board.allSatisfied && groups > 1) {
      status.value = 'Numbers met, but $groups groups: link them · $mistakes';
      return;
    }
    status.value =
        'Isles ${board.satisfiedCount}/${puzzle.islands.length} · $mistakes';
  }

  @override
  String get semanticsSummary => [
    '${board.satisfiedCount} of ${puzzle.islands.length} islands done',
    if (board.groups > 1) '${board.groups} groups',
    plural(board.mistakes, 'mistake'),
  ].join(', ');

  String _islandName(int i) {
    final island = puzzle.islands[i];
    return 'island ${island.need} at '
        '${cellName(island.row, island.col).toLowerCase()}';
  }

  /// One node per island (read only) and one per pair of islands that a
  /// bridge can link; a tap on that one steps its bridges.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    return [
      for (var i = 0; i < puzzle.islands.length; i++)
        ArcadeSemanticsNode(
          rect: Rect.fromCenter(
            center: islandCenter(i),
            width: cell,
            height: cell,
          ),
          label: [
            'Island ${puzzle.islands[i].need}',
            cellName(puzzle.islands[i].row, puzzle.islands[i].col),
            'has ${plural(board.countAt(i), 'bridge')}',
            if (board.isOver(i))
              'too many'
            else if (board.countAt(i) == puzzle.islands[i].need)
              'done',
          ].join(', '),
        ),
      for (var e = 0; e < puzzle.edges.length; e++) _edgeNode(e),
    ];
  }

  ArcadeSemanticsNode _edgeNode(int e) {
    final edge = puzzle.edges[e];
    final from = islandCenter(edge.a), to = islandCenter(edge.b);
    final span = Rect.fromPoints(from, to);
    // A strip along the water between the islands, a cell wide; half a
    // cell where another strip crosses it, so both can be found.
    final half = puzzle.crossings[e].isEmpty ? cell / 2 : cell / 4;
    final rect = edge.horizontal
        ? Rect.fromLTRB(
            span.left + cell / 2,
            span.top - half,
            span.right - cell / 2,
            span.top + half,
          )
        : Rect.fromLTRB(
            span.left - half,
            span.top + cell / 2,
            span.left + half,
            span.bottom - cell / 2,
          );
    return ArcadeSemanticsNode(
      rect: rect,
      label:
          'Water between ${_islandName(edge.a)} and ${_islandName(edge.b)}, '
          '${plural(board.bridgesOn(e), 'bridge')}',
      onTap: () => cycleEdge(e),
    );
  }

  @override
  bool get isMoving => flash > 0 || hintGlow > 0 || waysGlow > 0;

  @override
  void update(double dt) {
    super.update(dt);
    final step = min(dt, 0.1);
    clock += step;
    if (flash > 0) flash = max(0, flash - step * 1.5);
    if (waysGlow > 0) waysGlow = max(0, waysGlow - step);
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
