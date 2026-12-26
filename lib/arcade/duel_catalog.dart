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
  final String about;

  /// The rule that decides who wins, for the hand-over card.
  final String rule;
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

  /// What both players play, in a sentence: 'town' or 'picture'.
  final String puzzle;
}

/// Rounds on one shared game until one player wins two, see
/// [BestOfMatch]. The game must be a [RoundGame].
class RoundDuelPlan extends DuelPlan {
  const RoundDuelPlan({
    required super.about,
    required super.rule,
    required this.createRound,
    required this.roundName,
  });

  /// Builds round [ArcadeSetup.level] of a match with [seed], opened by
  /// [starter].
  final ArcadeLevelGame Function(ArcadeSetup setup, Seat starter, int seed)
  createRound;

  /// What one round is called: 'core'.
  final String roundName;
}

ArcadeLevelGame _spokeCore(ArcadeSetup setup, Seat starter, int seed) =>
    SpokeSpinGame.duel(setup, starter: starter, seed: seed);

/// The games that have a two-player mode.
extension ArcadeDuel on ArcadeGame {
  /// The two-player mode of this game, or null when it has none.
  DuelPlan? get duel => switch (this) {
    ArcadeGame.glowTown => const TurnDuelPlan(
      about:
          'Two players build the same town, one after the other. The '
          'higher score wins.',
      rule: 'The higher score wins.',
      create: GlowTownGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: 'town',
    ),
    ArcadeGame.glyphGlow => const TurnDuelPlan(
      about:
          'Two players light the same picture, one after the other. Fewer '
          'slips win; time breaks a tie.',
      rule: 'Fewer slips win; with as many slips, the quicker one wins.',
      create: GlyphGlowGame.new,
      firstLevel: 4,
      lastLevel: 18,
      puzzle: 'picture',
    ),
    ArcadeGame.kings => const TurnDuelPlan(
      about: 'Two players place the same kings, one after the other. Fewer mistakes win; time breaks a tie.',
      rule: 'Fewer mistakes win; with as many mistakes, the quicker one wins.',
      create: KingsGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: 'board',
    ),
    ArcadeGame.shikaku => const TurnDuelPlan(
      about: 'Two players split the same grid, one after the other. Fewer mistakes win; time breaks a tie.',
      rule: 'Fewer mistakes win; with as many mistakes, the quicker one wins.',
      create: ShikakuGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: 'grid',
    ),
    ArcadeGame.isleLink => const TurnDuelPlan(
      about: 'Two players link the same islands, one after the other. Fewer mistakes win; time breaks a tie.',
      rule: 'Fewer mistakes win; with as many mistakes, the quicker one wins.',
      create: IsleLinkGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: 'map',
    ),
    ArcadeGame.loopTurn => const TurnDuelPlan(
      about: 'Two players close the same loops, one after the other. Fewer taps win; time breaks a tie.',
      rule: 'Fewer taps win; with as many taps, the quicker one wins.',
      create: LoopTurnGame.new,
      firstLevel: 9,
      lastLevel: 24,
      puzzle: 'board',
    ),
    ArcadeGame.spokeSpin => const RoundDuelPlan(
      about:
          'Take turns on the same core, one shot each. Bounce a spoke and '
          'you lose the core. Best of three cores.',
      rule:
          'Take turns, one shot each. The first spoke to bounce off loses '
          'the core.',
      createRound: _spokeCore,
      roundName: 'core',
    ),
    _ => null,
  };

  bool get hasDuel => duel != null;
}
