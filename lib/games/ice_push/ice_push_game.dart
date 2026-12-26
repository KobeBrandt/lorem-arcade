import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show BuildContext, Widget;

import '../../arcade/arcade_level_game.dart';
import '../../arcade/game_keys.dart';
import '../../ui/color_symbol.dart';
import 'ice_push_board.dart';
import 'ice_push_controls.dart';
import 'ice_push_generator.dart';
import 'ice_push_painter.dart';

/// Ice Push: a skater on a frozen grid kicks crates onto the goal rings.
///
/// A swipe (or an arrow button or key) sends the skater sliding until
/// something stops it; a crate it ends up against gets kicked and slides
/// on its own. Rough tiles stop whatever slides onto them, holes swallow
/// a crate and become ice, and colored crates only count on rings of
/// their color. Remix levels ([isIceRemix]) add a lock borrowed from Bolt
/// Out, see [IceLock]. See [IceTerrain.move] for the exact rules.
///
/// Every move counts, and undo takes a move back without taking it off
/// the count; the shell's restart starts over at zero. Stars compare the
/// moves with the level's par, see [icePushStars]. There is no way to
/// lose.
class IcePushGame extends ArcadeLevelGame with DragCallbacks {
  IcePushGame(super.setup)
    : board = IcePushBoard(icePushPuzzles.of(setup.level)) {
    _updateStatus();
  }

  /// Widest grid on tablets, in logical pixels.
  static const double maxGridWidth = 560;

  /// Swipe distance in logical pixels that counts as one move.
  static const double swipeDistance = 24;

  /// Slide time per cell and the time a crate takes to drop in a hole.
  static const double secondsPerCell = 0.055;
  static const double fallSeconds = 0.14;

  final IcePushBoard board;
  final IcePushPainter _painter = IcePushPainter();

  /// Grid rectangle on screen and the size of one cell.
  Rect gridRect = Rect.zero;
  double cell = 0;

  /// The move being animated, or null when everything stands still.
  IceMove? animating;
  double _animTime = 0;
  Slide? _queued;
  Slide facing = Slide.down;

  Offset _swipe = Offset.zero;
  bool _swiped = false;

