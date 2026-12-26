import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../ui/color_symbol.dart';
import 'rail_lay_board.dart';
import 'rail_lay_generator.dart';
import 'rail_lay_painter.dart';

/// Rail Lay: link each pair of same-colored stations with track.
///
/// Tiles come one at a time from a queue; the next two are shown. Tap
/// the tile in hand to turn it, tap an empty cell to lay it. Laid tiles
/// stay. Lines of two colors may never join. One free skip throws the
/// tile in hand away. The level is won once every pair is linked, and
/// lost when the queue runs out first. Stars come from the tiles left
/// (closed loops count as one more each), see [railStars].
///
/// Levels are endless; [generateRailPuzzle] builds each from its level
/// number, so the same level is always the same puzzle.
class RailLayGame extends ArcadeLevelGame with TapCallbacks {
  RailLayGame(super.setup)
    : board = RailBoard(generateRailPuzzle(setup.level)) {
    _updateStatus();
  }

  /// Widest grid on tablets, in logical pixels.
  static const double maxGridSize = 520;

  final RailBoard board;
  final RailLayPainter _painter = RailLayPainter();

  bool _touched = false;

  /// Grid rectangle on screen and the size of one cell.
  Rect gridRect = Rect.zero;
  double cell = 0;

  /// The tile in hand (tap to turn), the skip button and the two
  /// upcoming tiles.
  Rect handRect = Rect.zero;
  Rect skipRect = Rect.zero;
  List<Rect> nextRects = const [];

  /// Real time since the start, for the hand pulse.
  double clock = 0;

