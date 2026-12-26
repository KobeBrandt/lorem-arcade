import 'package:material_ui/material_ui.dart';

import '../arcade/arcade_catalog.dart';
import '../arcade/arcade_level_screen.dart';
import '../arcade/daily_puzzle.dart';
import '../arcade/duel_catalog.dart';
import '../arcade/duel_screen.dart';
import '../game/game_feedback.dart';
import '../game/game_mode.dart';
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
String zenRule(ArcadeGame game) => switch (game) {
  ArcadeGame.beadBelt => 'A jammed belt empties back into the hopper.',
  ArcadeGame.cogClash => 'Your fighter gets back up at full health.',
  ArcadeGame.gateDrop =>
    'If the horde breaks through or the balls run out, the cup refills '
        'and the horde walks back.',
  ArcadeGame.douse => 'When your water runs out it refills, and on you go.',
  ArcadeGame.bankShot => 'Shots never run out.',
  ArcadeGame.pinDrop => 'A vault that goes wrong fills up again.',
  ArcadeGame.inkRamp => 'Ink never runs out.',
  ArcadeGame.totterTower =>
    'Fallen blocks cost nothing and the blocks keep coming.',
  ArcadeGame.digFlow => 'A pour that goes wrong puts the sand back.',
  ArcadeGame.mergeMuster =>
    'A lost battle goes back to planning, with your army as it was.',
  ArcadeGame.spokeSpin => 'A bounced spoke goes back to the quiver.',
  ArcadeGame.mooMunch => 'A crash costs nothing; the cow just starts over.',
  _ => '',
};

class _ArcadeModeScreenState extends State<ArcadeModeScreen> {
  ArcadeGame get _game => widget.game;

  _ModeTexts get _texts => switch (_game) {
    ArcadeGame.cogClash => (
      intro:
          'Link gears to your weapons while the waves walk in. Defeated '
          'enemies pay coins for more gears.',
      levels: 'Beat every wave of the level. Your fighter does not heal.',
      endless:
          'Waves never stop and keep getting stronger. '
          '${Progress.endlessPointsPerStar} waves give 1 star.',
    ),
    ArcadeGame.gateDrop => (
      intro:
          'Pour balls through multiplier gates to stop the horde. Fill the '
          'fever meter for double damage.',
      levels:
          'Stop the horde before it reaches the wall. Every 5th level is a '
          'boss, every 7th a bonus.',
      endless:
          'Wave after wave on new shafts, each horde tougher. '
          '${Progress.endlessPointsPerStar} waves give 1 star.',
    ),
    ArcadeGame.douse => (
      intro:
          'Drag to steer your water through gates that add, subtract, '
          'multiply or divide it. Fires block the way.',
      levels: 'Douse the burning fort at the end. More water left gives more stars.',
      endless:
          'Wave after wave of gates and fires, each a bit tougher. '
          '${Progress.endlessPointsPerStar} waves give 1 star.',
    ),
    ArcadeGame.spokeSpin => (
      intro: _game.description,
      levels: 'Clear the core. You have 3 lives.',
      endless:
          'Core after core with the same 3 lives. '
          '${Progress.endlessPointsPerStar} cores give 1 star.',
    ),
    ArcadeGame.totterTower => (
      intro: _game.description,
      levels: 'Hold the tower above the goal line. You have 3 lives.',
      endless:
          'No goal line: stack as high as you can until 3 blocks fall. '
          'Height counts in tenths of a block.',
    ),
    ArcadeGame.glowTown => (
      intro:
          'Build a night town lot by lot. Each building scores from its '
          'neighbours the moment it goes down.',
      levels: 'Build the whole tray and reach the goal score.',
      endless: '',
    ),
    ArcadeGame.glyphGlow => (
      intro:
          'Light the cells the row and column numbers call for to reveal '
          'a glyph.',
      levels: 'Every move is checked at once. No slips give 3 stars.',
      endless: '',
    ),
    ArcadeGame.mooMunch => (
      intro:
          'Swipe or use the arrows to steer. Every carrot makes the '
          'tail longer.',
      levels: 'Eat every carrot of the level. You have 3 lives.',
      endless:
          'One life, faster with every carrot. '
          '${Progress.endlessPointsPerStar} carrots give 1 star.',
    ),
    _ => (
      intro: _game.description,
      levels: 'Play the levels for up to 3 stars each.',
      endless: '',
    ),
  };

  /// The Zen card's description.
  String get _zenText =>
      'No lives, no fail and no stars. ${zenRule(_game)} '
      'Nothing is saved.';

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
        title: 'Daily puzzles',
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
    final level = 'Level ${p.gameLevel(_game.id)}';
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
          title: 'Levels',
          description: texts.levels,
          status: stars == 0 ? level : '$level · $stars ★',
          onTap: _open,
        ),
        if (_game.hasEndless) ...[
          const SizedBox(height: 12),
          HubCard(
            icon: Icons.all_inclusive_rounded,
            title: 'Endless',
            description: texts.endless,
            status: 'Best ${p.gameBest(_game.id)}',
            onTap: () => _open(endless: true),
          ),
        ],
        if (_game.hasZen) ...[
          const SizedBox(height: 12),
          HubCard(
            icon: Icons.spa_outlined,
            title: 'Zen',
            description: _zenText,
            status: 'Just play',
            onTap: () => _open(zen: true),
          ),
        ],
        if (_game.hasDaily) ...[
          const SizedBox(height: 12),
          HubCard(
            icon: Icons.calendar_today_rounded,
            title: 'Daily puzzle',
            description:
                'The same puzzle for everyone today. All earlier days stay '
                'open.',
            status: weekdayNames[DateTime.now().weekday - 1],
            onTap: _openDays,
          ),
        ],
        if (duel != null) ...[
          const SizedBox(height: 12),
          HubCard(
            icon: Icons.people_alt_outlined,
            title: '2 players',
            description: duel.about,
            status: 'Pass and play on one phone',
            onTap: _openDuel,
          ),
        ],
      ],
    );
  }
}
