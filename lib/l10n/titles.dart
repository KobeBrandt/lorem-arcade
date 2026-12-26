import '../arcade/arcade_catalog.dart';
import '../audio/music_track.dart';
import '../audio/sound_pack.dart';
import '../celebration.dart';
import '../game/game_mode.dart';
import '../hub/hub_game.dart';
import '../mastery.dart';
import '../settings.dart';
import 'app_localizations.dart';

/// Names and descriptions of everything the player can pick. The titles
/// of the games are names, so they are the same in every language.
extension Titles on AppLocalizations {
  String modeTitle(GameMode value) => switch (value) {
    GameMode.levels => modeLevels,
    GameMode.moves => modeMoves,
    GameMode.timed => modeTimed,
    GameMode.daily => modeDaily,
    GameMode.endless => modeEndless,
    GameMode.beltFull => modeBeltFull,
    GameMode.rush => modeRush,
  };

  String modeAbout(GameMode value) => switch (value) {
    GameMode.levels => modeLevelsAbout,
    GameMode.moves => modeMovesAbout,
    GameMode.timed => modeTimedAbout,
    GameMode.daily => modeDailyAbout,
    GameMode.endless => modeEndlessAbout,
    GameMode.beltFull => modeBeltFullAbout,
    GameMode.rush => modeRushAbout,
  };

  String hubViewTitle(HubView value) => switch (value) {
    HubView.list => hubViewList,
    HubView.grid => hubViewGrid,
    HubView.compact => hubViewCompact,
  };

  String hubSortTitle(HubSort value) => switch (value) {
    HubSort.custom => hubSortCustom,
    HubSort.recent => hubSortRecent,
  };

  String categoryTitle(HubCategory value) => switch (value) {
    HubCategory.puzzle => categoryPuzzle,
    HubCategory.arcade => categoryArcade,
    HubCategory.strategy => categoryStrategy,
  };

  String motionTitle(MotionSetting value) => switch (value) {
    MotionSetting.system => motionSystem,
    MotionSetting.reduce => motionReduce,
    MotionSetting.full => motionFull,
  };

  String speedTitle(GameSpeed value) => switch (value) {
    GameSpeed.full => speedFull,
    GameSpeed.relaxed => speedRelaxed,
    GameSpeed.slow => speedSlow,
  };

  String themeTitle(BlockTheme value) => switch (value) {
    BlockTheme.standard => themeStandard,
    BlockTheme.neon => themeNeon,
    BlockTheme.pastel => themePastel,
    BlockTheme.mono => themeMono,
    BlockTheme.sunset => themeSunset,
    BlockTheme.ocean => themeOcean,
    BlockTheme.forest => themeForest,
    BlockTheme.candy => themeCandy,
    BlockTheme.gold => themeGold,
    BlockTheme.midnight => themeMidnight,
  };

  String backgroundTitle(BackgroundTheme value) => switch (value) {
    BackgroundTheme.standard => backgroundStandard,
    BackgroundTheme.aurora => backgroundAurora,
    BackgroundTheme.starfield => backgroundStarfield,
    BackgroundTheme.deepSea => backgroundDeepSea,
    BackgroundTheme.ember => backgroundEmber,
    BackgroundTheme.grid => backgroundGrid,
  };

  String packTitle(SoundPack value) => switch (value) {
    SoundPack.classic => packClassic,
    SoundPack.chiptune => packChiptune,
    SoundPack.bells => packBells,
    SoundPack.synth => packSynth,
  };

  String packAbout(SoundPack value) => switch (value) {
    SoundPack.classic => packClassicAbout,
    SoundPack.chiptune => packChiptuneAbout,
    SoundPack.bells => packBellsAbout,
    SoundPack.synth => packSynthAbout,
  };

  String trackTitle(MusicTrack value) => switch (value) {
    MusicTrack.softPad => trackSoftPad,
    MusicTrack.lofiPluck => trackLofiPluck,
    MusicTrack.gentleChip => trackGentleChip,
    MusicTrack.nightBells => trackNightBells,
  };

