import 'package:material_ui/material_ui.dart';

import '../game/game_mode.dart';
import '../hub/hub_game.dart';
import '../mastery.dart';
import '../progress.dart';
import 'achievement.dart';

/// Games with achievements: every hub game but the secret ones (Moo
/// Munch and Star Stitch).
final List<HubGame> achievementGames = [
  for (final game in HubGame.values)
    if (!game.isSecret) game,
];

/// Color Flow modes with numbered levels.
final List<GameMode> _levelModes = [
  for (final mode in GameMode.values)
    if (mode.hasLevels) mode,
];

/// Won levels in every Color Flow level mode together.
int _colorFlowWins(Progress p) =>
    _levelModes.fold(0, (sum, mode) => sum + p.gameLevelsWon(mode.name));

/// Games (not the secret ones) with at least one won level. Color Flow counts
/// any mode and the daily puzzle.
int gamesWon(Progress p) => achievementGames.where((game) {
  if (game != HubGame.colorFlow) return p.gameLevelsWon(game.id) > 0;
  return GameMode.values.any((mode) => p.gameLevelsWon(mode.name) > 0);
}).length;

/// Games (not the secret ones) at [tier] mastery or higher.
int gamesAtMastery(Progress p, MasteryTier tier) => achievementGames
    .where((game) => p.mastery(game.id).index >= tier.index)
    .length;

/// Stars needed for Silver mastery.
final int _silverStars = MasteryTier.silver.stars;

/// An endless goal of a hub game: what to do, the value and the target.
typedef _Endless = (String, AchievementMeasure, int);

/// The usual six of a level game: first win, 10 wins, 10 perfect levels,
/// Silver mastery, 60 stars, then 30 wins or an [endless] goal. [names]
/// go in that order.
AchievementSet _gameSet(
  HubGame game,
  String masterTitle,
  List<String> names, {
  _Endless? endless,
}) {
  final id = game.id;
  final title = game.title;
  Achievement make(
    String key,
    int index,
    String description,
    int target,
    AchievementMeasure measure,
    IconData icon,
  ) => Achievement(
    id: '${id}_$key',
    name: names[index],
    description: description,
    target: target,
    measure: measure,
    icon: icon,
    game: game,
  );
  return AchievementSet(
    id: id,
    title: title,
    masterTitle: masterTitle,
    icon: game.icon,
    game: game,
    achievements: [
      make(
        'win1',
        0,
        'Win a $title level',
        1,
        (p) => p.gameLevelsWon(id),
        Icons.flag_rounded,
      ),
      make(
        'win10',
        1,
        'Win 10 $title levels',
        10,
        (p) => p.gameLevelsWon(id),
        Icons.trending_up_rounded,
      ),
      make(
        'perfect10',
        2,
        'Get 3 stars on 10 $title levels',
        10,
        (p) => p.gameThreeStarLevels(id),
        Icons.auto_awesome_rounded,
      ),
      make(
        'silver',
        3,
        'Reach Silver mastery in $title',
        _silverStars,
        (p) => p.masteryStars(id),
        Icons.workspace_premium_outlined,
      ),
      make(
        'stars60',
        4,
        'Earn 60 stars in $title',
        60,
        (p) => p.gameStars(id),
        Icons.star_rounded,
      ),
      if (endless case (final text, final measure, final target))
        make('endless', 5, text, target, measure, Icons.all_inclusive_rounded)
      else
        make(
          'win30',
          5,
          'Win 30 $title levels',
          30,
          (p) => p.gameLevelsWon(id),
          Icons.directions_run_rounded,
        ),
    ],
  );
}

/// Endless goal: clear 10 waves in the endless run of [game].
_Endless _waves(HubGame game) =>
    ('Clear 10 waves in ${game.title} endless', (p) => p.gameBest(game.id), 10);

final AchievementSet _colorFlowSet = () {
  Achievement make(
    String key,
    String name,
    String description,
    int target,
    AchievementMeasure measure,
    IconData icon,
  ) => Achievement(
    id: 'colorFlow_$key',
    name: name,
    description: description,
    target: target,
    measure: measure,
    icon: icon,
    game: HubGame.colorFlow,
  );
  return AchievementSet(
    id: HubGame.colorFlow.id,
    title: HubGame.colorFlow.title,
    masterTitle: 'Flow Master',
    icon: HubGame.colorFlow.icon,
    game: HubGame.colorFlow,
    achievements: [
      make(
        'win1',
        'First Pour',
        'Win a Color Flow level',
        1,
        _colorFlowWins,
        Icons.flag_rounded,
      ),
      make(
        'win25',
        'Tube Tamer',
        'Win 25 levels in Levels mode',
        25,
        (p) => p.gameLevelsWon(GameMode.levels.name),
        Icons.trending_up_rounded,
      ),
      make(
        'modes',
        'Mode Hopper',
        'Win a level in all 4 level modes',
        _levelModes.length,
        (p) => _levelModes.where((m) => p.gameLevelsWon(m.name) > 0).length,
        Icons.tune_rounded,
      ),
      make(
        'perfect10',
        'Neat Freak',
        'Get 3 stars on 10 Color Flow levels',
        10,
        (p) => _levelModes.fold(
          0,
          (sum, m) => sum + p.gameThreeStarLevels(m.name),
        ),
        Icons.auto_awesome_rounded,
      ),
      make(
        'silver',
        'Silver Flow',
        'Reach Silver mastery in Color Flow',
        _silverStars,
        (p) => p.masteryStars(Progress.colorFlowId),
        Icons.workspace_premium_outlined,
      ),
      make(
        'endless',
        'Endless Sorter',
        'Score 20 in Color Flow endless',
        20,
        (p) => p.endlessBest,
        Icons.all_inclusive_rounded,
      ),
      make(
        'rush',
        'Rush Hour',
        'Score 20 in Color Flow rush',
        20,
        (p) => p.rushBest,
        Icons.bolt_rounded,
      ),
    ],
  );
}();

