/// Sound packs: other timbres for the same sound effects, unlocked with
/// stars. Pure Dart, so `tool/make_sounds.dart` can use it.
library;

/// Each pack except [classic] lives in its own folder under
/// `assets/audio/`, with the same file names as the classic sounds.
enum SoundPack {
  classic(0, ''),
  chiptune(90, 'chiptune'),
  bells(200, 'bells'),
  synth(500, 'synth');

  const SoundPack(this.cost, this.folder);

  /// Total stars needed to unlock.
  final int cost;

  /// Folder under `assets/audio/` ('' for the classic sounds).
  final String folder;

  bool unlockedWith(int stars) => stars >= cost;

  /// Asset path (relative to `assets/audio/`) of [name], e.g. `tap.wav`.
  String file(String name) => folder.isEmpty ? name : '$folder/$name';
}
