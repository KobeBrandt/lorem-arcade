import 'dart:async';
import 'dart:math';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../arcade/arcade_level_game.dart';
import '../../arcade/tool_button.dart';
import 'grid_guard_levels.dart';
import 'grid_guard_model.dart';
import 'grid_guard_painter.dart';

/// A short red flash where something got hit.
class GuardFlash {
  GuardFlash(this.cell);

  final int cell;
  double age = 0;
}

/// Grid Guard: turn-based tactics on a small board.
///
/// Every foe shows in red where it will hit when the turn ends. Each turn
/// the player plays one of three movement cards on one guard: tap a card,
/// then a lit square. Moving into a foe strikes it: 1 damage and a push
/// one square away. A push into a wall, the edge or another unit hurts;
/// a push into a pit is the end of it. Then the foes attack, move and aim
/// again. Every rule is fixed, so each level is a puzzle.
///
/// The level is won when every foe is gone within the turn limit. It is
/// lost when a guard falls or the turns run out. Stars come from the
/// damage taken and the turns over par, see [guardStars]. Undo takes back
/// whole turns.
class GridGuardGame extends ArcadeLevelGame with TapCallbacks {
  GridGuardGame(super.setup) : level = generateGuardLevel(setup.level) {
    state = level.start();
    _updateStatus();
  }

  /// Widest board on tablets, in logical pixels.
  static const double maxBoardSize = 520;

  final GuardLevel level;
  late GuardState state;
  final List<GuardState> _history = [];
  final GridGuardPainter _painter = GridGuardPainter();

  /// The guard that moves next.
  int selectedHero = 0;

  /// The chosen card in hand, or -1.
  int selectedSlot = -1;

  final List<GuardFlash> flashes = [];

  /// Layout on screen, set in [onGameResize].
  Rect boardRect = Rect.zero;
  double cell = 0;
  Rect hintRect = Rect.zero;
  List<Rect> cardRects = const [];

  /// Real time since the start, for pulses.
  double clock = 0;

  @override
  bool get hasProgress => state.turn > 0;

  bool get canUndo => _history.isNotEmpty && result.value == null;

  @override
  VoidCallback? get undoAction => undo;

  @override
  Widget? buildControls(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([status, result]),
    builder: (context, _) => ToolRow(
      children: handed([
        ToolButton(
          icon: Icons.hourglass_empty_rounded,
          label: 'Wait',
          enabled: result.value == null,
          onPressed: waitTurn,
        ),
        ToolButton.undo(enabled: canUndo, onPressed: undo),
      ], leftHanded: setup.leftHanded),
    ),
  );

  /// Plays of the chosen card by the chosen guard.
  List<GuardMove> get selectedMoves =>
      selectedSlot < 0 ? const [] : state.movesFor(selectedHero, selectedSlot);

  /// The text above the board: what the chosen card does, else the level
  /// tip.
  String get hintText {
    if (selectedSlot >= 0) return state.hand[selectedSlot].help;
    if (level.hint != null) return level.hint!;
    if (level.heroes.length > 1) return 'Tap a guard, a card, then a square.';
    return 'Clear the room. Stay out of the red.';
  }

  @override
  bool get canResume => true;

  @override
  void playMove(String move) {
    if (move == _undoMove) return undo();
    final [hero, slot, target, dest, dir] = move
        .split(' ')
        .map(int.parse)
        .toList();
    play(
      GuardMove(
        hero: hero,
        slot: slot,
        target: target,
        dest: dest,
        strikeDir: dir,
      ),
    );
  }

  static const String _undoMove = 'z';

  @override
  Color backgroundColor() => const Color(0x00000000);

  /// Hint line, cards and gaps around the largest board.
  static const double _fullChrome = 2 * 16 + 44 + 140 + 2 * 12;

  @override
  Size get fullSize =>
      const Size(maxBoardSize + 2 * 16, maxBoardSize + _fullChrome);

  static const double _pad = 16;
  static const double _gap = 12;
  static const double _besideCardWidth = 100;