final AchievementSet _arcadeSet = () {
  Achievement make(
    String key,
    String name,
    String description,
    int target,
    AchievementMeasure measure,
    IconData icon,
  ) => Achievement(
    id: 'arcade_$key',
    name: name,
    description: description,
    target: target,
    measure: measure,
    icon: icon,
  );
  final games = achievementGames.length;
  return AchievementSet(
    id: 'arcade',
    title: 'Whole arcade',
    masterTitle: 'Arcade Legend',
    icon: Icons.emoji_events_rounded,
    achievements: [
      make(
        'games3',
        'Explorer',
        'Win a level in 3 games',
        3,
        gamesWon,
        Icons.explore_outlined,
      ),
      make(
        'games10',
        'Globetrotter',
        'Win a level in 10 games',
        10,
        gamesWon,
        Icons.public_rounded,
      ),
      make(
        'gamesAll',
        'Grand Tour',
        'Win a level in every game',
        games,
        gamesWon,
        Icons.map_outlined,
      ),
      make(
        'stars50',
        'Star Jar',
        'Earn 50 stars in all',
        50,
        (p) => p.totalStars,
        Icons.star_border_rounded,
      ),
      make(
        'stars250',
        'Star Hoard',
        'Earn 250 stars in all',
        250,
        (p) => p.totalStars,
        Icons.star_half_rounded,
      ),
      make(
        'stars1000',
        'Star Mountain',
        'Earn 1000 stars in all',
        1000,
        (p) => p.totalStars,
        Icons.star_rounded,
      ),
      make(
        'daily7',
        'Seven Dailies',
        'Solve 7 Color Flow daily puzzles, on any days',
        7,
        (p) => p.dailiesSolved,
        Icons.calendar_today_rounded,
      ),
      make(
        'bronzeAll',
        'Bronze Age',
        'Reach Bronze mastery in every game',
        games,
        (p) => gamesAtMastery(p, MasteryTier.bronze),
        Icons.shield_outlined,
      ),
      make(
        'gold3',
        'Gold Rush',
        'Reach Gold mastery in 3 games',
        3,
        (p) => gamesAtMastery(p, MasteryTier.gold),
        Icons.workspace_premium_rounded,
      ),
      make(
        'crown1',
        'Crowned',
        'Reach Crown mastery in a game',
        1,
        (p) => gamesAtMastery(p, MasteryTier.crown),
        Icons.diamond_outlined,
      ),
    ],
  );
}();

