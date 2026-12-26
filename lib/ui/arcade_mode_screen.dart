import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../arcade/arcade_catalog.dart';
import '../arcade/arcade_level_screen.dart';
import '../arcade/daily_puzzle.dart';
import '../arcade/duel_catalog.dart';
import '../arcade/duel_screen.dart';
import '../game/game_feedback.dart';
import '../progress.dart';
import '../settings.dart';
import 'app_theme.dart';
import 'day_list_screen.dart';
import 'glass_page.dart';
import 'hub_screen.dart';

/// Mode list of a hub game with more than its levels
/// ([ArcadeGame.hasModes] or [ArcadeDuel.hasDuel]): Levels, Endless when
/// the game has an endless run, Zen for the real-time games (no lives,
/// no fail, no stars, nothing saved), the daily puzzles of the logic games
/// and 2 players for the duel games.
class ArcadeModeScreen extends StatefulWidget {
  const ArcadeModeScreen({
    super.key,
    required this.game,
    required this.progress,
    required this.settings,
    this.sounds = const SilentSounds(),
  });

  /// A game with [ArcadeGame.hasModes] or [ArcadeDuel.hasDuel].
  final ArcadeGame game;
  final Progress progress;
  final Settings settings;
  final GameSounds sounds;

  @override
  State<ArcadeModeScreen> createState() => _ArcadeModeScreenState();
}

/// Texts of the mode list of one game; [endless] is empty for a game
/// without an endless run.
typedef _ModeTexts = ({String intro, String levels, String endless});

/// What Zen does instead of a lost level, per game (see
/// [ArcadeSetup.zen]).
String zenRule(AppLocalizations l10n, ArcadeGame game) => switch (game) {
  ArcadeGame.beadBelt => l10n.zenBeadBelt,
  ArcadeGame.cogClash => l10n.zenCogClash,
  ArcadeGame.gateDrop => l10n.zenGateDrop,
  ArcadeGame.douse => l10n.zenDouse,
  ArcadeGame.bankShot => l10n.zenBankShot,
  ArcadeGame.pinDrop => l10n.zenPinDrop,
  ArcadeGame.inkRamp => l10n.zenInkRamp,
  ArcadeGame.totterTower => l10n.zenTotterTower,
  ArcadeGame.digFlow => l10n.zenDigFlow,
  ArcadeGame.mergeMuster => l10n.zenMergeMuster,
  ArcadeGame.spokeSpin => l10n.zenSpokeSpin,
  ArcadeGame.mooMunch => l10n.zenMooMunch,
  _ => '',
};

class _ArcadeModeScreenState extends State<ArcadeModeScreen> {
  ArcadeGame get _game => widget.game;
  AppLocalizations get _l10n => context.l10n;

  _ModeTexts get _texts => switch (_game) {
    ArcadeGame.cogClash => (
      intro: context.l10n.introCogClash,
      levels: _l10n.levelsCogClash,
      endless: context.l10n.endlessCogClash(Progress.endlessPointsPerStar),
    ),
    ArcadeGame.gateDrop => (
      intro: context.l10n.introGateDrop,
      levels: context.l10n.levelsGateDrop,
      endless: context.l10n.endlessGateDrop(Progress.endlessPointsPerStar),
    ),
    ArcadeGame.douse => (
      intro: context.l10n.introDouse,
      levels: _l10n.levelsDouse,
      endless: context.l10n.endlessDouse(Progress.endlessPointsPerStar),
    ),
    ArcadeGame.spokeSpin => (
      intro: _l10n.arcadeAbout(_game),
      levels: _l10n.levelsSpokeSpin,
      endless: context.l10n.endlessSpokeSpin(Progress.endlessPointsPerStar),
    ),
    ArcadeGame.totterTower => (
      intro: _l10n.arcadeAbout(_game),
      levels: _l10n.levelsTotterTower,
      endless: context.l10n.endlessTotterTower,
    ),
    ArcadeGame.glowTown => (
      intro: context.l10n.introGlowTown,
      levels: _l10n.levelsGlowTown,
      endless: '',
    ),
    ArcadeGame.glyphGlow => (
      intro: context.l10n.introGlyphGlow,
      levels: _l10n.levelsGlyphGlow,
      endless: '',
    ),
    ArcadeGame.mooMunch => (
      intro: context.l10n.introMooMunch,
      levels: _l10n.levelsMooMunch,
      endless: context.l10n.endlessMooMunch(Progress.endlessPointsPerStar),
    ),
    _ => (
      intro: _l10n.arcadeAbout(_game),
      levels: _l10n.levelsDefault,
      endless: '',
    ),
  };

  /// The Zen card's description.
  String get _zenText => _l10n.zenAbout(zenRule(_l10n, _game));

  /// Opens a two-player match.
  Future<void> _openDuel() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DuelScreen(
        game: _game,
        progress: widget.progress,
        settings: widget.settings,
        sounds: widget.sounds,
      ),
    ),
  );

  /// The puzzles of the day. Each is a one-off, like a shared level.
  Future<void> _openDays() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DayListScreen(
        title: _l10n.dailyPuzzles,
        today: DateTime.now(),
        onOpen: _openDay,
      ),
    ),
  );

  Future<void> _openDay(DateTime day) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ArcadeLevelScreen(
        game: _game,
        progress: widget.progress,
        settings: widget.settings,
        sounds: widget.sounds,
        sharedLevel: _game.dailyLevel(day),
        day: day,
      ),
    ),
  );

  Future<void> _open({bool endless = false, bool zen = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArcadeLevelScreen(
          game: _game,
          progress: widget.progress,
          settings: widget.settings,
          sounds: widget.sounds,
          endless: endless,
          zen: zen,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.progress;
    final stars = p.gameStars(_game.id);
    final level = context.l10n.levelNumber(p.gameLevel(_game.id));
    final texts = _texts;
    final duel = _game.duel;
    return GlassPage(
      title: _game.title,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
          child: Text(texts.intro, style: AppText.body),
        ),
        HubCard(
          icon: Icons.flag_outlined,
          title: _l10n.levels,
          description: texts.levels,
          status: stars == 0 ? level : '$level · $stars ★',
          onTap: _open,
        ),
        if (_game.hasEndless) ...[
          const SizedBox(height: 12),
          HubCard(
            icon: Icons.all_inclusive_rounded,
            title: _l10n.endless,
            description: texts.endless,
            status: _l10n.bestScore(p.gameBest(_game.id)),
            onTap: () => _open(endless: true),
          ),
        ],
        if (_game.hasZen) ...[
          const SizedBox(height: 12),
          HubCard(
            icon: Icons.spa_outlined,
            title: _l10n.zen,
            description: _zenText,
            status: _l10n.justPlay,
            onTap: () => _open(zen: true),
          ),
        ],
        if (_game.hasDaily) ...[
          const SizedBox(height: 12),
          HubCard(
            icon: Icons.calendar_today_rounded,
            title: _l10n.dailyPuzzle,
            description: context.l10n.dailyAbout,
            status: _l10n.weekday(DateTime.now()),
            onTap: _openDays,
          ),
        ],
        if (duel != null) ...[
          const SizedBox(height: 12),
          HubCard(
            icon: Icons.people_alt_outlined,
            title: _l10n.twoPlayers,
            description: duel.about(_l10n),
            status: _l10n.passAndPlay,
            onTap: _openDuel,
          ),
        ],
      ],
    );
  }
}