  @override
  bool get hasProgress => board.moves > 0;

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    if (move == _undoMove) return undo();
    slide(Slide.values[int.parse(move)]);
    _endAnimation();
  }

  static const String _undoMove = 'z';

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  VoidCallback? get undoAction => undo;

  @override
  Widget? buildControls(BuildContext context) => IcePushControls(
    onSlide: slide,
    onUndo: undo,
    leftHanded: setup.leftHanded,
  );

  @override
  Size get fullSize => Size(
    maxGridWidth,
    (maxGridWidth - 2 * 20) / board.puzzle.cols * board.puzzle.rows + 2 * 20,
  );

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 20.0;
    final puzzle = board.puzzle;
    cell = max(
      1.0,
      min(
        (min(maxGridWidth, size.x) - pad * 2) / puzzle.cols,
        (size.y - pad * 2) / puzzle.rows,
      ),
    );
    final w = cell * puzzle.cols;
    final h = cell * puzzle.rows;
    gridRect = Rect.fromLTWH((size.x - w) / 2, (size.y - h) / 2, w, h);
  }

  /// Plays [direction], or queues it while a slide is still running.
  void slide(Slide direction) {
    if (result.value != null) return;
    if (animating != null) {
      _queued = direction;
      return;
    }
    final move = board.play(direction);
    facing = direction;
    if (move == null) {
      setup.sounds.blocked();
      return;
    }
    logMove('${direction.index}');
    animating = move;
    _animTime = 0;
    if (move.kicked) {
      setup.sounds.whoosh();
      if (setup.haptics) unawaited(HapticFeedback.selectionClick());
    } else {
      setup.sounds.tap();
    }
    _updateStatus();
  }

  /// Takes the last move back. The move count stays.
  void undo() {
    if (result.value != null) return;
    _endAnimation();
    // The slide that just ended may have won the level.
    if (result.value != null) return;
    if (board.undo()) {
      logMove(_undoMove);
      setup.sounds.tap();
      _updateStatus();
    } else {
      setup.sounds.blocked();
    }
  }

  /// Total time of the current animation.
  double get _duration {
    final move = animating;
    if (move == null) return 0;
    return _playerTime(move) + _crateTime(move) + (move.fell ? fallSeconds : 0);
  }

  double _playerTime(IceMove move) =>
      _distance(move.playerFrom, move.playerTo) * secondsPerCell;

  double _crateTime(IceMove move) => move.kicked
      ? max(1, _distance(move.crateFrom, move.crateTo)) * secondsPerCell
      : 0;

  int _distance(int a, int b) {
    final cols = board.puzzle.cols;
    return (a % cols - b % cols).abs() + (a ~/ cols - b ~/ cols).abs();
  }

  /// The state to draw: before the move while it is animating.
  IceState get shownState => animating?.before ?? board.state;

  Offset cellCenter(int i) {
    final cols = board.puzzle.cols;
    return Offset(
      gridRect.left + (i % cols + 0.5) * cell,
      gridRect.top + (i ~/ cols + 0.5) * cell,
    );
  }

  static double _ease(double t) => 1 - pow(1 - t.clamp(0.0, 1.0), 2).toDouble();

  Offset get playerOffset {
    final move = animating;
    if (move == null) return cellCenter(board.state.player);
    final span = _playerTime(move);
    final t = span <= 0 ? 1.0 : _animTime / span;
    return Offset.lerp(
      cellCenter(move.playerFrom),
      cellCenter(move.playerTo),
      _ease(t),
    )!;
  }

  /// Where the kicked crate of the current move is drawn.
  Offset get crateOffset {
    final move = animating!;
    final span = _crateTime(move);
    final t = (_animTime - _playerTime(move)) / span;
    return Offset.lerp(
      cellCenter(move.crateFrom),
      cellCenter(move.crateTo),
      _ease(t),
    )!;
  }

  /// 0 to 1 while a kicked crate drops into its hole.
  double get fallProgress {
    final move = animating!;
    final start = _playerTime(move) + _crateTime(move);
    return ((_animTime - start) / fallSeconds).clamp(0.0, 1.0);
  }

  void _endAnimation() {
    final move = animating;
    if (move == null) return;
    animating = null;
    _queued = null;
    if (move.kicked) {
      final done = board.puzzle.goals[move.crateTo] == move.crateColor;
      if (done) {
        setup.sounds.complete(1 + min(board.puzzle.goalsDone(board.state), 3));
        if (setup.haptics) unawaited(HapticFeedback.lightImpact());
      } else if (move.fell && setup.haptics) {
        unawaited(HapticFeedback.mediumImpact());
      }
    }
    if (board.won) {
      if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
      finish(ArcadeResult.won(icePushStars(board.moves, board.puzzle.par)));
    }
  }

  @override
  bool get isMoving => animating != null;

  @override
  bool get hasGlow => false;

  @override
  void update(double dt) {
    super.update(dt);
    if (animating == null) return;
    _animTime += min(dt, 0.1);
    if (_animTime < _duration) return;
    final queued = _queued;
    _endAnimation();
    if (queued != null) slide(queued);
  }

  /// Plays [direction] and its animation at once. Public for tests.
  @visibleForTesting
  IceMove? playNow(Slide direction) {
    slide(direction);
    final move = animating;
    _endAnimation();
    return move;
  }

  @override
  String get semanticsSummary {
    final puzzle = board.puzzle;
    final state = board.state;
    final cols = puzzle.cols;
    final player = state.player;
    return [
      '${board.moves} moves, par ${puzzle.par}',
      '${puzzle.goalsDone(state)} of ${puzzle.goals.length} crates on goals',
      'skater at ${cellName(player ~/ cols, player % cols).toLowerCase()}',
      if (puzzle.terrain.lock != null) state.open ? 'lock open' : 'lock shut',
    ].join(', ');
  }

  /// One read-only node per cell, so the board can be explored; the
  /// arrow buttons under it move the skater.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    final puzzle = board.puzzle;
    final cols = puzzle.cols;
    return [
      for (var i = 0; i < puzzle.terrain.cellCount; i++)
        ArcadeSemanticsNode(
          rect: Rect.fromLTWH(
            gridRect.left + (i % cols) * cell,
            gridRect.top + (i ~/ cols) * cell,
            cell,
            cell,
          ),
          label: _cellLabel(i),
        ),
    ];
  }

  String _cellLabel(int i) {
    final puzzle = board.puzzle;
    final state = board.state;
    final colored = puzzle.colors > 1;
    String color(int c) => colored ? ' ${colorSymbolName(c)}' : '';
    final hole = puzzle.terrain.holes.indexOf(i);
    final filled = hole >= 0 && state.filled & (1 << hole) != 0;
    final crate = state.crateAt(i);
    final goal = puzzle.goals[i];
    final lock = puzzle.terrain.lock;
    return [
      cellName(i ~/ puzzle.cols, i % puzzle.cols),
      switch (puzzle.terrain.tiles[i]) {
        IceTile.ice => 'ice',
        IceTile.rough => 'rough',
        IceTile.rock => 'rock',
        IceTile.hole => filled ? 'filled hole' : 'hole',
      },
      if (goal != null) 'goal${color(goal)}',
      if (lock != null && !state.open && lock.ring == i) 'key ring',
      if (crate >= 0) 'crate${color(state.crates[crate].color)}',
      if (crate >= 0 && puzzle.terrain.isLocked(state, i)) 'locked',
      if (state.player == i) 'skater',
    ].join(', ');
  }

  void _updateStatus() {
    final puzzle = board.puzzle;
    status.value =
        'Moves ${board.moves} · Par ${puzzle.par} · '
        'Goals ${puzzle.goalsDone(board.state)}/${puzzle.goals.length}';
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    _swipe = Offset.zero;
    _swiped = false;
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (_swiped) return;
    _swipe += Offset(event.localDelta.x, event.localDelta.y);
    if (_swipe.distance < swipeDistance) return;
    _swiped = true;
    slide(
      _swipe.dx.abs() > _swipe.dy.abs()
          ? (_swipe.dx > 0 ? Slide.right : Slide.left)
          : (_swipe.dy > 0 ? Slide.down : Slide.up),
    );
  }

  @override
  List<KeyHelp> get keyHelp => [KeyHelp('← ↑ ↓ →', (l) => l.keySlide)];

  @override
  bool get hasBoardCursor => false;

  @override
  bool handleKey(LogicalKeyboardKey key, {required bool down}) {
    if (key == LogicalKeyboardKey.backspace) {
      if (down) undo();
      return true;
    }
    final direction = switch (key) {
      LogicalKeyboardKey.arrowUp => Slide.up,
      LogicalKeyboardKey.arrowDown => Slide.down,
      LogicalKeyboardKey.arrowLeft => Slide.left,
      LogicalKeyboardKey.arrowRight => Slide.right,
      _ => null,
    };
    if (direction == null) return false;
    if (down) slide(direction);
    return true;
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
