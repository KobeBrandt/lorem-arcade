import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show BuildContext, Widget;

import '../../arcade/arcade_level_game.dart';
import '../../arcade/finger_drags.dart';
import '../../ui/color_symbol.dart';
import 'ink_ramp_controls.dart';
import 'ink_ramp_levels.dart';
import 'ink_ramp_model.dart';
import 'ink_ramp_painter.dart';

/// Where a level stands.
enum InkPhase {
  /// Lines can be drawn.
  drawing,

  /// The balls are rolling.
  running,

  /// The run ended without enough balls in the cups.
  missed,

  /// Enough balls landed.
  won,
}

/// A short burst where a ball popped or landed, in world units.
class InkPuff {
  InkPuff(this.at, this.color);

  final Offset at;
  final Color color;
  double age = 0;
}

/// Ink Ramp: draw lines with a finger, then tap Go. Balls drop from the
/// spout and roll on the lines; get enough of them into the cup.
///
/// Ink is limited; less ink gives more stars, see [inkStars]. Striped
/// zones and solid blocks take no ink. Later levels add spikes that pop
/// balls, bouncy pads, fans, sliding gates, colored balls that need the
/// cup of their color, and stars to roll through for full marks.
///
/// Reset puts the balls back and keeps the lines; Clear wipes the lines.
/// A run that misses never loses the level, so the only limit is the
/// ink; in Zen ([ArcadeSetup.zen]) the ink never runs out.
class InkRampGame extends ArcadeLevelGame with DragCallbacks, FingerDrags {
  InkRampGame(super.setup) : board = inkLevels.of(setup.level) {
    _updateStatus();
  }

  /// Seconds between the winning ball and the result card.
  static const double winDelay = 0.7;

  /// Seconds a puff shows.
  static const double puffLife = 0.45;

  /// Finger moves shorter than this (world units) add no point.
  static const double pointStep = 2;

  final InkLevel board;

  /// Lines drawn so far, as points in world units.
  final List<List<Offset>> strokes = [];

  /// The line under the finger, or null.
  List<Offset>? current;

  final ValueNotifier<InkPhase> phase = ValueNotifier(InkPhase.drawing);

  /// The run while balls roll, and after it until Reset.
  InkSim? sim;

  /// Real time since the start, for animations.
  double clock = 0;

  /// Shows briefly after a line hit a no-ink spot.
  double blockedFlash = 0;

  /// Where the last no-ink hit was.
  Offset blockedAt = Offset.zero;

  final List<InkPuff> puffs = [];

  // Screen layout, set in onGameResize.
  Rect boardRect = Rect.zero;
  double scale = 0;

  final InkRampPainter _painter = InkRampPainter();
  int? _pointer;
  bool _waitForClear = false;
  double _winLeft = -1;
  double _lastHaptic = -10;
  String _statusText = '';

  @override
  bool get isRealTime => true;

  /// While lines are drawn only the spout and the stars glow.
  @override
  bool get isMoving =>
      phase.value == InkPhase.running || phase.value == InkPhase.won;

  @override
  bool get hasProgress => strokes.isNotEmpty;

  /// Pours that did not fill every cup.
  int _failedPours = 0;

  @override
  int get failedTries => _failedPours;

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  VoidCallback? get undoAction => undo;

  @override
  Widget? buildControls(BuildContext context) => InkRampControls(game: this);

  /// Ink used by all lines, the current one too.
  double get inkUsed =>
      inkOf(strokes) + (current == null ? 0 : strokeLength(current!));

  /// Ink still to draw with; endless in Zen.
  double get inkLeft =>
      setup.zen ? double.infinity : max(0, board.budget - inkUsed);

  /// Stars the current ink would give, before missed pickups.
  int get inkStarsNow => inkStars(inkUsed, board.par, board.budget);

  Color colorOf(int id) {
    if (id < 0) return InkRampPainter.plainBall;
    final palette = setup.style.palette;
    return palette[id % palette.length];
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    const pad = 10.0;
    final w = max(1.0, size.x - pad * 2);
    final h = max(1.0, size.y - pad * 2);
    scale = min(w / worldWidth, h / worldHeight);
    final bw = worldWidth * scale;
    final bh = worldHeight * scale;
    boardRect = Rect.fromLTWH((size.x - bw) / 2, (size.y - bh) / 2, bw, bh);
  }

  Offset toWorld(Offset screen) =>
      (screen - boardRect.topLeft) / (scale <= 0 ? 1 : scale);

  Offset toScreen(Offset world) => boardRect.topLeft + world * scale;

  // ---- Drawing ----

