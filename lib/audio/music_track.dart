/// Background music tracks, unlocked with stars. Pure Dart, so the
/// synthesis and its tests run without Flutter.
library;

/// Short calm loops, synthesized in Dart when picked (see
/// `music_synth.dart`). Music is off until the player picks a track.
enum MusicTrack {
  softPad(0),
  lofiPluck(140),
  gentleChip(320),
  nightBells(550);

  const MusicTrack(this.cost);

  /// Total stars needed to unlock.
  final int cost;

  bool unlockedWith(int stars) => stars >= cost;
}
