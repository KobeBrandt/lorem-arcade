import '../l10n/l10n.dart';
import '../games/glow_town/glow_town_game.dart';
import '../games/glyph_glow/glyph_glow_game.dart';
import '../games/isle_link/isle_link_game.dart';
import '../games/kings/kings_game.dart';
import '../games/loop_turn/loop_turn_game.dart';
import '../games/shikaku/shikaku_game.dart';
import '../games/spoke_spin/spoke_spin_game.dart';
import 'arcade_catalog.dart';
import 'arcade_level_game.dart';
import 'pass_and_play.dart';

/// How a hub game plays with two players on one phone, see [DuelScreen].
sealed class DuelPlan {
  const DuelPlan({required this.about, required this.rule});

  /// What the "2 players" card on the mode list says.
  final L10nText about;

  /// The rule that decides who wins, for the hand-over card.
  final L10nText rule;
}

/// Each player plays the same level once, one after the other, and the
/// two results are compared, see [TurnMatch]. The game must be a
/// [TurnGame].
class TurnDuelPlan extends DuelPlan {
  const TurnDuelPlan({
    required super.about,
    required super.rule,
    required this.create,
    required this.firstLevel,
    required this.lastLevel,
    required this.puzzle,
  });

  final ArcadeLevelGame Function(ArcadeSetup setup) create;

  /// A match plays one level from [firstLevel] to [lastLevel], picked at
  /// random: past the first rules, short enough for a quick match.
  final int firstLevel;
  final int lastLevel;

  /// What both players play, in a sentence: 'the same town'.
  final L10nText puzzle;
}

/// Rounds on one shared game until one player wins two, see
/// [BestOfMatch]. The game must be a [RoundGame].
class RoundDuelPlan extends DuelPlan {
  const RoundDuelPlan({
    required super.about,
    required super.rule,
    required this.createRound,
  });

  /// Builds round [ArcadeSetup.level] of a match with [seed], opened by
  /// [starter].
  final ArcadeLevelGame Function(ArcadeSetup setup, Seat starter, int seed)
  createRound;
}

ArcadeLevelGame _spokeCore(ArcadeSetup setup, Seat starter, int seed) =>
    SpokeSpinGame.duel(setup, starter: starter, seed: seed);

/// The games that have a two-player mode.
extension ArcadeDuel on ArcadeGame {
  /// The two-player mode of this game, or null when it has none.
  DuelPlan? get duel => switch (this) {
    ArcadeGame.glowTown => TurnDuelPlan(
      about: (l) => l.duelGlowTown,
      rule: (l) => l.duelRuleGlowTown,
      create: GlowTownGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: (l) => l.duelSameGlowTown,
    ),
    ArcadeGame.glyphGlow => TurnDuelPlan(
      about: (l) => l.duelGlyphGlow,
      rule: (l) => l.duelRuleGlyphGlow,
      create: GlyphGlowGame.new,
      firstLevel: 4,
      lastLevel: 18,
      puzzle: (l) => l.duelSameGlyphGlow,
    ),
    ArcadeGame.kings => TurnDuelPlan(
      about: (l) => l.duelKings,
      rule: (l) => l.duelRuleKings,
      create: KingsGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: (l) => l.duelSameKings,
    ),
    ArcadeGame.shikaku => TurnDuelPlan(
      about: (l) => l.duelShikaku,
      rule: (l) => l.duelRuleShikaku,
      create: ShikakuGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: (l) => l.duelSameShikaku,
    ),
    ArcadeGame.isleLink => TurnDuelPlan(
      about: (l) => l.duelIsleLink,
      rule: (l) => l.duelRuleIsleLink,
      create: IsleLinkGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: (l) => l.duelSameIsleLink,
    ),
    ArcadeGame.loopTurn => TurnDuelPlan(
      about: (l) => l.duelLoopTurn,
      rule: (l) => l.duelRuleLoopTurn,
      create: LoopTurnGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: (l) => l.duelSameLoopTurn,
    ),
    ArcadeGame.spokeSpin => RoundDuelPlan(
      about: (l) => l.duelSpokeSpin,
      rule: (l) => l.duelRuleSpokeSpin,
      createRound: _spokeCore,
    ),
    _ => null,
  };

  bool get hasDuel => duel != null;
}
