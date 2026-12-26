import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../achievements/unlock_watch.dart';
import '../game/game_feedback.dart';
import '../progress.dart';
import '../settings.dart';
import '../ui/app_theme.dart';
import '../ui/confirm_dialog.dart';
import '../ui/level_complete_screen.dart';
import '../ui/level_picker.dart';
import '../ui/modal_card.dart';
import '../ui/motion_scope.dart';
import '../ui/play_code_dialog.dart';
import '../ui/wide_layout.dart';
import 'arcade_catalog.dart';
import 'arcade_hints.dart';
import 'arcade_level_game.dart';
import 'board_cursor.dart';
import 'board_scaler.dart';
import 'canvas_kit.dart';
import 'game_frame.dart';
import 'game_keys.dart';
import 'how_to_play_card.dart';
import 'level_spinner.dart';
import 'loading_game.dart';
import 'new_rule_banner.dart';
import 'puzzle_tools.dart';
import 'share_code.dart';
import 'zoom_board.dart';

/// Plays the levels of one hub game: top bar (home, title with the level
/// pill and status under it, how to play or pause, restart), the game below it, pause when the app
/// leaves the screen, a confirm before throwing away progress, and the
/// win and lose cards.
///
/// Real-time games ([ArcadeLevelGame.isRealTime]) get a pause button in
/// the slot of the "?" button, which then moves into the Paused card: four
/// buttons would leave a 360 dp wide phone too little room for the title. Stars and the next level are saved as soon as a level is won.
///
/// The first time a game opens, and when a level brings in a new rule, a
/// "How to play" card shows over the paused game (see [ArcadeHintBook]).
///
/// In a wide window the bar, the controls and the keyboard shortcuts sit
/// in a panel beside the board, see [GameFrame].
///
/// Tapping the level pill (or Levels on the Paused card) opens the level
/// picker, so any level reached can be played again for more stars.
/// After [skipAfterFails] losses in a row on one level the lose card
/// offers to skip it; a skipped level stays open in the picker.
///
/// Share level (on the Paused card and on the result card) sends the
/// level, or the seed of an endless run, as a code (see [ShareCode]). A
/// code played from the hub opens this screen with [sharedLevel] or
/// [runSeed]: a shared level is a one-off that never moves the level
/// reached, and its stars count only when the player already reached
/// that level.
///
/// In Zen ([zen]) the levels play without lives, a fail state or stars
/// (see [ArcadeSetup.zen]): nothing is saved, a cleared level shows a
/// calm card without stars, and a "Zen" marker sits next to the title.
///
/// A game whose level takes long to build ([ArcadeGame.prepare]) shows a
/// [LoadingGame] first; the level after it is built while this one is
/// played. A still turn-based game stops drawing, see
/// [ArcadeLevelGame.wake].
///
/// An unfinished level of a turn-based game ([ArcadeLevelGame.canResume])
/// is kept when the player leaves or the app goes to the background, and
/// goes on where it was. Only for the level reached: an earlier level
/// played again never replaces it.
///
/// For screen readers it reads the game's [ArcadeLevelGame.semanticsSummary]
/// and [ArcadeLevelGame.semanticsNodes] every [semanticsInterval] and
/// right after a screen reader tap.
class ArcadeLevelScreen extends StatefulWidget {
  const ArcadeLevelScreen({
    super.key,
    required this.game,
    required this.progress,
    required this.settings,
    this.sounds = const SilentSounds(),
    this.endless = false,
    this.sharedLevel,
    this.day,
    this.runSeed,
    this.share = shareWithSheet,
    this.zen = false,
  }) : assert(!(endless && zen), 'Zen plays the levels, not the run');

  final ArcadeGame game;

  /// Plays the game's endless run instead of its levels. Only for games
  /// with [ArcadeGame.hasEndless].
  final bool endless;

  /// Plays the levels in Zen: no lives, no fail, no stars and nothing
  /// saved. Only for games with [ArcadeGame.hasZen].
  final bool zen;
  final Progress progress;
  final Settings settings;
  final GameSounds sounds;

  /// Level of a code a friend shared, played as a one-off, or null to
  /// play the level reached.
  final int? sharedLevel;

  /// The day [sharedLevel] is the puzzle of, or null for a level code.
  final DateTime? day;

  /// Seed of a shared endless run, or null for a new random run. Only
  /// with [endless] and a game with [ArcadeGame.hasSeededRuns].
  final int? runSeed;

  /// Opens the share sheet for a level code. Tests pass a fake.
  final CodeSharer share;

  /// How long a finished game keeps drawing behind the result card.
  static const Duration endEffectsTime = Duration(seconds: 3);

  /// How long a lost board stays in view before the card covers it, in a
  /// game that ends right at the losing move.
  static const Duration lossTime = Duration(milliseconds: 700);

  /// How often the screen reader summary and nodes are read again.
  static const Duration semanticsInterval = Duration(seconds: 2);

  @override
  State<ArcadeLevelScreen> createState() => _ArcadeLevelScreenState();
}

/// The "How to play" card that is open.
class _OpenHint {
  const _OpenHint({this.rule, this.rules = const []});

  final RuleHint? rule;
  final List<RuleHint> rules;
}

