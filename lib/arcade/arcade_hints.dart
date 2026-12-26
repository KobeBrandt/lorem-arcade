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
import '../l10n/l10n.dart';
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
  final L10nText title;
  final L10nText text;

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

  final L10nText text;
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
final Map<ArcadeGame, GameHint> arcadeHints = {
  ArcadeGame.beadBelt: GameHint((l) => l.hintBeadBelt, [
    RuleHint(
      'tracks2',
      6,
      (l) => l.ruleBeadBeltTracks2Title,
      (l) => l.ruleBeadBeltTracks2,
    ),
    RuleHint(
      'tracks3',
      18,
      (l) => l.ruleBeadBeltTracks3Title,
      (l) => l.ruleBeadBeltTracks3,
    ),
  ]),
  ArcadeGame.cogClash: GameHint((l) => l.hintCogClash, [
    RuleHint(
      'swarm',
      4,
      (l) => l.ruleCogClashSwarmTitle,
      (l) => l.ruleCogClashSwarm,
    ),
    RuleHint(
      'runners',
      6,
      (l) => l.ruleCogClashRunnersTitle,
      (l) => l.ruleCogClashRunners,
    ),
    RuleHint(
      'armored',
      8,
      (l) => l.ruleCogClashArmoredTitle,
      (l) => l.ruleCogClashArmored,
    ),
  ]),
  ArcadeGame.gateDrop: GameHint((l) => l.hintGateDrop, [
    RuleHint(
      'lock',
      gate.lockFromLevel,
      (l) => l.ruleGateDropLockTitle,
      (l) => l.ruleGateDropLock,
    ),
    RuleHint(
      'trap',
      gate.trapFromLevel,
      (l) => l.ruleGateDropTrapTitle,
      (l) => l.ruleGateDropTrap,
    ),
    RuleHint.levelsOnly(
      'boss',
      gate.bossEvery,
      (l) => l.ruleGateDropBossTitle,
      (l) => l.ruleGateDropBoss,
    ),
    RuleHint(
      'tiers',
      gate.tiersFromLevel,
      (l) => l.ruleGateDropTiersTitle,
      (l) => l.ruleGateDropTiers,
    ),
    RuleHint.levelsOnly(
      'bonus',
      gate.bonusEvery,
      (l) => l.ruleGateDropBonusTitle,
      (l) => l.ruleGateDropBonus,
    ),
    RuleHint(
      'refill',
      gate.refillFromLevel,
      (l) => l.ruleGateDropRefillTitle,
      (l) => l.ruleGateDropRefill,
    ),
    RuleHint(
      'jackpot',
      gate.jackpotFromLevel,
      (l) => l.ruleGateDropJackpotTitle,
      (l) => l.ruleGateDropJackpot,
    ),
  ]),
  ArcadeGame.shikaku: GameHint((l) => l.hintShikaku),
  ArcadeGame.kings: GameHint((l) => l.hintKings, [
    RuleHint.remix(
      'remix',
      kings.kingsRemixFrom,
      (l) => l.ruleKingsRemixTitle,
      (l) => l.ruleKingsRemix,
    ),
  ]),
  ArcadeGame.douse: GameHint((l) => l.hintDouse, [
    RuleHint(
      'fires',
      douse.enemiesFromLevel,
      (l) => l.ruleDouseFiresTitle,
      (l) => l.ruleDouseFires,
    ),
    RuleHint(
      'bad',
      douse.badPairFromLevel,
      (l) => l.ruleDouseBadTitle,
      (l) => l.ruleDouseBad,
    ),
    RuleHint(
      'triple',
      douse.tripleFromLevel,
      (l) => l.ruleDouseTripleTitle,
      (l) => l.ruleDouseTriple,
    ),
    RuleHint(
      'three',
      douse.threeLanesFromLevel,
      (l) => l.ruleDouseThreeTitle,
      (l) => l.ruleDouseThree,
    ),
    RuleHint(
      'third',
      douse.thirdFromLevel,
      (l) => l.ruleDouseThirdTitle,
      (l) => l.ruleDouseThird,
    ),
  ]),
  ArcadeGame.loopTurn: GameHint((l) => l.hintLoopTurn, [
    RuleHint(
      'locked',
      6,
      (l) => l.ruleLoopTurnLockedTitle,
      (l) => l.ruleLoopTurnLocked,
    ),
    RuleHint(
      'source',
      11,
      (l) => l.ruleLoopTurnSourceTitle,
      (l) => l.ruleLoopTurnSource,
    ),
    RuleHint(
      'pairs',
      16,
      (l) => l.ruleLoopTurnPairsTitle,
      (l) => l.ruleLoopTurnPairs,
    ),
  ]),
  ArcadeGame.icePush: GameHint((l) => l.hintIcePush, [
    RuleHint(
      'rough',
      ice.iceRoughFrom,
      (l) => l.ruleIcePushRoughTitle,
      (l) => l.ruleIcePushRough,
    ),
    RuleHint(
      'holes',
      ice.iceHolesFrom,
      (l) => l.ruleIcePushHolesTitle,
      (l) => l.ruleIcePushHoles,
    ),
    RuleHint(
      'colors',
      ice.iceColorsFrom,
      (l) => l.ruleIcePushColorsTitle,
      (l) => l.ruleIcePushColors,
    ),
    RuleHint.remix(
      'remix',
      ice.iceRemixFrom,
      (l) => l.ruleIcePushRemixTitle,
      (l) => l.ruleIcePushRemix,
    ),
  ]),
  ArcadeGame.railLay: GameHint((l) => l.hintRailLay, [
    RuleHint(
      'skip',
      4,
      (l) => l.ruleRailLaySkipTitle,
      (l) => l.ruleRailLaySkip,
    ),
    RuleHint('tee', 5, (l) => l.ruleRailLayTeeTitle, (l) => l.ruleRailLayTee),
    RuleHint(
      'cross',
      8,
      (l) => l.ruleRailLayCrossTitle,
      (l) => l.ruleRailLayCross,
    ),
    RuleHint(
      'bridge',
      11,
      (l) => l.ruleRailLayBridgeTitle,
      (l) => l.ruleRailLayBridge,
    ),
  ]),
  ArcadeGame.isleLink: GameHint((l) => l.hintIsleLink),
  ArcadeGame.arrowOut: GameHint((l) => l.hintArrowOut, [
    RuleHint(
      'long',
      4,
      (l) => l.ruleArrowOutLongTitle,
      (l) => l.ruleArrowOutLong,
    ),
    RuleHint(
      'frozen',
      7,
      (l) => l.ruleArrowOutFrozenTitle,
      (l) => l.ruleArrowOutFrozen,
    ),
    RuleHint(
      'keys',
      10,
      (l) => l.ruleArrowOutKeysTitle,
      (l) => l.ruleArrowOutKeys,
    ),
    RuleHint(
      'stones',
      13,
      (l) => l.ruleArrowOutStonesTitle,
      (l) => l.ruleArrowOutStones,
    ),
  ]),
  ArcadeGame.bankShot: GameHint((l) => l.hintBankShot),
  ArcadeGame.diceForge: GameHint((l) => l.hintDiceForge, [
    RuleHint(
      'plate',
      2,
      (l) => l.ruleDiceForgePlateTitle,
      (l) => l.ruleDiceForgePlate,
    ),
    RuleHint(
      'twin',
      3,
      (l) => l.ruleDiceForgeTwinTitle,
      (l) => l.ruleDiceForgeTwin,
    ),
    RuleHint(
      'reroll',
      4,
      (l) => l.ruleDiceForgeRerollTitle,
      (l) => l.ruleDiceForgeReroll,
    ),
    RuleHint(
      'guard',
      forge.guardFrom,
      (l) => l.ruleDiceForgeGuardTitle,
      (l) => l.ruleDiceForgeGuard,
    ),
    RuleHint(
      'bellows',
      6,
      (l) => l.ruleDiceForgeBellowsTitle,
      (l) => l.ruleDiceForgeBellows,
    ),
    RuleHint(
      'charge',
      forge.chargeFrom,
      (l) => l.ruleDiceForgeChargeTitle,
      (l) => l.ruleDiceForgeCharge,
    ),
    RuleHint(
      'fights',
      10,
      (l) => l.ruleDiceForgeFightsTitle,
      (l) => l.ruleDiceForgeFights,
    ),
    RuleHint(
      'heal',
      forge.healFrom,
      (l) => l.ruleDiceForgeHealTitle,
      (l) => l.ruleDiceForgeHeal,
    ),
  ]),
  ArcadeGame.gridGuard: GameHint((l) => l.hintGridGuard, [
    RuleHint(
      'shell',
      3,
      (l) => l.ruleGridGuardShellTitle,
      (l) => l.ruleGridGuardShell,
    ),
    RuleHint(
      'spitter',
      4,
      (l) => l.ruleGridGuardSpitterTitle,
      (l) => l.ruleGridGuardSpitter,
    ),
    RuleHint(
      'ram',
      6,
      (l) => l.ruleGridGuardRamTitle,
      (l) => l.ruleGridGuardRam,
    ),
    RuleHint(
      'two',
      10,
      (l) => l.ruleGridGuardTwoTitle,
      (l) => l.ruleGridGuardTwo,
    ),
    RuleHint(
      'three',
      22,
      (l) => l.ruleGridGuardThreeTitle,
      (l) => l.ruleGridGuardThree,
    ),
  ]),
  ArcadeGame.powerClimb: GameHint((l) => l.hintPowerClimb, [
    RuleHint(
      'potions',
      climb.potionsFromLevel,
      (l) => l.rulePowerClimbPotionsTitle,
      (l) => l.rulePowerClimbPotions,
    ),
    RuleHint(
      'scrolls',
      climb.scrollsFromLevel,
      (l) => l.rulePowerClimbScrollsTitle,
      (l) => l.rulePowerClimbScrolls,
    ),
    RuleHint(
      'traps',
      climb.trapsFromLevel,
      (l) => l.rulePowerClimbTrapsTitle,
      (l) => l.rulePowerClimbTraps,
    ),
    RuleHint(
      'doors',
      climb.doorsFromLevel,
      (l) => l.rulePowerClimbDoorsTitle,
      (l) => l.rulePowerClimbDoors,
    ),
    RuleHint(
      'curses',
      climb.cursesFromLevel,
      (l) => l.rulePowerClimbCursesTitle,
      (l) => l.rulePowerClimbCurses,
    ),
  ]),
  ArcadeGame.pinDrop: GameHint((l) => l.hintPinDrop),
  ArcadeGame.beamBend: GameHint((l) => l.hintBeamBend, [
    RuleHint(
      'walls',
      3,
      (l) => l.ruleBeamBendWallsTitle,
      (l) => l.ruleBeamBendWalls,
    ),
    RuleHint(
      'fixed',
      4,
      (l) => l.ruleBeamBendFixedTitle,
      (l) => l.ruleBeamBendFixed,
    ),
    RuleHint(
      'dark',
      5,
      (l) => l.ruleBeamBendDarkTitle,
      (l) => l.ruleBeamBendDark,
    ),
    RuleHint(
      'splitters',
      6,
      (l) => l.ruleBeamBendSplittersTitle,
      (l) => l.ruleBeamBendSplitters,
    ),
    RuleHint(
      'colors',
      8,
      (l) => l.ruleBeamBendColorsTitle,
      (l) => l.ruleBeamBendColors,
    ),
    RuleHint(
      'filters',
      11,
      (l) => l.ruleBeamBendFiltersTitle,
      (l) => l.ruleBeamBendFilters,
    ),
  ]),
  ArcadeGame.inkRamp: GameHint((l) => l.hintInkRamp),
  ArcadeGame.totterTower: GameHint((l) => l.hintTotterTower),
  ArcadeGame.tileTray: GameHint((l) => l.hintTileTray),
  ArcadeGame.digFlow: GameHint((l) => l.hintDigFlow, [
    RuleHint(
      'rock',
      3,
      (l) => l.ruleDigFlowRockTitle,
      (l) => l.ruleDigFlowRock,
    ),
    RuleHint(
      'loose',
      5,
      (l) => l.ruleDigFlowLooseTitle,
      (l) => l.ruleDigFlowLoose,
    ),
    RuleHint(
      'lava',
      8,
      (l) => l.ruleDigFlowLavaTitle,
      (l) => l.ruleDigFlowLava,
    ),
    RuleHint(
      'sponges',
      11,
      (l) => l.ruleDigFlowSpongesTitle,
      (l) => l.ruleDigFlowSponges,
    ),
    RuleHint(
      'cups',
      14,
      (l) => l.ruleDigFlowCupsTitle,
      (l) => l.ruleDigFlowCups,
    ),
  ]),
  ArcadeGame.mergeMuster: GameHint((l) => l.hintMergeMuster),
  ArcadeGame.boltOut: GameHint((l) => l.hintBoltOut, [
    RuleHint(
      'pivot',
      6,
      (l) => l.ruleBoltOutPivotTitle,
      (l) => l.ruleBoltOutPivot,
    ),
    RuleHint(
      'locked',
      10,
      (l) => l.ruleBoltOutLockedTitle,
      (l) => l.ruleBoltOutLocked,
    ),
    RuleHint(
      'glass',
      14,
      (l) => l.ruleBoltOutGlassTitle,
      (l) => l.ruleBoltOutGlass,
    ),
  ]),
  ArcadeGame.glyphGlow: GameHint((l) => l.hintGlyphGlow, [
    RuleHint(
      'inks2',
      glyph.glyphTwoInksFrom,
      (l) => l.ruleGlyphGlowInks2Title,
      (l) => l.ruleGlyphGlowInks2,
    ),
    RuleHint(
      'inks3',
      glyph.glyphThreeInksFrom,
      (l) => l.ruleGlyphGlowInks3Title,
      (l) => l.ruleGlyphGlowInks3,
    ),
  ]),
  ArcadeGame.spokeSpin: GameHint((l) => l.hintSpokeSpin, [
    RuleHint(
      'pinned',
      spoke.pinnedFromLevel,
      (l) => l.ruleSpokeSpinPinnedTitle,
      (l) => l.ruleSpokeSpinPinned,
    ),
    RuleHint(
      'sparks',
      spoke.sparksFromLevel,
      (l) => l.ruleSpokeSpinSparksTitle,
      (l) => l.ruleSpokeSpinSparks,
    ),
    RuleHint(
      'sway',
      spoke.swayFromLevel,
      (l) => l.ruleSpokeSpinSwayTitle,
      (l) => l.ruleSpokeSpinSway,
    ),
    RuleHint(
      'surge',
      spoke.surgeFromLevel,
      (l) => l.ruleSpokeSpinSurgeTitle,
      (l) => l.ruleSpokeSpinSurge,
    ),
    RuleHint(
      'armor',
      spoke.armorFromLevel,
      (l) => l.ruleSpokeSpinArmorTitle,
      (l) => l.ruleSpokeSpinArmor,
    ),
    RuleHint(
      'moon',
      spoke.moonFromLevel,
      (l) => l.ruleSpokeSpinMoonTitle,
      (l) => l.ruleSpokeSpinMoon,
    ),
    RuleHint(
      'twin',
      spoke.twinMoonsFromLevel,
      (l) => l.ruleSpokeSpinTwinTitle,
      (l) => l.ruleSpokeSpinTwin,
    ),
  ]),
  ArcadeGame.glowTown: GameHint((l) => l.hintGlowTown, [
    RuleHint(
      'rocks',
      town.rocksFrom,
      (l) => l.ruleGlowTownRocksTitle,
      (l) => l.ruleGlowTownRocks,
    ),
    RuleHint(
      'lamp',
      town.lampFrom,
      (l) => l.ruleGlowTownLampTitle,
      (l) => l.ruleGlowTownLamp,
    ),
    RuleHint(
      'park',
      town.parkFrom,
      (l) => l.ruleGlowTownParkTitle,
      (l) => l.ruleGlowTownPark,
    ),
    RuleHint(
      'water',
      town.waterFrom,
      (l) => l.ruleGlowTownWaterTitle,
      (l) => l.ruleGlowTownWater,
    ),
    RuleHint(
      'market',
      town.marketFrom,
      (l) => l.ruleGlowTownMarketTitle,
      (l) => l.ruleGlowTownMarket,
    ),
    RuleHint(
      'mill',
      town.millFrom,
      (l) => l.ruleGlowTownMillTitle,
      (l) => l.ruleGlowTownMill,
    ),
    RuleHint(
      'tower',
      town.towerFrom,
      (l) => l.ruleGlowTownTowerTitle,
      (l) => l.ruleGlowTownTower,
    ),
    RuleHint(
      'glow',
      town.glowFrom,
      (l) => l.ruleGlowTownGlowTitle,
      (l) => l.ruleGlowTownGlow,
    ),
  ]),
  ArcadeGame.mooMunch: GameHint((l) => l.hintMooMunch),
  ArcadeGame.starStitch: GameHint((l) => l.hintStarStitch, [
    RuleHint(
      'end',
      stitch.stitchEndFromLevel,
      (l) => l.ruleStarStitchEndTitle,
      (l) => l.ruleStarStitchEnd,
    ),
    RuleHint(
      'order',
      stitch.stitchOrderFromLevel,
      (l) => l.ruleStarStitchOrderTitle,
      (l) => l.ruleStarStitchOrder,
    ),
    RuleHint(
      'order3',
      stitch.stitchThreeNumbersFromLevel,
      (l) => l.ruleStarStitchOrder3Title,
      (l) => l.ruleStarStitchOrder3,
    ),
  ]),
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
