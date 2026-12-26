import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/audio/sound_pack.dart';
import 'package:lorem_arcade/audio/sound_player.dart';

import 'support/english.dart';
import 'support/fake_audio.dart';

void main() {
  /// Every sound, with the file it plays in the classic pack.
  final events = <String, void Function(SoundPlayer)>{
    'tap.wav': (s) => s.tap(),
    'whoosh.wav': (s) => s.whoosh(),
    'blocked.wav': (s) => s.blocked(),
    'complete_1.wav': (s) => s.complete(0),
    'complete_3.wav': (s) => s.complete(3),
    'complete_5.wav': (s) => s.complete(99),
    'win.wav': (s) => s.win(),
    'fail.wav': (s) => s.fail(),
  };

  for (final pack in SoundPack.values) {
    testWidgets('${pack.title} plays its own file for every event', (
      tester,
    ) async {
      final audio = FakeAudio(tester);
      final sounds = await pumpUntil(tester, SoundPlayer.load());
      await pumpUntil(tester, sounds.setPack(pack));
      expect(sounds.pack, pack);
      for (final MapEntry(key: file, value: play) in events.entries) {
        audio.played.clear();
        play(sounds);
        await tester.pump(const Duration(milliseconds: 100));
        expect([for (final (name, _) in audio.played) name], [pack.file(file)]);
      }
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('nothing plays with sound off', (tester) async {
    final audio = FakeAudio(tester);
    final sounds = await pumpUntil(tester, SoundPlayer.load());
    var long = 0;
    sounds
      ..enabled = false
      ..onLongSound = () => long++;
    audio.played.clear();
    for (final play in events.values) {
      play(sounds);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(audio.played, isEmpty);
    expect(long, 0);
  });

  testWidgets('the volume counts for every sound', (tester) async {
    final audio = FakeAudio(tester);
    final sounds = await pumpUntil(tester, SoundPlayer.load());
    Future<List<double>> levels(double volume) async {
      sounds.volume = volume;
      audio.played.clear();
      // The shortest time between two taps goes by a real clock.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      for (final play in events.values) {
        play(sounds);
        await tester.pump(const Duration(milliseconds: 100));
      }
      return [for (final (_, level) in audio.played) level];
    }

    final full = await levels(1);
    final half = await levels(0.5);
    expect(half, [for (final level in full) closeTo(level / 2, 1e-9)]);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('longer sounds ask the music to make room', (tester) async {
    FakeAudio(tester);
    final sounds = await pumpUntil(tester, SoundPlayer.load());
    var long = 0;
    sounds.onLongSound = () => long++;
    sounds
      ..tap()
      ..whoosh()
      ..blocked();
    expect(long, 0);
    sounds
      ..complete(1)
      ..win()
      ..fail();
    expect(long, 3);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a pack picked while another loads wins', (tester) async {
    final audio = FakeAudio(tester);
    final sounds = await pumpUntil(tester, SoundPlayer.load());
    final first = sounds.setPack(SoundPack.values[1]);
    final second = sounds.setPack(SoundPack.values[2]);
    await pumpUntil(tester, Future.wait([first, second]));
    audio.played.clear();
    sounds.tap();
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.played.single.$1, SoundPack.values[2].file('tap.wav'));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a phone without audio plays on in silence', (tester) async {
    final audio = FakeAudio(tester)..broken = true;
    final sounds = await pumpUntil(tester, SoundPlayer.load());
    for (final play in events.values) {
      play(sounds);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 5));
    expect(audio.played, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
