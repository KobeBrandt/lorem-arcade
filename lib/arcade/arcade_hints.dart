import '../games/dice_forge/forge_levels.dart' as forge;
import '../games/douse/douse_levels.dart' as douse;
import '../games/gate_drop/gate_drop_levels.dart' as gate;
import '../games/glow_town/town_levels.dart' as town;
import '../games/glyph_glow/glyph_glow_generator.dart' as glyph;
import '../games/ice_push/ice_push_generator.dart' as ice;
import '../games/kings/kings_generator.dart' as kings;
import '../games/power_climb/power_climb_levels.dart' as climb;
import '../games/spoke_spin/spoke_levels.dart' as spoke;
import '../games/star_stitch/star_stitch_level.dart' as stitch;
import '../progress.dart';
import 'arcade_catalog.dart';
import 'remix.dart';

/// A rule that a later level brings in, with one or two short sentences.
class RuleHint {
  const RuleHint(this.id, this.fromLevel, this.title, this.text)
    : remix = false,
      levelsOnly = false;

  /// A rule that endless runs never use.
  const RuleHint.levelsOnly(this.id, this.fromLevel, this.title, this.text)
    : remix = false,
      levelsOnly = true;

  /// The twist of a game's remix levels, see [isRemixLevel]: in play only
  /// on those levels, from [fromLevel] on. [text] names the game it is
  /// borrowed from.
  const RuleHint.remix(this.id, this.fromLevel, this.title, this.text)
    : remix = true,
      levelsOnly = true;

  /// Saved with the game id: `hint_seen_{game}_{id}`.
  final String id;

  /// First level with the rule.
  final int fromLevel;

  /// A few words, for example 'Locked tiles'.
  final String title;
  final String text;

  /// True for the twist of a remix level.
  final bool remix;

  /// True when endless runs never use the rule.
  final bool levelsOnly;

  /// True when the rule is in play on [level].
  bool inPlayOn(int level) =>
      remix ? isRemixLevel(level, from: fromLevel) : fromLevel <= level;
}

/// The "How to play" text of one hub game: 2 to 4 short sentences, and
/// the rules later levels bring in.
///
/// Games that already show a line for each new rule inside the level
/// (Bank Shot, Ink Ramp, Pin Drop, Totter Tower, Tile Tray, Merge
/// Muster) have no [rules] here.
class GameHint {
  const GameHint(this.text, [this.rules = const []]);

  final String text;
  final List<RuleHint> rules;

  /// Rules in play on [level], oldest first. A remix twist counts only
  /// on its remix levels.
  List<RuleHint> rulesUpTo(int level) => [
    for (final r in rules)
      if (r.inPlayOn(level)) r,
  ];

  /// Every rule an endless run can use, oldest first.
  List<RuleHint> get endlessRules => [
    for (final r in rules)
      if (!r.levelsOnly) r,
  ];

  /// The remix twist of [level], or null when it is a normal level.
  RuleHint? remixOn(int level) {
    for (final r in rules) {
      if (r.remix && r.inPlayOn(level)) return r;
    }
    return null;
  }
}

