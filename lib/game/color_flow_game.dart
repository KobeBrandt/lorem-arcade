import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../ui/app_theme.dart';
import '../ui/color_symbol.dart';
import '../ui/wide_layout.dart';
import 'board.dart';
import 'game_feedback.dart';
import 'game_mode.dart';
import 'level_config.dart';
import 'level_generator.dart';

part 'color_flow_belt.dart';
part 'color_flow_input.dart';
part 'color_flow_layout.dart';
part 'color_flow_render.dart';
part 'color_flow_save.dart';
part 'color_flow_types.dart';
part 'color_flow_update.dart';

enum GameStatus { loading, playing, stuck, failed, won }

/// Builds the puzzle for a level. A [seed] gives the same puzzle every
/// time (daily mode).
typedef LevelSource = Future<Puzzle> Function(LevelConfig config, int? seed);

/// Default level source: runs the generator and solver on a background
/// isolate so a slow search never freezes a frame. Browsers have no
/// isolates; there [compute] runs it on the main thread.
Future<Puzzle> generateInBackground(LevelConfig config, int? seed) =>
    compute(_generate, (config, seed));

Puzzle _generate((LevelConfig, int?) request) {
  final (config, seed) = request;
  return LevelGenerator(random: seed == null ? null : Random(seed))
      .generate(config);
}

/// Default rush source: a fresh random start board.
Future<Puzzle> rushInBackground(LevelConfig config, int? seed) async =>
    rushStart(config, Random(seed));

/// Snapshot the Flutter HUD shows.
class HudState {
  const HudState({
    required this.level,
    required this.loopCount,
    required this.loopCapacity,
    required this.status,
    required this.blockedTaps,
    this.movesLeft,
    this.secondsLeft,
    this.score,
  });

  final int level;
  final int loopCount;
  final int loopCapacity;
  final GameStatus status;

  /// Goes up by one on every tap that did not fit in the loop.
  /// The HUD flashes the loop bar when it changes.
  final int blockedTaps;

  /// Move limit mode only.
  final int? movesLeft;

  /// Timed mode only.
  final int? secondsLeft;

  /// Endless and rush only: the run score.
  final int? score;
}

class ColorFlowGame extends FlameGame with TapCallbacks {
  ColorFlowGame({
    this.restoreState,
    this.savedLevel,
    this.mode = GameMode.levels,
    this.initialLevel = 1,
    this.seed,
    LevelSource? levelSource,
    this.onLevelReached,
    this.onScore,
    this.onWon,
    this.haptics = true,
    this.reduceMotion = false,
    this.style = const BlockStyle(palette: AppColors.blocks),
    this.sounds = const SilentSounds(),
    this.pace = 1,
  }) : _levelSource =
           levelSource ??
           (mode == GameMode.rush ? rushInBackground : generateInBackground);

  final GameMode mode;

  /// Share of the full speed, see [ArcadeSetup.pace]. The clock of Timed
  /// and Rush slows down with it.
  final double pace;
  final int initialLevel;

  /// A game saved with [saveState]. When it matches this mode (and level,
  /// or seed for daily), the game continues from it instead of building
  /// a new level. Invalid or mismatched data is ignored.
  final Map<String, Object?>? restoreState;

  /// The unfinished game kept for a level, in the form of [restoreState],
  /// or null. Asked for every level that opens later.
  final Map<String, Object?>? Function(int level)? savedLevel;

  /// Fixed generator seed (daily mode), or null for a random level.
  final int? seed;
  final LevelSource _levelSource;

  /// Called with the new level number when the player moves on,
  /// so the app can save progress.
  final ValueChanged<int>? onLevelReached;

  /// Endless and rush: called with the run score whenever it goes up.
  /// In rush every clear scores its combo level (+1, +2, +3, ...).
  final ValueChanged<int>? onScore;

  /// Called when a level is won, before the win overlay shows.
  final ValueChanged<LevelResult>? onWon;
  final bool haptics;

  /// Whether the player asked for less motion: a rejected tap only nudges
  /// its tube. Only the drawing changes, never the play.
  final bool reduceMotion;

  /// Block colors and shapes.
  final BlockStyle style;
  final GameSounds sounds;

  /// Default block colors.
  static const List<Color> palette = AppColors.blocks;

  final Random _random = Random();

