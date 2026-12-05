import '../../arcade/pass_and_play.dart';
import 'spoke_levels.dart';
import 'spoke_model.dart';

/// Endless rounds skipped before the first duel core, so the duel starts
/// with pinned spokes and a swaying spin rather than the easiest core.
const int duelRoundOffset = 4;

/// Core [round] (1-based) of a two-player duel with [seed]: a core of the
/// endless climb, without sparks, and with a quiver it can never take,
/// so the first bounce decides the round.
SpokeLevel buildDuelCore(int round, int seed) {
  final core = buildSpokeRound(round + duelRoundOffset, seed);
  return SpokeLevel(
    spin: core.spin,
    quiver: duelQuiver,
    pinned: core.pinned,
    armor: core.armor,
    moons: core.moons,
  );
}

/// Whose shot it is on a duel core that [starter] opened, after [placed]
/// spokes stuck: every spoke that sticks hands the shot over.
Seat duelShooter(Seat starter, int placed) =>
    placed.isEven ? starter : starter.other;