/// Every hint in one place. Moo Munch is a secret: one line only.
/// Star Stitch, the other secret, has a full hint, as a puzzle needs one.
const Map<ArcadeGame, GameHint> arcadeHints = {
  ArcadeGame.beadBelt: GameHint(
    'Tap a bucket to put it in a free dock. '
    'It scoops up beads of its color until it is full, then leaves. '
    'Clear the belt before it jams.',
    [
      RuleHint(
        'tracks2',
        6,
        'Two tracks',
        'The belt now has two tracks side by side. '
            'Each gets its own beads, and buckets scoop from both.',
      ),
      RuleHint(
        'tracks3',
        18,
        'Three tracks',
        'A third track joins the belt. More beads pass your buckets, '
            'and the belt holds more before it jams.',
      ),
    ],
  ),
  ArcadeGame.cogClash: GameHint(
    'Buy gears and place them so they link to your weapons. '
    'Number gears add power, 2x and 3x gears multiply their neighbours. '
    'A chain that touches both weapons jams. '
    'Beat every wave to win.',
    [
      RuleHint(
        'swarm',
        4,
        'Swarms',
        'A swarm is many small enemies: the burst weapon hits them all. '
            'Sockets no longer show the power a gear adds.',
      ),
      RuleHint('runners', 6, 'Runners', 'Runners reach you fast.'),
      RuleHint(
        'armored',
        8,
        'Armored',
        'Armored enemies shrug off small hits. '
            'Make the front weapon hit hard.',
      ),
    ],
  ),
  ArcadeGame.gateDrop: GameHint(
    'Hold and drag to pour balls into a lane. '
    'The gates in that lane multiply your balls. '
    'Every ball that reaches the pipe fires at the horde. '
    'Stop it before it breaks through.',
    [
      RuleHint(
        'lock',
        gate.lockFromLevel,
        'Locks',
        'Pay balls to open a locked lane. It often holds stronger gates.',
      ),
      RuleHint(
        'trap',
        gate.trapFromLevel,
        'Traps',
        'A /2 trap halves the balls that pass it.',
      ),
      RuleHint.levelsOnly(
        'boss',
        gate.bossEvery,
        'Boss',
        'Every 5th level is a boss with a shield.',
      ),
      RuleHint(
        'tiers',
        gate.tiersFromLevel,
        'Two tiers',
        'Upper lanes funnel into the lower lanes.',
      ),
      RuleHint.levelsOnly(
        'bonus',
        gate.bonusEvery,
        'Bonus',
        'Every 7th level is a bonus level without a horde. '
            'Deal as much damage as you can.',
      ),
      RuleHint(
        'refill',
        gate.refillFromLevel,
        'Refill',
        'A refill lane sends balls back to your cup.',
      ),
      RuleHint(
        'jackpot',
        gate.jackpotFromLevel,
        'Jackpot',
        'Buy into the locked x10 lane for a big payoff.',
      ),
    ],
  ),
  ArcadeGame.shikaku: GameHint(
    'Drag to draw rectangles. '
    'Every rectangle holds one number and covers that many cells. '
    'Tap a rectangle to remove it. Fill the whole grid.',
  ),
  ArcadeGame.kings: GameHint(
    'Place one king in every row, every column and every color. '
    'Kings may never touch, not even diagonally. '
    'Tap a cell to place a king, tap again to take it off. '
    'With Notes on, a tap marks a cell where no king can go.',
    [
      RuleHint.remix(
        'remix',
        kings.kingsRemixFrom,
        'Checked kings',
        'Borrowed from Glyph Glow: every king is checked at once. '
            'A wrong cell is a slip: it gets crossed out and counts as a '
            'mistake.',
      ),
    ],
  ),
  ArcadeGame.douse: GameHint(
    'Your water runs up the track. Drag to steer it through the gates. '
    'Gates add, subtract, multiply or divide your water. '
    'Douse the burning fort at the end.',
    [
      RuleHint(
        'fires',
        douse.enemiesFromLevel,
        'Fires',
        'Fires block the track and burn up water.',
      ),
      RuleHint(
        'bad',
        douse.badPairFromLevel,
        'Bad rows',
        'In some rows every gate hurts. Pick the smaller loss.',
      ),
      RuleHint(
        'triple',
        douse.tripleFromLevel,
        '×3 gates',
        '×3 gates triple your water.',
      ),
      RuleHint(
        'three',
        douse.threeLanesFromLevel,
        'Three gates',
        'Some rows have three gates.',
      ),
      RuleHint(
        'third',
        douse.thirdFromLevel,
        '÷3 gates',
        '÷3 gates cut your water to a third.',
      ),
    ],
  ),
  ArcadeGame.loopTurn: GameHint(
    'Tap a tile to turn it a quarter. '
    'Turn the tiles until every line end meets another one. '
    'Reach the par in taps for three stars.',
    [
      RuleHint('locked', 6, 'Locked tiles', 'Locked tiles never turn.'),
      RuleHint(
        'source',
        11,
        'Power source',
        'Every tile must connect to the power source.',
      ),
      RuleHint('pairs', 16, 'Pairs', 'Tinted tiles turn together.'),
    ],
  ),
  ArcadeGame.icePush: GameHint(
    'Swipe or use the arrows to slide your skater. '
    'It slides until something stops it, and kicks the crate it hits. '
    'Get every crate onto a goal ring.',
    [
      RuleHint(
        'rough',
        ice.iceRoughFrom,
        'Rough ice',
        'Rough patches stop whatever slides onto them.',
      ),
      RuleHint(
        'holes',
        ice.iceHolesFrom,
        'Holes',
        'A crate that slides into a hole fills it and makes new ice.',
      ),
      RuleHint(
        'colors',
        ice.iceColorsFrom,
        'Colored crates',
        'Colored crates only count on rings of their color.',
      ),
      RuleHint.remix(
        'remix',
        ice.iceRemixFrom,
        'Key ring',
        'Borrowed from Bolt Out: the crate with a padlock stays put '
            'until a crate sits on the gold key ring.',
      ),
    ],
  ),
  ArcadeGame.railLay: GameHint(
    'Link each pair of same-colored stations with track. '
    'Tap the tile in hand to turn it, then tap an empty cell to lay it. '
    'Lines of different colors may never touch.',
    [
      RuleHint(
        'skip',
        4,
        'Skip',
        'Some tiles do not fit. Use your one free skip to throw one away.',
      ),
      RuleHint('tee', 5, 'Tees', 'A tee joins three sides.'),
      RuleHint('cross', 8, 'Crossings', 'A crossing joins all four sides.'),
      RuleHint(
        'bridge',
        11,
        'Bridges',
        'A bridge lets one line pass over another without joining.',
      ),
    ],
  ),
  ArcadeGame.isleLink: GameHint(
    'Link the islands with straight bridges. '
    'Every island needs exactly its number of bridges. '
    'Drag from one island to the next, or tap the water between them, '
    'to add a bridge. '
    'In the end all islands must join up.',
  ),
  ArcadeGame.arrowOut: GameHint(
    'Tap a block to slide it the way its arrow points. '
    'With a clear way it leaves the board. '
    'If another block is in the way, it bumps and costs a heart.',
    [
      RuleHint(
        'long',
        4,
        'Long blocks',
        'Long blocks cover more cells and slide as one.',
      ),
      RuleHint(
        'frozen',
        7,
        'Frozen blocks',
        'Frozen blocks thaw once enough neighbours have left.',
      ),
      RuleHint(
        'keys',
        10,
        'Keys and locks',
        'A lock only slides once its key has left the board.',
      ),
      RuleHint(
        'stones',
        13,
        'Cracked stones',
        'A cracked stone stops a block halfway and breaks.',
      ),
    ],
  ),
  ArcadeGame.bankShot: GameHint(
    'Pull back anywhere to aim and set the power, then let go. '
    'The ball bounces off the walls and pops every orb it touches. '
    'Clear every orb within your shots.',
  ),
  ArcadeGame.diceForge: GameHint(
    'Roll your dice and drag them into the parts of your machine. '
    'Each part wants certain dice. '
    'The foe shows what it will do, so choose between hitting and blocking. '
    'Dice left in the tray are lost.',
    [
      RuleHint('plate', 2, 'Plate', 'The Plate blocks the value of its die.'),
      RuleHint(
        'twin',
        3,
        'Twin Press',
        'The Twin Press wants a pair and deals double the sum.',
      ),
      RuleHint(
        'reroll',
        4,
        'Rerolls',
        'Tap a die, then Reroll, to roll that die again.',
      ),
      RuleHint(
        'guard',
        forge.guardFrom,
        'Guard',
        'Some foes guard and block part of your hit.',
      ),
      RuleHint(
        'bellows',
        6,
        'Bellows',
        'Bellows take an odd die and double the next part.',
      ),
      RuleHint(
        'charge',
        forge.chargeFrom,
        'Charge',
        'Some foes charge up a big blow. Block it.',
      ),
      RuleHint(
        'fights',
        10,
        'More fights',
        'Win fight after fight, and pick a new part after each win.',
      ),
      RuleHint('heal', forge.healFrom, 'Heal', 'Some foes heal.'),
    ],
  ),
  ArcadeGame.gridGuard: GameHint(
    'Every foe shows in red where it will hit. '
    'Each turn, tap a movement card, then a lit square. '
    'Walk into a foe to strike it and push it back. '
    'Clear the room within the turn limit.',
    [
      RuleHint('shell', 3, 'Shells', 'Shells shrug off strikes. Push them.'),
      RuleHint('spitter', 4, 'Spitters', 'Spitters shoot down a line.'),
      RuleHint('ram', 6, 'Rams', 'Rams charge in a straight line.'),
      RuleHint('two', 10, 'Two guards', 'You now lead two guards.'),
      RuleHint('three', 22, 'Three guards', 'You now lead three guards.'),
    ],
  ),
  ArcadeGame.powerClimb: GameHint(
    'Tap a room next to one you cleared to hop there. '
    'Beat a foe with less power and its power becomes yours. '
    'Meet one as strong as you and the climb is over. '
    'Beat the boss on top of the last tower.',
    [
      RuleHint(
        'potions',
        climb.potionsFromLevel,
        'Potions',
        'Potions add to your power.',
      ),
      RuleHint(
        'scrolls',
        climb.scrollsFromLevel,
        'Scrolls',
        'Scrolls multiply your power. Take them late.',
      ),
      RuleHint(
        'traps',
        climb.trapsFromLevel,
        'Traps',
        'Traps take power away. You need more power than the trap.',
      ),
      RuleHint(
        'doors',
        climb.doorsFromLevel,
        'Keys',
        'Keys open locked doors.',
      ),
      RuleHint(
        'curses',
        climb.cursesFromLevel,
        'Curses',
        'Curses halve your power. Take them early.',
      ),
    ],
  ),
  ArcadeGame.pinDrop: GameHint(
    'Tap a pin to pull it, and everything on it falls. '
    'Get the gold into the cart at the bottom. '
    'Lava burns the cart and melts gold, and water cools lava to stone.',
  ),
  ArcadeGame.beamBend: GameHint(
    'Pick a mirror from the tray and tap a cell to put it down. '
    'Tap it again to flip it, or drag it off the grid. '
    'Bend the light onto every target.',
    [
      RuleHint('walls', 3, 'Walls', 'Walls stop the light.'),
      RuleHint('fixed', 4, 'Fixed pieces', 'Fixed pieces can not be moved.'),
      RuleHint('dark', 5, 'Dark targets', 'Keep the dark targets dark.'),
      RuleHint(
        'splitters',
        6,
        'Splitters',
        'Splitters send the light both ways.',
      ),
      RuleHint(
        'colors',
        8,
        'Two colors',
        'Each target wants light of its own color.',
      ),
      RuleHint('filters', 11, 'Filters', 'Filters tint the light.'),
    ],
  ),
  ArcadeGame.inkRamp: GameHint(
    'Draw lines with your finger, then tap Go. '
    'Balls drop from the spout and roll down your ink. '
    'Get enough of them into the cup. Less ink gives more stars.',
  ),
  ArcadeGame.totterTower: GameHint(
    'Drag to move the block, tap to turn it, swipe down or press Drop '
    'to drop it. '
    'Stack up to the goal line and keep the tower standing for three '
    'seconds. Blocks that fall off cost a life.',
  ),
  ArcadeGame.tileTray: GameHint(
    'Tap a free tile to move it into the tray. '
    'Three alike clear. '
    'Clear the pile to win, but a full tray loses.',
  ),
  ArcadeGame.digFlow: GameHint(
    'Drag to dig tunnels through the sand. '
    'Then tap the tank to let the water run down to the sprout. '
    'Short tunnels deliver more water.',
    [
      RuleHint('rock', 3, 'Rock', 'Rock can not be dug.'),
      RuleHint(
        'loose',
        5,
        'Loose sand',
        'Loose sand slumps into your tunnels.',
      ),
      RuleHint(
        'lava',
        8,
        'Lava',
        'Lava turns water to stone. Lava in a cup loses the level.',
      ),
      RuleHint('sponges', 11, 'Sponges', 'Sponges drink the water.'),
      RuleHint('cups', 14, 'Two cups', 'Both cups need their share.'),
    ],
  ),
  ArcadeGame.mergeMuster: GameHint(
    'Buy units and drag two equal ones together to merge them. '
    'Put fighters in front and archers behind. '
    'Tap Fight and both armies act on their own.',
  ),
  ArcadeGame.boltOut: GameHint(
    'Tap a bolt to unscrew it once no plate covers it. '
    'It flies into the open box of its color, or else the spare tray. '
    'Clear every plate before the tray fills up.',
    [
      RuleHint(
        'pivot',
        6,
        'Swinging plates',
        'Some plates swing down on their last bolt.',
      ),
      RuleHint(
        'locked',
        10,
        'Locked bolts',
        'Locked bolts open once the key bolt is out.',
      ),
      RuleHint(
        'glass',
        14,
        'Glass',
        'Glass plates show what lies below but still hold it.',
      ),
    ],
  ),
  ArcadeGame.glyphGlow: GameHint(
    'The numbers by each row and column are its runs of lit cells, in order, '
    'with a gap between two runs. '
    'Pick Light or Cross below, then tap or drag along a line. '
    'A wrong guess is a slip and shows the true cell.',
    [
      RuleHint(
        'inks2',
        glyph.glyphTwoInksFrom,
        'Two inks',
        'Each number now has an ink. Pick the right ink to light a cell. '
            'Runs of different inks may touch without a gap.',
      ),
      RuleHint(
        'inks3',
        glyph.glyphThreeInksFrom,
        'Three inks',
        'A third ink joins. Its shape is on its tool and its numbers.',
      ),
    ],
  ),
  ArcadeGame.spokeSpin: GameHint(
    'Tap to fire a spoke straight up into the spinning core. '
    'A spoke that lands too close to another one bounces off and costs a '
    'life. Place every spoke to clear the core.',
    [
      RuleHint(
        'pinned',
        spoke.pinnedFromLevel,
        'Pinned spokes',
        'Some spokes are in the core from the start. Shoot between them.',
      ),
      RuleHint(
        'sparks',
        spoke.sparksFromLevel,
        'Sparks',
        'Land a spoke on a spark to take it. '
            'A spark left on the rim costs a star.',
      ),
      RuleHint(
        'sway',
        spoke.swayFromLevel,
        'Sway',
        'This core turns back for a moment in every cycle.',
      ),
      RuleHint(
        'surge',
        spoke.surgeFromLevel,
        'Surge',
        'This core slows to a stop, then speeds up again.',
      ),
      RuleHint(
        'armor',
        spoke.armorFromLevel,
        'Armor',
        'Spokes bounce off the red armor on the rim.',
      ),
      RuleHint(
        'moon',
        spoke.moonFromLevel,
        'Moons',
        'A moon circles the core and blocks every shot it meets.',
      ),
      RuleHint(
        'twin',
        spoke.twinMoonsFromLevel,
        'Two moons',
        'Two moons can circle at once, going opposite ways.',
      ),
    ],
  ),
  ArcadeGame.glowTown: GameHint(
    'Tap a building in the tray, then a free lot. '
    'It scores right away from what is already built next to it, '
    'and those points never change. '
    'Build the whole tray and reach the goal: order matters.',
    [
      RuleHint(
        'rocks',
        town.rocksFrom,
        'Rocks',
        'Nothing can be built on rocks.',
      ),
      RuleHint(
        'lamp',
        town.lampFrom,
        'Lamps',
        'A Lamp scores 1 for each building in the 8 lots around it.',
      ),
      RuleHint(
        'park',
        town.parkFrom,
        'Parks',
        'A Park scores 2 for each free lot next to it. Build it early.',
      ),
      RuleHint(
        'water',
        town.waterFrom,
        'Ponds',
        'You cannot build on ponds, but a Garden scores 1 for each one.',
      ),
      RuleHint(
        'market',
        town.marketFrom,
        'Markets',
        'A Market scores 2 for each different kind of building next to it.',
      ),
      RuleHint(
        'mill',
        town.millFrom,
        'Mills',
        'A Mill scores 2 for each pond next to it and loses 2 for each Home.',
      ),
      RuleHint(
        'tower',
        town.towerFrom,
        'Towers',
        'A Tower scores 1 for each building in its row and its column.',
      ),
      RuleHint(
        'glow',
        town.glowFrom,
        'Glowing lots',
        'A building on a glowing lot scores double.',
      ),
    ],
  ),
  ArcadeGame.mooMunch: GameHint(
    'Steer the cow to the carrots and do not bump into its tail.',
  ),
  ArcadeGame.starStitch: GameHint(
    'Tap a star next to the glowing end of your line to stitch it in. '
    'Link every star in one line. '
    'Tap a linked star to step back to it; fewer step backs give more stars.',
    [
      RuleHint(
        'end',
        stitch.stitchEndFromLevel,
        'End star',
        'The line must finish on the star in the double ring.',
      ),
      RuleHint(
        'order',
        stitch.stitchOrderFromLevel,
        'Numbered stars',
        'Link the numbered stars in order: 1 first, then 2.',
      ),
      RuleHint(
        'order3',
        stitch.stitchThreeNumbersFromLevel,
        'Three numbers',
        'Now three stars are numbered. Link them 1, 2, 3.',
      ),
    ],
  ),
};