  final ValueNotifier<HudState> hud = ValueNotifier(
    const HudState(
      level: 1,
      loopCount: 0,
      loopCapacity: 0,
      status: GameStatus.loading,
      blockedTaps: 0,
    ),
  );

  int level = 1;
  late LevelConfig config;
  Puzzle? _puzzle;
  Board? _board;
  late TubeReservations reservations;
  final List<_FlyingBlock> _flying = [];
  final List<_Sparkle> _sparkles = [];
  GameStatus status = GameStatus.loading;
  int _blockedTaps = 0;
  int _loadToken = 0;
  int _movesLeft = 0;
  int _requestedLevel = 1;
  bool _buildFailed = false;

  /// Blocks on the loop without a target tube, in the order the solver
  /// keeps them (newest tap first). See [_planTargets].
  final List<_FlyingBlock> _waiting = [];

  /// Blocks falling into each tube right now, for the slot they fill.
  List<int> _fallingInto = [];
  double _timeLeft = 0;
  int _score = 0;

  /// Rush: tubes cleared this run. Growth and spawn speed use this,
  /// not the score.
  int _clears = 0;

  /// Rush: the next spawn group, kept until the belt has room for it.
  List<RushSpawn>? _nextSpawn;

  /// Rush: spawns new blocks on a timer. Tests turn it off to spawn by hand.
  @visibleForTesting
  bool autoSpawn = true;

  /// Rush: time since the last new block, and the seconds left before
  /// each bursting tube empties (0 when it is not bursting).
  double _spawnTimer = 0;
  List<double> _clearTimers = [];

  /// Rush: loop distance of the spawn point (top center of the loop).
  double _spawnDistance = 0;

  /// Why the level failed, shown on the fail overlay.
  String failReason = '';

  /// Loop blocks of a belt-full start, spawned once the layout is ready.
  bool _loopPending = false;
  double _time = 0;

  /// Remaining shake and completion pulse time per tube, in seconds.
  List<double> _shake = [];
  List<double> _pulse = [];

  /// Accepted taps and play time of this attempt, for [LevelResult].
  int _taps = 0;
  double _playTime = 0;

  /// Completions within [_comboWindow] seconds of each other.
  int _combo = 0;
  double _lastCompleteTime = double.negativeInfinity;
  double _comboLabelTime = 0;
  TextPainter? _comboPainter;
  int _comboPainterValue = 0;

  /// Combo strength of each tube's completion pulse.
  List<int> _pulseCombo = [];

  /// Time since the board started, for the slide-in of the tubes.
  double _slideTime = 0;

  /// Level 1 hint: visible until the first tap on a tube.
  bool _hintVisible = false;
  int _hintTube = 0;

  /// A tap made while the tubes slide in, applied when the slide ends.
  int? _queuedTap;

  /// Paused by the app (for example when it goes to the background).
  bool _paused = false;

  /// Blocks put on the loop once the layout is ready (belt-full start or
  /// a restored game).
  List<int> _pendingLoop = const [];

  /// Bumped on every relayout and every board change, so the Flutter
  /// screen can rebuild its accessibility labels.
  final ValueNotifier<int> layoutVersion = ValueNotifier(0);
  bool _versionBumpScheduled = false;

  /// Top system inset (status bar), set by the Flutter screen.
  double _topInset = 0;
  set topInset(double value) {
    if (value == _topInset) return;
    _topInset = value;
    _relayout();
  }

  /// Bottom system inset (navigation bar), set by the Flutter screen.
  double _bottomInset = 0;
  set bottomInset(double value) {
    if (value == _bottomInset) return;
    _bottomInset = value;
    _relayout();
  }

  /// Height of the Flutter HUD below the top inset.
  double _hudHeight = 96;
  set hudHeight(double value) {
    if (value == _hudHeight) return;
    _hudHeight = value;
    _relayout();
  }

  /// Room for the panel beside the board in a wide window; none (the
  /// default) elsewhere. A wide board is zoomed to fill the rest.
  EdgeInsets? _panelInset;
  set panelInset(EdgeInsets? value) {
    if (value == _panelInset) return;
    _panelInset = value;
    _relayout();
  }

  /// Smallest area of a wide board before it is zoomed.
  static const Size _wideBoard = Size(800, 600);

  /// Where the board starts on the screen, how much it is zoomed, and
  /// its size before that.
  Offset _origin = Offset.zero;
  double _zoom = 1;
  Size _area = Size.zero;

