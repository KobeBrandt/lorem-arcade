import '../game/game_mode.dart';
import '../progress.dart';
import 'hub_game.dart';

/// The hub's games as shown: [sorted] (already in the selected sort)
/// narrowed to [filter] (null shows every kind), with [favorites] first.
/// Both groups keep the order of [sorted].
List<HubGame> arrangeHub(
  List<HubGame> sorted, {
  Set<HubGame> favorites = const {},
  HubCategory? filter,
}) {
  final matching = [
    for (final game in sorted)
      if (filter == null || game.category == filter) game,
  ];
  return [
    ...matching.where(favorites.contains),
    ...matching.where((game) => !favorites.contains(game)),
  ];
}

/// The game of [candidates] played most recently, or null when none of
/// them has been played. [lastPlayed] gives when a game was last opened.
HubGame? continueGame(
  Iterable<HubGame> candidates,
  DateTime? Function(HubGame game) lastPlayed,
) {
  HubGame? best;
  DateTime? bestTime;
  for (final game in candidates) {
    final time = lastPlayed(game);
    if (time == null) continue;
    if (bestTime == null || time.isAfter(bestTime)) {
      best = game;
      bestTime = time;
    }
  }
  return best;
}

/// Level the player is at in [game]: the next level to win.
int frontierLevel(Progress progress, HubGame game) {
  final arcade = game.arcade;
  return arcade == null
      ? progress.level(GameMode.levels)
      : progress.gameLevel(arcade.id);
}
