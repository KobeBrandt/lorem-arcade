import 'dart:math' as math;

import 'package:clock/clock.dart' as time;
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import '../game/game_feedback.dart';
import 'game_keys.dart';

/// What the shell gives a level game when it builds one.
class ArcadeSetup {
  const ArcadeSetup({
    required this.level,
    required this.style,
    this.sounds = const SilentSounds(),
    this.haptics = true,
    this.reduceMotion = false,
    this.leftHanded = false,
    this.runSeed,
    this.zen = false,
    this.pace = 1,
    this.inMatch = false,
    this.textScaler = TextScaler.noScaling,
    this.texts,
  });

  /// 1-based level number. Levels get harder as it grows.
  final int level;

  /// Block colors of the selected theme (shared with Color Flow).
  final BlockStyle style;

  final GameSounds sounds;

  /// Whether the game may use haptic feedback.
  final bool haptics;

  /// Whether the player asked for less motion: no screen shake and
  /// smaller squashes. Only the drawing changes, never the play.
  final bool reduceMotion;

  /// Whether control rows put the main action under the left thumb (see
  /// [handed]).
  final bool leftHanded;

  /// Seed of an endless run shared as a code, or null for a new random
  /// run. Only games with [ArcadeLevelGame.runSeed] read it.
  final int? runSeed;

  /// Zen: the level plays without lives, a fail state or stars. Where a
  /// level would be lost, the game recovers calmly and plays on (for
  /// example a bounced spoke goes back to the quiver). A Zen game never
  /// finishes with [ArcadeResult.lost]; clearing the level still reports
  /// [ArcadeResult.won], which the shell shows without stars and does
  /// not save. Only real-time games ([ArcadeLevelGame.isRealTime]) read
  /// it.
  final bool zen;

  /// Share of the full speed a real-time game runs at. The rules stay the
  /// same, everything just takes longer.
  final double pace;

  /// Game seconds that pass in a frame of [dt] real seconds. Frames longer
  /// than [longest] count as that long.
  double frame(double dt, double longest) => math.min(dt, longest) * pace;

  /// A turn of a two-player match: no hints, so the best player wins.
  final bool inMatch;

  /// The player's text size for text drawn on the canvas, see
  /// [canvasTextScaler].
  final TextScaler textScaler;

  /// Looks up the texts in the language of the app, or null for English.
  /// Called on use: a game is built before its screen has a language.
  final AppLocalizations Function()? texts;

  AppLocalizations get l10n => texts?.call() ?? englishTexts;

  /// The same without sounds and haptics, to replay a saved level.
  ArcadeSetup get silent => ArcadeSetup(
    level: level,
    style: style,
    haptics: false,
    reduceMotion: reduceMotion,
    leftHanded: leftHanded,
    runSeed: runSeed,
    zen: zen,
    pace: pace,
    inMatch: inMatch,
    textScaler: textScaler,
  );
}

/// [children] of a control row in the player's hand order: as given, or
/// mirrored when [leftHanded], so the action on the right moves under
/// the left thumb. Only the order flips; icons and text stay as they are.
List<Widget> handed(List<Widget> children, {required bool leftHanded}) =>
    leftHanded ? children.reversed.toList() : children;

/// How a level ended.
class ArcadeResult {
  /// Won with 1 to 3 [stars].
  const ArcadeResult.won(int stars)
    : stars = stars < 1 ? 1 : (stars > 3 ? 3 : stars),
      reason = '',
      score = 0;

  /// Lost; [reason] is shown to the player, for example 'The belt is full'.
  const ArcadeResult.lost(this.reason) : stars = 0, score = 0;

  /// An endless run ended with [score]; [reason] says why.
  const ArcadeResult.ended(this.score, this.reason) : stars = 0;

  final int stars;
  final String reason;

  /// Score of an ended endless run, else 0.
  final int score;

  bool get won => stars > 0;
}

/// One spot of a game that a screen reader can find: a cell, a tile or a
/// button drawn on the canvas. With [onTap] it can be used, too.
class ArcadeSemanticsNode {
  const ArcadeSemanticsNode({
    required this.rect,
    required this.label,
    this.onTap,
    this.onLongPress,
  });

  /// Where it is, in game coordinates (the same as the game widget's).
  final Rect rect;

  /// What it is and its state, for example 'Row 2, column 3, king'.
  final String label;

