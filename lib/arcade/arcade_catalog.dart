import 'package:material_ui/material_ui.dart';

import '../games/arrow_out/arrow_out_game.dart';
import '../games/bank_shot/bank_shot_game.dart';
import '../games/bank_shot/bank_shot_levels.dart';
import '../games/beam_bend/beam_bend_game.dart';
import '../games/bead_belt/bead_belt_game.dart';
import '../games/bolt_out/bolt_out_game.dart';
import '../games/cog_clash/cog_clash_game.dart';
import '../games/dice_forge/dice_forge_game.dart';
import '../games/dig_flow/dig_flow_game.dart';
import '../games/douse/douse_game.dart';
import '../games/gate_drop/gate_drop_game.dart';
import '../games/gate_drop/gate_drop_levels.dart';
import '../games/glow_town/glow_town_game.dart';
import '../games/glow_town/town_levels.dart';
import '../games/glyph_glow/glyph_glow_game.dart';
import '../games/ice_push/ice_push_game.dart';
import '../games/ice_push/ice_push_generator.dart';
import '../games/isle_link/isle_link_game.dart';
import '../games/isle_link/isle_link_generator.dart';
import '../games/grid_guard/grid_guard_game.dart';
import '../games/grid_guard/grid_guard_levels.dart';
import '../games/ink_ramp/ink_ramp_game.dart';
import '../games/ink_ramp/ink_ramp_levels.dart';
import '../games/kings/kings_game.dart';
import '../games/loop_turn/loop_turn_game.dart';
import '../games/merge_muster/merge_muster_game.dart';
import '../games/moo_munch/moo_munch_game.dart';
import '../games/rail_lay/rail_lay_game.dart';
import '../games/pin_drop/pin_drop_game.dart';
import '../games/power_climb/power_climb_game.dart';
import '../games/shikaku/shikaku_game.dart';
import '../games/spoke_spin/spoke_spin_game.dart';
import '../games/star_stitch/star_stitch_game.dart';
import '../games/totter_tower/totter_tower_game.dart';
import '../games/tile_tray/tile_tray_game.dart';
import 'arcade_level_game.dart';

