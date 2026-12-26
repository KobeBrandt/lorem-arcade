import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/l10n.dart';
import '../arcade/game_frame.dart';
import '../arcade/game_keys.dart';
import '../achievements/unlock_watch.dart';
import '../game/color_flow_game.dart';
import '../game/game_feedback.dart';
import '../game/game_mode.dart';
import '../progress.dart';
import '../settings.dart';
import 'app_theme.dart';
import 'confirm_dialog.dart';
import 'hud.dart';
import 'level_complete_screen.dart';
import 'level_picker.dart';
import 'modal_card.dart';
import 'motion_scope.dart';
import 'result_banner.dart';
import 'tutorial_card.dart';
import 'wide_layout.dart';

/// Text for the share sheet after a daily win.
String dailyShareText(AppLocalizations l10n, DateTime day, int taps) =>
    l10n.dailyShare(l10n.weekday(day), taps);

/// Plays one mode. Home goes back to the mode list.
class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.mode,
    required this.progress,
    required this.settings,
    required this.sounds,
    this.earlierDay,
  });

  final GameMode mode;

  /// The day of an earlier daily puzzle, or null for the one of today.
  final DateTime? earlierDay;
  final Progress progress;
  final Settings settings;
  final GameSounds sounds;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  /// The day of the puzzle. Taken once, so a daily puzzle that runs past
  /// midnight still counts for the day it belongs to.
  late final DateTime _day = widget.earlierDay ?? DateTime.now();

  late final ColorFlowGame _game = _createGame();
  double? _inset;
  double? _bottomInset;
  double? _textScale;
  EdgeInsets? _panelInset;

  /// The last win, shown on the win card.
  LevelResult? _lastResult;

  late bool _showTutorial = !widget.progress.tutorialSeen(widget.mode);

  /// The Paused card shows after the app comes back from the background.
  bool _showPaused = false;

  /// The app went to the background (or lost focus) during this screen.
  bool _pausedByLifecycle = false;

  /// A leave or restart dialog is open.
  bool _dialogOpen = false;

  bool _left = false;
  GameStatus? _lastStatus;

  /// Failed or stuck tries in a row on [_failLevel], for the skip offer.
  int _fails = 0;
  int? _failLevel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watch = _newWatch();
    _game.hud.addListener(_onHudChanged);
    // Nothing runs under the tutorial card. The game keeps this through
    // loading, so a level that is built while the card shows stays paused.
    if (_showTutorial) _game.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _game.hud.removeListener(_onHudChanged);
    _saveState();
    // GameWidget has already removed the game; free what it holds last.
    _game.disposeResources();
    super.dispose();
  }

  ColorFlowGame _createGame() {
    final mode = widget.mode;
    final progress = widget.progress;
    final settings = widget.settings;
    final style = settings.blockStyle(progress.totalStars);
    final haptics = settings.haptics;
    final reduceMotion = reduceMotionAt(context, settings);
    final sounds = widget.sounds;
    final pace = settings.gameSpeed.pace;
    return switch (mode) {
      GameMode.daily => ColorFlowGame(
        mode: mode,
        initialLevel: dailyLevelFor(_day),
        seed: dayKey(_day),
        // Only a game saved for today's puzzle.
        restoreState: progress.savedState(mode, _day),
        style: style,
        sounds: sounds,
        haptics: haptics,
        reduceMotion: reduceMotion,
        pace: pace,
        onWon: _onDailyWon,
      ),
      GameMode.endless => ColorFlowGame(
        mode: mode,
        style: style,
        sounds: sounds,
        haptics: haptics,
        reduceMotion: reduceMotion,
        pace: pace,
        onScore: (score) {
          // Every call is one new point.
          _lastSave = Future.wait([
            progress.reportEndlessScore(score),
            progress.addEndlessPoints(1),
          ]);
        },
      ),
      GameMode.rush => ColorFlowGame(
        mode: mode,
        style: style,
        sounds: sounds,
        haptics: haptics,
        reduceMotion: reduceMotion,
        pace: pace,
        // Saved on every point, so the best score survives a quit.
        onScore: (score) => _lastSave = progress.reportRushScore(score),
      ),
      _ => ColorFlowGame(
        mode: mode,
        initialLevel: progress.level(mode),
        restoreState: progress.savedState(mode, _day),
        savedLevel: _savedLevel,
        style: style,
        sounds: sounds,
        haptics: haptics,
        reduceMotion: reduceMotion,
        pace: pace,
        onLevelReached: (level) => progress.reachLevel(mode, level),
        onWon: _onLevelWon,
      ),
    };
  }

  /// Made before anything is saved.
  late UnlockWatch _watch;

  /// Lines for the result card about what it unlocked, else empty.
  String _unlockLines = '';

  /// The save of the last result or point.
  Future<void> _lastSave = Future.value();

  UnlockWatch _newWatch() => UnlockWatch(widget.progress, Progress.colorFlowId);

  /// Puts what the last result unlocked on its card, once it is saved.
  Future<void> _showUnlocks() async {
    await _lastSave;
    if (!mounted) return;
    setState(() => _unlockLines = _watch.linesIn(context.l10n));
    _watch = _newWatch();
  }

  /// A won or failed level has nothing left to resume. Also rebuilds the
  /// tube semantics layer, which only shows while playing.
  void _onHudChanged() {
    _announceTime();
    final status = _game.hud.value.status;
    if (status == _lastStatus) return;
    _lastStatus = status;
    // A win clears its saved game itself, after the win is saved.
    if (status == GameStatus.failed) _clearState();
    if (status == GameStatus.won) _fails = 0;
    if (status == GameStatus.failed || status == GameStatus.stuck) {
      _countFail();
    }
    final card = _cardLabel(status);
    _unlockLines = '';
    if (card != null) {
      _announce(card);
      unawaited(_showUnlocks());
    }
    if (mounted) setState(() {});
  }

  /// Seconds left on the clock at which a screen reader says the time.
  static const Set<int> _timeCalls = {60, 30, 10};
  int? _announcedSeconds;

  void _announceTime() {
    final seconds = _game.hud.value.secondsLeft;
    if (seconds == _announcedSeconds) return;
    _announcedSeconds = seconds;
    if (_timeCalls.contains(seconds)) {
      _announce(context.l10n.secondsLeft(seconds!));
    }
  }

  /// What a screen reader says for the card of [status], or null when
  /// [status] shows none.
  String? _cardLabel(GameStatus status) => switch (status) {
    GameStatus.won => switch (widget.mode) {
      GameMode.daily => context.l10n.dailySolved,
      GameMode.endless => context.l10n.boardCleared,
      _ => context.l10n.levelNumberComplete(_game.level),
    },
    GameStatus.failed => _game.failReason,
    GameStatus.stuck => context.l10n.stuck,
    _ => null,
  };

  void _announce(String text) {
    if (!mounted || !SemanticsBinding.instance.semanticsEnabled) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        text,
        Directionality.of(context),
      ),
    );
  }

  /// The unfinished game of [level]: only the level reached has one.
  Map<String, Object?>? _savedLevel(int level) =>
      level == widget.progress.level(widget.mode)
      ? widget.progress.savedState(widget.mode, _day)
      : null;

  /// Whether the saved game belongs to the level on screen. Only the
  /// level reached is saved: playing an earlier one again leaves it be.
  /// An earlier daily puzzle does not replace the one of today.
  bool get _ownsSave =>
      widget.earlierDay == null &&
      (!widget.mode.hasLevels ||
          _game.level >= widget.progress.level(widget.mode));

  void _clearState() {
    if (_ownsSave) unawaited(widget.progress.clearGameState(widget.mode));
  }

  void _countFail() {
    if (!widget.mode.hasLevels) return;
    if (_failLevel != _game.level) {
      _failLevel = _game.level;
      _fails = 0;
    }
    _fails++;
  }

  /// Whether the stuck or failed card offers to skip the level.
  bool get _canSkip =>
      widget.mode.hasLevels &&
      _failLevel == _game.level &&
      _fails >= skipAfterFails;

  /// Moves on past a level the player keeps losing. It stays unwon, so
  /// it can be played later from the level picker.
  void _skip() {
    _fails = 0;
    _clearState();
    unawaited(_game.nextLevel());
  }

  /// Opens the level picker from the title and starts the picked level,
  /// after a confirm when that throws away progress. Playing an earlier
  /// level does not lower the level reached.
  Future<void> _pickLevel() async {
    if (_dialogOpen || _showTutorial) return;
    final mode = widget.mode;
    final progress = widget.progress;
    _dialogOpen = true;
    final wasPaused = _game.isPaused;
    _game.pause();
    final int? picked;
    try {
      picked = await showLevelPicker(
        context,
        title: context.l10n.modeTitle(mode),
        reached: max(progress.level(mode), _game.level),
        current: _game.level,
        starsOf: (level) => progress.levelStars(mode, level),
      );
    } finally {
      _dialogOpen = false;
      if (!wasPaused && !_showPaused && mounted) _game.resume();
    }
    if (picked == null || !mounted) return;
    final again = picked == _game.level;
    final ask = leaveNeedsConfirm(
      status: _game.status,
      hasProgress: _game.hasProgress,
    );
    if (ask &&
        !await _confirm(
          title: context.l10n.playLevelTitle(picked),
          message: again
              ? context.l10n.levelStartsOver
              : leaveMessage(context.l10n, mode, kept: _ownsSave),
          confirmLabel: context.l10n.playLevel(picked),
        )) {
      return;
    }
    if (!mounted) return;
    _fails = 0;
    if (again) {
      _clearState();
    } else {
      // Keep the level reached as it is now, to go on with it later.
      _saveState();
    }
    await _game.startLevel(picked);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        if (_pausedByLifecycle) return;
        _pausedByLifecycle = true;
        _game.pause();
        _saveState();
      case AppLifecycleState.resumed:
        if (!_pausedByLifecycle) return;
        _pausedByLifecycle = false;
        // The tutorial card keeps the game paused until it closes.
        if (_showTutorial) return;
        final status = _game.status;
        if (status == GameStatus.playing || status == GameStatus.stuck) {
          // Wait for the player before the clock runs again.
          if (mounted) setState(() => _showPaused = true);
        } else if (!_dialogOpen) {
          _game.resume();
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Saves the unfinished level so it can go on later. A won or failed
  /// level removes the saved game; nothing changes while a level builds.
  void _saveState() {
    final mode = widget.mode;
    if (!Progress.keepsState(mode) || !_ownsSave) return;
    final status = _game.status;
    if (status == GameStatus.loading) return;
    if (status == GameStatus.won || status == GameStatus.failed) {
      unawaited(widget.progress.clearGameState(mode));
      return;
    }
    unawaited(widget.progress.saveGameState(mode, _game.saveState(), _day));
  }

  void _resume() {
    setState(() => _showPaused = false);
    if (!_dialogOpen) _game.resume();
  }

  void _onLevelWon(LevelResult result) {
    _lastResult = result;
    _lastSave = _saveWin(result, owned: _ownsSave);
  }

  /// Saves the stars and the next level, so leaving on the win card moves
  /// on. The saved game goes last: at every moment either it or the win
  /// is there, also when the app is closed in between.
  Future<void> _saveWin(LevelResult result, {required bool owned}) async {
    final progress = widget.progress;
    final mode = widget.mode;
    final level = _game.level;
    await Future.wait([
      progress.recordStars(mode, level, result.stars),
      progress.saveLevelWon(mode, level),
      progress.recordTime(mode, result.seconds),
      if (owned) progress.clearGameState(mode),
    ]);
  }

  void _onDailyWon(LevelResult result) {
    _lastResult = result;
    _lastSave = _saveDailyWin(result);
  }

  /// In the same order as [_saveWin].
  Future<void> _saveDailyWin(LevelResult result) async {
    final progress = widget.progress;
    await Future.wait([
      progress.recordDailyStars(_day, result.stars),
      if (_ownsSave) progress.markDailySolved(_day),
      progress.recordTime(GameMode.daily, result.seconds),
      if (_ownsSave) progress.clearGameState(GameMode.daily),
    ]);
  }

  /// Leaves at once (from a result card or after confirming).
  void _home() {
    if (_left) return;
    _left = true;
    _saveState();
    Navigator.of(context).pop();
  }

  /// Back button and the HUD's Home button: closes the tutorial card,
  /// else leaves, asking first when there is progress to lose.
  Future<void> _requestLeave() async {
    if (_showTutorial) {
      _closeTutorial();
      return;
    }
    if (_dialogOpen) return;
    final ask = leaveNeedsConfirm(
      status: _game.status,
      hasProgress: _game.hasProgress,
    );
    if (!ask) {
      _home();
      return;
    }
    final leave = await _confirm(
      title: context.l10n.leaveRunTitle,
      message: leaveMessage(context.l10n, widget.mode, kept: _ownsSave),
      confirmLabel: context.l10n.leave,
      cancelLabel: context.l10n.stay,
    );
    if (leave && mounted) _home();
  }

  /// The HUD's round button: asks first when there is progress to lose.
  Future<void> _requestRestart() async {
    if (_dialogOpen) return;
    if (_game.hasProgress) {
      final mode = widget.mode;
      final restart = await _confirm(
        title: restartTitle(context.l10n, mode),
        message: restartMessage(context.l10n, mode),
        confirmLabel: context.l10n.restart,
      );
      if (!restart || !mounted) return;
    }
    _game.restartPressed();
  }

  /// Shows a confirm dialog with the game paused behind it.
  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
    String? cancelLabel,
  }) async {
    _dialogOpen = true;
    final wasPaused = _game.isPaused;
    _game.pause();
    try {
      return await showConfirmDialog(
        context,
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
      );
    } finally {
      _dialogOpen = false;
      // Stay paused behind the Paused card.
      if (!wasPaused && !_showPaused && !_showTutorial && mounted) {
        _game.resume();
      }
    }
  }

  void _closeTutorial() {
    unawaited(widget.progress.markTutorialSeen(widget.mode));
    setState(() => _showTutorial = false);
    // The game was paused under the card; a saved game goes on as it was.
    if (!_showPaused && !_dialogOpen) _game.resume();
  }

  Future<void> _shareDaily() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final text = dailyShareText(l10n, _day, _lastResult?.taps ?? 0);
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } on Exception {
      await Clipboard.setData(ClipboardData(text: text));
      messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailedCopied)));
    }
  }

  Widget _won(BuildContext context, ColorFlowGame game) {
    final celebration = widget.settings.celebrationFor(
      widget.progress.totalStars,
    );
    switch (game.mode) {
      case GameMode.daily:
        return LevelCompleteScreen(
          celebration: celebration,
          pill: context.l10n.weekday(_day),
          title: context.l10n.dailySolved,
          message: '${context.l10n.nicelySorted}$_unlockLines',
          stars: _lastResult?.stars,
          buttonLabel: context.l10n.home,
          onPressed: _home,
          secondaryLabel: context.l10n.share,
          onSecondary: _shareDaily,
        );
      case GameMode.endless:
        return LevelCompleteScreen(
          celebration: celebration,
          pill: context.l10n.scoreIs(game.hud.value.score ?? 0),
          title: context.l10n.boardCleared,
          message: '${context.l10n.nextBoardBigger}$_unlockLines',
          buttonLabel: context.l10n.continueLabel,
          onPressed: game.nextLevel,
        );
      default:
        return LevelCompleteScreen(
          celebration: celebration,
          pill: context.l10n.levelNumber(game.level),
          title: context.l10n.levelComplete,
          message: '${context.l10n.everyTubeSorted}$_unlockLines',
          stars: _lastResult?.stars,
          buttonLabel: context.l10n.continueLabel,
          onPressed: game.nextLevel,
        );
    }
  }

  Widget _loading(BuildContext context, ColorFlowGame game) {
    final text = game.mode == GameMode.rush || game.mode == GameMode.endless
        ? context.l10n.buildingBoard
        : context.l10n.buildingLevel(game.hud.value.level);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Semantics(
          liveRegion: true,
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppColors.accentMint),
                const SizedBox(height: 16),
                Text(text, style: AppText.body, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// [card] over the game, as the only thing a screen reader finds.
  Widget Function(BuildContext, ColorFlowGame) _asModal(
    GameStatus status,
    Widget Function(BuildContext, ColorFlowGame) card,
  ) =>
      (context, game) => ModalCard(
        label: _cardLabel(status) ?? '',
        child: card(context, game),
      );

  Widget _stuck(BuildContext context, ColorFlowGame game) {
    final endless = game.mode == GameMode.endless;
    return ResultBanner(
      title: context.l10n.stuck,
      message: '${context.l10n.stuckAbout}$_unlockLines',
      actionLabel: endless ? context.l10n.skip : context.l10n.retry,
      onAction: endless ? game.skipBoard : game.retryLevel,
      onHome: _home,
      secondaryLabel: _canSkip ? context.l10n.skipLevel : null,
      onSecondary: _skip,
    );
  }

  Widget _failed(BuildContext context, ColorFlowGame game) => ResultBanner(
    title: game.failReason,
    message: game.mode == GameMode.rush
        ? '${context.l10n.rushFailed(game.hud.value.score ?? 0)}$_unlockLines'
        : _canSkip
        ? context.l10n.tryOrSkip
        : context.l10n.tryAgain,
    actionLabel: context.l10n.retry,
    onAction: game.retryLevel,
    onHome: _home,
    secondaryLabel: _canSkip ? context.l10n.skipLevel : null,
    onSecondary: _skip,
  );

  /// One screen reader button per tube over the board. It holds no
  /// hit-testable widgets, so real taps go through to the game.
  Widget _tubeSemantics() => ValueListenableBuilder<int>(
    valueListenable: _game.layoutVersion,
    builder: (context, _, _) => Stack(
      children: [
        for (var i = 0; i < _game.tubeCount; i++)
          Positioned.fromRect(
            rect: _game.tubeTapRect(i),
            child: Semantics(
              button: true,
              label: _game.tubeLabel(i),
              onTap: () => _game.tapTube(i),
              excludeSemantics: true,
              child: const SizedBox.expand(),
            ),
          ),
      ],
    ),
  );

  Widget _pausedCard() => ColoredBox(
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
                  AccentButton(label: context.l10n.resume, onPressed: _resume),
                  const SizedBox(height: 10),
                  GlassButton(
                    label: context.l10n.howToPlay,
                    onPressed: _openTutorial,
                  ),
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
  );

  /// Passes the insets and the text scale to the game after this frame:
  /// they can relayout the game and update the HUD, which must not
  /// happen during a build.
  void _syncMetrics(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final panel = _isWide ? _panelInsets(padding) : null;
    if (padding.top == _inset &&
        padding.bottom == _bottomInset &&
        scale == _textScale &&
        panel == _panelInset) {
      return;
    }
    _inset = padding.top;
    _bottomInset = padding.bottom;
    _textScale = scale;
    _panelInset = panel;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _game.topInset = padding.top;
      _game.bottomInset = padding.bottom;
      _game.textScale = scale;
      _game.panelInset = panel;
      if (panel != null) _game.hudHeight = 0;
    });
  }

  bool get _isWide => isWideWindow(MediaQuery.sizeOf(context));

  /// The side of the screen the panel takes, with the insets beside it.
  EdgeInsets _panelInsets(EdgeInsets padding) => widget.settings.leftHanded
      ? EdgeInsets.only(
          left: padding.left + sidePanelWidth,
          right: padding.right,
        )
      : EdgeInsets.only(
          left: padding.left,
          right: padding.right + sidePanelWidth,
        );

  /// The bar over the board, or the panel beside it.
  Widget _hud(BuildContext context, ColorFlowGame game) {
    final wide = _isWide;
    final hud = Hud(
      game: game,
      onHome: _requestLeave,
      onRestart: _requestRestart,
      onRules: _openTutorial,
      onPause: widget.mode.isRealTime ? _pauseFromButton : null,
      day: _day,
      onHeight: (height) => game.hudHeight = wide ? 0 : height,
      onPickLevel: widget.mode.hasLevels ? _pickLevel : null,
    );
    if (!wide) return hud;
    return SafeArea(
      child: Align(
        alignment: widget.settings.leftHanded
            ? Alignment.centerLeft
            : Alignment.centerRight,
        child: SidePanel(
          header: hud,
          controls: null,
          keys: [for (final command in _commands.keys) command.help],
        ),
      ),
    );
  }

  /// The shared shortcuts. The tubes are played with the mouse.
  Map<GameCommand, VoidCallback> get _commands => {
    GameCommand.restart: _restartKey,
    GameCommand.rules: _openTutorial,
    GameCommand.back: _backKey,
  };

  /// R asks first during play, and does what the stuck or failed card
  /// offers. A won board is over.
  void _restartKey() {
    if (_playing) {
      unawaited(_requestRestart());
    } else if (_game.status == GameStatus.failed ||
        _game.status == GameStatus.stuck) {
      if (!_dialogOpen && !_showPaused) _game.restartPressed();
    }
  }

  bool get _playing =>
      _game.status == GameStatus.playing &&
      !_showPaused &&
      !_showTutorial &&
      !_dialogOpen;

  /// Opens the rules over a running game or the Paused card.
  void _openTutorial() {
    if (!_playing && !_showPaused) return;
    _game.pause();
    setState(() => _showTutorial = true);
  }

  /// Shows the Paused card and tells screen readers.
  void _pauseFromButton() {
    if (!_playing) return;
    _game.pause();
    setState(() => _showPaused = true);
    _announce(context.l10n.paused);
  }

  /// Escape closes the open card, the rules first, else pauses the game,
  /// or leaves when nothing runs.
  void _backKey() {
    if (_showTutorial) return _closeTutorial();
    if (_showPaused) return _resume();
    if (_playing) return _pauseFromButton();
    unawaited(_requestLeave());
  }

  @override
  Widget build(BuildContext context) {
    _syncMetrics(context);
    final showTubes =
        !_showTutorial && !_showPaused && _game.status == GameStatus.playing;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestLeave());
      },
      child: Scaffold(
        backgroundColor: AppColors.bgDeep,
        body: GameKeys(
          session: _game,
          commands: _commands,
          onGameKey: (_, {required down}) => false,
          child: Stack(
            children: [
              GameWidget<ColorFlowGame>(
                game: _game,
                autofocus: false,
                backgroundBuilder: (context) => const GlowBackground(),
                initialActiveOverlays: const ['hud'],
                overlayBuilderMap: {
                  'hud': _hud,
                  'loading': _loading,
                  'stuck': _asModal(GameStatus.stuck, _stuck),
                  'failed': _asModal(GameStatus.failed, _failed),
                  'won': _asModal(GameStatus.won, _won),
                },
              ),
              if (showTubes) Positioned.fill(child: _tubeSemantics()),
              if (_showPaused && !_showTutorial)
                Positioned.fill(
                  child: ModalCard(
                    label: context.l10n.paused,
                    child: _pausedCard(),
                  ),
                ),
              if (_showTutorial)
                Positioned.fill(
                  child: ModalCard(
                    label: context.l10n.howToPlayGame(
                      context.l10n.modeTitle(widget.mode),
                    ),
                    child: TutorialCard(
                      mode: widget.mode,
                      onDone: _closeTutorial,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
