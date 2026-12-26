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
import '../../arcade/side_keys.dart';
import 'totter_controls.dart';
import 'totter_levels.dart';
import 'totter_model.dart';
import 'totter_painter.dart';
import 'totter_physics.dart';

/// A springy squash of one block, for the wobble after a landing.
class TotterWobble {
  double squash = 0;
  double speed = 0;
}

/// Totter Tower: stack falling blocks into a tower that reaches the goal
/// line and stands there for three seconds.
///
/// A block hangs above the tower. Dragging moves it sideways, a tap (or
/// the turn button) turns it a quarter turn, and the drop button or a
/// quick swipe down lets it go. Letting go of a drag never drops, so the
/// block can be lined up over several drags. The
/// next block shows in the corner, so the order and the turns can be
/// planned. Blocks that fall off cost a life; the third one ends the
/// level. Later levels stand on a narrow pillar, a sloped rock or a
/// seesaw, and gusts of wind (shown by arrows) push the tower.
///
/// Stars: 3, minus one per lost block and one for using more blocks than
/// the par, see [totterStars].
///
/// The endless run ([TotterTowerGame.endless]) never ends on height:
/// keep stacking; the score is the best standing height in tenths of a
/// block, and it ends when three blocks have fallen.
///
/// In Zen ([ArcadeSetup.zen]) fallen blocks cost nothing and the blocks
/// keep coming, see [TotterPlay.zen].
class TotterTowerGame extends ArcadeLevelGame
    with DragCallbacks, TapCallbacks, SideKeys {
  /// One level of the level list.
  TotterTowerGame(super.setup)
    : endless = false,
      play = TotterPlay.level(buildTotterLevel(setup.level), zen: setup.zen) {
    _updateStatus();
  }

  /// An endless run; [runSeed] picks the blocks and gusts.
  TotterTowerGame.endless(super.setup, {int? runSeed})
    : endless = true,
      play = TotterPlay.endless(
        runSeed ?? setup.runSeed ?? Random().nextInt(1 << 20),
      ) {
    _updateStatus();
  }

  /// Blocks across the view (the play area plus a margin).
  static const double viewWidth = TotterPlay.halfWidth * 2 + 0.6;

  /// Widest layout on tablets, in logical pixels.
  static const double maxWidth = 480;

  /// Seconds a hint shows at the start of a level.
  static const double hintTime = 6;

  /// Downward speed, in logical pixels a second, that makes the end of a
  /// drag a swipe that drops the block.
  static const double swipeSpeed = 800;

  /// How many times faster than sideways a swipe must go down to drop.
  static const double swipeSteepness = 2;

  final bool endless;
  final TotterPlay play;

  /// Real time, for animations.
  double clock = 0;

  /// Screen shake, from 0 to 1.
  double shake = 0;

  /// World y of the view's bottom edge; it glides up as the tower grows.
  double cameraBottom = -1.5;

  /// The play area on screen and pixels per block.
  Rect viewRect = Rect.zero;
  double scale = 0;

  /// Springy squash per block, for the wobble.
  final Map<Body, TotterWobble> wobbles = {};

  final TotterPainter _painter = TotterPainter();
  int? _pointer;
  bool _touched = false;
  String _status = '';

  @override
  bool get isRealTime => true;

  /// Without wind, a tower at rest waits for the next drop.
  @override
  bool get isMoving => play.hasWind || !play.isStill;

  @override
  int? get runSeed => endless ? play.seed : null;

  @override
  bool get hasProgress => play.used > 0;

  @override
  int get endlessScore => play.score;

  @override
  Color backgroundColor() => const Color(0x00000000);

  /// A line for the first levels, each bringing one new thing.
  String get hint {
    if (endless) return clock < hintTime ? 'Stack as high as you can' : '';
    if (_touched && play.used > 0 && clock > hintTime) return '';
    return switch (setup.level) {
      1 => 'Drag to move the block, swipe down or press Drop to drop it',
      2 => 'Tap to turn a block. Planks lie flat or stand up',
      3 => 'Wedges: turn them so a flat side faces up',
      4 => 'Ells hook over the edge of a block',
      5 => 'A smaller slab: keep the weight in the middle',
      6 => 'A narrow pillar. Wide blocks hang over the edge',
      7 => 'Wind! Arrows warn before each gust',
      8 => 'A sloped rock: level it out first',
      9 => 'A seesaw: balance the load on both sides',
      10 => 'Stones roll. Give them a hollow to sit in',
      _ => '',
    };
  }

  @override
  Widget? buildControls(BuildContext context) => TotterControls(
    onRotate: rotate,
    onDrop: drop,
    leftHanded: setup.leftHanded,
  );

  /// Shows as much of the tower as a phone does.
  static const double _fullHeight = 760;

  @override
  Size get fullSize => const Size(maxWidth, _fullHeight);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 12.0;
    final width = min(size.x, maxWidth);
    final left = (size.x - width) / 2;
    viewRect = Rect.fromLTWH(
      left + pad,
      pad,
      width - pad * 2,
      max(1, size.y - pad * 2),
    );
    scale = viewRect.width / viewWidth;
  }

  double toScreenX(double x) => viewRect.center.dx + x * scale;
  double toScreenY(double y) => viewRect.bottom - (y - cameraBottom) * scale;
  Offset toScreen(V p) => Offset(toScreenX(p.x), toScreenY(p.y));

  /// Turns the hanging block.
  void rotate() {
    if (result.value != null) return;
    _touched = true;
    play.rotate();
  }

  /// Drops the hanging block.
  void drop() {
    if (result.value != null) return;
    _touched = true;
    play.drop();
  }

  @override
  List<KeyHelp> get keyHelp => [
    KeyHelp('← →', (l) => l.keyMove),
    KeyHelp('↑', (l) => l.keyTurn),
    KeyHelp('↓ Space', (l) => l.keyDrop),
  ];

  @override
  bool handleKey(LogicalKeyboardKey key, {required bool down}) {
    final action = switch (key) {
      LogicalKeyboardKey.arrowUp => rotate,
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.space => drop,
      _ => null,
    };
    if (action == null) return super.handleKey(key, down: down);
    if (down) action();
    return true;
  }

  /// Blocks a second the arrow keys move the hanging block.
  static const double keySpeed = 4;

  void _moveWithKeys(double frame) {
    if (sideways == 0 || result.value != null) return;
    _touched = true;
    play.moveTo(play.hangX + sideways * keySpeed * frame);
  }

  @override
  void pauseEngine() {
    super.pauseEngine();
    _pointer = null;
  }

  @override
  void onTapUp(TapUpEvent event) {
    super.onTapUp(event);
    rotate();
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null) return;
    _pointer = event.pointerId;
    _touched = true;
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    if (event.pointerId != _pointer || scale <= 0) return;
    if (play.hanging == null) return;
    play.moveTo(play.hangX + event.localDelta.x / scale);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId != _pointer) return;
    _pointer = null;
    if (isDropSwipe(event.velocity.x, event.velocity.y)) drop();
  }

  /// Whether a drag that ends at this speed is a swipe down: fast and
  /// mostly straight down, so a sideways drag that ends sloppily stays.
  static bool isDropSwipe(double vx, double vy) =>
      vy >= swipeSpeed && vy >= vx.abs() * swipeSteepness;

  @override
  void onDragCancel(DragCancelEvent event) {
    // First, as Flame ends the drag on a cancel, and that would play it.
    if (event.pointerId == _pointer) _pointer = null;
    super.onDragCancel(event);
  }

  @override
  void update(double dt) {
    super.update(dt);
    tick(dt);
  }

  /// Plays [dt] seconds: the physics, the effects and the outcome.
  @visibleForTesting
  void tick(double dt) {
    final frame = setup.frame(dt, 0.05);
    clock += frame;
    shake = max(0, shake - frame * 3);
    _moveWithKeys(frame);
    play.tick(frame);
    _handleEvents();
    _updateWobbles(frame);
    _updateCamera(frame);
    _updateStatus();
    final outcome = play.outcome;
    if (outcome != null && result.value == null) {
      finish(switch (outcome) {
        TotterOutcome(won: true) => ArcadeResult.won(outcome.stars),
        _ when endless => ArcadeResult.ended(outcome.score, outcome.reason),
        _ => ArcadeResult.lost(outcome.reason),
      });
    }
  }

  void _handleEvents() {
    for (final event in play.events) {
      switch (event) {
        case TotterEvent.rotate:
          setup.sounds.tap();
        case TotterEvent.drop || TotterEvent.gust:
          setup.sounds.whoosh();
        case TotterEvent.land:
          setup.sounds.complete(1);
          _buzz(false);
        case TotterEvent.thud:
          setup.sounds.blocked();
          shake = max(shake, 0.35);
          _buzz(true);
        case TotterEvent.lost:
          // The shell plays the fail sound when the last life is gone.
          if (play.zen || play.lives > 0) setup.sounds.fail();
          shake = max(shake, 0.6);
          _buzz(true);
        case TotterEvent.goal:
          setup.sounds.complete(3);
      }
    }
    play.events.clear();
  }

  void _buzz(bool strong) {
    if (!setup.haptics) return;
    if (strong) {
      unawaited(HapticFeedback.mediumImpact());
    } else {
      unawaited(HapticFeedback.lightImpact());
    }
  }

  void _updateWobbles(double frame) {
    wobbles.removeWhere((body, _) => !play.pieces.contains(body));
    for (final body in play.pieces) {
      final wobble = wobbles.putIfAbsent(body, TotterWobble.new);
      if (body.impact > 0.4) {
        wobble.speed -= min(1.2, body.impact * 0.25);
        body.impact = 0;
      }
      // A stiff, lightly damped spring: a quick jelly bounce.
      wobble.speed += (-260 * wobble.squash - 9 * wobble.speed) * frame;
      wobble.squash = (wobble.squash + wobble.speed * frame).clamp(-0.12, 0.12);
    }
  }

  void _updateCamera(double frame) {
    if (scale <= 0) return;
    final visible = viewRect.height / scale;
    var want = play.hangBottom + 3.2;
    if (!endless) want = max(want, play.goal + 1.6);
    final target = max(-1.5, want - visible);
    cameraBottom += (target - cameraBottom) * min(1.0, frame * 3);
  }

  void _updateStatus() {
    final text = endless
        ? 'Height ${(play.height * 10).floor()} · Best ${play.score} · '
              'Lives ${play.lives}'
        : setup.zen
        ? 'Blocks ${play.used}'
        : 'Blocks ${play.used}/${play.level!.par} · '
              'Left ${play.piecesLeft} · Lives ${play.lives}';
    if (text == _status) return;
    _status = text;
    status.value = text;
  }

  // ------------------------------------------------------- screen reader

  /// Blocks the move buttons of a screen reader shift the hanging block.
  static const double readerStep = 0.25;

  /// '1.5 blocks left of the middle' for world x [x].
  static String sideWords(double x) {
    final d = (x.abs() * 10).round() / 10;
    if (d == 0) return 'in the middle';
    final side = x < 0 ? 'left' : 'right';
    return '${d.toStringAsFixed(1)} blocks $side of the middle';
  }

  /// 'plank, standing up' for [kind] turned [turns] quarter turns.
  static String pieceWords(PieceKind kind, int turns) {
    final t = turns % kind.distinctTurns;
    final how = switch (kind) {
      PieceKind.box || PieceKind.stone => '',
      PieceKind.plank => t == 0 ? ', lying flat' : ', standing up',
      PieceKind.wedge || PieceKind.ell =>
        t == 0 ? ', not turned' : ', turned ${plural(t, 'quarter turn')}',
    };
    return '${kind.name}$how';
  }

  String _num(double v) => v.toStringAsFixed(1);

  @override
  String get semanticsSummary {
    final top = play.pieces.isEmpty
        ? null
        : play.pieces.reduce((a, b) => a.position.y > b.position.y ? a : b);
    final gust = play.upcomingGust;
    final next = play.preview;
    final hang = play.hanging;
    return [
      if (endless)
        'height ${_num(play.height)}, best ${_num(play.bestHeight)}'
      else ...[
        'height ${_num(play.height)} of ${_num(play.goal)}',
        if (play.hold > 0)
          'above the line, hold ${(TotterPlay.holdTime - play.hold).ceil()} '
              'more seconds',
        if (setup.zen)
          plural(play.used, 'block')
        else
          'blocks ${play.used} of par ${play.level!.par}, '
              '${play.piecesLeft} left',
      ],
      if (!setup.zen) plural(play.lives, 'life', 'lives'),
      if (top != null) 'tower top ${sideWords(top.position.x)}',
      if (hang != null)
        'hanging ${pieceWords(hang, play.turns)}, ${sideWords(play.hangX)}'
      else
        'a block is falling',
      if (next != null) 'next ${next.name}',
      if (gust != null)
        'gust to the ${gust.$2 < 0 ? 'left' : 'right'} in '
            '${plural(gust.$1.ceil(), 'second')}',
    ].join(', ');
  }

  /// The hanging block (tap turns it) and move left and right buttons at
  /// the sides. Turn and Drop are also Flutter buttons under the game.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    final hang = play.hanging;
    if (scale <= 0 || hang == null) return const [];
    var box = Rect.zero;
    for (final poly in play.hangingShape()) {
      for (final p in poly) {
        final s = Rect.fromCenter(center: toScreen(p), width: 1, height: 1);
        box = box == Rect.zero ? s : box.expandToInclude(s);
      }
    }
    box = box.intersect(viewRect);
    if (box.width <= 0 || box.height <= 0) {
      box = Rect.fromLTWH(viewRect.left, viewRect.top, viewRect.width, 48);
    }
    final side = Rect.fromLTWH(viewRect.left, box.top, 56, 56);
    void move(double by) {
      if (result.value != null) return;
      _touched = true;
      play.moveTo(play.hangX + by);
      setup.sounds.tap();
    }

    return [
      ArcadeSemanticsNode(
        rect: box,
        label:
            'Hanging ${pieceWords(hang, play.turns)}, '
            '${sideWords(play.hangX)}, tap to turn',
        onTap: rotate,
      ),
      ArcadeSemanticsNode(
        rect: side,
        label: 'Move block left',
        onTap: () => move(-readerStep),
      ),
      ArcadeSemanticsNode(
        rect: side.translate(viewRect.width - side.width, 0),
        label: 'Move block right',
        onTap: () => move(readerStep),
      ),
    ];
  }

  @override
  void render(Canvas canvas) {
    if (scale > 0) {
      if (shake > 0 && !setup.reduceMotion) {
        canvas.save();
        final amount = shake * shake * 6;
        canvas.translate(sin(clock * 91) * amount, cos(clock * 77) * amount);
        _painter.render(canvas, this);
        canvas.restore();
      } else {
        _painter.render(canvas, this);
      }
    }
    super.render(canvas);
  }
}
