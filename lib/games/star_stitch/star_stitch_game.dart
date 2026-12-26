import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../arcade/finger_drags.dart';
import 'star_stitch_board.dart';
import 'star_stitch_level.dart';
import 'star_stitch_painter.dart';

/// Star Stitch, a secret hub game: link every star of a small night sky
/// into one constellation, in one line of side-by-side steps.
///
/// Tap (or drag onto) a star next to the open end of the line to stitch
/// it in. Tap a linked star to make it the line end again; that is a
/// step back. Later levels add an end star the line must finish on and
/// numbered stars to link in order. Stars come from the step backs, see
/// [stitchStars]. There is no way to lose.
///
/// Every level is a walk that never crosses itself, see
/// [buildStitchLevel], so every level can be won.
class StarStitchGame extends ArcadeLevelGame
    with TapCallbacks, DragCallbacks, FingerDrags {
  StarStitchGame(ArcadeSetup setup)
    : this._(setup, buildStitchLevel(setup.level));

  StarStitchGame._(super.setup, this.level) : board = StitchBoard(level) {
    _updateStatus();
  }

  /// Widest grid on tablets, in logical pixels.
  static const double maxGridSize = 520;

  /// Space around the grid, in logical pixels.
  static const double gridPadding = 24;

  final StitchLevel level;
  final StitchBoard board;
  final StitchPainter _painter = StitchPainter();

  bool _touched = false;
  int? _dragPointer;

  /// The cell under the dragging finger, so resting on it acts once.
  int? _dragCell;

  /// Grid rectangle on screen and the size of one cell.
  Rect gridRect = Rect.zero;
  double cell = 0;

  /// Real time since the start, for the twinkle and the pulse.
  double clock = 0;

  @override
  bool get hasProgress => _touched;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    final cell = int.parse(move.substring(1));
    move.startsWith(_dragMove) ? _dragTo(cell) : tapCell(cell);
  }

  static const String _tapMove = 't';
  static const String _dragMove = 'o';

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Size get fullSize => const Size.square(maxGridSize + 2 * gridPadding);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    final fitW = (size.x - gridPadding * 2) / level.cols;
    final fitH = (size.y - gridPadding * 2) / level.rows;
    cell = max(1.0, min(maxGridSize / level.cols, min(fitW, fitH)));
    final w = cell * level.cols, h = cell * level.rows;
    gridRect = Rect.fromLTWH((size.x - w) / 2, (size.y - h) / 2, w, h);
  }

  /// Centre of [index] on screen.
  Offset cellCenter(int index) => Offset(
    gridRect.left + (level.colOf(index) + 0.5) * cell,
    gridRect.top + (level.rowOf(index) + 0.5) * cell,
  );

  /// The cell under [point], or null outside the grid.
  int? cellAt(Offset point) {
    if (cell <= 1 || !gridRect.contains(point)) return null;
    final col = ((point.dx - gridRect.left) / cell).floor();
    final row = ((point.dy - gridRect.top) / cell).floor();
    if (col >= level.cols || row >= level.rows) return null;
    return row * level.cols + col;
  }

  @override
  void onTapUp(TapUpEvent event) {
    final hit = cellAt(event.localPosition.toOffset());
    if (hit != null) tapCell(hit);
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_dragPointer != null) return;
    _dragPointer = event.pointerId;
    _dragCell = null;
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (event.pointerId != _dragPointer) return;
    final hit = cellAt(fingerOf(event));
    if (hit == _dragCell) return;
    _dragCell = hit;
    if (hit != null && hit != board.head) _dragTo(hit);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId == _dragPointer) _dragPointer = null;
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    if (event.pointerId == _dragPointer) _dragPointer = null;
  }

  /// A tap on [index]. Public for tests and the screen reader.
  StitchMove tapCell(int index) {
    if (result.value != null) return StitchMove.ignored;
    return _apply(board.tap(index), '$_tapMove$index');
  }

  void _dragTo(int index) {
    if (result.value != null) return;
    _apply(board.dragOver(index), '$_dragMove$index');
  }

  StitchMove _apply(StitchMove move, String code) {
    switch (move) {
      case StitchMove.ignored:
        return move;
      case StitchMove.linked:
        setup.sounds.complete(1 + min(board.linkedCount ~/ 6, 3));
        if (setup.haptics) unawaited(HapticFeedback.selectionClick());
      case StitchMove.steppedBack:
        setup.sounds.tap();
        if (setup.haptics) unawaited(HapticFeedback.lightImpact());
      case StitchMove.blocked:
        setup.sounds.blocked();
        if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
    }
    _touched = true;
    logMove(code);
    _updateStatus();
    if (board.solved) {
      if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
      finish(ArcadeResult.won(stitchStars(board.stepBacks)));
    }
    return move;
  }

  void _updateStatus() {
    status.value =
        'Stars ${board.linkedCount}/${board.starCount} · '
        'Step backs ${board.stepBacks}';
  }

  @override
  String get semanticsSummary {
    final next = board.nextNumber;
    return [
      '${board.linkedCount} of ${board.starCount} stars linked',
      plural(board.stepBacks, 'step back'),
      'line ends at ${cellName(level.rowOf(board.head), level.colOf(board.head))}',
      if (next != null) 'next numbered star is ${level.numberOf(next)}',
    ].join(', ');
  }

  /// One node per star: 'Row 2, column 3, star 1, next to the line end'.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    final sorted = level.stars.toList()..sort();
    return [
      for (final index in sorted)
        ArcadeSemanticsNode(
          rect: Rect.fromCenter(
            center: cellCenter(index),
            width: cell,
            height: cell,
          ),
          label: _cellLabel(index),
          onTap: () => tapCell(index),
        ),
    ];
  }

  String _cellLabel(int index) {
    final number = level.numberOf(index);
    final kind = index == level.start
        ? 'start star'
        : index == level.end
        ? 'end star'
        : number > 0
        ? 'star $number'
        : 'star';
    final state = index == board.head
        ? 'line end'
        : board.isLinked(index)
        ? 'linked'
        : level.adjacent(index, board.head)
        ? 'next to the line end'
        : 'free';
    return '${cellName(level.rowOf(index), level.colOf(index))}, $kind, $state';
  }

  @override
  bool get isMoving => false;

  @override
  void update(double dt) {
    super.update(dt);
    clock += min(dt, 0.1);
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
