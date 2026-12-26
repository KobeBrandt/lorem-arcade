import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/audio/sound_pack.dart';
import 'package:lorem_arcade/audio/sound_player.dart';
import 'package:lorem_arcade/audio/wav_synth.dart';
import 'package:lorem_arcade/celebration.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/celebration_overlay.dart';
import 'package:lorem_arcade/ui/level_complete_screen.dart';
import 'package:lorem_arcade/ui/themes_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// Prefs holding [levels] levels with 3 stars each.
Future<SharedPreferences> _prefsWithStars(int levels) =>
    _prefs({for (var i = 1; i <= levels; i++) 'stars_levels_$i': 3});

class _FakeSounds extends SilentSounds {
  int wins = 0;

  @override
  void win() => wins++;
}

const _paint = ValueKey('celebration-paint');

Widget _winCard({Celebration? celebration}) => MaterialApp(
  home: Scaffold(
    body: LevelCompleteScreen(
      pill: 'Level 1',
      title: 'Level complete',
      message: 'Done.',
      buttonLabel: 'Next',
      onPressed: () {},
      celebration: celebration,
    ),
  ),
);

void main() {
  group('Celebration', () {
    test('costs rise and only Default is free', () {
      expect(Celebration.standard.cost, 0);
      expect(Celebration.confetti.cost, 40);
      expect(Celebration.fireworks.cost, 120);
      expect(Celebration.starShower.cost, 250);
      expect(Celebration.bubbles.cost, 400);
      expect(Celebration.goldenRain.cost, 650);
      expect(Celebration.confetti.unlockedWith(39), isFalse);
      expect(Celebration.confetti.unlockedWith(40), isTrue);
      expect(Celebration.standard.unlockedWith(0), isTrue);
    });

    test(
      'saves when unlocked, ignores locked, falls back when locked',
      () async {
        final prefs = await _prefs();
        final settings = Settings(prefs);
        expect(settings.celebration, Celebration.standard);
        expect(
          await settings.selectCelebration(Celebration.fireworks, 100),
          isFalse,
        );
        expect(settings.celebration, Celebration.standard);
        expect(
          await settings.selectCelebration(Celebration.fireworks, 120),
          isTrue,
        );
        expect(Settings(prefs).celebration, Celebration.fireworks);
        expect(settings.celebrationFor(120), Celebration.fireworks);
        // Stars dropped (progress reset): back to Default.
        expect(settings.celebrationFor(50), Celebration.standard);
      },
    );

    test('unknown saved name reads as Default', () async {
      final settings = Settings(
        await _prefs({'setting_celebration': 'lasers'}),
      );
      expect(settings.celebration, Celebration.standard);
    });
  });

  group('Win card', () {
    testWidgets('plays the celebration when given one', (tester) async {
      await tester.pumpWidget(_winCard(celebration: Celebration.confetti));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(_paint), findsOneWidget);
      await tester.pumpAndSettle();
      // Buttons still work under the overlay.
      expect(find.text('Next').hitTestable(), findsOneWidget);
    });

    testWidgets('shows no overlay without one or for Default', (tester) async {
      await tester.pumpWidget(_winCard());
      await tester.pumpAndSettle();
      expect(find.byType(CelebrationOverlay), findsNothing);
      await tester.pumpWidget(_winCard(celebration: Celebration.standard));
      await tester.pumpAndSettle();
      expect(find.byKey(_paint), findsNothing);
    });

    testWidgets('skips the effect with reduced motion', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: _winCard(celebration: Celebration.fireworks),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_paint), findsNothing);
    });

    testWidgets('every celebration paints without errors', (tester) async {
      for (final celebration in Celebration.values.skip(1)) {
        await tester.pumpWidget(_winCard(celebration: celebration));
        for (var ms = 0; ms < 2400; ms += 300) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        await tester.pumpWidget(const SizedBox());
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('SoundPack', () {
    test('costs and unlocks', () {
      expect([for (final p in SoundPack.values) p.cost], [0, 90, 200, 500]);
      expect(SoundPack.chiptune.unlockedWith(89), isFalse);
      expect(SoundPack.chiptune.unlockedWith(90), isTrue);
    });

    test('saves when unlocked, falls back to Classic when locked', () async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      expect(settings.soundPack, SoundPack.classic);
      expect(await settings.selectSoundPack(SoundPack.synth, 499), isFalse);
      expect(await settings.selectSoundPack(SoundPack.bells, 200), isTrue);
      expect(Settings(prefs).soundPack, SoundPack.bells);
      expect(settings.soundPackFor(250), SoundPack.bells);
      expect(settings.soundPackFor(100), SoundPack.classic);
    });

    test('each pack maps every sound into its own folder', () {
      final classic = SoundPlayer.filesFor(SoundPack.classic);
      expect(classic, contains('tap.wav'));
      expect(classic, contains('complete_5.wav'));
      expect(SoundPlayer.filesFor(SoundPack.chiptune), [
        for (final name in classic) 'chiptune/$name',
      ]);
      expect(SoundPack.bells.file('win.wav'), 'bells/win.wav');
      expect(SoundPack.synth.file('fail.wav'), 'synth/fail.wav');
    });

    test('asset folders are listed in pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final pack in SoundPack.values.skip(1)) {
        expect(pubspec, contains('- assets/audio/${pack.folder}/'));
      }
    });

    for (final pack in SoundPack.values.skip(1)) {
      group(pack.name, () {
        final sounds = buildPackSounds(pack);

        test('builds the same files as the classic pack', () {
          expect(sounds.keys.toSet(), buildAllSounds().keys.toSet());
        });

        test('asset files are up to date (run tool/make_sounds.dart)', () {
          for (final entry in sounds.entries) {
            final file = File('assets/audio/${pack.file(entry.key)}');
            expect(file.readAsBytesSync(), entry.value, reason: file.path);
          }
        });

        test('sounds are mono at the pack rate, peak-limited and faded', () {
          final classic = buildAllSounds();
          for (final entry in sounds.entries) {
            final data = ByteData.sublistView(entry.value);
            expect(data.getUint16(22, Endian.little), 1);
            expect(data.getUint32(24, Endian.little), packSampleRate);
            final count = (data.lengthInBytes - 44) ~/ 2;
            final classicCount = (classic[entry.key]!.length - 44) ~/ 2;
            // Same length as the classic sound.
            expect(
              count / packSampleRate,
              closeTo(classicCount / sampleRate, 0.001),
              reason: entry.key,
            );
            var loudest = 0;
            for (var i = 0; i < count; i++) {
              final value = data.getInt16(44 + i * 2, Endian.little).abs();
              if (value > loudest) loudest = value;
            }
            expect(loudest, lessThanOrEqualTo((maxPeak * 32767).ceil()));
            // Not silent; sound_test.dart checks how loud it is.
            expect(loudest, greaterThan(32767 * 0.05), reason: entry.key);
            expect(data.getInt16(44, Endian.little), 0);
            expect(data.getInt16(44 + (count - 1) * 2, Endian.little), 0);
          }
        });
      });
    }
  });

  group('Themes screen', () {
    // 34 levels with 3 stars: 102 stars.
    Future<(Settings, _FakeSounds)> pumpThemes(WidgetTester tester) async {
      final prefs = await _prefsWithStars(34);
      final settings = Settings(prefs);
      final sounds = _FakeSounds();
      await tester.pumpWidget(
        MaterialApp(
          home: ThemesScreen(
            progress: Progress(prefs),
            settings: settings,
            sounds: sounds,
          ),
        ),
      );
      return (settings, sounds);
    }

    Future<void> tapItem(WidgetTester tester, String text) async {
      await tester.scrollUntilVisible(
        find.text(text),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(text), warnIfMissed: false);
      await tester.pumpAndSettle();
    }

    testWidgets('selects unlocked celebrations and previews them', (
      tester,
    ) async {
      final (settings, _) = await pumpThemes(tester);
      await tapItem(tester, 'Fireworks');
      expect(settings.celebration, Celebration.standard);
      await tester.scrollUntilVisible(
        find.text('Confetti'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Confetti'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(settings.celebration, Celebration.confetti);
      expect(find.byKey(_paint), findsWidgets);
      await tester.pumpAndSettle();
      expect(find.text('650'), findsOneWidget);
    });

    testWidgets('selects unlocked sound packs and plays a sample', (
      tester,
    ) async {
      final (settings, sounds) = await pumpThemes(tester);
      await tapItem(tester, 'Soft bells');
      expect(settings.soundPack, SoundPack.classic);
      expect(sounds.wins, 0);
      await tapItem(tester, 'Chiptune');
      expect(settings.soundPack, SoundPack.chiptune);
      expect(sounds.wins, 1);
      expect(find.text('500'), findsOneWidget);
    });
  });
}
