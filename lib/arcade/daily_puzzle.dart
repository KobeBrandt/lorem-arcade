import 'arcade_catalog.dart';

/// The puzzle of the day in the logic games: one of their levels, picked
/// from the date alone, so every phone gets the same one.
extension DailyPuzzle on ArcadeGame {
  /// Levels past the first rules that still suit everybody.
  static const int _firstLevel = 9;
  static const int _levels = 16;

  /// Without a factor in common with [_levels], so all levels come by and
  /// two days in a row differ.
  static const int _step = 7;

  bool get hasDaily => switch (this) {
    ArcadeGame.kings ||
    ArcadeGame.shikaku ||
    ArcadeGame.isleLink ||
    ArcadeGame.loopTurn ||
    ArcadeGame.glyphGlow => true,
    _ => false,
  };

  int dailyLevel(DateTime day) {
    // In UTC every day has 24 hours.
    final date = DateTime.utc(day.year, day.month, day.day);
    final days = date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    return _firstLevel + days * _step % _levels;
  }
}