  /// Starts a line at world point [p]. False when no line may start.
  @visibleForTesting
  bool beginStroke(Offset p) {
    if (phase.value != InkPhase.drawing || result.value != null) return false;
    _waitForClear = false;
    if (inkLeft <= 0.5) {
      _block(p);
      return false;
    }
    if (!board.canDrawAt(p)) {
      _block(p);
      _waitForClear = true;
      return false;
    }
    current = [p];
    return true;
  }

  /// Moves the finger to world point [p] while drawing.
  @visibleForTesting
  void extendStroke(Offset p) {
    if (phase.value != InkPhase.drawing) return;
    final line = current;
    if (line == null) {
      // After a no-ink spot, a new line starts once the finger is clear.
      if (_waitForClear && board.canDrawAt(p) && inkLeft > 0.5) {
        _waitForClear = false;
        current = [p];
      }
      return;
    }
    final last = line.last;
    var next = p;
    final step = (next - last).distance;
    if (step < pointStep) return;
    final left = inkLeft;
    var outOfInk = false;
    if (step > left) {
      next = last + (next - last) * (left / step);
      outOfInk = true;
    }
    if (!board.canDrawSegment(last, next)) {
      _block(next);
      endStroke();
      _waitForClear = true;
      return;
    }
    line.add(next);
    if (outOfInk) {
      _block(next);
      endStroke();
    }
  }

  /// Ends the line under the finger. Very short lines are dropped.
  @visibleForTesting
  void endStroke() {
    final line = current;
    current = null;
    if (line == null) return;
    if (line.length >= 2 && strokeLength(line) >= 2.5) {
      strokes.add(line);
      setup.sounds.tap();
    }
    _updateStatus();
  }

  void _block(Offset at) {
    blockedAt = at;
    if (blockedFlash <= 0.2) setup.sounds.blocked();
    blockedFlash = 1;
  }

  /// Takes back the last line.
  void undo() {
    if (phase.value != InkPhase.drawing || strokes.isEmpty) return;
    strokes.removeLast();
    setup.sounds.tap();
    _updateStatus();
  }

  /// Wipes every line and puts the balls back.
  void clear() {
    if (phase.value == InkPhase.won) return;
    reset();
    if (strokes.isEmpty) return;
    strokes.clear();
    setup.sounds.whoosh();
    _updateStatus();
  }

  /// Puts the balls back and keeps the lines.
  void reset() {
    if (phase.value == InkPhase.won) return;
    current = null;
    lineStart = null;
    sim = null;
    puffs.clear();
    phase.value = InkPhase.drawing;
    _updateStatus();
  }

  /// Reset takes the place of Go, so the second tap of a double tap on Go
  /// must not count.
  static const double _doubleTapSeconds = 0.4;
  double _wentAt = 0;

  /// The Reset button: [reset], unless the balls only just started.
  void tapReset() {
    final justWent =
        phase.value == InkPhase.running && clock - _wentAt < _doubleTapSeconds;
    if (!justWent) reset();
  }

  /// Drops the balls.
  void go() {
    if (phase.value != InkPhase.drawing || result.value != null) return;
    endStroke();
    sim = InkSim(board, [for (final s in strokes) List.of(s)]);
    phase.value = InkPhase.running;
    _wentAt = clock;
    setup.sounds.whoosh();
    _updateStatus();
  }

  /// Draws [lines] at once, for tests and the level check.
  @visibleForTesting
  void drawLines(List<List<Offset>> lines) {
    for (final line in lines) {
      strokes.add(List.of(line));
    }
    _updateStatus();
  }

  // ---- Input ----

