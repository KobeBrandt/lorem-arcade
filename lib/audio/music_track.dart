/// Background music tracks, unlocked with stars. Pure Dart, so the
/// synthesis and its tests run without Flutter.
library;

/// Short calm loops, synthesized in Dart when picked (see
/// `music_synth.dart`). Music is off until the player picks a track.
enum MusicTrack {
  softPad('Soft pad', 0, 'Slow warm chords.'),
  lofiPluck('Lo-fi pluck', 140, 'Mellow plucks over a soft beat.'),
  gentleChip('Gentle chiptune', 320, 'A quiet 8-bit tune.'),
  nightBells('Night bells', 550, 'A music box under the stars.');

  const MusicTrack(this.title, this.cost, this.description);

  final String title;

  /// Total stars needed to unlock.
  final int cost;

  final String description;

  bool unlockedWith(int stars) => stars >= cost;
}
