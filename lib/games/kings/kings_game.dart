import 'dart:async';
import 'dart:math';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../arcade/arcade_level_game.dart';
import '../../arcade/game_keys.dart';
import '../../arcade/puzzle_tools.dart';
import '../../arcade/tool_button.dart';
import '../../arcade/pass_and_play.dart';
import '../../arcade/play_clock.dart';
import 'kings_board.dart';
import 'kings_generator.dart';
import 'kings_painter.dart';

/// Kings: place one king in every row, every column and every colored
/// region. No two kings may touch, not even diagonally.
///
/// A tap puts a king on a cell or takes it off. Every cell a standing
/// king rules out gets a cross on its own. A king on a crossed cell still
/// goes down, turns red and counts as a mistake; taking a king off counts
/// as a mistake too. Stars come from the mistakes, see [kingsStars]. The level is won as soon as all kings
/// stand and every rule holds. There is no way to lose.
///
/// Levels are endless; [generateKingsPuzzle] builds each from its level
/// number, so the same level is always the same puzzle.
///
/// Remix levels ([isKingsRemix]) borrow Glyph Glow's checked moves: the
/// same puzzle, but a king off the solution is a slip that crosses the
/// cell out and costs like a mistake, see [KingsBoard.checked].
class KingsGame extends ArcadeLevelGame
    with TapCallbacks, PuzzleTools, PlayClock
    implements TurnGame {
  KingsGame(super.setup)
    : board = KingsBoard(
        generateKingsPuzzle(setup.level),
        checked: isKingsRemix(setup.level),
      ) {
    _updateStatus();
  }

  /// Widest grid on tablets, in logical pixels.
  static const double maxGridSize = 520;

  final KingsBoard board;
  final KingsPainter _painter = KingsPainter();

  bool _touched = false;

  /// Grid rectangle on screen and the size of one cell.
  Rect gridRect = Rect.zero;
  double cell = 0;

  /// Real time since the start, for the clash pulse.
  double clock = 0;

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
    if (playToolMove(move)) return;
    if (move.startsWith(_noteMove)) {
      final index = int.parse(move.substring(_noteMove.length));
      toggleNote(index ~/ board.size, index % board.size);
      return;
    }
    final index = int.parse(move);
    tapCell(index ~/ board.size, index % board.size);
  }

  /// In front of the cell in the move of a note.
  static const String _noteMove = 'n';

  /// True while a tap writes a note in place of a king.
  bool notesOn = false;

  /// Turns the notes on or off.
  void toggleNotes() {
    if (!toolsOpen) return;
    notesOn = !notesOn;
    setup.sounds.tap();
    toolsTick.value++;
  }

  @override
  Widget buildControls(BuildContext context) => PuzzleToolBar(
    game: this,
    leading: (_) => ToolButton(
      icon: Icons.edit_note_rounded,
      label: notesOn ? context.l10n.notesOn : context.l10n.notesOff,
      enabled: toolsOpen,
      selected: notesOn,
      onPressed: toggleNotes,
    ),
  );

  @override
  List<KeyHelp> get keyHelp => [KeyHelp('N', (l) => l.keyNotes)];

  @override
  bool handleKey(LogicalKeyboardKey key, {required bool down}) {
    if (key != LogicalKeyboardKey.keyN) return false;
    if (down) toggleNotes();
    return true;
  }

  @override
  Object takeSnapshot() => board.snapshot();

  @override
  void restoreSnapshot(Object snapshot) =>
      board.restore(snapshot as KingsSnapshot);

  @override
  (int, String)? applyHint() {
    final index = board.hint();
    if (index == null) return null;
    _touched = true;
    return (index, 'king at ${_cellWords(index)}');
  }

  String _cellWords(int index) =>
      cellName(index ~/ board.size, index % board.size).toLowerCase();

  @override
  Rect hintRect(int spot) => Rect.fromLTWH(
    gridRect.left + (spot % board.size) * cell,
    gridRect.top + (spot ~/ board.size) * cell,
    cell,
    cell,
  );

  @override
  void afterTool() {
    _updateStatus();
    _checkSolved();
  }

  void _checkSolved() {
    if (!board.solved) return;
    if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
    finish(ArcadeResult.won(capStars(kingsStars(board.mistakes))));
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Size get fullSize => const Size.square(maxGridSize + 2 * 24);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 24.0;
    final side = min(maxGridSize, min(size.x, size.y) - pad * 2);
    cell = max(1.0, side / board.size);
    final w = cell * board.size;
    gridRect = Rect.fromLTWH((size.x - w) / 2, (size.y - w) / 2, w, w);
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (cell <= 1) return;
    final p = event.canvasPosition.toOffset();
    if (!gridRect.contains(p)) return;
    final col = ((p.dx - gridRect.left) / cell).floor();
    final row = ((p.dy - gridRect.top) / cell).floor();
    _touchCell(row, col);
  }

  void _touchCell(int row, int col) =>
      notesOn ? toggleNote(row, col) : tapCell(row, col);

  /// Puts a note on a cell or takes it off. Public for tests.
  void toggleNote(int row, int col) {
    if (result.value != null) return;
    final before = takeSnapshot();
    if (!board.toggleNote(row, col)) {
      setup.sounds.blocked();
      return;
    }
    setup.sounds.tap();
    if (setup.haptics) unawaited(HapticFeedback.selectionClick());
    _touched = true;
    logMove('$_noteMove${row * board.size + col}');
    remember(before);
  }

  /// A tap on the cell at [row], [col]. Public for tests.
  KingsTapOutcome tapCell(int row, int col) {
    if (result.value != null) return KingsTapOutcome.ignored;
    final before = takeSnapshot();
    final outcome = board.tap(row, col);
    switch (outcome) {
      case KingsTapOutcome.ignored:
        return outcome;
      case KingsTapOutcome.cleared:
        setup.sounds.tap();
        if (setup.haptics) unawaited(HapticFeedback.selectionClick());
      case KingsTapOutcome.king:
        setup.sounds.complete(1 + min(board.kingCount ~/ 3, 3));
        if (setup.haptics) unawaited(HapticFeedback.lightImpact());
      case KingsTapOutcome.clash || KingsTapOutcome.slip:
        setup.sounds.blocked();
        if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
    }
    _touched = true;
    logMove('${row * board.size + col}');
    // A slip leaves the kings as they were, so there is nothing to undo.
    if (outcome != KingsTapOutcome.slip) remember(before);
    _updateStatus();
    _checkSolved();
    return outcome;
  }

  /// What a mistake is called: a slip on a remix level.
  String get _mistakeWord => board.checked ? 'slip' : 'mistake';

  void _updateStatus() {
    final word = board.checked ? 'Slips' : 'Mistakes';
    status.value =
        'Kings ${board.kingCount}/${board.size} · $word ${board.mistakes}';
  }

  @override
  String get semanticsSummary {
    final clashing = board.clashingKings.length;
    return [
      '${board.kingCount} of ${board.size} kings',
      plural(board.mistakes, _mistakeWord),
      if (clashing > 0) '$clashing kings clash',
    ].join(', ');
  }

  /// One tappable node per cell: 'Row 2, column 3, region 4, king'.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    final clashing = board.clashingKings;
    return [
      for (var row = 0; row < board.size; row++)
        for (var col = 0; col < board.size; col++)
          ArcadeSemanticsNode(
            rect: Rect.fromLTWH(
              gridRect.left + col * cell,
              gridRect.top + row * cell,
              cell,
              cell,
            ),
            label: [
              cellName(row, col),
              'region ${board.puzzle.regionAt(row, col) + 1}',
              switch (board.markAt(row, col)) {
                KingsMark.king =>
                  clashing.contains(row * board.size + col)
                      ? 'king, clashes'
                      : 'king',
                KingsMark.cross =>
                  board.slipCells.contains(row * board.size + col)
                      ? 'slip, no king'
                      : 'ruled out',
                KingsMark.note => 'noted, no king',
                KingsMark.empty => 'empty',
              },
            ].join(', '),
            onTap: () => _touchCell(row, col),
          ),
    ];
  }

  @override
  bool get isMoving => hintGlow > 0;

  @override
  bool get hasGlow => board.clashingKings.isNotEmpty;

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
