import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show BuildContext, ValueNotifier, Widget;

import '../../arcade/arcade_level_game.dart';
import '../../arcade/finger_drags.dart';
import '../../ui/color_symbol.dart';
import '../../arcade/pass_and_play.dart';
import 'glyph_glow_controls.dart';
import 'glyph_glow_generator.dart';
import 'glyph_glow_model.dart';
import 'glyph_glow_painter.dart';

/// Theme palette index of each ink (1-based ink minus one): green, pink
/// and yellow glow well together on the dark board.
const List<int> glyphInkPalette = [3, 0, 1];

/// Palette index of [ink] (1 to [glyphMaxInks]).
int glyphPaletteIndex(int ink) => glyphInkPalette[(ink - 1) % glyphMaxInks];

/// Glyph Glow: light the cells of a hidden glyph. The numbers left of
/// each row and above each column give its runs of lit cells, in order.
///
/// Pick a tool under the board, then tap a cell or drag along a row or
/// column: an ink lights cells, the cross marks them blank. Every move is
/// checked at once; a wrong one is a slip, and the cell shows its true
/// value. Finished lines cross out their other cells on their own. There
/// is no way to lose; stars come from the slips, see [glyphStars].
///
/// In a two-player match both players light the same picture: fewer
/// slips win and [playTime] breaks a tie, see [turnScore].
class GlyphGlowGame extends ArcadeLevelGame
    with DragCallbacks, FingerDrags, TapCallbacks
    implements TurnGame {
  GlyphGlowGame(super.setup)
    : board = GlyphBoard(buildGlyphPuzzle(setup.level)) {
    _updateStatus();
  }

  /// Largest cell side in logical pixels, so tablets do not get huge cells.
  static const double maxCell = 64;

  /// Share of the spare height that goes above the board; the rest goes
  /// below. Under a half, so on tall phones the board sits high instead
  /// of leaving a big empty gap above it.
  static const double boardLift = 0.2;

  /// A clue number's slot, as a share of a cell side.
  static const double clueScale = 0.62;

  /// Width of a row clue's slot in one-ink levels, as a share of a cell
  /// side. Row clues are single digits (rows are at most 9 cells wide)
  /// side by side, so they fit closer than the stacked column clues, and
  /// the cells get that width.
  static const double rowClueScale = 0.5;

  /// Space between the clues and the grid, as a share of a cell side.
  static const double clueGap = 0.25;

  /// Margin around the whole board in logical pixels.
  static const double pad = 16;

  /// How fast the glow of a fresh mark fades (per second).
  static const double _glowFade = 3;

  /// Longest frame counted in [playTime], in seconds, so a hitch after
  /// the app comes back does not add time.
  static const double _longestFrame = 1;

  final GlyphBoard board;
  final GlyphGlowPainter _painter = GlyphGlowPainter();

  /// The tool in hand: [glyphBlank] for the cross, else an ink.
  final ValueNotifier<int> tool = ValueNotifier(1);

  /// Grid rectangle on screen and the side of one cell.
  Rect gridRect = Rect.zero;
  double cell = 0;

  /// Real time since the start, for the win shimmer.
  double clock = 0;

  /// Seconds spent on the puzzle until it was solved. It stops while the
  /// game is paused; two-player matches compare it.
  double playTime = 0;

  /// The last marked cell index and its glow, fading from 1 to 0.
  int? lastMarked;
  double markGlow = 0;

  /// The line the current stroke paints: its start cell and the cell
  /// under the finger, or null.
  (int, int)? strokeFrom;
  (int, int)? strokeTo;
  int? _pointer;
  bool _touched = false;

  GlyphPuzzle get puzzle => board.puzzle;

  @override
  bool get hasProgress => _touched;

  @override
  TurnScore get turnScore =>
      SolveRun.timed(slips: board.slips, seconds: playTime);

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    final [row, col, ink] = move.split(' ').map(int.parse).toList();
    tool.value = ink;
    markCell(row, col);
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Widget? buildControls(BuildContext context) => GlyphGlowControls(game: this);

  /// Side of one clue slot.
  double get clueSlot => cell * clueScale;

  /// Width of one row clue slot: narrower than [clueSlot] when the clues
  /// are plain digits, as wide when they sit on ink pills.
  double get rowClueSlot => cell * _rowClueScale;

  double get _rowClueScale => puzzle.inks == 1 ? rowClueScale : clueScale;

  @override
  Size get fullSize => Size(
    maxCell * (puzzle.cols + puzzle.widestRowClue * _rowClueScale + clueGap) +
        pad * 2,
    maxCell * (puzzle.rows + puzzle.tallestColClue * clueScale + clueGap) +
        pad * 2,
  );

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    final across = puzzle.cols + puzzle.widestRowClue * _rowClueScale + clueGap;
    final down = puzzle.rows + puzzle.tallestColClue * clueScale + clueGap;
    cell = max(
      1.0,
      min(maxCell, min((size.x - pad * 2) / across, (size.y - pad * 2) / down)),
    );
    final left = (size.x - across * cell) / 2;
    final spare = max(0.0, size.y - pad * 2 - down * cell);
    final top = pad + spare * boardLift;
    gridRect = Rect.fromLTWH(
      left + (across - puzzle.cols) * cell,
      top + (down - puzzle.rows) * cell,
      puzzle.cols * cell,
      puzzle.rows * cell,
    );
  }

  /// Screen rectangle of a cell.
  Rect cellRect(int row, int col) => Rect.fromLTWH(
    gridRect.left + col * cell,
    gridRect.top + row * cell,
    cell,
    cell,
  );

  /// Screen rectangle of the clues left of [row].
  Rect rowClueRect(int row) {
    final width = puzzle.widestRowClue * rowClueSlot;
    final r = cellRect(row, 0);
    return Rect.fromLTWH(r.left - clueGap * cell - width, r.top, width, cell);
  }

  /// Screen rectangle of the clues above [col].
  Rect colClueRect(int col) {
    final height = puzzle.tallestColClue * clueSlot;
    final r = cellRect(0, col);
    return Rect.fromLTWH(r.left, r.top - clueGap * cell - height, cell, height);
  }

  /// The (row, col) under [point], or null outside the grid.
  (int, int)? cellAt(Offset point) {
    if (cell <= 1 || !gridRect.contains(point)) return null;
    final col = ((point.dx - gridRect.left) / cell).floor();
    final row = ((point.dy - gridRect.top) / cell).floor();
    if (row >= puzzle.rows || col >= puzzle.cols) return null;
    return (row, col);
  }

  // ---------------------------------------------------------------- input

  @override
  void onTapUp(TapUpEvent event) {
    final hit = cellAt(event.localPosition.toOffset());
    if (hit != null) markCell(hit.$1, hit.$2);
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null) return;
    if (beginStroke(event.localPosition.toOffset())) {
      _pointer = event.pointerId;
    }
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (event.pointerId == _pointer) {
      moveStroke(fingerOf(event));
    }
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId == _pointer) endStroke();
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    if (event.pointerId == _pointer) endStroke();
  }

  /// Starts a stroke at [point] and marks the cell there. Returns false
  /// when the point is off the grid, the level is over or the first cell
  /// was a slip.
  bool beginStroke(Offset point) {
    final start = cellAt(point);
    if (start == null || result.value != null) return false;
    strokeFrom = start;
    strokeTo = start;
    if (markCell(start.$1, start.$2) == GlyphOutcome.slip) {
      endStroke();
      return false;
    }
    return true;
  }

  /// Moves the stroke's end to [point] and marks the line up to it.
  void moveStroke(Offset point) {
    final from = strokeFrom;
    final hit = cellAt(point);
    if (from == null || hit == null) return;
    final to = _snapToLine(from, hit);
    strokeTo = to;
    _paintLine(from, to);
  }

  /// Ends the stroke.
  void endStroke() {
    _pointer = null;
    strokeFrom = null;
    strokeTo = null;
  }

  /// [hit] moved onto the row or column of [from], whichever is closer,
  /// so a drag only ever paints one straight line.
  (int, int) _snapToLine((int, int) from, (int, int) hit) {
    final dRow = (hit.$1 - from.$1).abs();
    final dCol = (hit.$2 - from.$2).abs();
    return dCol >= dRow ? (from.$1, hit.$2) : (hit.$1, from.$2);
  }

  /// Marks the unknown cells from [from] to [to] with the tool, nearest
  /// first. A slip ends the drag, so one wrong guess never spreads.
  void _paintLine((int, int) from, (int, int) to) {
    final steps = max((to.$1 - from.$1).abs(), (to.$2 - from.$2).abs());
    final dRow = (to.$1 - from.$1).sign;
    final dCol = (to.$2 - from.$2).sign;
    for (var k = 0; k <= steps; k++) {
      final outcome = markCell(from.$1 + dRow * k, from.$2 + dCol * k);
      if (outcome == GlyphOutcome.slip) {
        endStroke();
        return;
      }
    }
  }

  /// Marks [row], [col] with the tool in hand. Public for tests and the
  /// screen reader.
  GlyphOutcome markCell(int row, int col) {
    if (result.value != null) return GlyphOutcome.ignored;
    final outcome = board.mark(row, col, tool.value);
    if (outcome == GlyphOutcome.ignored) return outcome;
    _touched = true;
    logMove('$row $col ${tool.value}');
    lastMarked = puzzle.index(row, col);
    markGlow = 1;
    _feedback(outcome);
    _updateStatus();
    if (outcome == GlyphOutcome.solved) {
      finish(ArcadeResult.won(glyphStars(board.slips)));
    }
    return outcome;
  }

  void _feedback(GlyphOutcome outcome) {
    switch (outcome) {
      case GlyphOutcome.ignored:
        return;
      case GlyphOutcome.right:
        setup.sounds.tap();
        if (setup.haptics) HapticFeedback.selectionClick();
      case GlyphOutcome.slip:
        setup.sounds.blocked();
        if (setup.haptics) HapticFeedback.mediumImpact();
      case GlyphOutcome.solved:
        setup.sounds.complete(3);
        if (setup.haptics) HapticFeedback.heavyImpact();
    }
  }

  /// Picks the tool: [glyphBlank] for the cross, else an ink.
  void pickTool(int value) {
    if (value < glyphBlank || value > puzzle.inks) return;
    tool.value = value;
  }

  void _updateStatus() {
    status.value =
        'Lit ${board.found}/${puzzle.litCount} · Slips ${board.slips}';
  }

  // --------------------------------------------------------- screen reader

  /// Spoken shape of [ink], the same in every theme: 'circle'.
  String inkShape(int ink) => colorSymbolName(glyphPaletteIndex(ink));

  /// Spoken name of a cell lit with [ink]: its shape in multi-ink levels.
  String inkName(int ink) => puzzle.inks == 1 ? 'lit' : 'lit ${inkShape(ink)}';

  /// Spoken name of the tool in hand.
  String get toolName {
    if (tool.value == glyphBlank) return 'cross';
    return puzzle.inks == 1 ? 'light' : inkShape(tool.value);
  }

  @override
  String get semanticsSummary => [
    '${board.found} of ${puzzle.litCount} lit cells found',
    plural(board.slips, 'slip'),
    'tool: $toolName',
  ].join(', ');

  /// The clues of each row and column, then one tappable node per cell.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    return [
      for (var row = 0; row < puzzle.rows; row++)
        ArcadeSemanticsNode(
          rect: rowClueRect(row),
          label: 'Row ${row + 1} clues: ${_spokenClues(puzzle.rowClues[row])}',
        ),
      for (var col = 0; col < puzzle.cols; col++)
        ArcadeSemanticsNode(
          rect: colClueRect(col),
          label:
              'Column ${col + 1} clues: ${_spokenClues(puzzle.colClues[col])}',
        ),
      for (var row = 0; row < puzzle.rows; row++)
        for (var col = 0; col < puzzle.cols; col++)
          ArcadeSemanticsNode(
            rect: cellRect(row, col),
            label: _cellLabel(row, col),
            onTap: () => markCell(row, col),
          ),
    ];
  }

  String _spokenClues(List<GlyphClue> clues) => [
    for (final clue in clues)
      puzzle.inks == 1
          ? '${clue.length}'
          : '${clue.length} ${inkShape(clue.ink)}',
  ].join(', ');

  String _cellLabel(int row, int col) {
    final value = board.at(row, col);
    return [
      cellName(row, col),
      switch (value) {
        null => 'unknown',
        glyphBlank => 'crossed out',
        _ => inkName(value),
      },
      if (board.slipCells.contains(puzzle.index(row, col))) 'slip',
    ].join(', ');
  }

  // ------------------------------------------------------------- frame

  @override
  bool get isMoving => markGlow > 0;

  @override
  bool get hasGlow => false;

  @override
  void update(double dt) {
    super.update(dt);
    final step = min(dt, 0.1);
    clock += step;
    if (result.value == null) playTime += min(dt, _longestFrame);
    if (markGlow > 0) markGlow = max(0, markGlow - step * _glowFade);
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }

  @override
  void disposeNotifiers() {
    tool.dispose();
    super.disposeNotifiers();
  }
}