  /// A low, wide area: the cards in a column beside the board, no tip.
  void _layoutBeside(Vector2 size, double width) {
    final side = min(size.y - _pad * 2, width - _gap - _besideCardWidth);
    final top = (size.y - side) / 2;
    final left = (size.x - side - _gap - _besideCardWidth) / 2;
    hintRect = Rect.zero;
    cell = side / level.layout.size;
    boardRect = Rect.fromLTWH(left, top, side, side);
    final cardH = (side - _gap * 2) / 3;
    cardRects = [
      for (var i = 0; i < 3; i++)
        Rect.fromLTWH(
          boardRect.right + _gap,
          top + i * (cardH + _gap),
          _besideCardWidth,
          cardH,
        ),
    ];
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = _pad, gap = _gap, tipH = 44.0;
    final n = level.layout.size;
    final width = min(size.x - pad * 2, maxBoardSize);
    final cardH = (width * 0.3).clamp(92.0, 140.0);
    final room = size.y - pad * 2 - cardH - gap;
    if (room < ArcadeLevelGame.minSquare * n && size.x > size.y) {
      return _layoutBeside(size, width);
    }
    final showTip = room - tipH - gap >= ArcadeLevelGame.minSquare * n;
    final hintH = showTip ? tipH + gap : 0.0;
    final side = max(40.0, min(width, room - hintH));
    final total = hintH + side + cardH + gap;
    final top = max(pad, (size.y - total) / 2);
    final left = (size.x - width) / 2;
    hintRect = Rect.fromLTWH(left, top, width, showTip ? tipH : 0);
    cell = side / n;
    boardRect = Rect.fromLTWH((size.x - side) / 2, top + hintH, side, side);
    final cardW = (width - gap * 2) / 3;
    final cardTop = boardRect.bottom + gap;
    cardRects = [
      for (var i = 0; i < 3; i++)
        Rect.fromLTWH(left + i * (cardW + gap), cardTop, cardW, cardH),
    ];
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (cell <= 1) return;
    final p = event.canvasPosition.toOffset();
    if (boardRect.contains(p)) {
      final n = level.layout.size;
      final col = ((p.dx - boardRect.left) / cell).floor().clamp(0, n - 1);
      final row = ((p.dy - boardRect.top) / cell).floor().clamp(0, n - 1);
      tapCell(row * n + col);
      return;
    }
    for (var i = 0; i < cardRects.length; i++) {
      if (cardRects[i].inflate(4).contains(p)) {
        selectCard(i);
        return;
      }
    }
  }

  /// Chooses card [slot], or lets go of it when it was chosen.
  void selectCard(int slot) {
    if (result.value != null || slot < 0 || slot >= state.hand.length) return;
    selectedSlot = selectedSlot == slot ? -1 : slot;
    setup.sounds.tap();
    if (setup.haptics) unawaited(HapticFeedback.selectionClick());
  }

  /// A tap on board [cell]: picks a guard, or plays the chosen card when
  /// the cell is lit. Returns true when a turn was played.
  bool tapCell(int cell) {
    if (result.value != null) return false;
    final hero = state.heroAt(cell);
    if (hero >= 0) {
      selectedHero = hero;
      setup.sounds.tap();
      if (setup.haptics) unawaited(HapticFeedback.selectionClick());
      return false;
    }
    for (final move in selectedMoves) {
      if (move.target == cell) {
        play(move);
        return true;
      }
    }
    if (selectedSlot >= 0) setup.sounds.blocked();
    return false;
  }

  /// Skips moving; the foes still act.
  void waitTurn() {
    if (result.value != null) return;
    play(GuardMove.wait);
  }

  /// Takes back the last turn.
  void undo() {
    if (!canUndo) {
      setup.sounds.blocked();
      return;
    }
    state = _history.removeLast();
    logMove(_undoMove);
    selectedSlot = -1;
    flashes.clear();
    setup.sounds.whoosh();
    _updateStatus();
  }

