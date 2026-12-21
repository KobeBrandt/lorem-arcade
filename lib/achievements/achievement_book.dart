import 'package:shared_preferences/shared_preferences.dart';

import '../progress.dart';
import 'achievement.dart';
import 'achievement_catalog.dart';

/// Which achievements are unlocked, which are new (unlocked but not yet
/// seen on the achievements screen), and the master titles. Everything
/// is worked out from saved progress; only the seen list is saved, under
/// [seenKey].
class AchievementBook {
  AchievementBook(this.progress);

  final Progress progress;

  static const String seenKey = 'achievements_seen';

  /// Seen list of the sticker album that achievements replaced.
  static const String oldSeenKey = 'album_seen';

  /// Saved keys of the removed Daily 3.
  static const List<String> oldDailyThreeKeys = [
    'daily3',
    'daily3_streak',
    'daily3_longest',
  ];

  SharedPreferences get _prefs => progress.prefs;

  /// How far [achievement] is, at most its target.
  int value(Achievement achievement) {
    final value = achievement.measure(progress);
    return value > achievement.target ? achievement.target : value;
  }

  bool isUnlocked(Achievement achievement) =>
      _unlockedIn(progress, achievement);

  static bool _unlockedIn(Progress progress, Achievement achievement) =>
      achievement.measure(progress) >= achievement.target;

  Set<String> get unlockedIds {
    final now = progress.frozen();
    return {
      for (final achievement in allAchievements)
        if (_unlockedIn(now, achievement)) achievement.id,
    };
  }

  int get unlockedCount => unlockedIds.length;

  /// First start with achievements: everything already unlocked counts as
  /// seen, so an update does not flood the player with new badges. Also
  /// drops the old sticker album's seen list, and on every start the
  /// saved data of the removed Daily 3. Ids of removed achievements may
  /// stay in the seen list; they match nothing.
  Future<void> migrate() async {
    for (final key in oldDailyThreeKeys) {
      if (_prefs.containsKey(key)) await _prefs.remove(key);
    }
    if (_prefs.containsKey(seenKey)) return;
    await _prefs.setStringList(seenKey, unlockedIds.toList()..sort());
    await _prefs.remove(oldSeenKey);
  }

  /// The saved seen list, or null before [migrate] ran.
  Set<String>? get _seen => _prefs.getStringList(seenKey)?.toSet();

  /// Unlocked but not looked at yet. Before [migrate] ran nothing is new.
  bool isNew(Achievement achievement) {
    final seen = _seen;
    return seen != null &&
        !seen.contains(achievement.id) &&
        isUnlocked(achievement);
  }

  int newCount(AchievementSet set) => set.achievements.where(isNew).length;

  bool get hasNew {
    final seen = _seen;
    if (seen == null) return false;
    final now = progress.frozen();
    return allAchievements.any(
      (a) => !seen.contains(a.id) && _unlockedIn(now, a),
    );
  }

  /// Saves the unlocked ones of [achievements] as seen.
  Future<void> markSeen(Iterable<Achievement> achievements) async {
    final seen = _seen ?? unlockedIds;
    final before = seen.length;
    seen.addAll(achievements.where(isUnlocked).map((a) => a.id));
    if (seen.length != before || !_prefs.containsKey(seenKey)) {
      await _prefs.setStringList(seenKey, seen.toList()..sort());
    }
  }

  int unlockedIn(AchievementSet set) =>
      set.achievements.where(isUnlocked).length;

  bool isComplete(AchievementSet set) => set.achievements.every(isUnlocked);

  /// Master titles of every completed set.
  List<String> get titles => [
    for (final set in achievementSets)
      if (isComplete(set)) set.masterTitle,
  ];

  /// Achievements in [after] that are not in [before], in screen order.
  static List<Achievement> gained(Set<String> before, Set<String> after) => [
    for (final achievement in allAchievements)
      if (after.contains(achievement.id) && !before.contains(achievement.id))
        achievement,
  ];
}