  @override
  void pauseEngine() {
    super.pauseEngine();
    if (_pointer != null) endStroke();
    _pointer = null;
  }

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    if (_pointer != null) return;
    _pointer = event.pointerId;
    beginStroke(toWorld(event.localPosition.toOffset()));
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    if (event.pointerId != _pointer) return;
    extendStroke(toWorld(fingerOf(event)));
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    if (event.pointerId != _pointer) return;
    _pointer = null;
    _waitForClear = false;
    endStroke();
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    if (event.pointerId != _pointer) return;
    _pointer = null;
    _waitForClear = false;
    endStroke();
  }

  // ---- Play ----

  @override
  void update(double dt) {
    super.update(dt);
    tick(dt);
  }

  /// Plays [dt] seconds. Frames longer than 50 ms count as 50 ms.
  @visibleForTesting
  void tick(double dt) {
    final frame = setup.frame(dt, 0.05);
    clock += frame;
    blockedFlash = max(0, blockedFlash - frame * 2.5);
    for (final p in puffs) {
      p.age += frame;
    }
    puffs.removeWhere((p) => p.age > puffLife);
    if (_winLeft >= 0) {
      _winLeft -= frame;
      if (_winLeft < 0) _finishWin();
      return;
    }
    final run = sim;
    if (run == null || phase.value != InkPhase.running) return;
    run.advance(frame);
    _handle(run);
    if (run.won) {
      phase.value = InkPhase.won;
      _winLeft = winDelay;
      _buzz(force: true);
    } else if (run.done) {
      phase.value = InkPhase.missed;
      _failedPours++;
      setup.sounds.fail();
    }
    _updateStatus();
  }

  void _handle(InkSim run) {
    for (final e in run.events) {
      switch (e.kind) {
        case SimEventKind.drop:
          break;
        case SimEventKind.bounce:
          setup.sounds.tap();
        case SimEventKind.landed:
          setup.sounds.complete(min(run.totalCaught, 6));
          _puff(e.at, colorOf(e.color));
          _buzz();
        case SimEventKind.pickup:
          setup.sounds.complete(4);
          _puff(e.at, InkRampPainter.gold);
        case SimEventKind.wrong:
        case SimEventKind.pop:
          setup.sounds.blocked();
          _puff(e.at, InkRampPainter.popColor);
      }
    }
    run.events.clear();
  }

  void _finishWin() {
    final run = sim;
    final missed = board.pickups.length - (run?.pickedUp.length ?? 0);
    finish(
      ArcadeResult.won(
        inkStars(inkUsed, board.par, board.budget, missed: missed),
      ),
    );
  }

  void _puff(Offset at, Color color) {
    if (puffs.length > 24) puffs.removeAt(0);
    puffs.add(InkPuff(at, color));
  }

  void _buzz({bool force = false}) {
    if (!setup.haptics) return;
    if (!force && clock - _lastHaptic < 0.15) return;
    _lastHaptic = clock;
    unawaited(HapticFeedback.lightImpact());
  }

  /// Ink left as a share of the budget, 0 to 100.
  int get _inkPercent =>
      board.budget <= 0 ? 0 : (inkLeft / board.budget * 100).round();

  void _updateStatus() {
    final run = sim;
    final caught = run?.totalCaught ?? 0;
    final need = board.cups.fold(0, (a, c) => a + c.need);
    final String text;
    switch (phase.value) {
      case InkPhase.drawing:
        text = setup.zen ? 'Cup 0/$need' : 'Ink $_inkPercent% · Cup 0/$need';
      case InkPhase.running:
      case InkPhase.won:
        text = 'Cup $caught/$need';
      case InkPhase.missed:
        text = 'Cup $caught/$need · Reset to try again';
    }
    if (text == _statusText) return;
    _statusText = text;
    status.value = text;
  }

  // ------------------------------------------------------- screen reader

  /// 'top left' or 'middle' for world point [p].
  static String placeOf(Offset p) {
    final v = p.dy < worldHeight / 3
        ? 'top'
        : (p.dy < worldHeight * 2 / 3 ? 'middle' : 'bottom');
    final h = p.dx < worldWidth / 3
        ? 'left'
        : (p.dx < worldWidth * 2 / 3 ? 'middle' : 'right');
    return v == h ? v : '$v $h';
  }

  /// 'circle ' for a colored ball or cup, '' for any color.
  static String colorWords(int id) =>
      id == anyColor ? '' : '${colorSymbolName(id)} ';

  String _cupLabel(int i) {
    final cup = board.cups[i];
    final caught = sim?.caught[i] ?? 0;
    return 'Cup ${placeOf(cup.inner.center)}, '
        '${_colored ? colorWords(cup.color) : ''}'
        '$caught of ${cup.need} balls';
  }

  /// Balls and cups only have a color when there is more than one cup
  /// (as drawn).
  bool get _colored => board.cups.length > 1;

  String _spoutLabel(Spout s) {
    final counts = <int, int>{};
    for (final c in s.colors) {
      counts[c] = (counts[c] ?? 0) + 1;
    }
    final balls = _colored
        ? [
            for (final e in counts.entries)
              plural(e.value, '${colorWords(e.key)}ball'),
          ].join(', ')
        : plural(s.count, 'ball');
    return 'Spout ${placeOf(s.at)}, $balls';
  }

  @override
  String get semanticsSummary {
    final run = sim;
    return [
      switch (phase.value) {
        InkPhase.drawing => [
          'Drawing',
          if (!setup.zen) 'ink $_inkPercent percent left',
          '${plural(strokes.length, 'line')} drawn',
          lineStart == null
              ? 'tap a spot to start a line'
              : 'tap another spot to draw the line',
        ].join(', '),
        InkPhase.running => 'Balls rolling',
        InkPhase.won => 'Done',
        InkPhase.missed => 'Not enough balls landed, reset to try again',
      },
      for (final s in board.spouts) _spoutLabel(s),
      for (var i = 0; i < board.cups.length; i++) _cupLabel(i),
      if (board.spikes.isNotEmpty) plural(board.spikes.length, 'spike strip'),
      if (board.pads.isNotEmpty) plural(board.pads.length, 'bouncy pad'),
      if (board.fans.isNotEmpty) plural(board.fans.length, 'fan'),
      if (board.gates.isNotEmpty) plural(board.gates.length, 'sliding gate'),
      if (board.pickups.isNotEmpty)
        'stars ${run?.pickedUp.length ?? 0} of ${board.pickups.length}',
      if (board.hint.isNotEmpty) board.hint,
    ].join(', ');
  }

  Rect _screenRect(Rect world) =>
      Rect.fromPoints(toScreen(world.topLeft), toScreen(world.bottomRight));

  // Drawing by taps: one tap on a spot starts a line, the next one ends
  // it.
  static const int spotCols = 10;
  static const int spotRows = 16;
  static const double _spotSize = worldWidth / spotCols;

  /// The spot where a line by taps starts, or null.
  (int, int)? lineStart;

  static Offset spotCenter(int row, int col) =>
      Offset((col + 0.5) * _spotSize, (row + 0.5) * _spotSize);

  /// Starts a line at a spot, or draws it from the start to there.
  void tapSpot(int row, int col) {
    if (phase.value != InkPhase.drawing || result.value != null) return;
    final from = lineStart;
    final at = spotCenter(row, col);
    if (from == null) {
      if (!board.canDrawAt(at)) return _block(at);
      lineStart = (row, col);
      setup.sounds.tap();
      return;
    }
    lineStart = null;
    if (from == (row, col)) return;
    if (beginStroke(spotCenter(from.$1, from.$2))) {
      extendStroke(at);
      endStroke();
    }
  }

  String _spotLabel(int row, int col) => [
    cellName(row, col),
    if (!board.canDrawAt(spotCenter(row, col))) 'no ink here',
    if (lineStart == (row, col)) 'line starts here',
  ].join(', ');

  List<ArcadeSemanticsNode> get _spotNodes => [
    for (var row = 0; row < spotRows; row++)
      for (var col = 0; col < spotCols; col++)
        ArcadeSemanticsNode(
          rect: _screenRect(
            Rect.fromCircle(
              center: spotCenter(row, col),
              radius: _spotSize / 2,
            ),
          ),
          label: _spotLabel(row, col),
          onTap: () => tapSpot(row, col),
        ),
  ];

  /// While drawing, spots for lines by taps; then the parts of the board,
  /// read only. Undo, Clear and Go are Flutter buttons under the board.
  @override
  List<ArcadeSemanticsNode> get semanticsNodes {
    if (scale <= 0) return const [];
    final picked = sim?.pickedUp ?? const <int>{};
    return [
      if (phase.value == InkPhase.drawing) ..._spotNodes,
      for (final s in board.spouts)
        ArcadeSemanticsNode(rect: _screenRect(s.area), label: _spoutLabel(s)),
      for (var i = 0; i < board.cups.length; i++)
        ArcadeSemanticsNode(
          rect: _screenRect(board.cups[i].area),
          label: _cupLabel(i),
        ),
      for (final s in board.spikes)
        ArcadeSemanticsNode(
          rect: _screenRect(s.area),
          label: 'Spikes ${placeOf(s.area.center)}, pop balls',
        ),
      for (final s in board.pads)
        ArcadeSemanticsNode(
          rect: _screenRect(s.area),
          label: 'Bouncy pad ${placeOf(s.area.center)}',
        ),
      for (final f in board.fans)
        ArcadeSemanticsNode(
          rect: _screenRect(f.area),
          label:
              'Fan ${placeOf(f.area.center)}, blows '
              '${f.push < 0 ? 'left' : 'right'}',
        ),
      for (final g in board.gates)
        ArcadeSemanticsNode(
          rect: _screenRect(g.sweep),
          label: 'Sliding gate ${placeOf(g.rest.center)}',
        ),
      for (var i = 0; i < board.pickups.length; i++)
        ArcadeSemanticsNode(
          rect: Rect.fromCenter(
            center: toScreen(board.pickups[i]),
            width: 24,
            height: 24,
          ),
          label:
              'Star ${placeOf(board.pickups[i])}'
              '${picked.contains(i) ? ', collected' : ''}',
        ),
    ];
  }

  @override
  void disposeNotifiers() {
    phase.dispose();
    super.disposeNotifiers();
  }

  @override
  void render(Canvas canvas) {
    if (scale > 0) _painter.render(canvas, this);
    super.render(canvas);
  }
}