  /// Plays one whole turn. Public for tests.
  void play(GuardMove move) {
    if (result.value != null) return;
    _history.add(state.clone());
    final report = state.play(move);
    logMove(
      '${move.hero} ${move.slot} ${move.target} ${move.dest} '
      '${move.strikeDir}',
    );
    selectedSlot = -1;
    for (final cell in report.hits) {
      flashes.add(GuardFlash(cell));
    }
    if (report.hurt > 0) {
      setup.sounds.blocked();
      if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
    } else if (report.kills > 0) {
      setup.sounds.complete(min(report.kills, 4));
      if (setup.haptics) unawaited(HapticFeedback.lightImpact());
    } else {
      setup.sounds.whoosh();
    }
    _updateStatus();
    if (state.won) {
      if (setup.haptics) unawaited(HapticFeedback.heavyImpact());
      finish(
        ArcadeResult.won(
          guardStars(turns: state.turn, par: level.par, hpLost: state.hpLost),
        ),
      );
    } else if (state.heroDown) {
      finish(const ArcadeResult.lost('A guard fell'));
    } else if (state.turn >= level.turnLimit) {
      finish(const ArcadeResult.lost('Out of turns'));
    }
  }

  @override
  String get semanticsSummary => [
    'Turn ${state.turn} of ${level.turnLimit}, par ${level.par}',
    plural(state.foes.length, 'foe'),
    for (var h = 0; h < state.heroPos.length; h++)
      '${state.heroPos.length > 1 ? 'guard ${h + 1}' : 'guard'} '
          'health ${state.heroHp[h]}',
    if (selectedSlot >= 0) '${state.hand[selectedSlot].title} card chosen',
  ].join(', ');

  /// Nodes for every square and the three cards. Taps do what a
  /// finger tap does.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    final n = level.layout.size;
    final threats = <int>{for (final f in state.foes) ...state.threatCells(f)};
    final lit = {for (final m in selectedMoves) m.target};
    return [
      for (var i = 0; i < n * n; i++)
        ArcadeSemanticsNode(
          rect: Rect.fromLTWH(
            boardRect.left + (i % n) * cell,
            boardRect.top + (i ~/ n) * cell,
            cell,
            cell,
          ),
          label: _squareLabel(i, threats.contains(i), lit.contains(i)),
          onTap: () => tapCell(i),
        ),
      for (var i = 0; i < state.hand.length && i < cardRects.length; i++)
        ArcadeSemanticsNode(
          rect: cardRects[i],
          label:
              '${state.hand[i].title} card, ${state.hand[i].help}'
              '${selectedSlot == i ? ' Chosen.' : ''}',
          onTap: () => selectCard(i),
        ),
    ];
  }

  String _squareLabel(int cell, bool threatened, bool lit) {
    final n = level.layout.size;
    final hero = state.heroAt(cell);
    final foe = state.foeAt(cell);
    return [
      cellName(cell ~/ n, cell % n),
      switch (level.layout.terrain[cell]) {
        GuardTerrain.floor => '',
        GuardTerrain.wall => 'wall',
        GuardTerrain.pit => 'pit',
      },
      if (hero >= 0)
        '${state.heroPos.length > 1 ? 'guard ${hero + 1}' : 'guard'}'
            '${hero == selectedHero && state.heroPos.length > 1 ? ', moves next' : ''}',
      if (foe >= 0)
        '${state.foes[foe].kind.title}, health ${state.foes[foe].hp}',
      if (threatened) 'red, will be hit',
      if (lit) 'lit, tap to move here',
    ].where((part) => part.isNotEmpty).join(', ');
  }

  void _updateStatus() {
    status.value =
        'Turn ${state.turn}/${level.turnLimit} · Par ${level.par} · '
        'Foes ${state.foes.length}';
  }

  @override
  bool get isMoving => flashes.isNotEmpty;

  @override
  void update(double dt) {
    super.update(dt);
    final step = min(dt, 0.1);
    clock += step;
    for (final flash in flashes) {
      flash.age += step;
    }
    flashes.removeWhere((f) => f.age > 0.6);
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
