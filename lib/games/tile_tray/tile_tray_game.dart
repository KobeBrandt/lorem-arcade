import 'dart:math';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../arcade/arcade_level_game.dart';
import '../../ui/app_theme.dart';
import 'tile_tray_generator.dart';
import 'tile_tray_model.dart';
import 'tile_tray_painter.dart';

/// Tile Tray: a pile of tiles with symbols in overlapping layers. Tap a
/// free tile (nothing on top of it) to move it into the 7-slot tray;
/// three equal tiles there clear. Clear the whole pile to win. A full
/// tray without a triple loses, unless a tool can still get out of it.
///
/// Later levels add side piles that only show their top tile, a one-use
/// Undo, frozen tiles that thaw after some clears and a one-use tool that
/// sends three tray tiles back to the shelf. Stars: 3 without tools, one
/// less per tool used, see [tileTrayStars].
class TileTrayGame extends ArcadeLevelGame with TapCallbacks {
  TileTrayGame(super.setup)
    : board = TileTrayBoard(generateTileTray(setup.level)) {
    _updateStatus();
  }

  /// Largest tile on tablets, in logical pixels.
  static const double maxCell = 72;

  final TileTrayBoard board;
  final TileTrayPainter _painter = TileTrayPainter();

  /// Bumps when the tools change, so the buttons rebuild.
  final ValueNotifier<int> toolsTick = ValueNotifier(0);

  /// Size of one tile on the board and top left of the board.
  double cell = 0;
  Offset origin = Offset.zero;

  /// Tray panel and the size of one slot.
  Rect trayRect = Rect.zero;
  double slot = 0;

  double clock = 0;

