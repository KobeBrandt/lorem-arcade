import 'dart:math';

import 'arcade_level_game.dart';

/// Counts how long a player takes for a level, to compare two players.
mixin PlayClock on ArcadeLevelGame {
  /// Longest frame counted, in seconds, so a hitch after the app comes
  /// back does not add time.
  static const double _longestFrame = 1;

  /// Seconds the level has been played, without the time it was paused.
  double playTime = 0;

  /// False once the level is solved.
  bool get clockRuns => result.value == null;

  @override
  void update(double dt) {
    super.update(dt);
    if (clockRuns) playTime += min(dt, _longestFrame);
  }

  /// A player who thinks for long still uses time.
  @override
  void onRested(double seconds) {
    super.onRested(seconds);
    if (clockRuns) playTime += seconds;
  }
}
