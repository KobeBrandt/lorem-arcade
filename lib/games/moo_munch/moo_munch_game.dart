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
import 'moo_munch_arrows.dart';
import 'moo_munch_board.dart';
import 'moo_munch_level.dart';
import 'moo_munch_painter.dart';

/// Moo Munch: steer a cow to the carrots. Every carrot adds a spot to
/// its tail; the fence, rocks and its own tail stop it.
///
/// Levels: eat the level's carrots with [mooLives] lives. A crash costs
/// a life and puts the cow back at the start; stars are the lives left.
/// Endless: one life, the cow gets faster with every carrot, and the
/// score is the carrots eaten. In Zen ([ArcadeSetup.zen]) a crash
/// costs no life; the cow just goes back to the start.
///
/// Turn by swiping on the field, with the arrow buttons under it, or
/// with the arrow keys.
class MooMunchGame extends ArcadeLevelGame with DragCallbacks {
  MooMunchGame.levels(super.setup) : endless = false {
    level = buildMooMunchLevel(setup.level);
    board = MooMunchBoard(
      cols: mooCols,
      rows: mooRows,
      rocks: level.rocks,
      seed: setup.level,
    );
    _updateStatus();
  }

  MooMunchGame.endless(super.setup) : endless = true {
    level = const MooMunchLevel(carrots: 0, stepSeconds: 0.22, rocks: {});
    board = MooMunchBoard(
      cols: mooCols,
      rows: mooRows,
      seed: DateTime.now().millisecondsSinceEpoch,
    );
    _updateStatus();
  }

  /// Swipe distance in logical pixels that counts as one turn.
  static const double swipeDistance = 18;

  final bool endless;
  late final MooMunchLevel level;
  late final MooMunchBoard board;
  final MooMunchPainter _painter = MooMunchPainter();

  int carrots = 0;
  int lives = mooLives;

  /// Fades from 1 to 0 after a crash, for the red flash.
  double crashFlash = 0;

  /// Field rectangle on screen and the size of one cell.
  Rect fieldRect = Rect.zero;
  double cell = 0;

  double _clock = 0;
  Offset _swipe = Offset.zero;

  @override
  bool get isRealTime => true;

  /// The cow waits for the first turn.
  @override
  bool get isMoving => board.moving;

  @override
  bool get hasProgress => board.moving || carrots > 0;

  @override
  int get endlessScore => carrots;

  @override
  Color backgroundColor() => const Color(0x00000000);

  double get stepSeconds =>
      endless ? mooEndlessStep(carrots) : level.stepSeconds;

  /// Queues a turn; plays a tap when it was taken.
  void steer(Heading heading) {
    if (result.value != null) return;
    if (board.turn(heading)) setup.sounds.tap();
  }