  @override
  bool get hasProgress => board.moves > 0;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    switch (move) {
      case _undoMove:
        useUndo();
      case _backMove:
        useSendBack();
      default:
        tapTile(int.parse(move));
    }
  }

  static const String _undoMove = 'z';
  static const String _backMove = 'b';

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 16.0;
    const gap = 20.0;
    final level = board.level;
    slot = min(64.0, (size.x - pad * 2 - 16) / trayCapacity);
    final trayH = slot + 16;
    final cols = level.width / 2;
    final rows = level.height / 2;
    cell = max(
      1.0,
      min(
        maxCell,
        min((size.x - pad * 2) / cols, (size.y - pad * 2 - trayH - gap) / rows),
      ),
    );
    final boardW = cell * cols;
    final boardH = cell * rows;
    final top = max(pad, (size.y - boardH - gap - trayH) / 2);
    origin = Offset((size.x - boardW) / 2, top);
    final trayW = slot * trayCapacity + 16;
    trayRect = Rect.fromLTWH(
      (size.x - trayW) / 2,
      top + boardH + gap,
      trayW,
      trayH,
    );
  }

  /// Screen rectangle of a box in half-tile units.
  Rect halfRect(int x, int y, int w, int h) => Rect.fromLTWH(
    origin.dx + x * cell / 2,
    origin.dy + y * cell / 2,
    w * cell / 2,
    h * cell / 2,
  );

  /// Screen rectangle of tray slot [s].
  Rect slotRect(int s) => Rect.fromLTWH(
    trayRect.left + 8 + s * slot,
    trayRect.top + 8,
    slot,
    slot,
  ).deflate(2);

  @override
  void onTapDown(TapDownEvent event) {
    if (cell <= 1) return;
    final p = event.canvasPosition.toOffset();
    final hx = (p.dx - origin.dx) / (cell / 2);
    final hy = (p.dy - origin.dy) / (cell / 2);
    final i = board.tileAt(hx, hy);
    if (i >= 0) tapTile(i);
  }

  /// A tap on tile [i]. Public for tests.
  PickOutcome tapTile(int i) {
    if (result.value != null) return PickOutcome.ignored;
    final outcome = board.pick(i);
    switch (outcome) {
      case PickOutcome.ignored:
        return outcome;
      case PickOutcome.blocked:
        setup.sounds.blocked();
        if (setup.haptics) HapticFeedback.selectionClick();
        return outcome;
      case PickOutcome.placed:
        setup.sounds.tap();
        if (setup.haptics) HapticFeedback.selectionClick();
      case PickOutcome.cleared:
        setup.sounds.complete(min(board.clears, 4));
        if (setup.haptics) HapticFeedback.lightImpact();
    }
    logMove('$i');
    _afterChange();
    return outcome;
  }

  /// Uses the one-use Undo. Public for tests.
  bool useUndo() {
    if (result.value != null || !board.undo()) return false;
    logMove(_undoMove);
    setup.sounds.whoosh();
    _afterChange();
    return true;
  }

  /// Uses the one-use "send back" tool. Public for tests.
  bool useSendBack() {
    if (result.value != null || !board.sendBack()) return false;
    logMove(_backMove);
    setup.sounds.whoosh();
    _afterChange();
    return true;
  }

  void _afterChange() {
    toolsTick.value++;
    _updateStatus();
    // The shell plays the win and fail sounds.
    if (board.won) {
      if (setup.haptics) HapticFeedback.heavyImpact();
      finish(ArcadeResult.won(tileTrayStars(board.toolsUsed)));
    } else if (board.stuck && !board.hasTools) {
      if (setup.haptics) HapticFeedback.heavyImpact();
      finish(
        ArcadeResult.lost(
          board.trayFull ? 'The tray is full' : 'No tile is free',
        ),
      );
    }
  }

  /// The rule this level brings in, shown until the first tap.
  String? get newRule => switch (setup.level) {
    1 => 'Tap free tiles · 3 alike clear',
    pilesFromLevel => 'New: side piles show only their top',
    undoFromLevel => 'New: one Undo',
    frozenFromLevel => 'New: ice thaws after clears',
    sendBackFromLevel => 'New: send 3 back to the shelf',
    _ => null,
  };

  /// Spoken names of the symbols, by kind; see drawTileSymbol.
  static const List<String> symbolNames = [
    'apple',
    'cherries',
    'star',
    'heart',
    'gem',
    'moon',
    'drop',
    'flower',
    'leaf',
    'triangle',
    'ring',
    'clover',
  ];

  String _symbol(int tile) =>
      symbolNames[board.tiles[tile].kind % symbolNames.length];

  String get _trayWords => board.tray.isEmpty
      ? 'tray empty'
      : 'tray ${board.tray.length} of $trayCapacity: '
            '${board.tray.map(_symbol).join(', ')}';

  @override
  String get semanticsSummary {
    final free = board.freeTiles.length;
    return [
      '${board.tilesLeft} tiles left',
      '$free free',
      _trayWords,
      if (board.stuck && board.hasTools) 'tray full, use a tool',
    ].join(', ');
  }

  /// One node per free tile (a tap moves it into the tray) and one for
  /// the tray.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    return [
      for (final i in board.freeTiles)
        ArcadeSemanticsNode(
          rect: () {
            final (x, y) = board.posOf(i);
            return halfRect(x, y, 2, 2);
          }(),
          label: 'Free tile, ${_symbol(i)}',
          onTap: () => tapTile(i),
        ),
      ArcadeSemanticsNode(
        rect: trayRect,
        label: _trayWords.replaceFirst('t', 'T'),
      ),
    ];
  }

  void _updateStatus() {
    final rule = newRule;
    if (board.moves == 0 && rule != null) {
      status.value = rule;
    } else if (board.stuck && board.hasTools) {
      status.value = 'Tray full · use a tool';
    } else {
      status.value =
          'Tiles ${board.tilesLeft} · Tray ${board.tray.length}/$trayCapacity';
    }
  }

  @override
  Widget? buildControls(BuildContext context) {
    if (!board.level.undo && !board.level.sendBack) return null;
    return ValueListenableBuilder<int>(
      valueListenable: toolsTick,
      builder: (context, _, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: handed([
            if (board.level.undo)
              _tool(Icons.undo_rounded, 'Undo', board.canUndo, useUndo),
            if (board.level.undo && board.level.sendBack)
              const SizedBox(width: 32),
            if (board.level.sendBack)
              _tool(
                Icons.move_up_rounded,
                'Send 3 back',
                board.canSendBack,
                useSendBack,
              ),
          ], leftHanded: setup.leftHanded),
        ),
      ),
    );
  }

  Widget _tool(
    IconData icon,
    String label,
    bool enabled,
    bool Function() use,
  ) => Semantics(
    enabled: enabled,
    child: Opacity(
      opacity: enabled ? 1 : 0.35,
      child: IgnorePointer(
        ignoring: !enabled,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RoundIconButton(icon: icon, tooltip: label, onPressed: use),
            const SizedBox(height: 4),
            // The button already says it.
            ExcludeSemantics(child: Text(label, style: AppText.caption)),
          ],
        ),
      ),
    ),
  );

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

  @override
  void disposeNotifiers() {
    toolsTick.dispose();
    super.disposeNotifiers();
  }
}