  /// System text scale factor, used for all text drawn on the canvas.
  double _textScale = 1;
  set textScale(double value) {
    if (value == _textScale) return;
    _textScale = value;
    _centerKey = '';
    _comboPainter = null;
    wake();
  }

  // Layout.
  late Rect _loopRect;
  late ui.Path _loopPath;
  late ui.PathMetric _metric;
  late List<Rect> _tubeRects;
  late List<Rect> _tapRects;
  late List<double> _dropDistance;
  late double _slotHeight;
  late double _tubeAreaCenter;
  List<Rect> _cardRects = const [];
  List<Paint> _cardFills = const [];
  bool _layoutReady = false;

  // Cached paints.
  final Paint _cardBorder = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = AppColors.glassBorder;
  final Paint _loopBorder = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = _channelWidth + 2
    ..color = AppColors.glassBorder;
  final Paint _loopWell = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = _channelWidth
    ..color = AppColors.well;
  final Paint _arrowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = const Color(0x33FFFFFF);
  final Paint _tubeFill = Paint()..color = AppColors.well;
  final Paint _tubeOutline = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  final Paint _blockPaint = Paint();
  final Paint _shinePaint = Paint()..color = const Color(0x59FFFFFF);
  final Paint _symbolPaint = Paint();
  final Paint _glowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
  final Paint _sparklePaint = Paint();
  final Paint _atlasPaint = Paint()..filterQuality = FilterQuality.low;

