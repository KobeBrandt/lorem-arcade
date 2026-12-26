import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import 'game/game_mode.dart';
import 'mastery.dart';
import 'safe_prefs.dart';

/// Saved progress, separate per mode.
///
/// In a browser other tabs may save too (`sharedWithTabs`). Values that
/// only go up are then read again right before they are raised.
class Progress {
  Progress(SharedPreferences prefs, {this._sharedWithTabs = kIsWeb})
    : _prefs = SafePrefs.of(prefs),
      _frozenStars = null;

  Progress._frozen(this._prefs, this._frozenStars) : _sharedWithTabs = false;

  final SafePrefs _prefs;
  final bool _sharedWithTabs;

  /// Turns true when progress could not be saved.
  ValueListenable<bool> get saveFailed => _prefs.failed;

  /// Stars per level by game id, read once, or null to read the saved
  /// keys on every question.
  final Map<String, List<int>>? _frozenStars;

  /// This progress with its stars read once, for asking many questions in
  /// a row. It does not see stars saved later, so use it and drop it.
  Progress frozen() {
    final stars = <String, List<int>>{};
    for (final key in _starKeys) {
      final end = key.lastIndexOf('_');
      if (end < _starsPrefix.length) continue;
      final id = key.substring(_starsPrefix.length, end);
      (stars[id] ??= []).add(_prefs.getInt(key) ?? 0);
    }
    return Progress._frozen(_prefs, stars);
  }

  /// The saved values, for add-ons that keep their own keys (the
  /// achievements' seen list).
  SharedPreferences get prefs => _prefs;

  static const String _endlessBestKey = 'endless_best';

  static const String _rushBestKey = 'rush_best';

  /// Points earned in all endless runs together; 5 points give 1 star.
  static const String _endlessPointsKey = 'endless_points';

  /// Last solved day and streak in one value ('yyyymmdd:streak'), so
  /// they can never be saved half.
  static const String _dailyKey = 'daily';

  static const String _dailyLongestKey = 'daily_longest';

  /// Best stars per solved level: `stars_{mode}_{level}` for level modes,
  /// `stars_daily_{yyyymmdd}` for the daily puzzle.
  static const String _starsPrefix = 'stars_';

  static const int endlessPointsPerStar = 5;

  /// Levels mode keeps the original 'level' key so old progress stays.
  static String _levelKey(GameMode mode) =>
      mode == GameMode.levels ? 'level' : 'level_${mode.name}';

  static String _starsKey(GameMode mode, int level) =>
      '$_starsPrefix${mode.name}_$level';

  static String _bestTimeKey(GameMode mode) => 'best_time_${mode.name}';

  static String _tutorialKey(GameMode mode) => 'tutorial_seen_${mode.name}';

  static String _savedStateKey(GameMode mode) => 'saved_${mode.name}';

  /// Modes whose unfinished level is kept when the player leaves: the
  /// level modes and the daily puzzle. Endless and rush runs end.
  static bool keepsState(GameMode mode) =>
      mode.hasLevels || mode == GameMode.daily;

  int level(GameMode mode) => _prefs.getInt(_levelKey(mode)) ?? 1;

  Future<void> setLevel(GameMode mode, int level) =>
      _prefs.setInt(_levelKey(mode), level);

  /// Raises the level reached in [mode] to [level]. Playing an earlier
  /// level again (from the level picker) never lowers it.
  Future<void> reachLevel(GameMode mode, int level) async {
    if (_sharedWithTabs) await _prefs.reload();
    if (level > this.level(mode)) await setLevel(mode, level);
  }

  /// Saves the next level right after [level] is won, so leaving on the
  /// win card does not play the same level again. Only for level modes.
  Future<void> saveLevelWon(GameMode mode, int level) async {
    if (mode.hasLevels) await reachLevel(mode, level + 1);
  }

  int get endlessBest => _prefs.getInt(_endlessBestKey) ?? 0;

  Future<void> reportEndlessScore(int score) async {
    if (_sharedWithTabs) await _prefs.reload();
    if (score > endlessBest) await _prefs.setInt(_endlessBestKey, score);
  }

  int get rushBest => _prefs.getInt(_rushBestKey) ?? 0;

  Future<void> reportRushScore(int score) async {
    if (_sharedWithTabs) await _prefs.reload();
    if (score > rushBest) await _prefs.setInt(_rushBestKey, score);
  }

  int get endlessPoints => _prefs.getInt(_endlessPointsKey) ?? 0;

  Future<void> addEndlessPoints(int points) async {
    if (_sharedWithTabs) await _prefs.reload();
    await _prefs.setInt(_endlessPointsKey, endlessPoints + points);
  }