extension ArcadeGameHint on ArcadeGame {
  GameHint get hint => arcadeHints[this]!;
}

/// What the level screen shows on its own when a level starts.
class HintPlan {
  const HintPlan._(this.rule);

  /// The rule to show, or null for the game's general hint.
  final RuleHint? rule;
}

/// Decides and saves which "How to play" card shows on its own.
class ArcadeHintBook {
  const ArcadeHintBook(this.progress, this.game);

  final Progress progress;
  final ArcadeGame game;

  String get _gameKey => game.id;
  String _ruleKey(RuleHint rule) => '${game.id}_${rule.id}';

  /// The card to show when [level] starts, or null for none. The first
  /// time a game opens it shows the general hint; after that the newest
  /// rule of [level] the player has not seen yet. Endless runs only get
  /// the general hint.
  HintPlan? due(int level, {bool endless = false}) {
    if (!progress.hintSeen(_gameKey)) return const HintPlan._(null);
    if (endless) return null;
    final rules = game.hint.rulesUpTo(level);
    for (final rule in rules.reversed) {
      if (!progress.hintSeen(_ruleKey(rule))) return HintPlan._(rule);
    }
    return null;
  }

  String _waveKey(RuleHint rule) => '${game.id}_endless_${rule.id}';

  Iterable<RuleHint> _rulesInWave(int wave) => game.hint.endlessRules.where(
    (rule) => rule.fromLevel <= game.endlessLevel(wave),
  );

