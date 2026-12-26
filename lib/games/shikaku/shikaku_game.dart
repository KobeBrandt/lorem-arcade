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
import 'shikaku_board.dart';
import 'shikaku_levels.dart';
import 'shikaku_painter.dart';

/// Shikaku: split the grid into rectangles. Each rectangle holds exactly
/// one number, and its area equals that number.
///
/// Drag from one cell to another to draw a rectangle; it replaces the
/// rectangles it overlaps. Tap a rectangle to remove it, or tap a free 1
/// to draw a single cell. A rectangle that breaks the rules stays on the
/// board in red and counts as a mistake. There is no way to lose; the
/// level is won when valid rectangles cover every cell.
///
/// Stars come from the mistakes, see [shikakuStars].
class ShikakuGame extends ArcadeLevelGame
    with DragCallbacks, FingerDrags, TapCallbacks, PuzzleTools, PlayClock
    implements TurnGame {
  ShikakuGame(super.setup) : puzzle = buildShikakuPuzzle(setup.level) {
    board = ShikakuBoard(puzzle);
    _updateStatus();
  }

  /// Largest cell side in logical pixels, so tablets do not get huge cells.
  static const double maxCell = 64;

  final ShikakuPuzzle puzzle;
  late final ShikakuBoard board;
  final ShikakuPainter _painter = ShikakuPainter();

  /// Grid rectangle on screen and the side of one cell.
  Rect gridRect = Rect.zero;
  double cell = 0;

  /// The rectangle being dragged, or null.
  ShikakuRect? preview;

  /// The last drawn rectangle and a glow that fades from 1 to 0.
  PlacedRect? lastPlaced;
  double placeGlow = 0;

  int? _pointer;
  (int, int)? _dragStart;

  /// Whether the drag has been outside its first cell.
  bool _dragLeftStart = false;

  @override
  bool get hasProgress => board.drawn > 0;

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
    if (playToolMove(move)) return;
    final args = move.substring(1).split(' ').map(int.parse).toList();
    if (move.startsWith(_removeMove)) {
      tapCell(args[0], args[1]);
    } else {
      draw(ShikakuRect(args[0], args[1], args[2], args[3]));
    }
  }

  static const String _drawMove = 'd';
  static const String _removeMove = 'x';

  @override
  Object takeSnapshot() => board.snapshot();

  @override
  void restoreSnapshot(Object snapshot) =>
      board.restore(snapshot as List<PlacedRect>);

  @override
  (int, String)? applyHint() {
    final index = board.hint();
    if (index == null) return null;
    corner = null;
    final r = puzzle.solution[index];
    return (
      index,
      '${r.width} by ${r.height} rectangle from '
          '${cellName(r.top, r.left).toLowerCase()}',
    );
  }

  @override
  Rect hintRect(int spot) {
    final r = puzzle.solution[spot];
    return cellRect(
      r.left,
      r.top,
    ).expandToInclude(cellRect(r.right - 1, r.bottom - 1));
  }

  @override
  void afterTool() {
    _updateStatus();
    if (board.isSolved) _win();
  }

  void _win() {
    if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
    finish(ArcadeResult.won(capStars(shikakuStars(board.mistakes))));
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Size get fullSize =>
      Size(puzzle.cols * maxCell + 2 * 16, puzzle.rows * maxCell + 2 * 16);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 16.0;
    cell = max(
      1.0,
      min(
        maxCell,
        min((size.x - pad * 2) / puzzle.cols, (size.y - pad * 2) / puzzle.rows),
      ),
    );
    final w = cell * puzzle.cols;
    final h = cell * puzzle.rows;
    gridRect = Rect.fromLTWH((size.x - w) / 2, (size.y - h) / 2, w, h);
  }

  /// Screen rectangle of a cell, for tests and the painter.
  Rect cellRect(int col, int row) => Rect.fromLTWH(
    gridRect.left + col * cell,
    gridRect.top + row * cell,
    cell,
    cell,
  );

  /// The cell under [point], or null outside the grid. With [clamp] a
  /// point outside snaps to the nearest cell.
  (int, int)? cellAt(Offset point, {bool clamp = false}) {
    if (cell <= 1) return null;
    final col = ((point.dx - gridRect.left) / cell).floor();
    final row = ((point.dy - gridRect.top) / cell).floor();
    if (clamp) {
      return (col.clamp(0, puzzle.cols - 1), row.clamp(0, puzzle.rows - 1));
    }
    if (col < 0 || row < 0 || col >= puzzle.cols || row >= puzzle.rows) {
      return null;
    }
    return (col, row);
  }

  // ---------------------------------------------------------------- input

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null || result.value != null) return;
    final start = cellAt(event.localPosition.toOffset());
    if (start == null) return;
    _pointer = event.pointerId;
    _dragStart = start;
    _dragLeftStart = false;
    preview = ShikakuRect.spanning(start.$1, start.$2, start.$1, start.$2);
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (event.pointerId != _pointer) return;
    final start = _dragStart!;
    final end = cellAt(fingerOf(event), clamp: true)!;
    if (end != start) _dragLeftStart = true;
    preview = ShikakuRect.spanning(start.$1, start.$2, end.$1, end.$2);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId != _pointer) return;
    final rect = preview;
    final leftStart = _dragLeftStart;
    _endDrag();
    if (rect == null) return;
    if (rect.width > 1 || rect.height > 1) {
      draw(rect);
    } else if (!leftStart) {
      // A tap with a shaky finger. Dragging back to the start cancels.
      tapCell(rect.left, rect.top);
    }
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
    _dragStart = null;
    preview = null;
  }

  @override
  void onTapUp(TapUpEvent event) {
    final hit = cellAt(event.localPosition.toOffset());
    if (hit != null) tapCell(hit.$1, hit.$2);
  }

  /// A tap on a cell: removes the rectangle there, or draws a single cell
  /// on a free 1. Other free cells ignore taps, so a stray tap is never a
  /// mistake.
  void tapCell(int col, int row) {
    if (result.value != null) return;
    final before = takeSnapshot();
    if (board.removeAt(col, row) != null) {
      logMove('$_removeMove$col $row');
      remember(before);
      setup.sounds.whoosh();
      if (setup.haptics) unawaited(HapticFeedback.selectionClick());
      _updateStatus();
      return;
    }
    if (puzzle.clueAt(col, row) == 1) draw(ShikakuRect(col, row, 1, 1));
  }

  /// Draws [rect] on the board, replacing what it overlaps.
  void draw(ShikakuRect rect) {
    if (result.value != null || !puzzle.fits(rect)) return;
    remember(takeSnapshot());
    logMove('$_drawMove${rect.left} ${rect.top} ${rect.width} ${rect.height}');
    final outcome = board.place(rect);
    lastPlaced = outcome.placed;
    placeGlow = 1;
    if (outcome.solved) {
      setup.sounds.complete(3);
      _updateStatus();
      _win();
      return;
    }
    if (outcome.placed.valid) {
      setup.sounds.tap();
      if (setup.haptics) unawaited(HapticFeedback.lightImpact());
    } else {
      setup.sounds.blocked();
      if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
    }
    _updateStatus();
  }

  void _updateStatus() {
    status.value =
        'Cells ${board.doneCells}/${puzzle.cellCount} · '
        'Mistakes ${board.mistakes}';
  }

  /// First corner of a rectangle a screen reader user is drawing with
  /// two taps, or null.
  (int, int)? corner;

  /// A screen reader tap on a cell. Without a corner it removes the
  /// rectangle there, draws a free 1, or sets the first corner; with a
  /// corner it draws the rectangle from the corner to this cell.
  void semanticsTap(int col, int row) {
    final from = corner;
    corner = null;
    if (from != null) {
      if (from != (col, row)) {
        draw(ShikakuRect.spanning(from.$1, from.$2, col, row));
      }
      return;
    }
    if (board.at(col, row) != null || puzzle.clueAt(col, row) == 1) {
      tapCell(col, row);
      return;
    }
    corner = (col, row);
  }

  @override
  String get semanticsSummary {
    final from = corner;
    return [
      '${board.doneCells} of ${puzzle.cellCount} cells covered',
      plural(board.mistakes, 'mistake'),
      if (from != null)
        'corner set at ${cellName(from.$2, from.$1).toLowerCase()}, '
            'tap the opposite corner',
    ].join(', ');
  }

  /// One node per cell: 'Row 1, column 2, number 4, free'.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    return [
      for (var row = 0; row < puzzle.rows; row++)
        for (var col = 0; col < puzzle.cols; col++)
          ArcadeSemanticsNode(
            rect: cellRect(col, row),
            label: _cellLabel(col, row),
            onTap: () => semanticsTap(col, row),
          ),
    ];
  }

  String _cellLabel(int col, int row) {
    final clue = puzzle.clueAt(col, row);
    final placed = board.at(col, row);
    final r = placed?.rect;
    return [
      cellName(row, col),
      if (clue > 0) 'number $clue',
      if (r == null)
        'free'
      else
        'in a ${r.width} by ${r.height} rectangle'
            '${placed!.valid ? '' : ' that breaks the rules'}',
      if (corner == (col, row)) 'corner',
    ].join(', ');
  }

  @override
  bool get isMoving => placeGlow > 0 || hintGlow > 0;

  @override
  bool get hasGlow => false;

  @override
  void update(double dt) {
    super.update(dt);
    if (placeGlow > 0) placeGlow = max(0, placeGlow - min(dt, 0.1) * 2.5);
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