  String trackAbout(MusicTrack value) => switch (value) {
    MusicTrack.softPad => trackSoftPadAbout,
    MusicTrack.lofiPluck => trackLofiPluckAbout,
    MusicTrack.gentleChip => trackGentleChipAbout,
    MusicTrack.nightBells => trackNightBellsAbout,
  };

  String celebrationTitle(Celebration value) => switch (value) {
    Celebration.standard => celebrationStandard,
    Celebration.confetti => celebrationConfetti,
    Celebration.fireworks => celebrationFireworks,
    Celebration.starShower => celebrationStarShower,
    Celebration.bubbles => celebrationBubbles,
    Celebration.goldenRain => celebrationGoldenRain,
  };

  String celebrationAbout(Celebration value) => switch (value) {
    Celebration.standard => celebrationStandardAbout,
    Celebration.confetti => celebrationConfettiAbout,
    Celebration.fireworks => celebrationFireworksAbout,
    Celebration.starShower => celebrationStarShowerAbout,
    Celebration.bubbles => celebrationBubblesAbout,
    Celebration.goldenRain => celebrationGoldenRainAbout,
  };

  String tierTitle(MasteryTier value) => switch (value) {
    MasteryTier.none => tierNone,
    MasteryTier.bronze => tierBronze,
    MasteryTier.silver => tierSilver,
    MasteryTier.gold => tierGold,
    MasteryTier.crown => tierCrown,
  };

  String arcadeAbout(ArcadeGame value) => switch (value) {
    ArcadeGame.beadBelt => arcadeBeadBeltAbout,
    ArcadeGame.cogClash => arcadeCogClashAbout,
    ArcadeGame.gateDrop => arcadeGateDropAbout,
    ArcadeGame.shikaku => arcadeShikakuAbout,
    ArcadeGame.kings => arcadeKingsAbout,
    ArcadeGame.douse => arcadeDouseAbout,
    ArcadeGame.loopTurn => arcadeLoopTurnAbout,
    ArcadeGame.icePush => arcadeIcePushAbout,
    ArcadeGame.railLay => arcadeRailLayAbout,
    ArcadeGame.isleLink => arcadeIsleLinkAbout,
    ArcadeGame.arrowOut => arcadeArrowOutAbout,
    ArcadeGame.bankShot => arcadeBankShotAbout,
    ArcadeGame.diceForge => arcadeDiceForgeAbout,
    ArcadeGame.gridGuard => arcadeGridGuardAbout,
    ArcadeGame.powerClimb => arcadePowerClimbAbout,
    ArcadeGame.pinDrop => arcadePinDropAbout,
    ArcadeGame.beamBend => arcadeBeamBendAbout,
    ArcadeGame.inkRamp => arcadeInkRampAbout,
    ArcadeGame.totterTower => arcadeTotterTowerAbout,
    ArcadeGame.tileTray => arcadeTileTrayAbout,
    ArcadeGame.digFlow => arcadeDigFlowAbout,
    ArcadeGame.mergeMuster => arcadeMergeMusterAbout,
    ArcadeGame.boltOut => arcadeBoltOutAbout,
    ArcadeGame.glyphGlow => arcadeGlyphGlowAbout,
    ArcadeGame.spokeSpin => arcadeSpokeSpinAbout,
    ArcadeGame.glowTown => arcadeGlowTownAbout,
    ArcadeGame.mooMunch => arcadeMooMunchAbout,
    ArcadeGame.starStitch => arcadeStarStitchAbout,
  };

  /// The day of the week, with a capital as it stands on its own.
  String weekday(DateTime day) {
    final name = weekdayOf('d${day.weekday}');
    return name[0].toUpperCase() + name.substring(1);
  }

  /// [day] as '26 December 2026'.
  String dayName(DateTime day) =>
      dateOf(day.day, monthOf('m${day.month}'), day.year);
}