  @override
  Widget? buildControls(BuildContext context) => MooMunchArrows(onTurn: steer);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 12.0;
    cell = max(
      1.0,
      min((size.x - pad * 2) / mooCols, (size.y - pad * 2) / mooRows),
    );
    final w = cell * mooCols;
    final h = cell * mooRows;
    fieldRect = Rect.fromLTWH((size.x - w) / 2, (size.y - h) / 2, w, h);
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    _swipe = Offset.zero;
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    _swipe += Offset(event.localDelta.x, event.localDelta.y);
    if (_swipe.distance < swipeDistance) return;
    steer(
      _swipe.dx.abs() > _swipe.dy.abs()
          ? (_swipe.dx > 0 ? Heading.right : Heading.left)
          : (_swipe.dy > 0 ? Heading.down : Heading.up),
    );
    _swipe = Offset.zero;
  }

  @override
  List<KeyHelp> get keyHelp => [KeyHelp('← ↑ ↓ →', (l) => l.keySteer)];

  @override
  bool handleKey(LogicalKeyboardKey key, {required bool down}) {
    final heading = switch (key) {
      LogicalKeyboardKey.arrowUp => Heading.up,
      LogicalKeyboardKey.arrowDown => Heading.down,
      LogicalKeyboardKey.arrowLeft => Heading.left,
      LogicalKeyboardKey.arrowRight => Heading.right,
      _ => null,
    };
    if (heading == null) return false;
    if (down) steer(heading);
    return true;
  }

  @override
  void update(double dt) {
    super.update(dt);
    final frame = setup.frame(dt, 0.1);
    if (crashFlash > 0) crashFlash = max(0, crashFlash - frame * 2);
    if (result.value != null) return;
    _clock += frame;
    while (_clock >= stepSeconds && result.value == null) {
      _clock -= stepSeconds;
      tick();
    }
  }

  /// One cow step. Public for tests.
  @visibleForTesting
  void tick() {
    switch (board.step()) {
      case StepOutcome.idle:
      case StepOutcome.moved:
        break;
      case StepOutcome.ate:
        carrots++;
        setup.sounds.complete(1 + min(carrots ~/ 5, 3));
        if (setup.haptics) unawaited(HapticFeedback.lightImpact());
        if (!endless && carrots >= level.carrots) {
          finish(ArcadeResult.won(lives));
        } else if (board.carrot == null) {
          // The tail fills the whole field.
          finish(
            endless
                ? ArcadeResult.ended(carrots, 'The field is full')
                : ArcadeResult.won(lives),
          );
        }
      case StepOutcome.crashed:
        _crash();
    }
    _updateStatus();
  }

  void _crash() {
    crashFlash = 1;
    if (setup.haptics) unawaited(HapticFeedback.mediumImpact());
    if (endless) {
      finish(ArcadeResult.ended(carrots, 'The cow bumped into something'));
      return;
    }
    if (!setup.zen) lives--;
    if (lives <= 0) {
      finish(const ArcadeResult.lost('Out of lives'));
      return;
    }
    setup.sounds.blocked();
    board.reset();
    _clock = 0;
  }

  void _updateStatus() {
    status.value = endless
        ? 'Carrots $carrots'
        : setup.zen
        ? 'Carrots $carrots/${level.carrots}'
        : 'Carrots $carrots/${level.carrots} · Lives $lives';
  }

  // ------------------------------------------------------- screen reader

  bool _blocked(Cell c) =>
      c.x < 0 ||
      c.y < 0 ||
      c.x >= board.cols ||
      c.y >= board.rows ||
      board.rocks.contains(c) ||
      board.body.contains(c);

  /// Free cells in front of the head going [h] before something stops
  /// the cow.
  int _freeAhead(Heading h) {
    var n = 0;
    var c = board.head;
    while (true) {
      c = (x: c.x + h.dx, y: c.y + h.dy);
      if (_blocked(c)) return n;
      n++;
    }
  }

  /// '3 up, 2 left' from the head to [c].
  String _wayTo(Cell c) {
    final dx = c.x - board.head.x;
    final dy = c.y - board.head.y;
    return [
      if (dy != 0) '${dy.abs()} ${dy < 0 ? 'up' : 'down'}',
      if (dx != 0) '${dx.abs()} ${dx < 0 ? 'left' : 'right'}',
    ].join(', ');
  }

  @override
  String get semanticsSummary {
    final carrot = board.carrot;
    final h = board.facing;
    final sides = [
      for (final s in Heading.values)
        if (s != h && s != h.opposite) '${s.name} ${_freeAhead(s)}',
    ];
    return [
      if (endless)
        'Carrots $carrots'
      else if (setup.zen)
        'Carrots $carrots of ${level.carrots}'
      else
        'Carrots $carrots of ${level.carrots}, '
            '${plural(lives, 'life', 'lives')}',
      board.moving
          ? 'cow going ${h.name}, ${_freeAhead(h)} free ahead'
          : 'cow waiting, use the arrows to start',
      'free cells ${sides.join(', ')}',
      if (carrot != null) 'carrot ${_wayTo(carrot)}',
      'length ${board.body.length}',
    ].join(', ');
  }

  Rect _cellRect(Cell c) => Rect.fromLTWH(
    fieldRect.left + c.x * cell,
    fieldRect.top + c.y * cell,
    cell,
    cell,
  );

  /// The cow's head and the carrot, read only: the arrow buttons under
  /// the field (and swipes and keys) steer.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (cell <= 1) return const [];
    final carrot = board.carrot;
    return [
      ArcadeSemanticsNode(
        rect: _cellRect(board.head).inflate(max(0, (44 - cell) / 2)),
        label:
            'Cow, going ${board.facing.name}, '
            '${_freeAhead(board.facing)} free ahead',
      ),
      if (carrot != null)
        ArcadeSemanticsNode(
          rect: _cellRect(carrot).inflate(max(0, (44 - cell) / 2)),
          label: 'Carrot, ${_wayTo(carrot)} from the cow',
        ),
    ];
  }

  @override
  void render(Canvas canvas) {
    if (cell > 1) _painter.render(canvas, this);
    super.render(canvas);
  }
}