class _ArcadeLevelScreenState extends State<ArcadeLevelScreen>
    with WidgetsBindingObserver {
  late int _level =
      widget.sharedLevel ??
      (widget.endless ? 1 : widget.progress.gameLevel(widget.game.id));

  /// True while playing a shared level: a one-off that never moves the
  /// level reached.
  bool get _oneOff => widget.sharedLevel != null;
  late ArcadeLevelGame _game;
  ArcadeResult? _result;

  /// Best endless score before this run, and how much of the run's score
  /// is saved already.
  late int _bestBefore;
  int _savedScore = 0;

  /// True while [_skip] saves, so a second tap does not skip again.
  bool _skipping = false;

  /// Losses in a row on [_level] during this visit.
  int _fails = 0;

  /// Lines for the result card about what it unlocked, else empty.
  String _unlockLines = '';

  /// True while the player looks at the board of a lost level again.
  bool _showsLostBoard = false;

  /// Whether a move of this level was taken back after a loss: a win then
  /// gives one star.
  bool _tookBack = false;

  /// Moves the next game starts with, after [_takeBack].
  List<String>? _startMoves;

  /// How many moves the last [_takeBack] kept, and how many the lost game
  /// had.
  int _keptMoves = 0;
  int _lostAfter = 0;
  bool _paused = false;
  bool _dialogOpen = false;
  bool _pickerOpen = false;

  /// The open "How to play" card, or null.
  _OpenHint? _hint;

  late final ArcadeHintBook _hints = ArcadeHintBook(
    widget.progress,
    widget.game,
  );

  /// What a screen reader gets of the game, read every few seconds.
  String _summary = '';
  List<ArcadeSemanticsNode> _nodes = const [];
  String _nodesKey = '';
  Timer? _semanticsTimer;

  /// The spot on the board that the keyboard has reached.
  final BoardCursor _cursor = BoardCursor();
  final FocusNode _boardFocus = FocusNode(debugLabel: 'Board');

  /// Stops the finished game once its last effects have played.
  Timer? _stopTimer;

  /// Opens the card of a lost level.
  Timer? _cardTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_wakeOnKey);
    PaintingBinding.instance.systemFonts.addListener(_wakeOnFont);
    _game = _open();
    _startRun();
    _showDueHint();
    _semanticsTimer = Timer.periodic(
      ArcadeLevelScreen.semanticsInterval,
      (_) => _refreshSemantics(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshSemantics());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_wakeOnKey);
    PaintingBinding.instance.systemFonts.removeListener(_wakeOnFont);
    _semanticsTimer?.cancel();
    _stopTimer?.cancel();
    _cardTimer?.cancel();
    _cursor.dispose();
    _boardFocus.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _game.result.removeListener(_onResult);
    _game.disposeNotifiers();
    super.dispose();
  }

  /// The game for [_level], or a [LoadingGame] while its level is built
  /// in the background.
  ArcadeLevelGame _open() {
    final pending = widget.endless ? null : widget.game.prepare(_level);
    if (pending == null) return _build();
    final loading = LoadingGame(_setup());
    unawaited(
      pending.whenComplete(() {
        if (mounted && identical(_game, loading)) _showBuilt();
      }),
    );
    return loading;
  }

  /// Swaps the built game in for the [LoadingGame]. An open card stays
  /// open, with the new game paused behind it.
  void _showBuilt() {
    final loading = _game;
    _cursor.reset();
    setState(() => _game = _build());
    if (_paused || _hint != null || _dialogOpen || _pickerOpen) {
      _game.pauseEngine();
    }
    _dropAfterFrame(loading);
  }

  /// Frees [old] once its widget is gone, after this frame.
  void _dropAfterFrame(ArcadeLevelGame old) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old.disposeNotifiers();
      _refreshSemantics();
    });
  }

  /// Whether a screen reader explores the screen. It acts without touches,
  /// so the game keeps drawing. Other accessibility services, such as an
  /// auto clicker, turn on semantics as well but do not count.
  bool get _screenReaderOn => WidgetsBinding
      .instance
      .platformDispatcher
      .accessibilityFeatures
      .accessibleNavigation;

  /// Text drawn before its font arrived shows an empty box.
  void _wakeOnFont() => _game.wake();

  bool _wakeOnKey(KeyEvent event) {
    _game.wake();
    return false;
  }

  ArcadeSetup _setup() => ArcadeSetup(
    texts: () => context.l10n,
    textScaler: canvasTextScaler(context),
    level: _level,
    style: widget.settings.blockStyle(widget.progress.totalStars),
    sounds: widget.sounds,
    haptics: widget.settings.haptics,
    reduceMotion: reduceMotionAt(context, widget.settings),
    leftHanded: widget.settings.leftHanded,
    runSeed: widget.runSeed,
    zen: widget.zen,
    pace: widget.settings.gameSpeed.pace,
  );

  ArcadeLevelGame _build() {
    final create = widget.endless
        ? widget.game.createEndless!
        : widget.game.create;
    final game =
        _withoutLastMove(create) ?? _resumed(create) ?? create(_setup());
    game.mayRest = !_screenReaderOn;
    game.result.addListener(_onResult);
    if (game.result.value != null) {
      // The app closed between the last move and the result card.
      WidgetsBinding.instance.addPostFrameCallback((_) => _onResult());
    }
    if (!widget.endless) {
      // The next level is ready by the time this one is won.
      unawaited(widget.game.prepare(_level + 1) ?? Future.value());
    }
    return game;
  }

  /// Whether an unfinished [_level] is kept.
  bool get _keepsLevel =>
      _game.canResume &&
      !_oneOff &&
      !widget.endless &&
      _level == widget.progress.gameLevel(widget.game.id);

  /// The unfinished game of [_level] as the player left it, or null.
  ArcadeLevelGame? _resumed(ArcadeLevelGame Function(ArcadeSetup) create) {
    final id = widget.game.id;
    if (_oneOff || widget.endless || _level != widget.progress.gameLevel(id)) {
      return null;
    }
    final saved = widget.progress.savedGameLevel(id, _level);
    if (saved == null) return null;
    final game = create(_setup());
    if (game.replay(saved.moves) && game.status.value == saved.check) {
      _tookBack = saved.tookBack;
      return game;
    }
    game.disposeNotifiers();
    return null;
  }

  /// The level played again up to where [_takeBack] wants it, or null.
  ArcadeLevelGame? _withoutLastMove(
    ArcadeLevelGame Function(ArcadeSetup) create,
  ) {
    final moves = _startMoves;
    _startMoves = null;
    if (moves == null || moves.isEmpty) return null;
    final game = create(_setup());
    if (game.replay(moves)) {
      _tookBack = !widget.game.hasFreeUndo;
      return game;
    }
    game.disposeNotifiers();
    return null;
  }

  /// Whether the card of a lost level offers to take the last move back.
  bool get _canTakeBack =>
      widget.game.takesMovesBack && !widget.endless && _game.moves.isNotEmpty;

  /// Goes back to just before the losing move. Losing again without having
  /// come any further goes back one move more.
  void _takeBack() {
    final moves = _game.moves;
    final stuck = _lostAfter > 0 && moves.length <= _lostAfter;
    _keptMoves = max(0, (stuck ? _keptMoves : moves.length) - 1);
    _lostAfter = moves.length;
    _startMoves = moves.sublist(0, _keptMoves);
    _restartLevel();
  }

  /// Starts the level over from the first move.
  void _retry() {
    _lostAfter = 0;
    _restartLevel();
  }

  /// Keeps the unfinished level, if it is one to keep.
  Future<void> _saveLevel() async {
    if (_result != null || _game.result.value != null || !_keepsLevel) return;
    if (_game.moves.isEmpty) return;
    await widget.progress.saveGameLevel(
      widget.game.id,
      level: _level,
      moves: _game.moves,
      check: _game.status.value,
      tookBack: _tookBack,
    );
  }

  /// Forgets the unfinished level: it ended or starts over.
  Future<void> _clearLevel() async {
    if (_keepsLevel) await widget.progress.clearGameLevel(widget.game.id);
  }

  void _startRun() {
    _bestBefore = widget.progress.gameBest(widget.game.id);
    _savedScore = 0;
  }

  /// Replaces the game with a fresh one for [_level].
  void _restartLevel() {
    final old = _game;
    _stopTimer?.cancel();
    old.result.removeListener(_onResult);
    _cursor.reset();
    _cardTimer?.cancel();
    setState(() {
      _result = null;
      _unlockLines = '';
      _showsLostBoard = false;
      _tookBack = false;
      _paused = false;
      _hint = null;
      // The old nodes act on the old game.
      _summary = '';
      _nodes = const [];
      _nodesKey = '';
      _game = _open();
      _startRun();
      _showDueHint();
    });
    _dropAfterFrame(old);
  }

  /// Opens the hint card due for [_level], if any, and marks it seen.
  /// Call it from initState or inside setState.
  void _showDueHint() {
    final plan = _hints.due(_level, endless: widget.endless);
    if (plan == null) return;
    _hint = _OpenHint(rule: plan.rule);
    _game.pauseEngine();
    unawaited(
      _hints.markSeen(
        _level,
        endless: widget.endless,
        onlyRule: _oneOff ? plan : null,
      ),
    );
  }

  /// Opens the general "How to play" card from the "?" button.
  void _openHowToPlay() {
    if (_hint != null || _result != null) return;
    _game.pauseEngine();
    setState(
      () => _hint = _OpenHint(
        rules: widget.endless
            ? widget.game.hint.endlessRules
            : widget.game.hint.rulesUpTo(_level),
      ),
    );
  }

  void _closeHint() {
    if (_hint == null) return;
    if (!_paused && _result == null) _game.resumeEngine();
    setState(() => _hint = null);
  }

  /// Reads the screen reader summary and nodes of the game again, and
  /// rebuilds when they changed. Does nothing while no screen reader (or
  /// other semantics client) is on.
  void _refreshSemantics() {
    if (mounted) _cursor.follow(_game);
    if (!mounted || !SemanticsBinding.instance.semanticsEnabled) return;
    // The screen reader may have been turned on during the level.
    _game.mayRest = !_screenReaderOn;
    if (_screenReaderOn) _game.wake();
    final summary = _game.semanticsSummary;
    final nodes = _game.semanticsNodes;
    final key = [for (final n in nodes) '${n.rect}|${n.label}'].join(';');
    if (summary == _summary && key == _nodesKey) return;
    setState(() {
      _summary = summary;
      _nodes = nodes;
      _nodesKey = key;
    });
  }

  Future<void> _onResult() async {
    final game = _game;
    final played = game.result.value;
    if (played == null || !mounted) return;
    final result = played.won && _tookBack ? const ArcadeResult.won(1) : played;
    final kept = _keepsLevel;
    if (result.won) _fails = 0;
    if (widget.zen) {
      // Zen saves nothing: no stars, levels, achievements or mastery.
      if (result.won) widget.sounds.win();
    } else if (widget.endless) {
      await _saveRun(result);
    } else if (result.won) {
      await _saveWin(result);
    } else {
      _fails++;
      widget.sounds.fail();
    }
    // Last, so a win is never lost when the app is closed in between.
    if (kept) await widget.progress.clearGameLevel(widget.game.id);
    // The level may have been started over meanwhile.
    if (!mounted || !identical(game, _game)) return;
    _announceResult(result);
    if (result.won || widget.game.showsLosingMove) return _showCard(result);
    _cardTimer?.cancel();
    _cardTimer = Timer(ArcadeLevelScreen.lossTime, () => _showCard(result));
  }

  void _showCard(ArcadeResult result) {
    setState(() => _result = result);
    // The card blurs the game behind it, so every drawn frame costs a lot.
    _stopTimer?.cancel();
    _stopTimer = Timer(ArcadeLevelScreen.endEffectsTime, _game.pauseEngine);
  }

  void _announceResult(ArcadeResult result) {
    if (SemanticsBinding.instance.semanticsEnabled) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          _resultLabel(result),
          Directionality.of(context),
        ),
      );
    }
  }

  /// Whether a win on [_level] saves its stars: always, except for a
  /// shared level the player has not reached yet, so a code never skips
  /// ahead.
  bool get _starsCount =>
      !_oneOff || _level <= widget.progress.gameLevel(widget.game.id);

  /// Saves the score of an ended endless run.
  Future<void> _saveRun(ArcadeResult result) async {
    final l10n = context.l10n;
    final watch = UnlockWatch(widget.progress, widget.game.id);
    await _reportRun(result.score);
    _unlockLines = watch.linesIn(l10n);
    if (result.score > _bestBefore) {
      widget.sounds.win();
    } else {
      widget.sounds.fail();
    }
  }

  /// Saves the stars and the next level of a won level, and notes a new
  /// mastery tier and new achievements for the win card.
  Future<void> _saveWin(ArcadeResult result) async {
    widget.sounds.win();
    final l10n = context.l10n;
    final watch = UnlockWatch(widget.progress, widget.game.id);
    if (_starsCount) {
      await widget.progress.recordGameStars(
        widget.game.id,
        _level,
        result.stars,
      );
    }
    if (!_oneOff) {
      await widget.progress.reachGameLevel(widget.game.id, _level + 1);
    }
    _unlockLines = watch.linesIn(l10n);
  }

  /// What a screen reader says when the level ends.
  String _resultLabel(ArcadeResult result) {
    if (widget.endless) {
      return context.l10n.runOverSaid(result.reason, result.score);
    }
    if (widget.zen) return context.l10n.levelNumberCleared(_level);
    if (result.won) {
      return context.l10n.levelDoneSaid(_level, result.stars);
    }
    return context.l10n.levelFailedSaid(_level, result.reason);
  }

  void _next() => _goTo(_level + 1);

  /// Starts [level] fresh.
  void _goTo(int level) {
    _level = level;
    _fails = 0;
    _retry();
  }

  /// Moves on past a level the player keeps losing. It stays unwon, so
  /// it can be played later from the level picker.
  Future<void> _skip() async {
    if (_skipping) return;
    _skipping = true;
    await _clearLevel();
    await widget.progress.reachGameLevel(widget.game.id, _level + 1);
    _skipping = false;
    if (mounted) _next();
  }

  bool get _canSkip =>
      !_oneOff &&
      !widget.zen &&
      !widget.endless &&
      _fails + _game.failedTries >= skipAfterFails;

  /// Opens the level picker and starts the picked level, after a confirm
  /// when that throws away progress.
  Future<void> _pickLevel() async {
    if (widget.endless || _oneOff || _hint != null || _dialogOpen) return;
    final running = !_paused && _result == null;
    if (running) _game.pauseEngine();
    final id = widget.game.id;
    _pickerOpen = true;
    final picked = await showLevelPicker(
      context,
      title: widget.game.title,
      reached: max(widget.progress.gameLevel(id), _level),
      current: _level,
      starsOf: (level) => widget.progress.gameLevelStars(id, level),
      startLevels: widget.game.startLevels,
    );
    _pickerOpen = false;
    if (!mounted) return;
    if (picked == null) {
      // The app may have gone to the background (and paused) meanwhile.
      if (running && !_paused) _game.resumeEngine();
      return;
    }
    if (picked > widget.progress.gameLevel(id) && picked != _level) {
      return _startAt(picked);
    }
    if (_needsConfirm &&
        !await _confirm(
          context.l10n.playLevelTitle(picked),
          _leaveMessage,
          context.l10n.playLevel(picked),
        )) {
      return;
    }
    await _saveLevel();
    if (mounted) _goTo(picked);
  }

  /// Jumps ahead to [level] after a confirm. The levels in between stay
  /// open and unwon, as after [_skip].
  Future<void> _startAt(int level) async {
    final ok = await _confirm(
      context.l10n.startAtTitle(level),
      context.l10n.startAtAbout,
      context.l10n.startAtLevel(level),
    );
    if (!ok) return;
    await _clearLevel();
    await widget.progress.reachGameLevel(widget.game.id, level);
    if (mounted) _goTo(level);
  }

  /// The code for what is being played: the level, or the seed of an
  /// endless run. Null when there is nothing to share (an endless run
  /// without a seed).
  ShareCode? get _shareCode {
    if (!widget.endless) {
      return _level <= maxShareLevel
          ? ShareCode.level(widget.game, _level)
          : null;
    }
    final seed = _game.runSeed;
    return widget.game.hasSeededRuns && seed != null && seed <= maxRunSeed
        ? ShareCode.run(widget.game, seed)
        : null;
  }

  /// 'Share level' or 'Share run'.
  String get _shareLabel =>
      widget.endless ? context.l10n.shareRun : context.l10n.shareLevel;

  /// Opens the share sheet with the code of [_shareCode].
  Future<void> _share() async {
    final code = _shareCode;
    if (code == null) return;
    await shareLevelCode(context, code, share: widget.share);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed || _result != null) return;
    unawaited(_saveLevel());
    unawaited(_saveUnfinishedRun());
    if (!_paused) _pause();
  }

  void _pause() {
    _game.pauseEngine();
    setState(() => _paused = true);
  }

  /// The pause button: shows the Paused card and tells screen readers.
  void _pauseFromButton() {
    if (_paused || _hint != null || _result != null) return;
    _pause();
    if (SemanticsBinding.instance.semanticsEnabled) {
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          context.l10n.paused,
          Directionality.of(context),
        ),
      );
    }
  }

  void _resume() {
    if (_hint == null) _game.resumeEngine();
    setState(() => _paused = false);
  }

  bool get _needsConfirm => _game.result.value == null && _game.hasProgress;

  Future<bool> _confirm(String title, String message, String label) async {
    if (_dialogOpen) return false;
    _dialogOpen = true;
    final wasPaused = _paused || _hint != null;
    if (!wasPaused) _game.pauseEngine();
    final ok = await showConfirmDialog(
      context,
      title: title,
      message: message,
      confirmLabel: label,
      cancelLabel: context.l10n.stay,
    );
    _dialogOpen = false;
    // The app may have gone to the background (and paused) meanwhile.
    if (!ok && !wasPaused && mounted && !_paused && _hint == null) {
      _game.resumeEngine();
    }
    return ok;
  }

  String get _lostMessage => widget.endless
      ? _game.endlessScore > 0
            ? context.l10n.runWillEndSaved
            : context.l10n.runWillEnd
      : context.l10n.progressLost;

  String get _leaveMessage =>
      _keepsLevel ? context.l10n.progressKept : _lostMessage;

  /// Saves the score of an endless run that has not ended: the player
  /// leaves, or the app may be closed in the background.
  Future<void> _saveUnfinishedRun() async {
    if (!widget.endless || _result != null) return;
    await _reportRun(_game.endlessScore);
  }

  /// Saves [score] and the points it adds to what this run already saved.
  Future<void> _reportRun(int score) async {
    if (score <= _savedScore) return;
    final paid = widget.game.endlessPoints(_savedScore);
    _savedScore = score;
    await widget.progress.reportGameRun(
      widget.game.id,
      score,
      points: widget.game.endlessPoints(score) - paid,
    );
  }

  Future<void> _requestLeave() async {
    if (_needsConfirm &&
        !await _confirm(
          widget.endless
              ? context.l10n.leaveRunTitle
              : context.l10n.leaveLevelTitle,
          _leaveMessage,
          context.l10n.leave,
        )) {
      return;
    }
    await _saveUnfinishedRun();
    await _saveLevel();
    if (mounted) _home();
  }

  Future<void> _requestRestart() async {
    if (_needsConfirm &&
        !await _confirm(
          widget.endless
              ? context.l10n.newRunTitle
              : context.l10n.restartLevelTitle,
          _lostMessage,
          context.l10n.restart,
        )) {
      return;
    }
    await _saveUnfinishedRun();
    await _clearLevel();
    if (mounted) _retry();
  }

  @override
  Widget build(BuildContext context) {
    final controls = _game.buildControls(context);
    final commands = _commands;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Back closes the hint card first.
        if (_hint != null) {
          _closeHint();
        } else if (_showsLostBoard) {
          _toggleLostBoard();
        } else {
          unawaited(_requestLeave());
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bgDeep,
        body: GameKeys(
          session: _game,
          commands: commands,
          onGameKey: _onGameKey,
          board: _boardFocus,
          cardOpen: _cardOpen,
          child: Stack(
            children: [
              const GlowBackground(),
              SafeArea(
                child: GameFrame(
                  header: _topBar(),
                  board: _boardStop(_gameArea()),
                  controls: controls == null ? null : _wakeOnTouch(controls),
                  keys: [
                    if (_game.hasBoardCursor) ...BoardCursor.help,
                    ..._game.keyHelp,
                    ...commands.keys.map((c) => c.help),
                  ],
                  leftHanded: widget.settings.leftHanded,
                  cardOpen: _cardOpen,
                ),
              ),
              if (_paused && _result == null)
                ModalCard(label: context.l10n.paused, child: _pausedCard()),
              if (_showsLostBoard)
                _BackToCard(onPressed: _toggleLostBoard)
              else if (_result != null)
                ModalCard(
                  label: _resultLabel(_result!),
                  child: _resultCard(_result!),
                ),
              if (_hint != null && _result == null) _hintCard(_hint!),
            ],
          ),
        ),
      ),
    );
  }

  /// True while the player can act on the board: no card covers it.
  bool get _live => !_cardOpen && !_dialogOpen;

  bool get _cardOpen => _paused || _hint != null || _result != null;

  /// True from the end of a level until its result is saved and shown.
  bool get _savingResult => _game.result.value != null && _result == null;

  /// The shared shortcuts this game has.
  Map<GameCommand, VoidCallback> get _commands => {
    if (_game case final PuzzleTools game)
      GameCommand.hint: () => _whenLive(() => playHint(context, game)),
    if (_game.undoAction case final undo?)
      GameCommand.undo: () => _whenLive(undo),
    GameCommand.restart: () {
      if (_hint == null && !_savingResult) unawaited(_requestRestart());
    },
    GameCommand.rules: _openHowToPlay,
    GameCommand.back: _backKey,
  };

  void _whenLive(VoidCallback action) {
    if (_live) action();
  }

  /// Escape closes the open card, else pauses a real-time game and leaves
  /// the others.
  void _backKey() {
    if (_hint != null) return _closeHint();
    if (_showsLostBoard) return _toggleLostBoard();
    if (_result == null && _paused) return _resume();
    if (_result == null && _game.isRealTime) return _pauseFromButton();
    unawaited(_requestLeave());
  }

  /// A key that is let go always reaches the game, so none sticks.
  bool _onGameKey(LogicalKeyboardKey key, {required bool down}) =>
      (_live || !down) &&
      (_game.handleKey(key, down: down) || (down && _cursorKey(key)));

  bool _cursorKey(LogicalKeyboardKey key) =>
      _game.hasBoardCursor && _cursor.handleKey(_game, key);

  /// 'Bead Belt, level 4', 'Bead Belt, shared level 4' or 'Gate Drop,
  /// endless run', for screen readers.
  String get _spokenTitle => widget.endless
      ? context.l10n.titleEndless(widget.game.title)
      : _oneOff
      ? '${widget.game.title}, ${_oneOffText.toLowerCase()}'
      : widget.zen
      ? context.l10n.titleZen(widget.game.title, _level)
      : context.l10n.titleLevel(widget.game.title, _level);

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: switch (HeaderShape.of(MediaQuery.sizeOf(context))) {
      HeaderShape.normal => Column(
        children: [_buttonRow(_titleBlock()), _status()],
      ),
      HeaderShape.stacked => Column(
        children: [_buttonRow(const SizedBox()), _titleBlock(), _status()],
      ),
      HeaderShape.low => _buttonRow(
        Row(
          spacing: 8,
          children: [
            Flexible(child: _levelPill()),
            Flexible(child: _status()),
          ],
        ),
      ),
    },
  );

  /// The title with its markers, over the level.
  Widget _titleBlock() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [_title(), _levelPill()],
  );

  /// Shrinks as a whole when large text makes it too wide.
  Widget _title() => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      children: [
        // The level pill says the title to screen readers.
        ExcludeSemantics(
          child: Text(widget.game.title, style: AppText.title, maxLines: 1),
        ),
        if (widget.zen) const ZenMarker(),
        if (_isRemix) ...[
          const SizedBox(width: ZenMarker.gap),
          const _RemixPill(),
        ],
      ],
    ),
  );

  /// Home, [middle] and the buttons of the level.
  Widget _buttonRow(Widget middle) => Row(
    children: [
      RoundIconButton(
        icon: Icons.home_rounded,
        tooltip: context.l10n.home,
        onPressed: _requestLeave,
      ),
      const SizedBox(width: 12),
      Expanded(child: middle),
      const SizedBox(width: 8),
      if (_game.isRealTime)
        RoundIconButton(
          icon: Icons.pause_rounded,
          tooltip: context.l10n.pause,
          onPressed: _pauseFromButton,
        )
      else
        RoundIconButton(
          icon: Icons.help_outline_rounded,
          tooltip: context.l10n.howToPlay,
          onPressed: _openHowToPlay,
        ),
      const SizedBox(width: 8),
      RoundIconButton(
        icon: Icons.refresh_rounded,
        tooltip: widget.endless
            ? context.l10n.newRun
            : context.l10n.restartLevel,
        onPressed: _requestRestart,
      ),
    ],
  );

  /// True when [_level] is a remix level of the game.
  bool get _isRemix =>
      !widget.endless && widget.game.hint.remixOn(_level) != null;

  /// The counters of the game, on their own line under the title so they
  /// fit. The line keeps its height while a level loads.
  Widget _status() => ValueListenableBuilder<String>(
    valueListenable: _game.status,
    builder: (context, text, _) => text.isEmpty
        ? const Text('', style: AppText.caption)
        // A live region: screen readers say the counters when they
        // change, at most every semanticsInterval.
        : Semantics(
            liveRegion: true,
            label: _summary.isEmpty ? spokenStatus(text) : _summary,
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(text, style: AppText.caption, maxLines: 1),
            ),
          ),
  );

  /// What a one-off is called: 'Shared level 4' or '26 December 2026'.
  String get _oneOffText => switch (widget.day) {
    null => context.l10n.sharedLevel(_level),
    final day => context.l10n.dayName(day),
  };

  /// Text of the level pill: 'Level 4', 'Shared level 4' or 'Endless'.
  String get _pillText => widget.endless
      ? context.l10n.endless
      : _oneOff
      ? _oneOffText
      : context.l10n.levelNumber(_level);

  /// Smallest tap target of the level pill.
  static const double _minTapTarget = 48;

  /// The small level pill under the title, the header for screen
  /// readers. Outside an endless run or a shared level a tap opens the
  /// level picker, shown by the arrow after the level.
  Widget _levelPill() {
    final canPick = !widget.endless && !_oneOff;
    final pill = DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.glassStrong,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(10, 2, canPick ? 4 : 10, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _pillText,
                  style: AppText.caption.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                  maxLines: 1,
                ),
              ),
            ),
            if (canPick)
              const Icon(
                Icons.expand_more_rounded,
                size: 18,
                color: AppColors.textMuted,
              ),
          ],
        ),
      ),
    );
    if (!canPick) {
      return Semantics(
        header: true,
        label: _spokenTitle,
        excludeSemantics: true,
        child: pill,
      );
    }
    return Semantics(
      header: true,
      button: true,
      label: _spokenTitle,
      hint: context.l10n.chooseLevel,
      onTap: _pickLevel,
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey('levelPicker'),
        onTap: _pickLevel,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: _minTapTarget,
            minHeight: _minTapTarget,
          ),
          child: Align(widthFactor: 1, heightFactor: 1, child: pill),
        ),
      ),
    );
  }

  /// Any touch on [child] wakes a resting game before it gets the touch.
  Widget _wakeOnTouch(Widget child) => Listener(
    onPointerDown: (_) => _game.wake(),
    onPointerMove: (_) => _game.wake(),
    onPointerUp: (_) => _game.wake(),
    onPointerCancel: (_) => _game.wake(),
    child: child,
  );

  /// Lets Tab stop at the board, which then shows its cursor. A touch
  /// hides it.
  Widget _boardStop(Widget board) => Focus(
    focusNode: _boardFocus,
    canRequestFocus: _game.hasBoardCursor,
    includeSemantics: false,
    onFocusChange: (focused) => focused ? _cursor.show(_game) : _cursor.hide(),
    child: Listener(
      onPointerDown: (_) => _cursor.hide(),
      child: _wakeOnTouch(ZoomBoard(game: _game, child: board)),
    ),
  );

  /// The game, with a screen reader description of it and its nodes on
  /// top. The nodes take no pointer events, so touches reach the game.
  Widget _gameArea() => Semantics(
    container: true,
    label: context.l10n.gameArea(_spokenTitle),
    value: _summary,
    child: BoardScaler(
      fullSize: _game.fullSize,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            key: ObjectKey(_game),
            child: GameWidget<ArcadeLevelGame>(game: _game, autofocus: false),
          ),
          if (_game is LoadingGame) const LevelSpinner(),
          if (widget.endless)
            Align(
              alignment: Alignment.topCenter,
              child: NewRuleBanner(
                key: ObjectKey(_game),
                game: _game,
                hints: _hints,
              ),
            ),
          BoardCursorView(cursor: _cursor),
          for (final node in _nodes)
            Positioned.fromRect(
              rect: node.rect,
              child: Semantics(
                container: true,
                button: node.onTap != null,
                label: node.label,
                onTap: node.onTap == null ? null : () => _act(node.onTap!),
                onLongPress: node.onLongPress == null
                    ? null
                    : () => _act(node.onLongPress!),
                child: const SizedBox.expand(),
              ),
            ),
        ],
      ),
    ),
  );

  /// Runs a screen reader action of a node, then reads the game again.
  void _act(VoidCallback action) {
    if (_hint != null || _paused || _result != null) return;
    _game.wake();
    action();
    _refreshSemantics();
  }

  Widget _hintCard(_OpenHint open) => HowToPlayCard(
    title: widget.game.title,
    hint: widget.game.hint,
    rule: open.rule,
    rules: open.rules,
    zooms: !_game.isRealTime,
    onDone: _closeHint,
  );

  Widget _resultCard(ArcadeResult result) {
    if (widget.zen) return _zenCard();
    final canShare = _shareCode != null;
    final shareLabel = canShare ? _shareLabel : null;
    final onShare = canShare ? _share : null;
    if (widget.endless) {
      return LevelCompleteScreen(
        pill: context.l10n.endless,
        title: context.l10n.runOver,
        message:
            '${context.l10n.runOverAbout(result.reason, result.score, widget.progress.gameBest(widget.game.id))}$_unlockLines',
        buttonLabel: context.l10n.playAgain,
        onPressed: _retry,
        onShowBoard: _toggleLostBoard,
        secondaryLabel: context.l10n.home,
        onSecondary: _home,
        shareLabel: shareLabel,
        onShare: onShare,
      );
    }
    if (!result.won) {
      return LevelCompleteScreen(
        pill: _pillText,
        title: context.l10n.levelFailed,
        message: [
          result.reason,
          if (_game.status.value.isNotEmpty) _game.status.value,
          if (_canSkip) context.l10n.stuckSkip,
        ].join('\n'),
        buttonLabel: context.l10n.retry,
        onPressed: _retry,
        onShowBoard: _toggleLostBoard,
        extraLabel: _canTakeBack ? _takeBackLabel : null,
        onExtra: _takeBack,
        secondaryLabel: _canSkip ? context.l10n.skipLevel : context.l10n.home,
        onSecondary: _canSkip ? _skip : _home,
        tertiaryLabel: _canSkip ? context.l10n.home : null,
        onTertiary: _home,
        shareLabel: shareLabel,
        onShare: onShare,
      );
    }
    final message =
        switch (result.stars) {
          _ when _tookBack => context.l10n.doneTookBack,
          3 => context.l10n.donePerfect,
          2 => context.l10n.doneNice,
          _ => context.l10n.doneMore,
        } +
        _unlockLines +
        (_starsCount ? '' : context.l10n.starsCountLater);
    final again = result.stars < 3;
    return LevelCompleteScreen(
      pill: _pillText,
      title: context.l10n.levelComplete,
      message: message,
      stars: result.stars,
      celebration: widget.settings.celebrationFor(widget.progress.totalStars),
      // A shared level is a one-off: no next level.
      buttonLabel: _oneOff ? context.l10n.home : context.l10n.nextLevel,
      onPressed: _oneOff ? _home : _next,
      secondaryLabel: again
          ? context.l10n.playAgain
          : (_oneOff ? null : context.l10n.home),
      onSecondary: again ? _retry : _home,
      tertiaryLabel: again && !_oneOff ? context.l10n.home : null,
      onTertiary: _home,
      shareLabel: shareLabel,
      onShare: onShare,
    );
  }

  bool _left = false;

  /// Leaves once: a second key press would close the hub as well.
  void _home() {
    if (_left) return;
    _left = true;
    Navigator.of(context).pop();
  }

  /// The card of a level cleared in Zen: no stars, nothing saved.
  Widget _zenCard() => LevelCompleteScreen(
    pill: context.l10n.zenLevel(_level),
    title: context.l10n.levelCleared,
    message: context.l10n.zenDone,
    buttonLabel: context.l10n.nextLevel,
    onPressed: _next,
    secondaryLabel: context.l10n.playAgain,
    onSecondary: _retry,
    tertiaryLabel: context.l10n.home,
    onTertiary: _home,
  );

  String get _takeBackLabel => widget.game.hasFreeUndo
      ? context.l10n.undoBuilding
      : context.l10n.takeBack;

  /// Shows the board of the lost level without the card, or the card again.
  void _toggleLostBoard() => setState(() => _showsLostBoard = !_showsLostBoard);

  /// Covers the whole screen, so the paused game and the top bar take no
  /// taps; its buttons resume, explain, restart or leave.
  Widget _pausedCard() => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () {},
    child: ColoredBox(
      color: AppColors.bgDeep.withValues(alpha: 0.6),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: GlassCard(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        context.l10n.paused,
                        style: AppText.display,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 24),
                    AccentButton(
                      label: context.l10n.resume,
                      onPressed: _resume,
                    ),
                    const SizedBox(height: 10),
                    GlassButton(
                      label: context.l10n.howToPlay,
                      onPressed: _openHowToPlay,
                    ),
                    const SizedBox(height: 10),
                    GlassButton(
                      label: widget.endless
                          ? context.l10n.newRun
                          : context.l10n.restartLevel,
                      onPressed: _requestRestart,
                    ),
                    if (!widget.endless && !_oneOff) ...[
                      const SizedBox(height: 10),
                      GlassButton(
                        label: context.l10n.levels,
                        onPressed: _pickLevel,
                      ),
                    ],
                    if (_canSkip) ...[
                      const SizedBox(height: 10),
                      GlassButton(
                        label: context.l10n.skipLevel,
                        onPressed: _skip,
                      ),
                    ],
                    if (_shareCode != null) ...[
                      const SizedBox(height: 10),
                      GlassButton(label: _shareLabel, onPressed: _share),
                    ],
                    const SizedBox(height: 10),
                    GlassButton(
                      label: context.l10n.home,
                      onPressed: _requestLeave,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Lies over the board of a lost level; a tap anywhere brings the result
/// card back.
class _BackToCard extends StatelessWidget {
  const _BackToCard({required this.onPressed});

  final VoidCallback onPressed;

  static const double _maxWidth = 240;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: onPressed,
    child: SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: AccentButton(label: context.l10n.back, onPressed: onPressed),
          ),
        ),
      ),
    ),
  );
}

/// A small "Remix" tag in the top bar of a remix level.
class _RemixPill extends StatelessWidget {
  const _RemixPill();

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.remixLevel,
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.accentLavender,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        context.l10n.remix,
        style: AppText.caption.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.textOnAccent,
        ),
      ),
    ),
  );
}

/// The small "Zen" pill next to the title while a level plays in Zen.
/// Screen readers hear "Zen" in the title instead.
class ZenMarker extends StatelessWidget {
  const ZenMarker({super.key});

  /// Space between the title and the pill.
  static const double gap = 6;
  static const EdgeInsets padding = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 2,
  );
  static const double fontSize = 12;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: gap),
    child: Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.glassStrong,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: AppColors.accentMint),
      ),
      child: Text(
        context.l10n.zen,
        style: AppText.caption.copyWith(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: AppColors.accentMint,
        ),
      ),
    ),
  );
}