/// The level games in the hub, next to Color Flow.
///
/// The secret games [mooMunch] and [starStitch] only show once they are
/// unlocked, see [Progress.mooMunchUnlocked] and
/// [Progress.starStitchUnlocked].
enum ArcadeGame {
  beadBelt(
    'Bead Belt',
    'Send buckets to scoop matching beads off the belt before it overflows.',
    Icons.shopping_basket_outlined,
    BeadBeltGame.new,
  ),
  cogClash(
    'Cog Clash',
    'Link gears to your weapons while the waves walk in.',
    Icons.settings_suggest_outlined,
    CogClashGame.new,
    CogClashGame.endless,
  ),
  gateDrop(
    'Gate Drop',
    'Pour balls through multiplier gates to stop the horde.',
    Icons.filter_alt_outlined,
    GateDropGame.new,
    GateDropGame.endless,
  ),
  shikaku(
    'Shikaku',
    'Split the grid into rectangles. Each holds one number and covers that many cells.',
    Icons.dashboard_outlined,
    ShikakuGame.new,
  ),
  kings(
    'Kings',
    'Crown one king in every row, column and color. Kings may never touch.',
    Icons.workspace_premium_outlined,
    KingsGame.new,
  ),
  douse(
    'Douse',
    'Steer your water through the better gates and douse the fires.',
    Icons.water_drop_outlined,
    DouseGame.new,
    DouseGame.endless,
  ),
  loopTurn(
    'Loop Turn',
    'Turn the tiles until every line meets another and no loose end is left.',
    Icons.all_inclusive_rounded,
    LoopTurnGame.new,
  ),
  icePush(
    'Ice Push',
    'Slide across the ice and kick every crate onto a goal ring.',
    Icons.ac_unit_rounded,
    IcePushGame.new,
  ),
  railLay(
    'Rail Lay',
    'Lay the tiles you draw to link each pair of same-colored stations.',
    Icons.train_outlined,
    RailLayGame.new,
  ),
  isleLink(
    'Isle Link',
    'Build bridges so every island gets its number and all islands join up.',
    Icons.hub_outlined,
    IsleLinkGame.new,
  ),
  arrowOut(
    'Arrow Out',
    'Tap arrow blocks to slide them off the board. Bumping costs a heart.',
    Icons.open_with_rounded,
    ArrowOutGame.new,
  ),
  bankShot(
    'Bank Shot',
    'Ricochet the ball off the walls to pop every orb within your shots.',
    Icons.sports_baseball_outlined,
    BankShotGame.new,
  ),
  diceForge(
    'Dice Forge',
    'Feed your dice into the parts of your machine and fire it at the foe.',
    Icons.casino_outlined,
    DiceForgeGame.new,
  ),
  gridGuard(
    'Grid Guard',
    'Play movement cards, dodge the red squares and clear the room.',
    Icons.shield_outlined,
    GridGuardGame.new,
  ),
  powerClimb(
    'Power Climb',
    'Beat weaker foes to grow, and climb the towers in the right order.',
    Icons.stairs_outlined,
    PowerClimbGame.new,
  ),
  pinDrop(
    'Pin Drop',
    'Pull the pins in the right order and drop the gold into the cart.',
    Icons.vertical_align_bottom_rounded,
    PinDropGame.new,
  ),
  beamBend(
    'Beam Bend',
    'Place mirrors, splitters and filters to bend the light onto every target.',
    Icons.flare_rounded,
    BeamBendGame.new,
  ),
  inkRamp(
    'Ink Ramp',
    'Draw ramps with a little ink and roll the balls into the cup.',
    Icons.gesture_rounded,
    InkRampGame.new,
  ),
  totterTower(
    'Totter Tower',
    'Stack wobbly blocks up to the goal line and keep the tower standing.',
    Icons.view_in_ar_outlined,
    TotterTowerGame.new,
    TotterTowerGame.endless,
  ),
  tileTray(
    'Tile Tray',
    'Pick free tiles off the pile into the tray. Three alike clear.',
    Icons.layers_outlined,
    TileTrayGame.new,
  ),
  digFlow(
    'Dig Flow',
    'Dig tunnels through the sand and lead the water down to the thirsty sprouts.',
    Icons.water_outlined,
    DigFlowGame.new,
  ),
  mergeMuster(
    'Merge Muster',
    'Buy and merge your army, place it against the foe, then watch it fight.',
    Icons.groups_outlined,
    MergeMusterGame.new,
  ),
  boltOut(
    'Bolt Out',
    'Unscrew the bolts into matching toolboxes and clear the plates.',
    Icons.hardware_outlined,
    BoltOutGame.new,
  ),
  glyphGlow(
    'Glyph Glow',
    'Light the cells the row and column numbers call for to reveal a glyph.',
    Icons.auto_awesome_mosaic_outlined,
    GlyphGlowGame.new,
  ),
  spokeSpin(
    'Spoke Spin',
    'Time your taps to fire spokes into the spinning core without a clash.',
    Icons.track_changes_rounded,
    SpokeSpinGame.new,
    SpokeSpinGame.endless,
  ),
  glowTown(
    'Glow Town',
    'Build a night town lot by lot. Each building scores from its neighbours.',
    Icons.location_city_outlined,
    GlowTownGame.new,
  ),

  /// Secret game, see [HubGame.mooMunch]. Its levels play here; its
  /// endless run has its own screen.
  mooMunch(
    'Moo Munch',
    'Steer a hungry cow to the carrots. Do not bump into your own tail.',
    Icons.grass_rounded,
    MooMunchGame.levels,
    MooMunchGame.endless,
  ),

