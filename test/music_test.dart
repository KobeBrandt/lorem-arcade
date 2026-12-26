import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/audio/music_player.dart';
import 'package:lorem_arcade/audio/music_synth.dart';
import 'package:lorem_arcade/audio/music_track.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/music_section.dart';
import 'package:lorem_arcade/ui/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// Largest jump the loop may make from its last sample back to its first
/// (about -34 dBFS): far too small to hear as a click.
const double _seamTolerance = 0.02;

/// Records what the music player asks of the audio output.
class _FakeOutput implements MusicOutput {
  final List<String> calls = [];
  double volume = 0;

  @override
  Future<void> play(Uint8List wav, double volume) async {
    this.volume = volume;
    calls.add('play ${wav.length}');
  }

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> setVolume(double volume) async {
    this.volume = volume;
    calls.add('volume');
  }
}

/// A tiny stand-in WAV per track, so player tests skip real synthesis.
Future<Uint8List> _fakeRender(MusicTrack track) async =>
    Uint8List(track.index + 1);

/// The slider of the music, not the one of the sounds.
final Finder _musicVolume = find.descendant(
  of: find.byType(MusicSection),
  matching: find.byType(Slider),
);

void main() {
  group('MusicTrack', () {
    test('costs rise and only the first track is free', () {
      final costs = [for (final t in MusicTrack.values) t.cost];
      expect(costs, [0, 140, 320, 550]);
      expect(costs.toList()..sort(), costs);
      expect(MusicTrack.values.length, inInclusiveRange(3, 4));
      expect(MusicTrack.lofiPluck.unlockedWith(139), isFalse);
      expect(MusicTrack.lofiPluck.unlockedWith(140), isTrue);
    });
  });

  group('synthesis', () {
    for (final track in MusicTrack.values) {
      group(track.name, () {
        late Float64List samples;
        setUpAll(() => samples = synthMusic(track));

        test('is deterministic', () {
          expect(synthMusic(track), samples);
        });

        test('is a short loop, peak-limited and not silent', () {
          final seconds = samples.length / musicSampleRate;
          expect(seconds, inInclusiveRange(8, 20));
          expect(
            musicLoopLength(track).inMilliseconds,
            closeTo(seconds * 1000, 1),
          );
          final loudest = samples.map((s) => s.abs()).reduce(_max);
          expect(loudest, closeTo(musicPeak, 1e-9));
        });

        test('joins without a click', () {
          final seam = (samples.first - samples.last).abs();
          expect(seam, lessThan(_seamTolerance));
        });

        test('encodes as 16-bit mono WAV at the music rate', () {
          final data = ByteData.sublistView(buildMusicWav(track));
          expect(data.getUint16(22, Endian.little), 1);
          expect(data.getUint32(24, Endian.little), musicSampleRate);
          expect(data.getUint16(34, Endian.little), 16);
          expect((data.lengthInBytes - 44) ~/ 2, samples.length);
        });
      });
    }
  });

  group('Settings', () {
    test('music is off by default at half volume', () async {
      final settings = Settings(await _prefs());
      expect(settings.music, isNull);
      expect(settings.musicFor(1000), isNull);
      expect(settings.musicVolume, Settings.defaultMusicVolume);
    });

    test('a track saves only when unlocked and persists', () async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      expect(await settings.selectMusic(MusicTrack.nightBells, 549), isFalse);
      expect(settings.music, isNull);
      expect(await settings.selectMusic(MusicTrack.softPad, 0), isTrue);
      expect(Settings(prefs).music, MusicTrack.softPad);
      expect(await settings.selectMusic(MusicTrack.gentleChip, 320), isTrue);
      expect(Settings(prefs).music, MusicTrack.gentleChip);
      expect(await settings.selectMusic(null, 0), isTrue);
      expect(Settings(prefs).music, isNull);
    });

    test('a track no longer unlocked falls back to the free one', () async {
      final settings = Settings(
        await _prefs({'setting_music': MusicTrack.nightBells.name}),
      );
      expect(settings.musicFor(600), MusicTrack.nightBells);
      expect(settings.musicFor(10), MusicTrack.softPad);
    });

    test('unknown saved name reads as off', () async {
      final settings = Settings(await _prefs({'setting_music': 'polka'}));
      expect(settings.music, isNull);
    });

    test('volume persists and stays within 0..1', () async {
      final prefs = await _prefs();
      await Settings(prefs).setMusicVolume(0.3);
      expect(Settings(prefs).musicVolume, 0.3);
      await Settings(prefs).setMusicVolume(4);
      expect(Settings(prefs).musicVolume, 1);
    });
  });

  group('MusicPlayer', () {
    late _FakeOutput output;
    late MusicPlayer player;

    setUp(() {
      output = _FakeOutput();
      player = MusicPlayer(output: output, render: _fakeRender);
    });

    test('plays nothing while off', () async {
      await player.apply(null, 0.5);
      expect(output.calls, isEmpty);
    });

    test('plays, switches and stops tracks', () async {
      await player.apply(MusicTrack.softPad, 0.5);
      expect(output.calls, ['play 1']);
      expect(output.volume, 0.5);
      await player.apply(MusicTrack.gentleChip, 0.5);
      expect(output.calls.last, 'play 3');
      await player.apply(MusicTrack.gentleChip, 0.2);
      expect(output.volume, 0.2);
      await player.apply(null, 0.2);
      expect(output.calls.last, 'stop');
      expect(player.loaded, isNull);
    });

    test('pauses in the background and resumes on return', () async {
      await player.apply(MusicTrack.softPad, 0.5);
      player.didChangeAppLifecycleState(AppLifecycleState.inactive);
      player.didChangeAppLifecycleState(AppLifecycleState.hidden);
      player.didChangeAppLifecycleState(AppLifecycleState.paused);
      await pumpEventQueue();
      expect(output.calls, ['play 1', 'pause']);
      player.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(output.calls, ['play 1', 'pause', 'resume']);
    });

    test('a track picked in the background starts on return', () async {
      player.didChangeAppLifecycleState(AppLifecycleState.paused);
      await player.apply(MusicTrack.softPad, 0.5);
      expect(output.calls, isEmpty);
      player.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(output.calls, ['play 1']);
    });

    testWidgets('ducks under a sound effect, then comes back', (tester) async {
      await player.apply(MusicTrack.softPad, 0.8);
      player.duck();
      await tester.pump();
      expect(player.ducked, isTrue);
      expect(output.volume, closeTo(0.8 * MusicPlayer.duckLevel, 1e-9));
      await tester.pump(MusicPlayer.duckTime);
      expect(player.ducked, isFalse);
      expect(output.volume, 0.8);
    });

    for (final (name, act) in <(String, Future<void> Function(WidgetTester))>[
      ('tap', (tester) => tester.tapAt(const Offset(50, 50))),
      ('key', (tester) => tester.sendKeyEvent(LogicalKeyboardKey.tab)),
    ]) {
      testWidgets('in a browser waits for the first $name', (tester) async {
        final waiting = MusicPlayer(
          output: output,
          render: _fakeRender,
          waitsForGesture: true,
        )..attach();
        addTearDown(() => tester.binding.removeObserver(waiting));
        await waiting.apply(MusicTrack.softPad, 0.5);
        expect(output.calls, isEmpty);
        await act(tester);
        await tester.pump();
        expect(output.calls, ['play 1']);
        await act(tester);
        await tester.pump();
        expect(output.calls, ['play 1']);
      });
    }

    test('does not duck while nothing plays', () {
      player.duck();
      expect(player.ducked, isFalse);
      expect(output.calls, isEmpty);
    });
  });

  group('Settings screen', () {
    Future<Settings> pumpScreen(WidgetTester tester, int stars) async {
      final settings = Settings(await _prefs());
      tester.view.physicalSize = const Size(1080, 8000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(settings: settings, stars: stars),
        ),
      );
      return settings;
    }

    testWidgets('picks a free track and keeps locked ones locked', (
      tester,
    ) async {
      final settings = await pumpScreen(tester, 150);
      expect(find.bySemanticsLabel('Music off'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Night bells music, locked, 550 stars'),
        findsOneWidget,
      );
      await tester.tap(find.text('Night bells'));
      await tester.pump();
      expect(settings.music, isNull);
      await tester.tap(find.text('Lo-fi pluck'));
      await tester.pump();
      expect(settings.music, MusicTrack.lofiPluck);
    });

    testWidgets('the volume slider works only while music is on', (
      tester,
    ) async {
      final settings = await pumpScreen(tester, 0);
      final slider = _musicVolume;
      expect(tester.widget<Slider>(slider).onChanged, isNull);
      await tester.tap(find.text('Soft pad'));
      await tester.pump();
      expect(tester.widget<Slider>(slider).onChanged, isNotNull);
      final box = tester.getRect(slider);
      await tester.tapAt(Offset(box.right - 30, box.center.dy));
      await tester.pump();
      expect(settings.musicVolume, greaterThan(Settings.defaultMusicVolume));
    });
  });
}

double _max(double a, double b) => a > b ? a : b;
