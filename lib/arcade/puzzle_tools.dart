import 'dart:math';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/app_theme.dart';
import 'arcade_level_game.dart';

/// Undo and hints for the logic puzzles.
///
/// Undo puts the board back as it was before the last move. Mistakes stay
/// counted, so undoing is no way to guess for free. A hint plays one move
/// of the solution and lights it up; a level won with a hint gives at
/// most [maxStarsWithHint] stars.
///
/// A game calls [remember] with a [takeSnapshot] from before each move
/// that changed the board, and passes its stars through [capStars].
mixin PuzzleTools on ArcadeLevelGame {
  static const int maxStarsWithHint = 2;

  /// Seconds the ring around a hint takes to fade.
  static const double hintSeconds = 2.5;

  static const String _undoMove = 'z';
  static const String _hintMove = 'h';

  final List<Object> _undoStack = [];
  final Paint _ring = Paint()..style = PaintingStyle.stroke;

  /// Goes up when Undo or Hint may look different.
  final ValueNotifier<int> toolsTick = ValueNotifier(0);

  int hintsUsed = 0;

  /// The last hint in words, for screen readers.
  String hintWords = '';

  /// What the last hint changed, for [hintRect], and how much its ring
  /// still glows (1 to 0).
  int _hintSpot = -1;
  double hintGlow = 0;

  /// The board as it is now, without the mistakes.
  @protected
  Object takeSnapshot();

  /// Puts a [takeSnapshot] back.
  @protected
  void restoreSnapshot(Object snapshot);

  /// Plays one move of the solution on the board: takes away or corrects
  /// something wrong first, else adds something right. Returns the spot
  /// for [hintRect] and the move in words, or null when nothing is left.
  @protected
  (int, String)? applyHint();

  /// Where the hint at [spot] is on the screen.
  @protected
  Rect hintRect(int spot);

  /// Updates the counters after a tool, and ends the level when a hint
  /// solved it.
  @protected
  void afterTool();

  /// False once the puzzle is solved.
  bool get toolsOpen => result.value == null;

  bool get canUndo => _undoStack.isNotEmpty && toolsOpen;

  /// Notes the board from before a move that changed it.
  @protected
  void remember(Object snapshot) {
    _undoStack.add(snapshot);
    toolsTick.value++;
  }

  int capStars(int stars) =>
      hintsUsed > 0 ? min(stars, maxStarsWithHint) : stars;

  void undo() {
    if (!canUndo) {
      setup.sounds.blocked();
      return;
    }
    restoreSnapshot(_undoStack.removeLast());
    logMove(_undoMove);
    hintGlow = 0;
    setup.sounds.whoosh();
    afterTool();
    toolsTick.value++;
  }

  void hint() {
    if (!toolsOpen) return;
    final before = takeSnapshot();
    final played = applyHint();
    if (played == null) return;
    final (spot, words) = played;
    hintsUsed++;
    hintWords = words;
    _hintSpot = spot;
    hintGlow = 1;
    logMove(_hintMove);
    remember(before);
    setup.sounds.complete(2);
    afterTool();
  }

  /// Replays an undo or a hint. False when [move] is a move of the game.
  @protected
  bool playToolMove(String move) {
    switch (move) {
      case _undoMove:
        undo();
      case _hintMove:
        hint();
      default:
        return false;
    }
    return true;
  }

  @override
  Widget? buildControls(BuildContext context) => PuzzleToolBar(game: this);

  @override
  void update(double dt) {
    super.update(dt);
    if (hintGlow > 0) hintGlow = max(0, hintGlow - min(dt, 0.1) / hintSeconds);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (hintGlow <= 0 || _hintSpot < 0) return;
    _ring
      ..color = AppColors.text.withValues(alpha: min(1, hintGlow * 1.5))
      ..strokeWidth = 4;
    canvas.drawRRect(
      RRect.fromRectAndRadius(hintRect(_hintSpot), const Radius.circular(10)),
      _ring,
    );
  }

  @override
  void disposeNotifiers() {
    toolsTick.dispose();
    super.disposeNotifiers();
  }
}

/// Undo and Hint under the board, each with its name.
class PuzzleToolBar extends StatelessWidget {
  const PuzzleToolBar({super.key, required this.game});

  final PuzzleTools game;

  static const double _gap = 40;

  void _hint(BuildContext context) {
    final used = game.hintsUsed;
    game.hint();
    if (game.hintsUsed == used) return;
    SemanticsService.sendAnnouncement(
      View.of(context),
      'Hint: ${game.hintWords}',
      Directionality.of(context),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: game.toolsTick,
    builder: (context, _, _) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: handed([
            _tool(Icons.undo_rounded, 'Undo', game.canUndo, game.undo),
            const SizedBox(width: _gap),
            _tool(
              Icons.lightbulb_outline_rounded,
              game.hintsUsed == 0
                  ? 'Hint, max ${PuzzleTools.maxStarsWithHint} stars'
                  : 'Hint, ${game.hintsUsed} used',
              game.toolsOpen,
              () => _hint(context),
            ),
          ], leftHanded: game.setup.leftHanded),
        ),
      ),
    ),
  );

  Widget _tool(
    IconData icon,
    String label,
    bool enabled,
    VoidCallback onPressed,
  ) => Semantics(
    enabled: enabled,
    child: Opacity(
      opacity: enabled ? 1 : 0.35,
      child: IgnorePointer(
        ignoring: !enabled,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RoundIconButton(icon: icon, tooltip: label, onPressed: onPressed),
            const SizedBox(height: 4),
            // The button already says it.
            ExcludeSemantics(child: Text(label, style: AppText.caption)),
          ],
        ),
      ),
    ),
  );
}