  /// What a screen reader tap does, or null when it is only read.
  final VoidCallback? onTap;

  /// What a screen reader long press does, or null.
  final VoidCallback? onLongPress;

  /// This node for a canvas that is drawn [scale] times as large.
  ArcadeSemanticsNode scaled(double scale) => scale == 1
      ? this
      : ArcadeSemanticsNode(
          rect: Rect.fromLTRB(
            rect.left * scale,
            rect.top * scale,
            rect.right * scale,
            rect.bottom * scale,
          ),
          label: label,
          onTap: onTap,
          onLongPress: onLongPress,
        );
}

/// Turns a compact status line into words a screen reader says well:
/// 'Belt 12/40 · Buckets 2/5' becomes 'Belt 12 of 40, Buckets 2 of 5'.
String spokenStatus(String status) => status
    .replaceAll(' · ', ', ')
    .replaceAllMapped(RegExp(r'(\d+)/(\d+)'), (m) => '${m[1]} of ${m[2]}')
    .replaceAll('×', 'times ')
    .replaceAll('÷', 'divided by ');

/// 'Row 2, column 3' for 0-based [row] and [col].
String cellName(int row, int col) => 'Row ${row + 1}, column ${col + 1}';

/// '1 bridge' or '2 bridges'.
String plural(int count, String one, [String? many]) =>
    '$count ${count == 1 ? one : (many ?? '${one}s')}';

/// Base class of the level games in the hub (Bead Belt, Cog Clash, Gate
/// Drop). The shell ([ArcadeLevelScreen]) owns the top bar, pause, back
/// confirm, the result cards, stars and saved levels. A game only plays
/// one level and reports how it ended through [result].
///
/// The game fills the area under the top bar. It must not draw its own
/// home or restart buttons.
abstract class ArcadeLevelGame extends FlameGame {
  ArcadeLevelGame(ArcadeSetup setup) : _setup = setup;

  final ArcadeSetup _setup;
  late final ArcadeSetup _silent = _setup.silent;

  ArcadeSetup get setup => _replaying ? _silent : _setup;

  /// One short line under the level title, for example 'Belt 12/40'.
  final ValueNotifier<String> status = ValueNotifier('');

  /// Set once when the level ends. The shell shows the result card.
  final ValueNotifier<ArcadeResult?> result = ValueNotifier(null);

  /// True once the player did something that leaving would throw away.
  /// The shell asks before leaving or restarting only then.
  bool get hasProgress;

  /// Optional Flutter controls the shell shows under the game, for
  /// example arrow buttons. Null (the default) shows none.
  Widget? buildControls(BuildContext context) => null;

  /// The area in which the whole board is drawn at its largest. A wide
  /// window zooms the game to fill more than that. Null (the default)
  /// for a board that fills any area by itself.
  Size? get fullSize => null;

  /// Takes the last move back, for the undo key, or null (the default)
  /// when the game has no undo.
  VoidCallback? get undoAction => null;

  /// Plays a hint and says it to screen readers, for the hint key, or null
  /// (the default) when the game has no hints.
  void Function(BuildContext context)? get hintAction => null;

  /// The keys of this game itself, for the shortcut list.
  List<KeyHelp> get keyHelp => const [];

  /// Handles a key of the game itself, pressed ([down]) or let go. The
  /// shell sends presses only while the game runs. Returns whether the
  /// game uses the key.
  bool handleKey(LogicalKeyboardKey key, {required bool down}) => false;

  /// Whether the arrow keys walk over [semanticsNodes] and Enter taps one.
  /// Not in a game with arrow keys of its own.
  bool get hasBoardCursor => !isRealTime;

  /// A short spoken description of the game right now, for screen
  /// readers, for example '12 beads on the belt, 2 of 3 docks used'. The
  /// shell reads it every few seconds and after a screen reader tap, so
  /// it should be cheap. By default it is [status] in words.
  String get semanticsSummary => spokenStatus(status.value);

  /// Spots on the canvas a screen reader can find and tap, for example
  /// the cells of a grid puzzle. Empty (the default) adds none. Read at
  /// the same times as [semanticsSummary].
  List<ArcadeSemanticsNode> get semanticsNodes => const [];

  /// True when the game runs on its own in time (a belt, waves, physics
  /// or a timer), so the player may want to pause it. The shell then
  /// shows a pause button in place of the "How to play" button. False
  /// (the default) for turn based puzzles that wait for the player.
  bool get isRealTime => false;

