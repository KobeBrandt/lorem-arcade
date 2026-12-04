// Writes the game's sound effects into assets/audio/, and every sound
// pack into its own folder (assets/audio/<pack>/).
//
// Run from the project root: dart run tool/make_sounds.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:lorem_arcade/audio/sound_pack.dart';
import 'package:lorem_arcade/audio/wav_synth.dart';

void main() {
  _write('assets/audio', buildAllSounds(), sampleRate);
  for (final pack in SoundPack.values) {
    if (pack.folder.isEmpty) continue;
    _write(
      'assets/audio/${pack.folder}',
      buildPackSounds(pack),
      packSampleRate,
    );
  }
}

void _write(String path, Map<String, Uint8List> sounds, int rate) {
  final directory = Directory(path);
  directory.createSync(recursive: true);
  for (final entry in sounds.entries) {
    final file = File('${directory.path}/${entry.key}');
    file.writeAsBytesSync(entry.value);
    final milliseconds = ((entry.value.length - 44) / 2 / rate * 1000).round();
    stdout.writeln('${file.path}  ${milliseconds}ms  ${entry.value.length} B');
  }
}
