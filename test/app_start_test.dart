import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/achievements/achievement_book.dart';
import 'package:lorem_arcade/arcade/level_cache.dart';
import 'package:lorem_arcade/audio/sound_pack.dart';
import 'package:lorem_arcade/audio/sound_player.dart';
import 'package:lorem_arcade/main.dart' as app;
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_audio.dart';

/// Stars that open every sound pack.
final Map<String, Object> _manyStars = {
  for (var level = 1; level <= 400; level++) 'stars_levels_$level': 3,
};

/// Starts the whole app with [saved] on the phone.
Future<HubScreen> _start(WidgetTester tester, Map<String, Object> saved) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => null,
  );
  SharedPreferences.setMockInitialValues(saved);
  addTearDown(() => LevelCache.background = false);
  await pumpUntil(tester, app.main());
  await tester.pump(const Duration(seconds: 1));
  return tester.widget<HubScreen>(find.byType(HubScreen));
}

Future<void> _stop(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  testWidgets('sound that was off stays off', (tester) async {
    final audio = FakeAudio(tester);
    final hub = await _start(tester, {'setting_sound': false});
    audio.played.clear();
    hub.sounds.win();
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.played, isEmpty);
    await hub.settings.setSound(true);
    hub.sounds.win();
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.played.single.$1, 'win.wav');
    await _stop(tester);
  });

  testWidgets('the volume and the sound pack come back', (tester) async {
    final audio = FakeAudio(tester);
    const pack = SoundPack.chiptune;
    final hub = await _start(tester, {
      ..._manyStars,
      'setting_sound_volume': 0.25,
      'setting_sound_pack': pack.name,
    });
    await tester.pump(const Duration(seconds: 1));
    expect((hub.sounds as SoundPlayer).pack, pack);
    audio.played.clear();
    hub.sounds.win();
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.played, [(pack.file('win.wav'), 0.25)]);

    await hub.settings.setSoundVolume(1);
    audio.played.clear();
    hub.sounds.win();
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.played.single.$2, 1);
    await _stop(tester);
  });

  testWidgets('an update does not call old achievements new', (tester) async {
    FakeAudio(tester);
    final hub = await _start(tester, _manyStars);
    final book = AchievementBook(hub.progress);
    expect(book.unlockedIds, isNotEmpty);
    expect(book.hasNew, isFalse);
    await _stop(tester);
  });

  testWidgets('broken settings do not stop the app', (tester) async {
    FakeAudio(tester);
    final hub = await _start(tester, {
      'setting_sound': 'loud',
      'setting_sound_volume': 'very',
      'setting_sound_pack': 7,
      'setting_game_speed': true,
      'setting_music': 3,
      'setting_theme': false,
      'setting_motion': 1.5,
      'level': 'nine',
      'stars_levels_1': 'three',
    });
    expect(tester.takeException(), isNull);
    expect(hub.settings.sound, isTrue);
    expect(Progress(hub.progress.prefs).totalStars, 0);
    await _stop(tester);
  });

  testWidgets('the status bar has light icons', (tester) async {
    FakeAudio(tester);
    await _start(tester, {});
    await tester.pump();
    expect(SystemChrome.latestStyle, SystemUiOverlayStyle.light);
    await _stop(tester);
  });
}