  // Center text, rebuilt only when the content changes.
  TextPainter? _centerPainter;
  String _centerKey = '';
  late TextPainter _questionPainter;
  late TextPainter _lockPainter;
  late final TextPainter _fingerPainter = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(Icons.touch_app_rounded.codePoint),
      style: TextStyle(
        fontFamily: Icons.touch_app_rounded.fontFamily,
        package: Icons.touch_app_rounded.fontPackage,
        fontSize: 44,
        color: AppColors.text,
        shadows: const [Shadow(blurRadius: 12, color: Color(0x99000000))],
      ),
    ),
  )..layout();

  // Particle batch drawing.
  ui.Image? _sprite;

  /// Set by [disposeResources]; the notifiers must not change after it.
  bool _resourcesDisposed = false;
  Float32List _transforms = Float32List(0);
  Float32List _rects = Float32List(0);
  Int32List _colors = Int32List(0);

  Board get board => _board!;

  /// Current combo count (0 before the first completion).
  @visibleForTesting
  int get combo => _combo;

  /// Accepted taps this attempt.
  @visibleForTesting
  int get taps => _taps;

  /// Endless and rush: the score of this run. Tests may set it in rush to
  /// skip ahead to a later stage.
  @visibleForTesting
  int get score => _score;
  @visibleForTesting
  set score(int value) => _score = value;

  /// Rush: tubes cleared this run. Tests may set it to skip ahead to a
  /// later stage.
  @visibleForTesting
  int get clears => _clears;
  @visibleForTesting
  set clears(int value) => _clears = value;

  /// Rush: seconds between two new blocks right now.
  double get spawnInterval => rushSpawnInterval(_clears);

  /// True while the tubes slide in; a tap is queued until it ends.
  bool get isSliding =>
      _board != null &&
      _slideTime < _slideDelay * (board.tubeCount - 1) + _slideDuration;

  /// True when no blocks are moving. Used by tests.
  @visibleForTesting
  bool get isSettled => _flying.isEmpty;

  /// True while the game is paused: nothing moves and taps are ignored.
  bool get isPaused => _paused;

  /// Stops all updates (timer, spawns, belt) until [resume].
  void pause() {
    _paused = true;
    _quietFor = 0;
  }

  void resume() {
    _paused = false;
    wake();
  }

  // Drawing stops a while after the last change, to save the battery.

  /// Seconds a paused game still draws, so the first frame behind a card
  /// is there.
  static const double _drawWhilePaused = 0.5;

  /// The same behind the Won, Stuck and Failed cards.
  static const double _drawAfterResult = 3;

  /// Seconds the arrows still move on a board that waits for a tap.
  static const double _drawWhileIdle = 10;

  double _quietFor = 0;
  bool _stoppedDrawing = false;

  /// How long the game may still draw, or null while it has to.
  double? get _drawTime {
    if (_paused) return _drawWhilePaused;
    return switch (status) {
      GameStatus.won ||
      GameStatus.stuck ||
      GameStatus.failed => _drawAfterResult,
      GameStatus.loading => null,
      GameStatus.playing => _waitsForTap ? _drawWhileIdle : null,
    };
  }

  /// True when no clock runs and no block is on its way or on the loop.
  bool get _waitsForTap =>
      mode != GameMode.timed &&
      mode != GameMode.rush &&
      _flying.isEmpty &&
      !isSliding;

  /// Draws again. Call it on every touch and key, and when the board or
  /// its place changed.
  void wake() {
    _quietFor = 0;
    if (!_stoppedDrawing) return;
    _stoppedDrawing = false;
    resumeEngine();
  }

  /// Notes [dt] quiet seconds. True when the game stops drawing now.
  bool _stopsDrawing(double dt) {
    final drawTime = _drawTime;
    _quietFor = drawTime == null ? 0 : _quietFor + dt;
    if (drawTime == null || _quietFor < drawTime) return false;
    _stoppedDrawing = true;
    pauseEngine();
    return true;
  }

  /// Frees [hud], [layoutVersion] and the particle sprite. Call once the
  /// host is done with this game, after its last [saveState]; GameWidget
  /// may attach a removed game again, so onRemove does not do this. Safe
  /// to call more than once.
  void disposeResources() {
    if (_resourcesDisposed) return;
    _resourcesDisposed = true;
    hud.dispose();
    layoutVersion.dispose();
    _sprite?.dispose();
    _sprite = null;
  }

  /// This attempt has an accepted tap (or, in rush and endless, a score).
  bool get hasProgress =>
      _taps > 0 ||
      ((mode == GameMode.rush || mode == GameMode.endless) && _score > 0);

  /// Number of tubes on screen (0 while there is no layout).
  int get tubeCount => _layoutReady ? _tubeRects.length : 0;

  /// Tap area of [tube] in game coordinates, as used for taps.
  Rect tubeTapRect(int tube) =>
      _layoutReady ? _toScreen(_tapRects[tube]) : Rect.zero;

  /// X of the point on the loop where blocks for [tube] drop off.
  @visibleForTesting
  double tubeDropX(int tube) => _pointOnLoop(_dropDistance[tube], 0).dx;

  /// Spoken name of [color]: its shape, which is right in every theme.
  static String _colorName(int color) =>
      color == Board.rainbow ? 'rainbow' : colorSymbolName(color);

  /// The runs of equal colors in [tube] from the top down, for example
  /// 'circle x2, then star x1'. Hidden blocks stay out.
  String _spokenRuns(Board b, int tube) {
    final blocks = b.tubes[tube];
    final runs = <(int, int)>[];
    for (var i = blocks.length - 1; i >= 0; i--) {
      if (b.hidden[tube].contains(i)) continue;
      final (color, count) = runs.isEmpty ? (blocks[i], 0) : runs.last;
      if (color == blocks[i] && runs.isNotEmpty) {
        runs.last = (color, count + 1);
      } else {
        runs.add((blocks[i], 1));
      }
    }
    return [for (final (color, count) in runs) '${_colorName(color)} x$count']
        .join(', then ');
  }

  /// Screen reader label for [tube], for example
  /// 'Tube 3, 4 of 6 blocks, top: circle x2, then star x2'.
  String tubeLabel(int tube) {
    final b = _board;
    final name = 'Tube ${tube + 1}';
    if (b == null || tube < 0 || tube >= b.tubeCount) return name;
    final t = b.tubes[tube];
    if (t.isEmpty) return '$name, empty';
    final parts = <String>['$name, ${t.length} of ${b.tubeSize} blocks'];
    if (b.isComplete(tube)) {
      parts.add('sorted');
    } else if (b.isLocked(tube, t.length - 1)) {
      parts.add('locked top: ${_spokenRuns(b, tube)}');
    } else {
      parts.add('top: ${_spokenRuns(b, tube)}');
    }
    final hidden = b.hidden[tube].length;
    if (hidden > 0) {
      parts.add('$hidden hidden ${hidden == 1 ? 'block' : 'blocks'}');
    }
    return parts.join(', ');
  }

  // Transparent: the Flutter screen paints the gradient background.
  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Future<void> onLoad() async {
    final sprite = await _buildSprite();
    if (_resourcesDisposed) {
      sprite.dispose();
      return;
    }
    _sprite = sprite;
    final saved = restoreState;
    if (saved != null && _restore(saved, initialLevel)) return;
    await startLevel(initialLevel);
  }

  /// Goes on with the game kept for [newLevel], or builds a new puzzle
  /// for it. With [save], the level is reported to [onLevelReached] once
  /// it has started.
  Future<void> startLevel(int newLevel, {bool save = false}) async {
    final kept = savedLevel?.call(newLevel);
    if (kept != null && _restore(kept, newLevel)) return;
    final token = ++_loadToken;
    status = GameStatus.loading;
    _requestedLevel = newLevel;
    _removeResultOverlays();
    // The app registers 'loading'; tests and other hosts may not.
    if (overlays.registeredOverlays.contains('loading')) {
      overlays.add('loading');
    }
    _publishHudFor(newLevel);

    final newConfig = mode.configFor(newLevel);
    final Puzzle puzzle;
    try {
      puzzle = await _levelSource(newConfig, seed);
    } catch (_) {
      if (token != _loadToken) return;
      _buildFailed = true;
      overlays.remove('loading');
      _fail('Could not build a level');
      return;
    }
    // A newer request (for example a fast double tap) wins.
    if (token != _loadToken) return;

    _buildFailed = false;
    level = newLevel;
    config = newConfig;
    _puzzle = puzzle;
    _begin();
    if (save && mode.hasLevels) onLevelReached?.call(newLevel);
  }

  /// Plays the current puzzle again from the start. After a failed build
  /// it tries to build the level again.
  void retryLevel() {
    // Rush: every retry is a fresh run on a new start board.
    if (mode == GameMode.rush) {
      unawaited(startLevel(1));
      return;
    }
    if (_buildFailed) {
      unawaited(startLevel(_requestedLevel, save: _requestedLevel != level));
      return;
    }
    if (_puzzle == null || status == GameStatus.loading) return;
    _begin();
  }

  /// Endless mode: a new board of the same size; the score keeps going.
  Future<void> skipBoard() =>
      status == GameStatus.loading ? Future.value() : startLevel(level);

  /// The round button in the HUD: Skip in endless, Retry elsewhere.
  void restartPressed() {
    if (mode == GameMode.endless) {
      unawaited(skipBoard());
    } else {
      retryLevel();
    }
  }

  Future<void> nextLevel() => startLevel(level + 1, save: true);

  // ----------------------------------------------------------- save/restore

  /// The game as a JSON-encodable map, to continue later through
  /// [restoreState]. Level modes only; null in rush and endless, while
  /// loading, and once the level is won or failed. Blocks on their way
  /// into a tube count as landed; the others stay on the loop.
  Map<String, Object?>? saveState() => _saveState();

  // ---------------------------------------------------------------- layout

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _relayout();
  }

  // ----------------------------------------------------------------- input

  @override
  void onTapDown(TapDownEvent event) {
    wake();
    if (!_layoutReady || _paused || status == GameStatus.loading) return;
    final tube = _tubeAt(_toBoard(event.canvasPosition.toOffset()));
    if (tube != null) tapTube(tube);
  }

  /// A tap on [tube] (also used by the accessibility layer). During the
  /// slide-in the last tap is queued and applied when the slide ends.
  void tapTube(int tube) {
    wake();
    _tapTube(tube);
  }

  // ---------------------------------------------------------------- update

  @override
  void update(double dt) {
    if (_stopsDrawing(dt) || _paused) return;
    super.update(dt);
    _step(dt);
  }

  /// Rush: puts one block of [color] on the loop at the top center.
  @visibleForTesting
  void spawnBlock(int color, {bool locked = false}) =>
      spawnGroup([RushSpawn(color, locked: locked)]);

  /// Rush: puts [group] on the loop in a row, head at the top center.
  /// Each block drops into the first tube with room from where it is.
  @visibleForTesting
  void spawnGroup(List<RushSpawn> group) => _spawnGroup(group);

  // ---------------------------------------------------------------- render

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (!_layoutReady) return;
    canvas
      ..save()
      ..translate(_origin.dx, _origin.dy)
      ..scale(_zoom);
    _renderCard(canvas);
    _renderLoop(canvas);
    _renderCenter(canvas);
    _renderTubes(canvas);
    _renderParticles(canvas);
    _renderBeltLocks(canvas);
    _renderSparkles(canvas);
    if (_comboLabelTime > 0 && _combo >= 2) _renderCombo(canvas);
    if (_hintVisible) _renderFinger(canvas);
    canvas.restore();
  }
}
