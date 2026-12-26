import 'dart:async';
import 'dart:math';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../arcade/arcade_level_game.dart';
import '../../arcade/pass_and_play.dart';
import '../../arcade/tool_button.dart';
import 'glow_town_painter.dart';
import 'town_levels.dart';
import 'town_model.dart';

/// Points rising from a lot that was just built on.
class TownPop {
  TownPop(this.cell, this.points);

  final int cell;
  final int points;
  double age = 0;
}

/// Glow Town: build a little night town on a small grid of lots.
///
/// The tray holds every building of the level. Tap a building, then a
/// free lot: it scores right away from what is already built around it,
/// and those points never change. Homes like Homes, Gardens like Homes,
/// Lamps like crowds, Parks like space, Markets like variety, Mills like
/// ponds and Towers like full rows. So the order is the puzzle. Build
/// the whole tray; the score decides the stars, see [townStars]. Undo is
/// free.
///
/// In a two-player match both players build the same level, and the
/// higher score wins, see [turnScore].
class GlowTownGame extends ArcadeLevelGame
    with TapCallbacks
    implements TurnGame {
  GlowTownGame(super.setup) : level = townLevels.of(setup.level) {
    state = level.start();
    kinds = [
      for (final p in TownPiece.values)
        if (level.tray[p.index] > 0) p,
    ];
    _updateStatus();
  }

  /// Widest board on tablets, in logical pixels.
  static const double maxBoardSize = 520;

  /// Seconds a score pop stays on screen.
  static const double popSeconds = 0.9;

  static const double _pad = 16;
  static const double _gap = 10;
  static const double _hintHeight = 44;
  static const double _barHeight = 30;
  static const double _trayHeight = 78;

  final TownLevel level;
  late TownState state;

  /// The kinds in this level's tray, in tray order. Their slots stay put
  /// when a kind runs out.
  late final List<TownPiece> kinds;

  final List<TownState> _history = [];
  final GlowTownPainter _painter = GlowTownPainter();

  /// The building in hand, or null.
  TownPiece? selected;

  final List<TownPop> pops = [];

  /// Layout on screen, set in [onGameResize].
  Rect hintRect = Rect.zero;
  Rect barRect = Rect.zero;
  Rect boardRect = Rect.zero;
  double cell = 0;
  List<Rect> slotRects = const [];

  /// Real time since the start, for the glow and the mill sails.
  double clock = 0;

  @override
  bool get hasProgress => state.moves.isNotEmpty;

  @override
  TurnScore get turnScore => PointsScore(state.score);

  bool get canUndo => _history.isNotEmpty && result.value == null;

  @override
  VoidCallback? get undoAction => undo;

  @override
  Widget? buildControls(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([status, result]),
    builder: (context, _) => ToolRow(
      children: handed([
        ToolButton.undo(enabled: canUndo, onPressed: undo),
      ], leftHanded: setup.leftHanded),
    ),
  );

  /// The text above the board: the rule of the building in hand, else
  /// the level tip.
  String get hintText {
    final piece = selected;
    if (piece != null) return '${piece.title}: ${_ruleOf(piece)}';
    return level.hint ?? 'Tap a building below, then a free lot.';
  }

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    if (move == _undoMove) return undo();
    final [piece, cell] = move.split(' ').map(int.parse).toList();
    build(TownPiece.values[piece], cell);
  }

  static const String _undoMove = 'z';

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Size get fullSize => const Size(
    maxBoardSize + _pad * 2,
    maxBoardSize + _pad * 2 + _hintHeight + _barHeight + _trayHeight + _gap * 3,
  );

  static const int _besideColumns = 3;
  static const double _besideSlotWidth = 48;

  /// A low, wide area: the buildings beside the board, no tip.
  void _layoutBeside(Vector2 size, double width) {
    const trayW =
        _besideColumns * _besideSlotWidth + (_besideColumns - 1) * _gap;
    final side = min(
      size.y - _pad * 2 - _barHeight - _gap,
      width - _gap - trayW,
    );
    final top = (size.y - side - _barHeight - _gap) / 2;
    final left = (size.x - side - _gap - trayW) / 2;
    hintRect = Rect.zero;
    barRect = Rect.fromLTWH(left, top, side + _gap + trayW, _barHeight);
    cell = side / level.layout.size;
    boardRect = Rect.fromLTWH(left, barRect.bottom + _gap, side, side);
    final rows = (kinds.length / _besideColumns).ceil();
    final slotH = min(_trayHeight, (side - _gap * (rows - 1)) / rows);
    slotRects = [
      for (var i = 0; i < kinds.length; i++)
        Rect.fromLTWH(
          boardRect.right +
              _gap +
              (i % _besideColumns) * (_besideSlotWidth + _gap),
          boardRect.top + (i ~/ _besideColumns) * (slotH + _gap),
          _besideSlotWidth,
          slotH,
        ),
    ];
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    final width = min(size.x - _pad * 2, maxBoardSize);
    final n = level.layout.size;
    const fixed = _barHeight + _trayHeight + _gap * 2;
    const tip = _hintHeight + _gap;
    final room = size.y - _pad * 2 - fixed;
    if (room < ArcadeLevelGame.minSquare * n && size.x > size.y) {
      return _layoutBeside(size, width);
    }
    final showTip = room - tip >= ArcadeLevelGame.minSquare * n;
    final hintH = showTip ? tip : 0.0;
    final side = max(40.0, min(width, room - hintH));
    final total = hintH + fixed + side;
    final top = max(_pad, (size.y - total) / 2);
    final left = (size.x - width) / 2;
    hintRect = Rect.fromLTWH(left, top, width, showTip ? _hintHeight : 0);
    barRect = Rect.fromLTWH(left, top + hintH, width, _barHeight);
    cell = side / n;
    boardRect = Rect.fromLTWH(
      (size.x - side) / 2,
      barRect.bottom + _gap,
      side,
      side,
    );
    slotRects = _slots(left, boardRect.bottom + _gap, width);
  }

  List<Rect> _slots(double left, double top, double width) {
    final n = kinds.length;
    final slotW = (width - _gap * (n - 1)) / n;
    return [
      for (var i = 0; i < n; i++)
        Rect.fromLTWH(left + i * (slotW + _gap), top, slotW, _trayHeight),
    ];
  }

  @override
  void onTapDown(TapDownEvent event) => tapAt(event.canvasPosition.toOffset());

  /// A tap at [p] in game coordinates. Public for tests.
  void tapAt(Offset p) {
    if (cell <= 1) return;
    if (boardRect.contains(p)) {
      tapCell(_cellAt(p));
      return;
    }
    for (var i = 0; i < slotRects.length; i++) {
      if (slotRects[i].inflate(4).contains(p)) {
        selectPiece(kinds[i]);
        return;
      }
    }
  }

  int _cellAt(Offset p) {
    final n = level.layout.size;
    final col = ((p.dx - boardRect.left) / cell).floor().clamp(0, n - 1);
    final row = ((p.dy - boardRect.top) / cell).floor().clamp(0, n - 1);
    return row * n + col;
  }

  /// Takes [piece] in hand, or puts it back when it was in hand.
  void selectPiece(TownPiece piece) {
    if (result.value != null) return;
    if (state.left[piece.index] == 0) {
      setup.sounds.blocked();
      return;
    }
    selected = selected == piece ? null : piece;
    setup.sounds.tap();
    if (setup.haptics) unawaited(HapticFeedback.selectionClick());
  }

  /// A tap on lot [cell]: builds the building in hand there. Returns
  /// true when it was built.
  bool tapCell(int cell) {
    final piece = selected;
    if (result.value != null || piece == null) return false;
    if (!state.canPlace(piece, cell)) {
      setup.sounds.blocked();
      return false;
    }
    build(piece, cell);
    return true;
  }

  /// Builds [piece] on [cell] and ends the level once the tray is
  /// empty. Public for tests.
  void build(TownPiece piece, int cell) {
    if (result.value != null || !state.canPlace(piece, cell)) return;
    _history.add(state.clone());
    final points = state.place(piece, cell);
    logMove('${piece.index} $cell');
    pops.add(TownPop(cell, points));
    if (state.left[piece.index] == 0) selected = null;
    _feedback(points);
    _updateStatus();
    if (state.done) _finishLevel();
  }

  void _feedback(int points) {
    if (points > 0) {
      setup.sounds.complete(min(points, 4));
      if (setup.haptics) unawaited(HapticFeedback.lightImpact());
    } else {
      setup.sounds.whoosh();
    }
  }

  void _finishLevel() {
    final stars = townStars(state.score, level.goals);
    if (stars == 0) {
      finish(const ArcadeResult.lost('Short of the goal'));
      return;
    }
    if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
    finish(ArcadeResult.won(stars));
  }

  /// Takes back the last building.
  void undo() {
    if (!canUndo) {
      setup.sounds.blocked();
      return;
    }
    state = _history.removeLast();
    logMove(_undoMove);
    pops.clear();
    setup.sounds.whoosh();
    _updateStatus();
  }

  @override
  String get semanticsSummary => [
    'Score ${state.score}, goal ${level.goal}, '
        '3 stars at ${level.goals.last}',
    '${plural(state.piecesLeft, 'building')} left',
    if (selected != null) '${selected!.title} in hand',
  ].join(', ');

  /// Nodes for every lot and the tray slots. Taps do what a finger
  /// tap does.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    return [
      for (var i = 0; i < level.layout.cellCount; i++)
        ArcadeSemanticsNode(
          rect: cellRect(i),
          label: _lotLabel(i),
          onTap: () => tapCell(i),
        ),
      for (var i = 0; i < kinds.length; i++)
        ArcadeSemanticsNode(
          rect: slotRects[i],
          label: _slotLabel(kinds[i]),
          onTap: () => selectPiece(kinds[i]),
        ),
    ];
  }

  /// Where lot [i] is on screen.
  Rect cellRect(int i) {
    final n = level.layout.size;
    return Rect.fromLTWH(
      boardRect.left + (i % n) * cell,
      boardRect.top + (i ~/ n) * cell,
      cell,
      cell,
    );
  }

  String _lotLabel(int i) {
    final n = level.layout.size;
    final piece = state.built[i];
    final ground = switch (level.layout.ground[i]) {
      TownGround.open => '',
      TownGround.rock => 'rock',
      TownGround.water => 'pond',
      TownGround.glow => 'glowing lot, double points',
    };
    final hand = selected;
    return [
      cellName(i ~/ n, i % n),
      ground,
      if (piece != null) piece.title,
      if (piece == null && state.layout.isBuildable(i)) 'free',
      if (hand != null && state.canPlace(hand, i))
        '${hand.title} here scores ${state.pointsFor(hand, i)}',
    ].where((part) => part.isNotEmpty).join(', ');
  }

  String _ruleOf(TownPiece piece) => piece.ruleOn(ponds: level.layout.hasPonds);

  String _slotLabel(TownPiece piece) =>
      '${piece.title}, ${state.left[piece.index]} left. '
      'Scores ${_ruleOf(piece)}'
      '${selected == piece ? ' In hand.' : ''}';

  void _updateStatus() {
    status.value =
        'Score ${state.score} · Goal ${level.goal} · '
        'Left ${state.piecesLeft}';
  }

  @override
  bool get isMoving => pops.isNotEmpty;

  @override
  void update(double dt) {
    super.update(dt);
    final step = min(dt, 0.1);
    clock += step;
    for (final pop in pops) {
      pop.age += step;
    }
    pops.removeWhere((p) => p.age > popSeconds);
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
