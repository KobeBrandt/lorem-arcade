import '../game/game_mode.dart';
import '../progress.dart';
import 'hub_game.dart';

/// One game of the Daily 3 and the level to win in it.
typedef DailyPick = ({HubGame game, int level});

/// Daily 3: every local day, three different hub games picked from the
/// date. Each pick's target is the level the player was at when the day's
/// picks were first made, so the hub opens it directly. Winning that level
/// or a later one checks the game off (see [Progress.noteDailyThreeWin]).
///
/// Moo Munch never takes part, so the secret game stays secret. Hidden
/// games are left out too, unless fewer than three games are visible.
/// The picks are saved for the day, so hiding a game later does not
/// change them.
abstract final class DailyThree {
  static const int count = 3;

  /// Games that can be picked, in enum order.
  static List<HubGame> pool({Set<HubGame> hidden = const {}}) {
    final all = [
      for (final game in HubGame.values)
        if (game != HubGame.mooMunch) game,
    ];
    final visible = [
      for (final game in all)
        if (!hidden.contains(game)) game,
    ];
    return visible.length >= count ? visible : all;
  }

  /// The [count] games of [day]: the same for the same date and pool.
  static List<HubGame> pick(DateTime day, {Set<HubGame> hidden = const {}}) {
    final games = pool(hidden: hidden);
    final random = _Lcg(dayKey(day));
    // Partial Fisher-Yates shuffle of the first [count] places.
    for (var i = 0; i < count; i++) {
      final j = i + random.nextInt(games.length - i);
      final swap = games[i];
      games[i] = games[j];
      games[j] = swap;
    }
    return games.take(count).toList();
  }

  /// Level the player is at in [game]: the next level to win.
  static int frontier(Progress progress, HubGame game) {
    final arcade = game.arcade;
    return arcade == null
        ? progress.level(GameMode.levels)
        : progress.gameLevel(arcade.id);
  }

  /// The picks of [day], made and saved on the first call of the day.
  static Future<List<DailyPick>> ensure(
    Progress progress,
    DateTime day, {
    Set<HubGame> hidden = const {},
  }) async {
    final saved = load(progress, day);
    if (saved != null) return saved;
    await progress.startDailyThree(day, [
      for (final game in pick(day, hidden: hidden))
        (game.id, frontier(progress, game)),
    ]);
    return load(progress, day) ?? const [];
  }

  /// The saved picks of [day], or null when none are saved (or a saved
  /// game no longer exists).
  static List<DailyPick>? load(Progress progress, DateTime day) {
    final saved = progress.dailyThreePicks(day);
    if (saved == null) return null;
    final picks = <DailyPick>[];
    for (final (id, level) in saved) {
      final game = HubGame.byId(id);
      if (game == null) return null;
      picks.add((game: game, level: level));
    }
    return picks;
  }
}

/// Small seeded random numbers that are the same on every platform.
class _Lcg {
  _Lcg(int seed) : _state = (seed * 2654435761 + 12345) & _mask;

  static const int _mask = 0x7FFFFFFF;
  int _state;

  int nextInt(int max) {
    // Park-Miller minimal standard generator.
    _state = (_state * 48271) % _mask;
    if (_state == 0) _state = 1;
    return _state % max;
  }
}