  /// Secret game, see [HubGame.starStitch].
  starStitch(
    'Star Stitch',
    'Stitch every star of the night sky into one line.',
    Icons.auto_awesome_outlined,
    StarStitchGame.new,
  );

  const ArcadeGame(
    this.title,
    this.description,
    this.icon,
    this.create, [
    this.createEndless,
  ]);

  final String title;
  final String description;
  final IconData icon;

  /// Builds the game for one level.
  final ArcadeLevelGame Function(ArcadeSetup setup) create;

  /// Builds an endless run, or null when the game has none. An endless
  /// run ends with [ArcadeResult.ended].
  final ArcadeLevelGame Function(ArcadeSetup setup)? createEndless;

  bool get hasEndless => createEndless != null;

  /// Whether its endless run takes a seed ([ArcadeSetup.runSeed]), so a
  /// run can be shared as a code and played again exactly.
  bool get hasSeededRuns => switch (this) {
    cogClash || douse || gateDrop || spokeSpin || totterTower => true,
    _ => false,
  };

  /// The level whose rules wave (or core) [wave] of an endless run uses,
  /// 1-based.
  int endlessLevel(int wave) => switch (this) {
    cogClash => 2 * wave - 2,
    douse => wave + 2,
    spokeSpin => 2 * wave + 2,
    _ => wave,
  };

  /// Harder levels a player may start at, where the board grows, in the
  /// puzzles that can not be lost. Empty in other games.
  List<int> get startLevels => switch (this) {
    kings || isleLink => const [9, 16, 25],
    beamBend => const [9, 17],
    loopTurn => const [9, 17, 26],
    shikaku => const [9, 17, 21],
    glyphGlow => const [8, 15, 26],
    _ => const [],
  };

  /// Points toward stars for an endless run with [score]. Totter Tower
  /// scores in tenths of a block, the others in whole waves or cores.
  int endlessPoints(int score) => this == totterTower ? score ~/ 10 : score;

  /// Builds [level] in the background in a game whose levels take long to
  /// make, or returns null when there is nothing to wait for.
  Future<void>? prepare(int level) => switch (this) {
    gridGuard => guardLevels.prepare(level),
    bankShot => bankLevels.prepare(level),
    glowTown => townLevels.prepare(level),
    gateDrop => gateDropLevels.prepare(level),
    inkRamp => inkLevels.prepare(level),
    isleLink => isleLinkPuzzles.prepare(level),
    icePush => icePushPuzzles.prepare(level),
    _ => null,
  };

  /// True when the game already waits a moment between the losing move and
  /// the end, so the player sees it.
  bool get showsLosingMove => switch (this) {
    powerClimb || pinDrop || loopTurn || boltOut || inkRamp => true,
    _ => false,
  };

  /// Whether a lost level can go on from before the last move. In Rail Lay
  /// one move back does not help.
  bool get takesMovesBack => switch (this) {
    arrowOut ||
    boltOut ||
    tileTray ||
    powerClimb ||
    gridGuard ||
    diceForge ||
    glowTown => true,
    _ => false,
  };

  /// Whether taking a move back costs no stars: undo is free in the game.
  bool get hasFreeUndo => this == glowTown;

  /// True for the real-time games ([ArcadeLevelGame.isRealTime]), which
  /// can also be played in Zen: no lives, no fail and no stars (see
  /// [ArcadeSetup.zen]).
  bool get hasZen => switch (this) {
    beadBelt ||
    cogClash ||
    gateDrop ||
    douse ||
    bankShot ||
    pinDrop ||
    inkRamp ||
    totterTower ||
    digFlow ||
    mergeMuster ||
    spokeSpin ||
    mooMunch => true,
    _ => false,
  };

  /// True when the game opens on a mode list (Levels, Endless, Zen)
  /// instead of straight into its levels.
  bool get hasModes => hasEndless || hasZen;

  /// Key for saved progress: `level_{id}` and `stars_{id}_{level}`.
  String get id => name;
}