/// Every set: the whole-arcade one first, then one per game in hub
/// order. The secret games have none.
final List<AchievementSet> achievementSets = [
  _arcadeSet,
  _colorFlowSet,
  _gameSet(HubGame.beadBelt, 'Bead Boss', [
    'First Scoop',
    'Belt Runner',
    'Clean Sweep',
    'Silver Beads',
    'Bead Hoard',
    'Belt Marathon',
  ]),
  _gameSet(HubGame.cogClash, 'Cog Master', [
    'First Spin',
    'Gear Head',
    'Perfect Mesh',
    'Silver Cogs',
    'Cog Pile',
    'Wave Breaker',
  ], endless: _waves(HubGame.cogClash)),
  _gameSet(HubGame.gateDrop, 'Gate Keeper', [
    'First Drop',
    'Ball Pit',
    'Gate Crasher',
    'Silver Gates',
    'Multiplier',
    'Horde Holder',
  ], endless: _waves(HubGame.gateDrop)),
  _gameSet(HubGame.shikaku, 'Box Sage', [
    'First Box',
    'Box Cutter',
    'Square Deal',
    'Silver Boxes',
    'Grid Hoard',
    'Box Marathon',
  ]),
  _gameSet(HubGame.kings, 'Kingmaker', [
    'First Reign',
    'Royal Court',
    'Perfect Rule',
    'Silver Throne',
    'Crown Jewels',
    'Long Reign',
  ]),
  _gameSet(HubGame.douse, 'Fire Chief', [
    'First Splash',
    'Fire Fighter',
    'Not a Spark',
    'Silver Hose',
    'Water Works',
    'Hot Streak',
  ], endless: _waves(HubGame.douse)),
  _gameSet(HubGame.loopTurn, 'Loop Wizard', [
    'First Loop',
    'Loop de Loop',
    'Full Circle',
    'Silver Loops',
    'Twist Stash',
    'Loop Marathon',
  ]),
  _gameSet(HubGame.icePush, 'Ice Pro', [
    'First Slide',
    'Ice Skater',
    'Clean Glide',
    'Silver Ice',
    'Snow Pile',
    'Long Slide',
  ]),
  _gameSet(HubGame.railLay, 'Rail Baron', [
    'First Track',
    'Track Layer',
    'On Time',
    'Silver Rails',
    'Rail Yard',
    'Long Haul',
  ]),
  _gameSet(HubGame.isleLink, 'Bridge Builder', [
    'First Bridge',
    'Island Hopper',
    'Perfect Span',
    'Silver Isles',
    'Archipelago',
    'Bridge Marathon',
  ]),
  _gameSet(HubGame.arrowOut, 'Arrow Ace', [
    'First Shot',
    'Quiver',
    'Bullseye',
    'Silver Arrows',
    'Arrow Stash',
    'Arrow Marathon',
  ]),
  _gameSet(HubGame.bankShot, 'Trick Shot', [
    'First Bank',
    'Pool Shark',
    'Clean Break',
    'Silver Cue',
    'Corner Pocket',
    'Long Game',
  ]),
  _gameSet(HubGame.diceForge, 'Dice Smith', [
    'First Roll',
    'High Roller',
    'Loaded Dice',
    'Silver Dice',
    'Dice Bag',
    'Forge Marathon',
  ]),
  _gameSet(HubGame.gridGuard, 'Grid Champion', [
    'First Guard',
    'Night Watch',
    'Flawless Defense',
    'Silver Shield',
    'Fortress',
    'Long Watch',
  ]),
  _gameSet(HubGame.powerClimb, 'Top Climber', [
    'First Step',
    'Climber',
    'Clean Ascent',
    'Silver Peak',
    'Summit',
    'Long Climb',
  ]),
  _gameSet(HubGame.pinDrop, 'Gold Digger', [
    'First Pin',
    'Pin Puller',
    'Perfect Pull',
    'Silver Pins',
    'Treasure Pile',
    'Pin Marathon',
  ]),
  _gameSet(HubGame.beamBend, 'Light Bender', [
    'First Beam',
    'Light Show',
    'Perfect Angle',
    'Silver Mirror',
    'Prism',
    'Beam Marathon',
  ]),
  _gameSet(HubGame.inkRamp, 'Ink Artist', [
    'First Ramp',
    'Ramp Maker',
    'Light Touch',
    'Silver Ink',
    'Ink Well',
    'Ink Marathon',
  ]),
  _gameSet(
    HubGame.totterTower,
    'Tower Tamer',
    [
      'First Stack',
      'Block Stacker',
      'Steady Hand',
      'Silver Tower',
      'Tall Order',
      'Sky High',
    ],
    endless: (
      'Stack 10 blocks high in Totter Tower endless',
      // The endless score is the height in tenths of a block.
      (p) => p.gameBest(HubGame.totterTower.id) ~/ 10,
      10,
    ),
  ),
  _gameSet(HubGame.tileTray, 'Tray Tidier', [
    'First Match',
    'Tile Tamer',
    'Tidy Tray',
    'Silver Tiles',
    'Tile Stack',
    'Tray Marathon',
  ]),
  _gameSet(HubGame.digFlow, 'Tunnel Digger', [
    'First Sprout',
    'Mole',
    'Green Thumb',
    'Silver Spade',
    'Garden',
    'Dig Marathon',
  ]),
  _gameSet(HubGame.mergeMuster, 'Warlord', [
    'First Battle',
    'Army Builder',
    'Flawless Victory',
    'Silver Banner',
    'War Chest',
    'Campaign',
  ]),
  _gameSet(HubGame.boltOut, 'Bolt Boss', [
    'First Bolt',
    'Screwdriver',
    'Tight Fit',
    'Silver Bolts',
    'Toolbox',
    'Bolt Marathon',
  ]),
  _gameSet(HubGame.glyphGlow, 'Glyph Reader', [
    'First Glyph',
    'Lamplighter',
    'Clean Lines',
    'Silver Glow',
    'Bright Ideas',
    'Glyph Gallery',
  ]),
  _gameSet(
    HubGame.spokeSpin,
    'Core Crafter',
    [
      'First Core',
      'Spoke Slinger',
      'Clean Spin',
      'Silver Spokes',
      'Star Hub',
      'Spin Cycle',
    ],
    endless: (
      'Clear 10 cores in Spoke Spin endless',
      (p) => p.gameBest(HubGame.spokeSpin.id),
      10,
    ),
  ),
  _gameSet(HubGame.glowTown, 'Town Planner', [
    'First Light',
    'Night Builder',
    'Bright Plan',
    'Silver Skyline',
    'Lantern Row',
    'Glow Marathon',
  ]),
];

/// The set with [id], or null.
AchievementSet? achievementSetById(String id) {
  for (final set in achievementSets) {
    if (set.id == id) return set;
  }
  return null;
}

/// Every achievement of every set, in screen order.
Iterable<Achievement> get allAchievements =>
    achievementSets.expand((s) => s.achievements);