  @override
  bool get hasProgress => _touched;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    switch (move) {
      case _turnMove:
        rotateHand();
      case _skipMove:
        skipHand();
      default:
        final index = int.parse(move);
        tapCell(index ~/ board.size, index % board.size);
    }
  }

  static const String _turnMove = 'r';
  static const String _skipMove = 's';

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Size get fullSize =>
      const Size(maxGridSize + 2 * 20, maxGridSize + 3 * 20 + 96);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 20.0;
    const gap = 14.0;
    final unit = min(1.0, (size.x - pad * 2) / 340);
    final hand = 96.0 * unit;
    final small = 64.0 * unit;
    final trayHeight = hand;
    final side = min(
      maxGridSize,
      min(size.x - pad * 2, size.y - trayHeight - pad * 3),
    );
    cell = max(1.0, side / board.size);
    final w = cell * board.size;
    final top = max(pad, (size.y - w - trayHeight - pad * 2) / 2);
    gridRect = Rect.fromLTWH((size.x - w) / 2, top, w, w);

    final trayWidth = small * 3 + hand + gap * 3;
    var x = (size.x - trayWidth) / 2;
    final trayTop = gridRect.bottom + pad * 1.5;
    final mid = trayTop + hand / 2;
    skipRect = Rect.fromCenter(
      center: Offset(x + small / 2, mid),
      width: small,
      height: small,
    );
    x += small + gap;
    handRect = Rect.fromLTWH(x, trayTop, hand, hand);
    x += hand + gap;
    nextRects = [
      for (var i = 0; i < RailBoard.preview; i++)
        Rect.fromCenter(
          center: Offset(x + small / 2 + i * (small + gap), mid),
          width: small,
          height: small,
        ),
    ];
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (cell <= 1) return;
    final p = event.canvasPosition.toOffset();
    if (handRect.inflate(6).contains(p)) {
      rotateHand();
    } else if (skipRect.inflate(6).contains(p)) {
      skipHand();
    } else if (gridRect.contains(p)) {
      final col = ((p.dx - gridRect.left) / cell).floor();
      final row = ((p.dy - gridRect.top) / cell).floor();
      tapCell(row, col);
    }
  }

  /// Turns the tile in hand. Public for tests.
  void rotateHand() {
    if (result.value != null) return;
    if (board.rotate()) {
      logMove(_turnMove);
      setup.sounds.tap();
      if (setup.haptics) unawaited(HapticFeedback.selectionClick());
    }
  }

  /// Uses the free skip. Public for tests.
  bool skipHand() {
    if (result.value != null) return false;
    if (!board.skip()) {
      setup.sounds.blocked();
      return false;
    }
    _touched = true;
    logMove(_skipMove);
    setup.sounds.whoosh();
    if (setup.haptics) unawaited(HapticFeedback.lightImpact());
    _afterMove();
    return true;
  }

  /// A tap on the cell at [row], [col]. Public for tests.
  RailPlaceOutcome tapCell(int row, int col) {
    if (result.value != null) return RailPlaceOutcome.ignored;
    final n = board.size;
    if (row < 0 || col < 0 || row >= n || col >= n) {
      return RailPlaceOutcome.ignored;
    }
    final outcome = board.place(row * n + col);
    switch (outcome) {
      case RailPlaceOutcome.ignored:
        setup.sounds.blocked();
        return outcome;
      case RailPlaceOutcome.placed:
        setup.sounds.tap();
        if (setup.haptics) unawaited(HapticFeedback.selectionClick());
      case RailPlaceOutcome.linked:
        setup.sounds.complete(board.layout.linked);
        if (setup.haptics) unawaited(HapticFeedback.lightImpact());
      case RailPlaceOutcome.clash:
        if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
    }
    _touched = true;
    logMove('${row * n + col}');
    _afterMove();
    return outcome;
  }

  void _afterMove() {
    _updateStatus();
    if (board.won) {
      if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
      final stars = railStars(
        board.tilesLeft,
        board.layout.loops,
        board.puzzle.spares,
      );
      finish(ArcadeResult.won(stars));
    } else if (board.lostReason != null) {
      finish(ArcadeResult.lost(board.lostReason!));
    }
  }

  static const List<String> _sides = ['north', 'east', 'south', 'west'];

  /// 'curve, north and east'.
  static String _pieceWords(RailPiece piece) {
    final ports = piece.ports;
    final sides = [
      for (var d = 0; d < 4; d++)
        if (ports & (1 << d) != 0) _sides[d],
    ];
    return '${piece.kind.name}, ${sides.join(' and ')}';
  }

  @override
  String get semanticsSummary {
    final hand = board.hand;
    return [
      '${board.layout.linked} of ${board.puzzle.colors} lines linked',
      '${board.tilesLeft} tiles left',
      if (hand != null) 'in hand: ${_pieceWords(hand)}',
      if (board.upcoming.isNotEmpty)
        'next: ${board.upcoming.map((k) => k.name).join(', ')}',
    ].join('. ');
  }

  /// Nodes for the tile in hand (a tap turns it), the skip and every
  /// cell (a tap on an empty one lays the tile).
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    final hand = board.hand;
    final size = board.size;
    return [
      if (hand != null)
        ArcadeSemanticsNode(
          rect: handRect,
          label: 'Tile in hand, ${_pieceWords(hand)}, tap to turn',
          onTap: rotateHand,
        ),
      if (board.skipsLeft > 0)
        ArcadeSemanticsNode(rect: skipRect, label: 'Skip', onTap: skipHand),
      for (var i = 0; i < size * size; i++)
        ArcadeSemanticsNode(
          rect: Rect.fromLTWH(
            gridRect.left + (i % size) * cell,
            gridRect.top + (i ~/ size) * cell,
            cell,
            cell,
          ),
          label: _cellLabel(i),
          onTap: () => tapCell(i ~/ size, i % size),
        ),
    ];
  }

  String _cellLabel(int i) {
    final terrain = board.puzzle.terrain[i];
    final piece = board.pieces[i];
    return [
      cellName(i ~/ board.size, i % board.size),
      if (terrain >= 0) '${colorSymbolName(terrain)} station',
      if (terrain == railRock) 'rock',
      if (terrain == railLake) 'lake',
      if (piece != null) _pieceWords(piece),
      if (terrain == railOpen && piece == null) 'empty',
    ].join(', ');
  }

  void _updateStatus() {
    final layout = board.layout;
    final loops = layout.loops > 0 ? ' · Loops ${layout.loops}' : '';
    status.value =
        'Lines ${layout.linked}/${board.puzzle.colors} · '
        'Tiles ${board.tilesLeft}$loops';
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
