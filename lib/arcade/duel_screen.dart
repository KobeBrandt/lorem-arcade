import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../game/game_feedback.dart';
import '../progress.dart';
import '../settings.dart';
import '../ui/app_theme.dart';
import '../ui/confirm_dialog.dart';
import '../ui/level_complete_screen.dart';
import '../ui/motion_scope.dart';
import '../ui/seat_style.dart';
import 'arcade_catalog.dart';
import 'arcade_hints.dart';
import 'arcade_level_game.dart';
import 'board_scaler.dart';
import 'canvas_kit.dart';
import 'arcade_level_screen.dart';
import 'duel_catalog.dart';
import 'game_frame.dart';
import 'game_keys.dart';
import 'how_to_play_card.dart';
import 'level_spinner.dart';
import 'pass_and_play.dart';
import 'zoom_board.dart';

/// Where a two-player match is.
enum DuelPhase {
  /// The hand-over card: pass the phone, tap to start.
  handOver,
  playing,

  /// The result card: winner, Rematch and Home.
  over,
}

/// A two-player match of one hub game on one phone (pass and play), see
/// [ArcadeDuel.duel]. Between turns a hand-over card asks to pass the
/// phone; the game only starts on a tap, so no one plays (or runs the
/// clock) by accident. At the end a result card names the winner.
///
/// Nothing of a match is saved: no stars, levels, best runs or
/// achievements.
class DuelScreen extends StatefulWidget {
  const DuelScreen({
    super.key,
    required this.game,
    required this.progress,
    required this.settings,
    this.sounds = const SilentSounds(),
    this.random,
  });

  /// A game with [ArcadeDuel.hasDuel].
  final ArcadeGame game;

  /// Only read, for the block theme.
  final Progress progress;
  final Settings settings;
  final GameSounds sounds;

  /// Picks the level or the cores of a match; a fresh one when null.
  final Random? random;

  @override
  State<DuelScreen> createState() => _DuelScreenState();
}

class _DuelScreenState extends State<DuelScreen> with WidgetsBindingObserver {
  late final DuelPlan _plan = widget.game.duel!;
  late final Random _random = widget.random ?? Random();

  final TurnMatch _turns = TurnMatch();
  final BestOfMatch _rounds = BestOfMatch();

  /// The level of a turn match, or the seed of a round match's cores.
  late int _pick = _newPick();

  DuelPhase _phase = DuelPhase.handOver;

  /// The game of the current turn or round; the last one stays behind the
  /// hand-over and result cards. Null before the first start.
  ArcadeLevelGame? _game;

  /// Ends when the level of the match is built; null once it is ready.
  Future<void>? _building;

  /// True after a tap on start while [_building] runs.
  bool _waiting = false;

  bool _paused = false;
  bool _howToPlay = false;
  bool _dialogOpen = false;

  /// What a screen reader gets of the game, read every few seconds.
  String _summary = '';
  List<ArcadeSemanticsNode> _nodes = const [];
  Timer? _semanticsTimer;

