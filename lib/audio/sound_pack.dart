/// Sound packs: other timbres for the same sound effects, unlocked with
/// stars. Pure Dart, so `tool/make_sounds.dart` can use it.
library;

/// Each pack except [classic] lives in its own folder under
/// `assets/audio/`, with the same file names as the classic sounds.
enum SoundPack {
  classic('Classic', 0, '', 'Soft and round.'),
  chiptune('Chiptune', 90, 'chiptune', 'Square waves, 8-bit style.'),
  bells('Soft bells', 200, 'bells', 'Gentle chimes and wood.'),
  synth('Arcade synth', 500, 'synth', 'Bright detuned saws.');

  const SoundPack(this.title, this.cost, this.folder, this.description);

  final String title;

  /// Total stars needed to unlock.
  final int cost;

  /// Folder under `assets/audio/` ('' for the classic sounds).
  final String folder;

  final String description;

  bool unlockedWith(int stars) => stars >= cost;

  /// Asset path (relative to `assets/audio/`) of [name], e.g. `tap.wav`.
  String file(String name) => folder.isEmpty ? name : '$folder/$name';
}