  /// Seed of the endless run being played, so the shell can share it as a
  /// code, or null (the default) when there is none to share. The shell
  /// reads it only in an endless run.
  int? get runSeed => null;

  /// Score of the endless run so far, saved when the player leaves it or
  /// starts a new one. The shell reads it only in an endless run.
  int get endlessScore => 0;

  /// Failed tries inside this level, in a game where a miss does not end
  /// the level. They count toward the offer to skip it.
  int get failedTries => 0;

  /// Ends the level. Later calls are ignored.
  @protected
  void finish(ArcadeResult outcome) {
    if (result.value != null) return;
    result.value = outcome;
  }

  /// Smallest side (dp) of a board square before the tip above the board
  /// gives its room to the board.
  @protected
  static const double minSquare = 24;

  /// Scale that fits a layout of at least [needed] pixels high on a screen
  /// of [height]: 1 when it fits as it is.
  @protected
  static double fitScale(double height, double needed) =>
      height <= 0 || height >= needed ? 1 : height / needed;

  // Moves: a turn-based game notes every move that changed something, so
  // the shell can save an unfinished level and play it back later.

  /// Whether the moves of a level can be saved and played back. Then the
  /// game calls [logMove] once per move and implements [playMove].
  bool get canResume => false;

  final List<String> _moves = [];
  bool _replaying = false;

  /// Longest time the effects of replayed moves are played out, in steps
  /// of [_settleStep] seconds.
  static const int _settleSteps = 100;
  static const double _settleStep = 0.1;

  /// The moves so far, for [replay].
  List<String> get moves => List.unmodifiable(_moves);

  /// Notes a move: a short code that [playMove] understands.
  @protected
  void logMove(String move) => _moves.add(move);

  /// Plays one noted move.
  @protected
  void playMove(String move) {}

  /// Plays [moves] on this fresh game without sound, up to where nothing
  /// moves. False when they do not fit the level (it was built by another
  /// version of the app); the game is then of no use.
  bool replay(List<String> moves) {
    _replaying = true;
    try {
      moves.forEach(playMove);
      for (var i = 0; i < _settleSteps && isMoving; i++) {
        update(_settleStep);
      }
      return listEquals(_moves, moves);
    } on Object {
      return false;
    } finally {
      _replaying = false;
    }
  }

  // Rest: a game stops drawing while nothing moves.

  /// Set by the shell when it calls [wake] on every touch and key.
  bool mayRest = false;

  /// True while something moves that the player must see to its end: a
  /// slide, a flash, a pending result. A real-time game moves always,
  /// unless it says when it waits for the player.
  bool get isMoving => true;

  /// True while only a soft glow or pulse plays. It may freeze after a
  /// while without a touch.
  bool get hasGlow => true;

  /// Seconds without a touch before a still game stops drawing.
  static const double restAfter = 1;

  /// The same while a glow still plays.
  static const double restAfterGlow = 10;

  double _still = 0;

  /// Runs while the game rests, else null.
  Stopwatch? _rest;

  /// True while the game stopped drawing on its own.
  bool get isResting => _rest != null;

  /// Called after a rest of [seconds], in which [update] did not run.
  @protected
  @mustCallSuper
  void onRested(double seconds) {}

  void _endRest() {
    final rest = _rest;
    _rest = null;
    if (rest == null) return;
    onRested(rest.elapsedMicroseconds / Duration.microsecondsPerSecond);
  }

  /// Draws again after a rest. Call it on every touch and key.
  void wake() {
    _still = 0;
    if (!isResting) return;
    _endRest();
    super.resumeEngine();
  }

  @override
  void pauseEngine() {
    _endRest();
    super.pauseEngine();
  }

  @override
  void resumeEngine() {
    _endRest();
    _still = 0;
    super.resumeEngine();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!mayRest || isMoving || result.value != null) {
      _still = 0;
      return;
    }
    _still += dt;
    if (_still < (hasGlow ? restAfterGlow : restAfter)) return;
    super.pauseEngine();
    _rest = time.clock.stopwatch()..start();
  }

  /// Releases the notifiers. The shell calls it when the game is replaced.
  @mustCallSuper
  void disposeNotifiers() {
    status.dispose();
    result.dispose();
  }
}