  /// Stops a finished game a moment after its card opened.
  Timer? _stopTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _semanticsTimer = Timer.periodic(
      ArcadeLevelScreen.semanticsInterval,
      (_) => _refreshSemantics(),
    );
    _prepare();
  }

  @override
  void dispose() {
    _semanticsTimer?.cancel();
    _stopTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _game?.result.removeListener(_onResult);
    _game?.disposeNotifiers();
    super.dispose();
  }

  int _newPick() => switch (_plan) {
    TurnDuelPlan(:final firstLevel, :final lastLevel) =>
      firstLevel + _random.nextInt(lastLevel - firstLevel + 1),
    RoundDuelPlan() => _random.nextInt(1 << 20),
  };

  /// Builds the level of a turn match while the hand-over card is read.
  void _prepare() {
    if (_plan is! TurnDuelPlan) return;
    final building = widget.game.prepare(_pick);
    _building = building;
    unawaited(
      building?.whenComplete(() {
        if (!mounted || !identical(_building, building)) return;
        _building = null;
        if (!_waiting) return;
        _waiting = false;
        _start();
      }),
    );
  }

  /// The player who plays (or opens the round) next.
  Seat get _seat => switch (_plan) {
    TurnDuelPlan() => _turns.next ?? _turns.first,
    RoundDuelPlan() => _rounds.starter,
  };

  ArcadeLevelGame _build() {
    final setup = ArcadeSetup(
      texts: () => context.l10n,
      inMatch: true,
      textScaler: canvasTextScaler(context),
      level: _plan is TurnDuelPlan ? _pick : _rounds.round,
      style: widget.settings.blockStyle(widget.progress.totalStars),
      sounds: widget.sounds,
      haptics: widget.settings.haptics,
      reduceMotion: reduceMotionAt(context, widget.settings),
      leftHanded: widget.settings.leftHanded,
    );
    final game = switch (_plan) {
      TurnDuelPlan(:final create) => create(setup),
      RoundDuelPlan(:final createRound) => createRound(setup, _seat, _pick),
    };
    game.result.addListener(_onResult);
    game.mayRest = !_screenReaderOn;
    return game;
  }

  /// A screen reader needs the summary of a live game.
  bool get _screenReaderOn => SemanticsBinding.instance.semanticsEnabled;

  void _wake() => _game?.wake();

  /// Unhooks [game] and frees it once its widget is gone.
  void _drop(ArcadeLevelGame? game) {
    if (game == null) return;
    game.result.removeListener(_onResult);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => game.disposeNotifiers(),
    );
  }

  /// The hand-over card's tap: the next turn or round starts.
  void _start() {
    if (_phase != DuelPhase.handOver || _waiting) return;
    if (_building != null) return setState(() => _waiting = true);
    _stopTimer?.cancel();
    final old = _game;
    setState(() {
      // The old nodes act on the old game.
      _summary = '';
      _nodes = const [];
      _game = _build();
      _phase = DuelPhase.playing;
      _paused = false;
    });
    _drop(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshSemantics());
  }

  void _onResult() {
    final game = _game;
    if (game == null || game.result.value == null || !mounted) return;
    switch (game) {
      case final TurnGame turn:
        _turns.record(turn.turnScore);
      case final RoundGame round:
        _rounds.winRound(round.roundLoser!.other);
    }
    final over = _plan is TurnDuelPlan ? _turns.over : _rounds.over;
    if (over) widget.sounds.win();
    _stopTimer?.cancel();
    _stopTimer = Timer(ArcadeLevelScreen.endEffectsTime, game.pauseEngine);
    setState(() => _phase = over ? DuelPhase.over : DuelPhase.handOver);
    _announce(over ? _resultTitle : _handOverTitle);
  }

  void _rematch() {
    setState(() {
      _turns.rematch();
      _rounds.reset();
      _pick = _newPick();
      _phase = DuelPhase.handOver;
    });
    _prepare();
    _announce(_handOverTitle);
  }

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

  void _refreshSemantics() {
    final game = _game;
    if (!mounted || game == null) return;
    game.mayRest = !_screenReaderOn;
    if (!_screenReaderOn) return;
    if (_running) game.wake();
    final summary = game.semanticsSummary;
    final nodes = game.semanticsNodes;
    if (summary == _summary && _sameNodes(nodes)) return;
    setState(() {
      _summary = summary;
      _nodes = nodes;
    });
  }

  bool _sameNodes(List<ArcadeSemanticsNode> nodes) =>
      nodes.length == _nodes.length &&
      [
        for (var i = 0; i < nodes.length; i++)
          nodes[i].rect == _nodes[i].rect && nodes[i].label == _nodes[i].label,
      ].every((same) => same);

  // ------------------------------------------------------- pause and leave

  bool get _running =>
      _phase == DuelPhase.playing && !_paused && !_howToPlay && !_dialogOpen;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    if (_phase == DuelPhase.playing && !_paused) _pause();
  }

  void _pause() {
    _game?.pauseEngine();
    setState(() => _paused = true);
  }

  void _pauseFromButton() {
    if (!_running) return;
    _pause();
    _announce(context.l10n.paused);
  }

  void _resume() {
    if (!_howToPlay) _game?.resumeEngine();
    setState(() => _paused = false);
  }

  void _openHowToPlay() {
    if (_howToPlay) return;
    _game?.pauseEngine();
    setState(() => _howToPlay = true);
  }

  void _closeHowToPlay() {
    if (_phase == DuelPhase.playing && !_paused) _game?.resumeEngine();
    setState(() => _howToPlay = false);
  }

  /// A match that has started and is not over yet would be lost.
  bool get _needsConfirm => _phase != DuelPhase.over && _game != null;

  Future<void> _requestLeave() async {
    if (_needsConfirm && !await _confirmLeave()) return;
    if (!mounted || _left) return;
    _left = true;
    Navigator.of(context).pop();
  }

  /// Leaves once: a second key press would close the hub as well.
  bool _left = false;

  Future<bool> _confirmLeave() async {
    if (_dialogOpen) return false;
    final wasRunning = _running;
    _dialogOpen = true;
    if (wasRunning) _game?.pauseEngine();
    final ok = await showConfirmDialog(
      context,
      title: context.l10n.leaveMatchTitle,
      message: context.l10n.leaveMatchAbout,
      confirmLabel: context.l10n.leave,
      cancelLabel: context.l10n.stay,
    );
    _dialogOpen = false;
    // The app may have gone to the background (and paused) meanwhile.
    if (!ok && wasRunning && mounted && !_paused) _game?.resumeEngine();
    return ok;
  }

  // ---------------------------------------------------------------- texts

  String get _title => context.l10n.gameTwoPlayers(widget.game.title);

  /// Whose turn it is ('Player 2'), or the round and the score of a
  /// round match ('Core 2 · 1 to 0').
  String get _turnLine => switch (_plan) {
    TurnDuelPlan() => _nameOf(_seat),
    RoundDuelPlan() => context.l10n.coreScore(
      _rounds.round,
      _rounds.winsOf(Seat.one),
      _rounds.winsOf(Seat.two),
    ),
  };

  String _nameOf(Seat seat) => seat.labelIn(context.l10n);

  /// The turn line in the player's color in a turn match; a round match
  /// changes hands every shot, so its game shows the shooter.
  Color get _turnColor =>
      _plan is TurnDuelPlan ? seatColor(_seat) : AppColors.textMuted;

  String get _handOverTitle => context.l10n.passPhone(_nameOf(_seat));

  String get _handOverMessage {
    final l10n = context.l10n;
    return switch (_plan) {
      TurnDuelPlan(:final puzzle, :final rule) => _turnMessage(
        puzzle(l10n),
        rule(l10n),
      ),
      RoundDuelPlan(:final rule) => _roundMessage(rule(l10n)),
    };
  }

  String _turnMessage(String puzzle, String rule) {
    final l10n = context.l10n;
    final first = _nameOf(_turns.first);
    final before = _turns.resultOf(_turns.first);
    return before == null
        ? l10n.turnFirst(first, _nameOf(_seat.other), puzzle, rule)
        : l10n.turnSecond(
            first,
            before.summaryIn(l10n),
            _nameOf(_seat),
            puzzle,
            rule,
          );
  }

  String _roundMessage(String rule) {
    final l10n = context.l10n;
    final one = _rounds.winsOf(Seat.one);
    final two = _rounds.winsOf(Seat.two);
    final leader = one > two ? Seat.one : Seat.two;
    final score = _rounds.round == 1
        ? l10n.bestOfCores(_rounds.maxRounds)
        : one == two
        ? l10n.scoreEven(one, two)
        : l10n.scoreLead(_nameOf(leader), max(one, two), min(one, two));
    return l10n.coreIntro(_rounds.round, score, _nameOf(_seat), rule);
  }

  Seat? get _winner => _plan is TurnDuelPlan ? _turns.winner : _rounds.winner;

  String get _resultTitle {
    final winner = _winner;
    return winner == null
        ? context.l10n.draw
        : context.l10n.playerWins(_nameOf(winner));
  }

  String get _resultMessage => switch (_plan) {
    TurnDuelPlan() => [
      for (final seat in Seat.values)
        '${_nameOf(seat)}: '
            '${_turns.resultOf(seat)?.summaryIn(context.l10n) ?? '-'}',
    ].join('\n'),
    RoundDuelPlan() => context.l10n.coresWon(
      _nameOf(Seat.one),
      _rounds.winsOf(Seat.one),
      _nameOf(Seat.two),
      _rounds.winsOf(Seat.two),
    ),
  };

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final commands = _commands;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_howToPlay) {
          _closeHowToPlay();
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
          cardOpen: _cardOpen,
          child: Stack(
            children: [
              const GlowBackground(),
              SafeArea(
                child: GameFrame(
                  header: _topBar(),
                  board: _board(),
                  controls: _phase == DuelPhase.playing
                      ? _game?.buildControls(context)
                      : null,
                  keys: [
                    ...?_game?.keyHelp,
                    ...commands.keys.map((c) => c.help),
                  ],
                  leftHanded: widget.settings.leftHanded,
                  cardOpen: _cardOpen,
                ),
              ),
              if (_phase == DuelPhase.over) _resultCard(),
              if (_paused && _phase == DuelPhase.playing) _pausedCard(),
              if (_howToPlay) _howToPlayCard(),
            ],
          ),
        ),
      ),
    );
  }

  /// The game with the hand-over card on top.
  Widget _board() => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(
        excluding: _phase != DuelPhase.playing,
        child: Listener(
          onPointerDown: (_) => _wake(),
          onPointerMove: (_) => _wake(),
          onPointerUp: (_) => _wake(),
          onPointerCancel: (_) => _wake(),
          child: switch (_game) {
            final game? => ZoomBoard(game: game, child: _gameArea()),
            null => _gameArea(),
          },
        ),
      ),
      if (_phase == DuelPhase.handOver)
        _waiting ? const LevelSpinner() : _handOverCard(),
    ],
  );

  /// The shared shortcuts of a match. It has no restart: that would throw
  /// away the turn of the other player.
  Map<GameCommand, VoidCallback> get _commands => {
    if (_game?.undoAction case final undo?)
      GameCommand.undo: () => _whenRunning(undo),
    GameCommand.rules: _rulesKey,
    GameCommand.back: _backKey,
  };

  bool get _cardOpen => _paused || _howToPlay || _phase == DuelPhase.over;

  void _whenRunning(VoidCallback action) {
    if (!_running) return;
    _wake();
    action();
  }

  void _rulesKey() {
    if (_phase != DuelPhase.over && !_dialogOpen) _openHowToPlay();
  }

  /// Escape closes the open card, else pauses the turn or leaves.
  void _backKey() {
    if (_howToPlay) return _closeHowToPlay();
    if (_phase != DuelPhase.playing) {
      unawaited(_requestLeave());
    } else if (_paused) {
      _resume();
    } else {
      _pauseFromButton();
    }
  }

  /// A key that is let go always reaches the game, so none sticks.
  bool _onGameKey(LogicalKeyboardKey key, {required bool down}) {
    if (!_running && down) return false;
    if (_running) _wake();
    return _game?.handleKey(key, down: down) ?? false;
  }

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Row(
      children: [
        RoundIconButton(
          icon: Icons.home_rounded,
          tooltip: context.l10n.home,
          onPressed: _requestLeave,
        ),
        const SizedBox(width: 12),
        Expanded(child: _heading()),
        const SizedBox(width: 8),
        if (_phase == DuelPhase.playing)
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
      ],
    ),
  );

  Widget _heading() {
    final game = _game;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            _title,
            style: AppText.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          _turnLine,
          style: AppText.caption.copyWith(color: _turnColor),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (game != null && _phase == DuelPhase.playing)
          ValueListenableBuilder<String>(
            valueListenable: game.status,
            builder: (context, text, _) => Semantics(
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
    );
  }

  /// Both players get the same puzzle, so the next one must not see how
  /// the first one solved it.
  bool get _hidesBoard => _plan is TurnDuelPlan && _phase == DuelPhase.handOver;

  /// The game, with a screen reader description and its nodes on top.
  Widget _gameArea() {
    final game = _game;
    if (game == null || _hidesBoard) return const SizedBox.expand();
    return Semantics(
      container: true,
      label: context.l10n.duelArea(widget.game.title, _nameOf(_seat)),
      value: _summary,
      child: BoardScaler(
        fullSize: game.fullSize,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeFocus(
              key: ObjectKey(game),
              child: GameWidget<ArcadeLevelGame>(game: game, autofocus: false),
            ),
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
  }

  void _act(VoidCallback action) {
    _whenRunning(action);
    _refreshSemantics();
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

  /// Covers the game; a tap anywhere on it starts the turn. The top bar
  /// stays usable, for Home and How to play.
  Widget _handOverCard() => Semantics(
    namesRoute: true,
    explicitChildNodes: true,
    label: _handOverTitle,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _start,
      child: ColoredBox(
        color: AppColors.bgDeep.withValues(alpha: 0.85),
        child: _cardFrame([
          Icon(Icons.swap_horiz_rounded, size: 48, color: seatColor(_seat)),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(
              _handOverTitle,
              style: AppText.display.copyWith(color: seatColor(_seat)),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _handOverMessage,
            style: AppText.body,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          AccentButton(label: context.l10n.tapToStart, onPressed: _start),
        ]),
      ),
    ),
  );

  Widget _resultCard() => _modal(
    LevelCompleteScreen(
      pill: context.l10n.twoPlayers,
      title: _resultTitle,
      message: _resultMessage,
      buttonLabel: context.l10n.rematch,
      onPressed: _rematch,
      secondaryLabel: context.l10n.home,
      onSecondary: () => Navigator.of(context).pop(),
    ),
    '$_resultTitle. $_resultMessage',
  );

  Widget _pausedCard() => _modal(
    GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: ColoredBox(
        color: AppColors.bgDeep.withValues(alpha: 0.6),
        child: _cardFrame([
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
          GlassButton(label: context.l10n.howToPlay, onPressed: _openHowToPlay),
          const SizedBox(height: 10),
          GlassButton(label: context.l10n.home, onPressed: _requestLeave),
        ]),
      ),
    ),
    context.l10n.paused,
  );

  Widget _cardFrame(List<Widget> children) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    ),
  );

  Widget _howToPlayCard() {
    final plan = _plan;
    final hint = widget.game.hint;
    return HowToPlayCard(
      title: widget.game.title,
      hint: hint,
      rules: plan is TurnDuelPlan ? hint.rulesUpTo(_pick) : const [],
      zooms: !(_game?.isRealTime ?? true),
      onDone: _closeHowToPlay,
    );
  }
}