  /// The newest rule in play in [wave] of an endless run that no run
  /// explained yet, or null.
  RuleHint? newInWave(int wave) =>
      _rulesInWave(wave)
          .where((rule) => !progress.hintSeen(_waveKey(rule)))
          .lastOrNull;

  /// Marks the rules up to [wave] as explained in an endless run.
  Future<void> markWaveSeen(int wave) async {
    for (final rule in _rulesInWave(wave)) {
      await progress.markHintSeen(_waveKey(rule));
    }
  }

  /// Marks the general hint and every rule up to [level] as seen, so a
  /// player who is already far does not get a stack of old rules.
  ///
  /// With [onlyRule] just the general hint and the rule of that card
  /// count as seen: a shared level can lie far ahead, and the rules
  /// before it are still new when the player gets there.
  Future<void> markSeen(
    int level, {
    bool endless = false,
    HintPlan? onlyRule,
  }) async {
    await progress.markHintSeen(_gameKey);
    if (endless) return;
    if (onlyRule != null) {
      final rule = onlyRule.rule;
      if (rule != null) await progress.markHintSeen(_ruleKey(rule));
      return;
    }
    for (final rule in game.hint.rulesUpTo(level)) {
      await progress.markHintSeen(_ruleKey(rule));
    }
  }
}