  /// (last solved day, streak), or null when never solved.
  (int, int)? get _daily {
    final parts = _prefs.getString(_dailyKey)?.split(':');
    if (parts == null || parts.length != 2) return null;
    final day = int.tryParse(parts[0]);
    final streak = int.tryParse(parts[1]);
    if (day == null || streak == null) return null;
    return (day, streak);
  }

  bool dailySolved(DateTime today) => _daily?.$1 == dayKey(today);

  /// Days solved in a row up to today or yesterday. A missed day shows 0.
  int dailyStreak(DateTime today) {
    final daily = _daily;
    if (daily == null) return 0;
    final (last, streak) = daily;
    if (last == dayKey(today) || last == dayKey(_yesterday(today))) {
      return streak;
    }
    return 0;
  }

  /// Longest daily streak ever. Also counts a streak saved before the
  /// longest streak was tracked.
  int get dailyLongestStreak =>
      max(_prefs.getInt(_dailyLongestKey) ?? 0, _daily?.$2 ?? 0);

  /// Daily puzzles solved, on any days. The streak below is only kept so
  /// older saves still count; the app shows no streak, so a missed day
  /// never costs anything.
  int get dailiesSolved {
    return max(gameLevelsWon(GameMode.daily.name), dailyLongestStreak);
  }

  /// Saves today's solve and returns the new streak.
  Future<int> markDailySolved(DateTime today) async {
    if (_sharedWithTabs) await _prefs.reload();
    if (dailySolved(today)) return dailyStreak(today);
    final streak = dailyStreak(today) + 1;
    final longest = max(dailyLongestStreak, streak);
    await _prefs.setString(_dailyKey, '${dayKey(today)}:$streak');
    await _prefs.setInt(_dailyLongestKey, longest);
    return streak;
  }

  /// Best stars (0 when never solved) for a level of a level mode.
  int levelStars(GameMode mode, int level) =>
      _prefs.getInt(_starsKey(mode, level)) ?? 0;

  int dailyStars(DateTime day) => levelStars(GameMode.daily, dayKey(day));

  /// Keeps the best of the saved and the new stars (1 to 3).
  Future<void> recordStars(GameMode mode, int level, int stars) async {
    if (_sharedWithTabs) await _prefs.reload();
    final value = stars.clamp(1, 3);
    if (value > levelStars(mode, level)) {
      await _prefs.setInt(_starsKey(mode, level), value);
    }
  }

  Future<void> recordDailyStars(DateTime day, int stars) =>
      recordStars(GameMode.daily, dayKey(day), stars);

  Iterable<String> get _starKeys =>
      _prefs.getKeys().where((key) => key.startsWith(_starsPrefix));

  /// Levels and daily puzzles solved at least once.
  int get levelsSolved =>
      _frozenStars?.values.fold<int>(0, (sum, list) => sum + list.length) ??
      _starKeys.length;

  int get endlessStars => endlessPoints ~/ endlessPointsPerStar;

  /// Best stars of every solved level and daily, plus the stars from
  /// endless points of Color Flow and the hub games.
  int get totalStars => _levelStarsSum + endlessStars + _gameEndlessStars;

  int get _levelStarsSum {
    final frozen = _frozenStars;
    if (frozen != null) {
      return frozen.keys.fold(0, (s, id) => s + gameStars(id));
    }
    return _starKeys.fold(0, (sum, key) => sum + (_prefs.getInt(key) ?? 0));
  }

  /// Fastest win in [mode] in seconds, or null when never won.
  double? bestTime(GameMode mode) => _prefs.getDouble(_bestTimeKey(mode));

  Future<void> recordTime(GameMode mode, double seconds) async {
    if (_sharedWithTabs) await _prefs.reload();
    final best = bestTime(mode);
    if (best == null || seconds < best) {
      await _prefs.setDouble(_bestTimeKey(mode), seconds);
    }
  }

  bool tutorialSeen(GameMode mode) =>
      _prefs.getBool(_tutorialKey(mode)) ?? false;

  Future<void> markTutorialSeen(GameMode mode) =>
      _prefs.setBool(_tutorialKey(mode), true);

  /// Saves the unfinished game of [mode] (from `ColorFlowGame.saveState`)
  /// for [day]. A null [state] removes the saved game.
  Future<void> saveGameState(
    GameMode mode,
    Map<String, Object?>? state,
    DateTime day,
  ) {
    final key = _savedStateKey(mode);
    if (state == null) return _prefs.remove(key);
    return _prefs.setString(
      key,
      jsonEncode({'day': dayKey(day), 'state': state}),
    );
  }

