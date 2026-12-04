import 'package:shared_preferences/shared_preferences.dart';

import '../game/game_mode.dart';
import '../hub/hub_game.dart';
import '../progress.dart';
import 'sticker_catalog.dart';

/// Album cover, upgraded by completing game sets.
enum AlbumCover {
  plain('Sticker Album', 0),
  silver('Silver Holo Album', 5),
  gold('Gold Holo Album', 10),
  prism('Prism Holo Album', 20);

  const AlbumCover(this.title, this.setsNeeded);

  final String title;

  /// Completed game sets needed for this cover.
  final int setsNeeded;

  bool get holographic => this != plain;

  /// The best cover for [completedSets] finished game sets.
  static AlbumCover forSets(int completedSets) =>
      values.lastWhere((cover) => completedSets >= cover.setsNeeded);

  /// The next cover to earn, or null at the top.
  AlbumCover? get next => index + 1 < values.length ? values[index + 1] : null;
}

/// Which stickers are earned, which are new (earned but not yet seen in
/// the album), and the set rewards. Everything is worked out from the
/// saved stars, so stickers can never be lost or earned twice. Only the
/// seen list is saved, under [seenKey].
class StickerAlbum {
  StickerAlbum(this.progress);

  final Progress progress;

  static const String seenKey = 'album_seen';

  SharedPreferences get _prefs => progress.prefs;

  /// Stars earned in the game of [set] (0 for the feats set).
  int setStars(StickerSet set) {
    final game = set.game;
    if (game == null) return 0;
    if (game == HubGame.colorFlow) return _colorFlowStars;
    return progress.gameStars(game.id);
  }

  /// Color Flow stars of every level mode and the daily puzzle.
  int get _colorFlowStars {
    final prefixes = [
      for (final mode in GameMode.values) 'stars_${mode.name}_',
    ];
    return _prefs
        .getKeys()
        .where((key) => prefixes.any(key.startsWith))
        .fold(0, (sum, key) => sum + (_prefs.getInt(key) ?? 0));
  }

  /// Game sets whose game has at least one star.
  int get gamesWon =>
      stickerSets.where((s) => s.isGameSet && setStars(s) > 0).length;

  /// How far [sticker]'s goal is.
  int value(StickerDef sticker) => switch (sticker.goal) {
    StickerGoal.setStars => setStars(stickerSetById(sticker.setId)!),
    StickerGoal.gamesWon => gamesWon,
    StickerGoal.totalStars => progress.totalStars,
    StickerGoal.dailyStreak => progress.dailyLongestStreak,
  };

  bool isEarned(StickerDef sticker) => value(sticker) >= sticker.target;

  /// What is still missing, for example '6 more stars in Cog Clash'.
  String hint(StickerDef sticker) {
    final left = sticker.target - value(sticker);
    if (left <= 0) return 'Earned';
    String plural(String word) => left == 1 ? word : '${word}s';
    return switch (sticker.goal) {
      StickerGoal.setStars =>
        '$left more ${plural('star')} in '
            '${stickerSetById(sticker.setId)!.title}',
      StickerGoal.gamesWon => 'Win a level in $left more ${plural('game')}',
      StickerGoal.totalStars => '$left more ${plural('star')} in any game',
      StickerGoal.dailyStreak =>
        'Solve the daily $left more ${plural('day')}'
            ' in a row',
    };
  }

  Set<String> get earnedIds => {
    for (final sticker in allStickers)
      if (isEarned(sticker)) sticker.id,
  };

  Set<String> get _seen => (_prefs.getStringList(seenKey) ?? const []).toSet();

  /// Earned but not looked at in the album yet.
  bool isNew(StickerDef sticker) =>
      isEarned(sticker) && !_seen.contains(sticker.id);

  int newCount(StickerSet set) => set.stickers.where(isNew).length;

  bool get hasNew => allStickers.any(isNew);

  /// Saves [stickers] as seen, so they stop glowing.
  Future<void> markSeen(Iterable<StickerDef> stickers) async {
    final seen = _seen;
    final before = seen.length;
    seen.addAll(stickers.map((s) => s.id));
    if (seen.length != before) {
      await _prefs.setStringList(seenKey, seen.toList()..sort());
    }
  }

  int earnedCount(StickerSet set) => set.stickers.where(isEarned).length;

  bool isComplete(StickerSet set) => set.stickers.every(isEarned);

  /// Completed game sets (the feats set does not count for the cover).
  int get completedGameSets =>
      stickerSets.where((s) => s.isGameSet && isComplete(s)).length;

  AlbumCover get cover => AlbumCover.forSets(completedGameSets);

  /// Master titles of every completed set.
  List<String> get titles => [
    for (final set in stickerSets)
      if (isComplete(set)) set.masterTitle,
  ];

  /// Stickers in [after] that are not in [before], in album order.
  static List<StickerDef> gained(Set<String> before, Set<String> after) => [
    for (final sticker in allStickers)
      if (after.contains(sticker.id) && !before.contains(sticker.id)) sticker,
  ];
}
