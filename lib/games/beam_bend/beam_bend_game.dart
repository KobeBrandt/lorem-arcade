import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../arcade/finger_drags.dart';
import '../../arcade/game_keys.dart';
import '../../arcade/puzzle_tools.dart';
import '../../game/game_feedback.dart';
import 'beam_bend_board.dart';
import 'beam_bend_generator.dart';
import 'beam_bend_painter.dart';

/// Beam Bend: bend the light of the emitters onto every target with
/// mirrors, splitters and filters from the tray.
///
/// Pick a piece in the tray and tap an open cell to put it down; tap it
/// again to flip it (a filter goes back to the tray instead). Long-press
/// a piece, or drag it off the grid, to send it back; drag it to another
/// cell to move it. Rotatable fixed pieces flip on a tap, locked ones do
/// not move. Every place, flip, move and removal is one move; stars
/// compare the moves with the level's par, see [starsFor]. The level is
/// won as soon as every target gets the right light and dark targets get
/// none. There is no way to lose.
class BeamBendGame extends ArcadeLevelGame
    with TapCallbacks, DragCallbacks, FingerDrags, PuzzleTools {
  BeamBendGame(super.setup)
    : board = BeamBoard(generateBeamPuzzle(setup.level)) {
    slots = board.trayCounts.keys.toList();
    selected = slots.isEmpty ? null : slots.first;
    _lit = board.litCount;
    _updateStatus();
  }

  /// Largest cell side in logical pixels, so tablets do not get huge cells.
  static const double maxCell = 72;

  final BeamBoard board;
  final BeamBendPainter _painter = BeamBendPainter();

  /// Tray slots, one per piece kind, in display order.
  late final List<BeamPiece> slots;

  /// The tray slot new pieces come from.
  BeamPiece? selected;

  /// Grid rectangle on screen and the side of one cell.
  Rect gridRect = Rect.zero;
  double cell = 0;

  /// Tray rectangles, one per slot.
  List<Rect> slotRects = const [];

  /// Real time since the start, for the beam shimmer.
  double clock = 0;

  /// A glow that fades from 1 to 0 after a target lights up.
  double litGlow = 0;

  /// What is being dragged: a placed piece's cell, or a tray slot.
  int? dragCell;
  BeamPiece? dragSlot;
  Offset? dragAt;

  int? _pointer;
  final Set<int> _longPressed = {};
  int _lit = 0;

  BeamPuzzle get puzzle => board.puzzle;

  @override
  bool get hasProgress => board.moves > 0;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    if (playToolMove(move)) return;
    final args = move.substring(1).split(' ').map(int.parse).toList();
    switch (move[0]) {
      case _placeMove:
        selected = slots[args[1]];
        tapCell(args[0]);
      case _tapMove:
        tapCell(args[0]);
      case _takeMove:
        removePiece(args[0]);
      case _carryMove:
        dropPiece(args[0], args[1]);
    }
  }

  static const String _placeMove = 'p';
  static const String _tapMove = 't';
  static const String _takeMove = 'r';
  static const String _carryMove = 'm';

  @override
  Object takeSnapshot() => board.snapshot();

  @override
  void restoreSnapshot(Object snapshot) {
    board.restore(snapshot as BeamSnapshot);
    _lit = board.litCount;
  }

  @override
  (int, String)? applyHint() {
    final index = board.hint();
    if (index == null) return null;
    final piece = board.pieceAt(index);
    final at = cellName(puzzle.rowOf(index), puzzle.colOf(index)).toLowerCase();
    return (
      index,
      piece == null ? 'piece taken from $at' : '${_pieceWords(piece)} at $at',
    );
  }

  @override
  Rect hintRect(int spot) => cellRect(spot);

  @override
  void afterTool() => _showLight();

  /// Celebrates newly lit targets, updates the counters and ends a solved
  /// level.
  void _showLight() {
    final lit = board.litCount;
    if (lit > _lit) {
      litGlow = 1;
      setup.sounds.complete(min(lit, 4));
      if (setup.haptics) unawaited(HapticFeedback.lightImpact());
    }
    _lit = lit;
    _updateStatus();
    if (!board.solved) return;
    if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
    finish(ArcadeResult.won(capStars(starsFor(board.moves, puzzle.par))));
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  /// Height of the largest tray.
  static const double _fullTray = 112;

  @override
  Size get fullSize => Size(
    puzzle.size * maxCell + 2 * 16,
    puzzle.size * maxCell + 3 * 16 + _fullTray,
  );

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 16.0;
    final n = puzzle.size;
    final trayH = (size.y * 0.16).clamp(72.0, 112.0);
    cell = max(
      1.0,
      min(maxCell, min((size.x - pad * 2) / n, (size.y - trayH - pad * 3) / n)),
    );
    final w = cell * n;
    final top = max(pad, (size.y - trayH - pad - w) / 2);
    gridRect = Rect.fromLTWH((size.x - w) / 2, top, w, w);
    final slotSide = min(
      trayH - 8,
      (size.x - pad * 2) / max(1, slots.length) - 8,
    );
    final rowW = slots.length * (slotSide + 8) - 8;
    final trayTop = gridRect.bottom + pad + (trayH - slotSide) / 2;
    slotRects = [
      for (var i = 0; i < slots.length; i++)
        Rect.fromLTWH(
          (size.x - rowW) / 2 + i * (slotSide + 8),
          trayTop,
          slotSide,
          slotSide,
        ),
    ];
  }

  /// Screen rectangle of a cell index.
  Rect cellRect(int index) => Rect.fromLTWH(
    gridRect.left + puzzle.colOf(index) * cell,
    gridRect.top + puzzle.rowOf(index) * cell,
    cell,
    cell,
  );

  /// The cell under [point], or null outside the grid.
  int? cellAt(Offset point) {
    if (cell <= 1 || !gridRect.contains(point)) return null;
    final col = ((point.dx - gridRect.left) / cell).floor();
    final row = ((point.dy - gridRect.top) / cell).floor();
    if (col < 0 || row < 0 || col >= puzzle.size || row >= puzzle.size) {
      return null;
    }
    return row * puzzle.size + col;
  }

  /// The tray slot under [point], or null.
  BeamPiece? slotAt(Offset point) {
    for (var i = 0; i < slotRects.length; i++) {
      if (slotRects[i].inflate(4).contains(point)) return slots[i];
    }
    return null;
  }

  // ---------------------------------------------------------------- input

  @override
  void onLongTapDown(TapDownEvent event) {
    final index = cellAt(event.canvasPosition.toOffset());
    if (index == null || !board.placed.containsKey(index)) return;
    _longPressed.add(event.pointerId);
    removePiece(index);
  }

  @override
  void onTapUp(TapUpEvent event) {
    if (_longPressed.remove(event.pointerId)) return;
    final point = event.canvasPosition.toOffset();
    final slot = slotAt(point);
    if (slot != null) {
      selectSlot(slot);
      return;
    }
    final index = cellAt(point);
    if (index != null) tapCell(index);
  }

  @override
  void onTapCancel(TapCancelEvent event) {
    _longPressed.remove(event.pointerId);
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null || result.value != null) return;
    final point = event.canvasPosition.toOffset();
    final index = cellAt(point);
    final slot = slotAt(point);
    if (index != null && board.placed.containsKey(index)) {
      dragCell = index;
    } else if (slot != null && board.left(slot) > 0) {
      dragSlot = slot;
    } else {
      return;
    }
    _pointer = event.pointerId;
    dragAt = point;
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (event.pointerId != _pointer) return;
    dragAt = fingerOf(event);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId != _pointer) return;
    final at = dragAt;
    final from = dragCell;
    final slot = dragSlot;
    _endDrag();
    if (at == null) return;
    final to = cellAt(at);
    if (from != null) {
      dropPiece(from, to);
    } else if (slot != null && to != null) {
      selected = slot;
      if (board.pieceAt(to) == null) {
        tapCell(to);
      } else {
        setup.sounds.blocked();
      }
    }
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    // First, as Flame ends the drag on a cancel, and that would play it.
    if (event.pointerId == _pointer) _endDrag();
    super.onDragCancel(event);
  }

  void _endDrag() {
    _pointer = null;
    dragCell = null;
    dragSlot = null;
    dragAt = null;
  }

  // -------------------------------------------------------------- actions

  /// Picks the tray slot new pieces come from.
  void selectSlot(BeamPiece slot) {
    if (result.value != null) return;
    selected = slot;
    if (board.left(slot) > 0) {
      setup.sounds.tap();
      if (setup.haptics) unawaited(HapticFeedback.selectionClick());
    } else {
      setup.sounds.blocked();
    }
  }

  /// A tap on cell [index]: flips the piece there, or puts down a piece
  /// of the selected kind on an open cell. Public for tests.
  BeamMove tapCell(int index) {
    if (result.value != null) return BeamMove.ignored;
    if (board.pieceAt(index) != null) {
      final before = takeSnapshot();
      final move = board.tapPiece(index);
      if (move == BeamMove.ignored) setup.sounds.blocked();
      return _after(move, before, '$_tapMove$index');
    }
    if (!puzzle.isOpen(index)) return BeamMove.ignored;
    final kind = _pieceToPlace();
    if (kind == null) {
      setup.sounds.blocked();
      if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
      return BeamMove.ignored;
    }
    selected = kind;
    final before = takeSnapshot();
    return _after(
      board.place(index, kind),
      before,
      '$_placeMove$index ${slots.indexOf(kind)}',
    );
  }

  /// The selected slot, or the first one with pieces left once it is
  /// empty.
  BeamPiece? _pieceToPlace() {
    final current = selected;
    if (current != null && board.left(current) > 0) return current;
    for (final slot in slots) {
      if (board.left(slot) > 0) return slot;
    }
    return null;
  }

  /// Sends the placed piece on [index] back to the tray. Public for tests.
  BeamMove removePiece(int index) {
    if (result.value != null) return BeamMove.ignored;
    final before = takeSnapshot();
    return _after(board.remove(index), before, '$_takeMove$index');
  }

  /// Drops the piece dragged from [from] on [to]; off the grid (null) it
  /// goes back to the tray. Public for tests.
  BeamMove dropPiece(int from, int? to) {
    if (result.value != null) return BeamMove.ignored;
    if (to == null) return removePiece(from);
    if (to == from) return BeamMove.ignored;
    final before = takeSnapshot();
    final move = board.move(from, to);
    if (move == BeamMove.ignored) setup.sounds.blocked();
    return _after(move, before, '$_carryMove$from $to');
  }

  BeamMove _after(BeamMove move, Object before, String code) {
    if (move == BeamMove.ignored) return move;
    logMove(code);
    remember(before);
    if (move == BeamMove.removed) {
      setup.sounds.whoosh();
    } else {
      setup.sounds.tap();
    }
    if (setup.haptics) unawaited(HapticFeedback.selectionClick());
    _showLight();
    return move;
  }

  static const List<String> _dirs = ['up', 'right', 'down', 'left'];

  static String _tint(int color) =>
      color == beamWhite ? 'white' : 'tint $color';

  static String _pieceWords(BeamPiece piece) => switch (piece.kind) {
    BeamPieceKind.mirror => 'mirror ${piece.slash ? 'slash' : 'backslash'}',
    BeamPieceKind.splitter => 'splitter ${piece.slash ? 'slash' : 'backslash'}',
    BeamPieceKind.filter => '${_tint(piece.color)} filter',
  };

  @override
  String get semanticsSummary => [
    '${board.litCount} of ${puzzle.litGoal} targets lit',
    '${board.moves} moves, par ${puzzle.par}',
    if (selected != null) 'placing ${_pieceWords(selected!)}',
  ].join(', ');

  /// Nodes for every cell (a tap places or flips, a long press takes a
  /// piece back) and the tray slots (a tap picks one).
  @override
  List<KeyHelp> get keyHelp => const [KeyHelp('Backspace', 'Remove a piece')];

  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    return [
      for (var i = 0; i < puzzle.cellCount; i++)
        ArcadeSemanticsNode(
          rect: cellRect(i),
          label: _cellLabel(i),
          onTap: () => tapCell(i),
          onLongPress: board.placed.containsKey(i)
              ? () => removePiece(i)
              : null,
        ),
      for (var s = 0; s < slots.length && s < slotRects.length; s++)
        ArcadeSemanticsNode(
          rect: slotRects[s],
          label:
              'Tray: ${_pieceWords(slots[s])}, ${board.left(slots[s])} left'
              '${selected == slots[s] ? ', picked' : ''}',
          onTap: () => selectSlot(slots[s]),
        ),
    ];
  }

  String _cellLabel(int i) {
    final trace = board.trace;
    final emitter = puzzle.emitterAt(i);
    final need = puzzle.targets[i];
    final piece = board.pieceAt(i);
    final fixed = puzzle.fixed[i];
    final light = trace.hits[i] ?? const <int>{};
    return [
      cellName(puzzle.rowOf(i), puzzle.colOf(i)),
      if (puzzle.walls.contains(i)) 'wall',
      if (emitter != null)
        '${_tint(emitter.color)} light shining ${_dirs[emitter.dir]}',
      if (need != null)
        switch (need) {
          targetDark => 'dark target',
          targetAny => 'target',
          _ => '${_tint(need)} target',
        },
      if (need != null && light.isNotEmpty)
        'gets ${light.map(_tint).join(' and ')} light',
      if (need != null) trace.satisfied(i, need) ? 'done' : 'not done',
      if (piece != null)
        '${fixed == null ? '' : (fixed.rotatable ? 'fixed, turns, ' : 'fixed, ')}'
            '${_pieceWords(piece)}',
      if (need == null && piece == null && trace.visited.contains(i))
        'light passes',
      if (puzzle.isOpen(i) && piece == null && need == null) 'open',
    ].join(', ');
  }

  void _updateStatus() {
    status.value =
        'Lit ${board.litCount}/${puzzle.litGoal} · '
        'Moves ${board.moves} · Par ${puzzle.par}';
  }

  @override
  bool get isMoving => litGlow > 0 || hintGlow > 0;

  @override
  void update(double dt) {
    super.update(dt);
    final step = min(dt, 0.1);
    clock += step;
    if (litGlow > 0) litGlow = max(0, litGlow - step * 1.5);
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