  Future<void> clearGameState(GameMode mode) =>
      _prefs.remove(_savedStateKey(mode));

  /// The saved unfinished game of [mode], or null. The daily puzzle only
  /// returns a game saved for [today]. Broken data counts as none.
  Map<String, Object?>? savedState(GameMode mode, DateTime today) {
    final raw = _prefs.getString(_savedStateKey(mode));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return null;
      final state = decoded['state'];
      if (state is! Map<String, Object?>) return null;
      if (mode == GameMode.daily && decoded['day'] != dayKey(today)) {
        return null;
      }
      return state;
    } on FormatException {
      return null;
    }
  }

  bool hasSavedState(GameMode mode, DateTime today) =>
      savedState(mode, today) != null;

  // Hub games (Bead Belt, Cog Clash, Gate Drop), by game id. Their stars
  // use the same 'stars_' prefix, so they count in [totalStars] and unlock
  // themes for every game.

  /// Level reached in the hub game [id] (1 when never played).
  int gameLevel(String id) => _prefs.getInt('level_$id') ?? 1;

  Future<void> setGameLevel(String id, int level) =>
      _prefs.setInt('level_$id', level);

  /// Raises the level reached in the hub game [id] to [level]. Winning or
  /// skipping an earlier level again never lowers it.
  Future<void> reachGameLevel(String id, int level) async {
    if (_sharedWithTabs) await _prefs.reload();
    if (level > gameLevel(id)) await setGameLevel(id, level);
  }

  /// Best stars (0 when never won) for [level] of the hub game [id].
  int gameLevelStars(String id, int level) =>
      _prefs.getInt('$_starsPrefix${id}_$level') ?? 0;

  /// Keeps the best of the saved and the new stars (1 to 3).
  Future<void> recordGameStars(String id, int level, int stars) async {
    if (_sharedWithTabs) await _prefs.reload();
    final value = stars.clamp(1, 3);
    if (value > gameLevelStars(id, level)) {
      await _prefs.setInt('$_starsPrefix${id}_$level', value);
    }
  }

  /// Best stars of every won level of the hub game [id] (or a Color
  /// Flow mode name), one value per level.
  Iterable<int> _gameLevelStars(String id) {
    final frozen = _frozenStars;
    if (frozen != null) return frozen[id] ?? const [];
    return _prefs
        .getKeys()
        .where((key) => key.startsWith('$_starsPrefix${id}_'))
        .map((key) => _prefs.getInt(key) ?? 0);
  }

  /// Levels of the hub game [id] won at least once. Also takes a Color
  /// Flow mode name ('levels').
  int gameLevelsWon(String id) =>
      _gameLevelStars(id).where((s) => s > 0).length;

  /// Levels of the hub game [id] won with 3 stars.
  int gameThreeStarLevels(String id) =>
      _gameLevelStars(id).where((s) => s >= 3).length;

  /// All stars earned in the hub game [id].
  int gameStars(String id) =>
      _gameLevelStars(id).fold(0, (sum, stars) => sum + stars);

  /// Whether anything has been played: a solve, a score, a best time or
  /// a level past the first.
  bool get hasPlayed =>
      levelsSolved > 0 ||
      endlessBest > 0 ||
      endlessPoints > 0 ||
      rushBest > 0 ||
      _daily != null ||
      GameMode.values.any((mode) => bestTime(mode) != null) ||
      GameMode.values.any((mode) => mode.hasLevels && level(mode) > 1) ||
      _prefs.getKeys().any(_isHubPlay);

  /// Whether [key] holds points of a hub game or a level past the first.
  bool _isHubPlay(String key) =>
      (key.startsWith(_gamePointsPrefix) && (_prefs.getInt(key) ?? 0) > 0) ||
      (key.startsWith('level_') && (_prefs.getInt(key) ?? 1) > 1);

  /// When the hub game [id] was last opened, or null when never.
  DateTime? lastPlayed(String id) {
    final ms = _prefs.getInt('played_$id');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> markPlayed(String id, DateTime when) =>
      _prefs.setInt('played_$id', when.millisecondsSinceEpoch);

  /// Moo Munch is the secret hub game. It joins the hub once every
  /// other game is hidden and stays from then on.
  static const String _mooUnlockedKey = 'moo_munch_unlocked';

  bool get mooMunchUnlocked => _prefs.getBool(_mooUnlockedKey) ?? false;

  Future<void> unlockMooMunch() => _prefs.setBool(_mooUnlockedKey, true);

  /// Star Stitch is the second secret hub game. It joins the hub once
  /// the player taps the star pill on the hub quickly a few times and
  /// stays from then on.
  static const String _stitchUnlockedKey = 'star_stitch_unlocked';

  bool get starStitchUnlocked => _prefs.getBool(_stitchUnlockedKey) ?? false;

  Future<void> unlockStarStitch() => _prefs.setBool(_stitchUnlockedKey, true);

  // Unfinished levels of the turn-based hub games.

  static String _savedLevelKey(String id) => 'saved_game_$id';

  /// Keeps the unfinished [level] of the hub game [id]: its [moves], and
  /// the counters they led to as a [check].
  Future<void> saveGameLevel(
    String id, {
    required int level,
    required List<String> moves,
    required String check,
    bool tookBack = false,
  }) => _prefs.setString(
    _savedLevelKey(id),
    jsonEncode({
      'level': level,
      'moves': moves,
      'check': check,
      if (tookBack) 'tookBack': true,
    }),
  );

  Future<void> clearGameLevel(String id) => _prefs.remove(_savedLevelKey(id));

  /// The saved moves and counters of [level] of the hub game [id], and
  /// whether a move was taken back after a loss, or null. Broken data and another level count as none.
  ({List<String> moves, String check, bool tookBack})? savedGameLevel(
    String id,
    int level,
  ) {
    final raw = _prefs.getString(_savedLevelKey(id));
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json
          case {
            'level': final int saved,
            'moves': final List<Object?> moves,
            'check': final String check,
          }
          when saved == level) {
        return (
          moves: moves.cast<String>().toList(),
          check: check,
          tookBack: json['tookBack'] == true,
        );
      }
    } on Object {
      // Not a saved level.
    }
    return null;
  }

  // Endless runs of hub games.

  /// Points of all endless runs of one hub game: `points_{id}`.
  static const String _gamePointsPrefix = 'points_';

  /// Best endless score of the hub game [id] (0 when never played).
  int gameBest(String id) => _prefs.getInt('best_$id') ?? 0;

  /// Points earned in all endless runs of the hub game [id].
  int gamePoints(String id) => _prefs.getInt('$_gamePointsPrefix$id') ?? 0;

  /// Saves an endless run of the hub game [id]: the best score and
  /// the points toward stars ([endlessPointsPerStar] points give 1 star).
  /// [points] is the score unless the game counts in smaller steps.
  Future<void> reportGameRun(String id, int score, {int? points}) async {
    if (score <= 0) return;
    if (_sharedWithTabs) await _prefs.reload();
    if (score > gameBest(id)) await _prefs.setInt('best_$id', score);
    await _prefs.setInt(
      '$_gamePointsPrefix$id',
      gamePoints(id) + (points ?? score),
    );
  }

  /// Stars from the endless points of every hub game, per game.
  int get _gameEndlessStars => _prefs
      .getKeys()
      .where((key) => key.startsWith(_gamePointsPrefix))
      .fold(
        0,
        (sum, key) => sum + (_prefs.getInt(key) ?? 0) ~/ endlessPointsPerStar,
      );

  // Mastery per game, see [MasteryTier].

  /// Hub id of Color Flow, whose stars are saved per mode.
  static const String colorFlowId = 'colorFlow';

  /// Stars that count toward the mastery of the hub game [id]. For Color
  /// Flow these are the stars of all its level modes (not the daily).
  int masteryStars(String id) {
    if (id != colorFlowId) return gameStars(id);
    var sum = 0;
    for (final mode in GameMode.values.where((m) => m.hasLevels)) {
      sum += gameStars(mode.name);
    }
    return sum;
  }

  /// Whether levels 1 to [MasteryTier.crownLevels] of the hub game [id]
  /// all have 3 stars. For Color Flow this is its Levels mode.
  bool masteryPerfect(String id) {
    final key = id == colorFlowId ? GameMode.levels.name : id;
    for (var level = 1; level <= MasteryTier.crownLevels; level++) {
      if (gameLevelStars(key, level) < 3) return false;
    }
    return true;
  }

  /// Mastery tier of the hub game [id].
  MasteryTier mastery(String id) =>
      MasteryTier.forStars(masteryStars(id), perfect: masteryPerfect(id));

  static DateTime _yesterday(DateTime day) =>
      DateTime(day.year, day.month, day.day - 1);

  /// Whether the "How to play" card [key] was shown: a hub game id
  /// ('beadBelt') or a game id and a rule ('loopTurn_locked').
  bool hintSeen(String key) => _prefs.getBool('hint_seen_$key') ?? false;

  Future<void> markHintSeen(String key) =>
      _prefs.setBool('hint_seen_$key', true);
}
