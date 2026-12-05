import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';

import '../achievements/achievement_book.dart';
import '../game/game_feedback.dart';
import '../mastery.dart';
import '../progress.dart';
import '../settings.dart';
import '../ui/app_theme.dart';
import '../ui/confirm_dialog.dart';
import '../ui/level_complete_screen.dart';
import '../ui/level_picker.dart';
import 'arcade_catalog.dart';
import 'arcade_hints.dart';
import 'arcade_level_game.dart';
import 'how_to_play_card.dart';

/// Plays the levels of one hub game: top bar (home, level, status, how
/// to play or pause, restart), the game below it, pause when the app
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
/// Tapping the title (or Levels on the Paused card) opens the level
/// picker, so any level reached can be played again for more stars.
/// After [skipAfterFails] losses in a row on one level the lose card
/// offers to skip it; a skipped level stays open in the picker.
///
/// In Zen ([zen]) the levels play without lives, a fail state or stars
/// (see [ArcadeSetup.zen]): nothing is saved, a cleared level shows a
/// calm card without stars, and a "Zen" marker sits next to the title.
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
  late int _level = widget.endless
      ? 1
      : widget.progress.gameLevel(widget.game.id);
  late ArcadeLevelGame _game;
  ArcadeResult? _result;

  /// Losses in a row on [_level] during this visit.
  int _fails = 0;

  /// Mastery tier this win reached, or null when the tier stayed.
  MasteryTier? _tierUp;

  /// Line for the win card when the win unlocked achievements, else
  /// empty.
  String _achievementLine = '';
  bool _paused = false;
  bool _dialogOpen = false;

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _game = _build();
    _showDueHint();
    _semanticsTimer = Timer.periodic(
      ArcadeLevelScreen.semanticsInterval,
      (_) => _refreshSemantics(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshSemantics());
  }

  @override
  void dispose() {
    _semanticsTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _game.result.removeListener(_onResult);
    _game.disposeNotifiers();
    super.dispose();
  }

  ArcadeLevelGame _build() {
    final create = widget.endless
        ? widget.game.createEndless!
        : widget.game.create;
    final game = create(
      ArcadeSetup(
        level: _level,
        style: widget.settings.blockStyle(widget.progress.totalStars),
        sounds: widget.sounds,
        haptics: widget.settings.haptics,
        zen: widget.zen,
      ),
    );
    game.result.addListener(_onResult);
    return game;
  }

  /// Replaces the game with a fresh one for [_level].
  void _restartLevel() {
    final old = _game;
    old.result.removeListener(_onResult);
    setState(() {
      _result = null;
      _tierUp = null;
      _paused = false;
      _hint = null;
      _game = _build();
      _showDueHint();
    });
    // The old game widget is gone after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old.disposeNotifiers();
      _refreshSemantics();
    });
  }

  /// Opens the hint card due for [_level], if any, and marks it seen.
  /// Call it from initState or inside setState.
  void _showDueHint() {
    final plan = _hints.due(_level, endless: widget.endless);
    if (plan == null) return;
    _hint = _OpenHint(rule: plan.rule);
    _game.pauseEngine();
    _hints.markSeen(_level, endless: widget.endless);
  }

  /// Opens the general "How to play" card from the "?" button.
  void _openHowToPlay() {
    if (_hint != null || _result != null) return;
    _game.pauseEngine();
    setState(
      () => _hint = _OpenHint(
        rules: widget.endless ? const [] : widget.game.hint.rulesUpTo(_level),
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
    if (!mounted || !SemanticsBinding.instance.semanticsEnabled) return;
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
    final result = _game.result.value;
    if (result == null || !mounted) return;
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
    if (!mounted) return;
    setState(() => _result = result);
    if (SemanticsBinding.instance.semanticsEnabled) {
      SemanticsService.sendAnnouncement(
        View.of(context),
        _resultLabel(result),
        Directionality.of(context),
      );
    }
  }

  /// Saves the score of an ended endless run.
  Future<void> _saveRun(ArcadeResult result) async {
    final best = widget.progress.gameBest(widget.game.id);
    await widget.progress.reportGameRun(widget.game.id, result.score);
    if (result.score > best) {
      widget.sounds.win();
    } else {
      widget.sounds.fail();
    }
  }

  /// Saves the stars and the next level of a won level, and notes a new
  /// mastery tier and new achievements for the win card.
  Future<void> _saveWin(ArcadeResult result) async {
    widget.sounds.win();
    final tierBefore = widget.progress.mastery(widget.game.id);
    final book = AchievementBook(widget.progress);
    final before = book.unlockedIds;
    await widget.progress.recordGameStars(widget.game.id, _level, result.stars);
    final after = widget.progress.mastery(widget.game.id);
    _tierUp = after.index > tierBefore.index ? after : null;
    await widget.progress.reachGameLevel(widget.game.id, _level + 1);
    final gained = AchievementBook.gained(before, book.unlockedIds);
    _achievementLine = gained.isEmpty
        ? ''
        : '\nAchievement unlocked: ${gained.map((a) => a.name).join(', ')}';
  }

  /// What a screen reader says when the level ends.
  String _resultLabel(ArcadeResult result) {
    if (widget.endless) {
      return 'Run over. ${result.reason}. Score ${result.score}.';
    }
    if (widget.zen) return 'Level $_level cleared.';
    if (result.won) {
      return 'Level $_level complete. ${plural(result.stars, 'star')} '
          'of 3.';
    }
    return 'Level $_level failed. ${result.reason}.';
  }

  /// Hides the game and the top bar from screen readers while a card
  /// covers them, and names the card.
  Widget _modal(Widget card, String label) => BlockSemantics(
    child: Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: label,
      child: card,
    ),
  );

  void _next() => _goTo(_level + 1);

  /// Starts [level] fresh.
  void _goTo(int level) {
    _level = level;
    _fails = 0;
    _restartLevel();
  }

  /// Moves on past a level the player keeps losing. It stays unwon, so
  /// it can be played later from the level picker.
  Future<void> _skip() async {
    await widget.progress.reachGameLevel(widget.game.id, _level + 1);
    if (mounted) _next();
  }

  bool get _canSkip => !widget.zen && _fails >= skipAfterFails;

  /// Opens the level picker and starts the picked level, after a confirm
  /// when that throws away progress.
  Future<void> _pickLevel() async {
    if (widget.endless || _hint != null || _dialogOpen) return;
    final running = !_paused && _result == null;
    if (running) _game.pauseEngine();
    final id = widget.game.id;
    final picked = await showLevelPicker(
      context,
      title: widget.game.title,
      reached: max(widget.progress.gameLevel(id), _level),
      current: _level,
      starsOf: (level) => widget.progress.gameLevelStars(id, level),
    );
    if (!mounted) return;
    if (picked == null) {
      // The app may have gone to the background (and paused) meanwhile.
      if (running && !_paused) _game.resumeEngine();
      return;
    }
    if (_needsConfirm &&
        !await _confirm(
          'Play level $picked?',
          _lostMessage,
          'Play level $picked',
        )) {
      return;
    }
    if (mounted) _goTo(picked);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed || _result != null) return;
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
      SemanticsService.sendAnnouncement(
        View.of(context),
        'Paused',
        Directionality.of(context),
      );
    }
  }

  void _resume() {
    if (_hint == null) _game.resumeEngine();
    setState(() => _paused = false);
  }

  bool get _needsConfirm => _result == null && _game.hasProgress;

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
      cancelLabel: 'Stay',
    );
    _dialogOpen = false;
    // The app may have gone to the background (and paused) meanwhile.
    if (!ok && !wasPaused && mounted && !_paused && _hint == null) {
      _game.resumeEngine();
    }
    return ok;
  }

  String get _lostMessage => widget.endless
      ? 'This run will end.'
      : 'Your progress in this level will be lost.';

  Future<void> _requestLeave() async {
    if (_needsConfirm &&
        !await _confirm(
          widget.endless ? 'Leave this run?' : 'Leave this level?',
          _lostMessage,
          'Leave',
        )) {
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _requestRestart() async {
    if (_needsConfirm &&
        !await _confirm(
          widget.endless ? 'Start a new run?' : 'Restart this level?',
          _lostMessage,
          'Restart',
        )) {
      return;
    }
    if (mounted) _restartLevel();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Back closes the hint card first.
        if (_hint != null) {
          _closeHint();
        } else {
          _requestLeave();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bgDeep,
        body: Stack(
          children: [
            const GlowBackground(),
            SafeArea(
              child: Column(
                children: [
                  _topBar(),
                  Expanded(child: _gameArea()),
                  ?_game.buildControls(context),
                ],
              ),
            ),
            if (_paused && _result == null) _modal(_pausedCard(), 'Paused'),
            if (_result != null)
              _modal(_resultCard(_result!), _resultLabel(_result!)),
            if (_hint != null && _result == null) _hintCard(_hint!),
          ],
        ),
      ),
    );
  }

  /// 'Bead Belt, level 4' or 'Gate Drop, endless run', for screen readers.
  String get _spokenTitle => widget.endless
      ? '${widget.game.title}, endless run'
      : widget.zen
      ? '${widget.game.title}, Zen, level $_level'
      : '${widget.game.title}, level $_level';

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Row(
      children: [
        RoundIconButton(
          icon: Icons.home_rounded,
          tooltip: 'Home',
          onPressed: _requestLeave,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(),
              ValueListenableBuilder<String>(
                valueListenable: _game.status,
                builder: (context, text, _) => text.isEmpty
                    ? const SizedBox.shrink()
                    // A live region: screen readers say the counters when
                    // they change, at most every semanticsInterval.
                    : Semantics(
                        liveRegion: true,
                        label: _summary.isEmpty ? spokenStatus(text) : _summary,
                        excludeSemantics: true,
                        child: Text(
                          text,
                          style: AppText.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (_game.isRealTime)
          RoundIconButton(
            icon: Icons.pause_rounded,
            tooltip: 'Pause',
            onPressed: _pauseFromButton,
          )
        else
          RoundIconButton(
            icon: Icons.help_outline_rounded,
            tooltip: 'How to play',
            onPressed: _openHowToPlay,
          ),
        const SizedBox(width: 8),
        RoundIconButton(
          icon: Icons.refresh_rounded,
          tooltip: widget.endless ? 'New run' : 'Restart level',
          onPressed: _requestRestart,
        ),
      ],
    ),
  );

  /// The game title and level. Outside the endless run a tap opens the
  /// level picker, shown by the arrow after the level.
  Widget _title() {
    final text = Text(
      widget.endless
          ? '${widget.game.title} · Endless'
          // A no-break space keeps "Level 11" together when a long title
          // wraps.
          : '${widget.game.title} · Level\u00a0$_level',
      style: AppText.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    if (widget.endless) {
      return Semantics(
        header: true,
        label: _spokenTitle,
        excludeSemantics: true,
        child: text,
      );
    }
    return Semantics(
      header: true,
      button: true,
      label: _spokenTitle,
      hint: 'Choose a level',
      excludeSemantics: true,
      child: InkWell(
        onTap: _pickLevel,
        borderRadius: BorderRadius.circular(AppRadii.block),
        child: Row(
          children: [
            Flexible(child: text),
            const Icon(Icons.expand_more_rounded, color: AppColors.textMuted),
            if (widget.zen) const ZenMarker(),
          ],
        ),
      ),
    );
  }

  /// The game, with a screen reader description of it and its nodes on
  /// top. The nodes take no pointer events, so touches reach the game.
  Widget _gameArea() => Semantics(
    container: true,
    label: '$_spokenTitle, game',
    value: _summary,
    child: Stack(
      fit: StackFit.expand,
      children: [
        GameWidget<ArcadeLevelGame>(key: ObjectKey(_game), game: _game),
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
  );

  /// Runs a screen reader action of a node, then reads the game again.
  void _act(VoidCallback action) {
    if (_hint != null || _paused || _result != null) return;
    action();
    _refreshSemantics();
  }

  Widget _hintCard(_OpenHint open) => HowToPlayCard(
    title: widget.game.title,
    hint: widget.game.hint,
    rule: open.rule,
    rules: open.rules,
    onDone: _closeHint,
  );

  Widget _resultCard(ArcadeResult result) => widget.zen
      ? _zenCard()
      : widget.endless
      ? LevelCompleteScreen(
          pill: 'Endless',
          title: 'Run over',
          message:
              '${result.reason}. Score ${result.score}, '
              'best ${widget.progress.gameBest(widget.game.id)}.',
          buttonLabel: 'Play again',
          onPressed: _restartLevel,
          secondaryLabel: 'Home',
          onSecondary: () => Navigator.of(context).pop(),
        )
      : result.won
      ? LevelCompleteScreen(
          pill: 'Level $_level',
          title: 'Level complete',
          message:
              _withTierUp(switch (result.stars) {
                3 => 'Perfect run.',
                2 => 'Nice. Play it again for 3 stars.',
                _ => 'Done. There is room for more stars.',
              }) +
              _achievementLine,
          stars: result.stars,
          celebration: widget.settings.celebrationFor(
            widget.progress.totalStars,
          ),
          buttonLabel: 'Next level',
          onPressed: _next,
          secondaryLabel: result.stars < 3 ? 'Play again' : 'Home',
          onSecondary: result.stars < 3
              ? _restartLevel
              : () => Navigator.of(context).pop(),
          tertiaryLabel: result.stars < 3 ? 'Home' : null,
          onTertiary: () => Navigator.of(context).pop(),
        )
      : LevelCompleteScreen(
          pill: 'Level $_level',
          title: 'Level failed',
          message: _canSkip
              ? '${result.reason}\nStuck? Skip it and come back for it later.'
              : result.reason,
          buttonLabel: 'Retry',
          onPressed: _restartLevel,
          secondaryLabel: _canSkip ? 'Skip level' : 'Home',
          onSecondary: _canSkip ? _skip : () => Navigator.of(context).pop(),
          tertiaryLabel: _canSkip ? 'Home' : null,
          onTertiary: () => Navigator.of(context).pop(),
        );

  /// The card of a level cleared in Zen: no stars, nothing saved.
  Widget _zenCard() => LevelCompleteScreen(
    pill: 'Zen · Level $_level',
    title: 'Level cleared',
    message: 'No stars in Zen, just the next level.',
    buttonLabel: 'Next level',
    onPressed: _next,
    secondaryLabel: 'Play again',
    onSecondary: _restartLevel,
    tertiaryLabel: 'Home',
    onTertiary: () => Navigator.of(context).pop(),
  );

  /// Adds a 'Silver mastery!' line when this win reached a new tier.
  String _withTierUp(String message) {
    final tier = _tierUp;
    return tier == null ? message : '$message\n${tier.reachedLabel}';
  }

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
                      child: const Text(
                        'Paused',
                        style: AppText.display,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 24),
                    AccentButton(label: 'Resume', onPressed: _resume),
                    const SizedBox(height: 10),
                    GlassButton(
                      label: 'How to play',
                      onPressed: _openHowToPlay,
                    ),
                    const SizedBox(height: 10),
                    GlassButton(
                      label: widget.endless ? 'New run' : 'Restart level',
                      onPressed: _requestRestart,
                    ),
                    if (!widget.endless) ...[
                      const SizedBox(height: 10),
                      GlassButton(label: 'Levels', onPressed: _pickLevel),
                    ],
                    const SizedBox(height: 10),
                    GlassButton(label: 'Home', onPressed: _requestLeave),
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
        'Zen',
        style: AppText.caption.copyWith(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: AppColors.accentMint,
        ),
      ),
    ),
  );
}
