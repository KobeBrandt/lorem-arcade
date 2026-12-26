import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/duel_screen.dart';
import 'package:lorem_arcade/backup.dart';
import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:lorem_arcade/ui/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const double _width = 400;
const double _height = 700;

/// One and a half seconds of the full speed.
const int _frames = 75;
const double _fullFrame = 0.02;

ArcadeLevelGame _play(ArcadeGame game, double pace) {
  final played = game.create(
    ArcadeSetup(
      level: 3,
      style: BlockTheme.values.first.style,
      haptics: false,
      pace: pace,
    ),
  )..onGameResize(Vector2(_width, _height));
  for (var i = 0; i < _frames; i++) {
    played.update(_fullFrame / pace);
  }
  return played;
}

Future<Uint8List> _pixels(ArcadeLevelGame game) async {
  final recorder = ui.PictureRecorder();
  game.render(ui.Canvas(recorder));
  final image = await recorder.endRecording().toImage(
    _width.toInt(),
    _height.toInt(),
  );
  final bytes = await image.toByteData();
  image.dispose();
  return bytes!.buffer.asUint8List();
}

Future<Settings> _settings([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return Settings(await SharedPreferences.getInstance());
}

Future<void> _pump(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump();
}

double _paceOnScreen(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!
    .setup
    .pace;

void main() {
  for (final game in ArcadeGame.values.where(
    (g) => g.hasZen || g == ArcadeGame.mooMunch,
  )) {
    testWidgets('${game.title} does the same at half speed', (tester) async {
      await tester.runAsync(() async {
        final full = _play(game, 1);
        final slow = _play(game, 0.5);
        expect(slow.status.value, full.status.value);
        expect(listEquals(await _pixels(slow), await _pixels(full)), isTrue);
      });
    });
  }

  testWidgets('the setting reaches a level, not a match', (tester) async {
    final settings = await _settings({
      'setting_game_speed': 'slow',
      'hint_seen_spokeSpin': true,
    });
    final progress = Progress(settings.prefs);
    await _pump(
      tester,
      ArcadeLevelScreen(
        game: ArcadeGame.spokeSpin,
        progress: progress,
        settings: settings,
      ),
    );
    expect(_paceOnScreen(tester), 0.5);
    await _pump(
      tester,
      DuelScreen(
        game: ArcadeGame.spokeSpin,
        progress: progress,
        settings: settings,
      ),
    );
    await tester.tap(find.text('Tap to start'));
    await tester.pump();
    expect(_paceOnScreen(tester), 1);
  });

  testWidgets('Color Flow follows it, too', (tester) async {
    final settings = await _settings({
      'setting_game_speed': 'relaxed',
      'tutorial_seen_timed': true,
    });
    await _pump(
      tester,
      GameScreen(
        mode: GameMode.timed,
        sounds: const SilentSounds(),
        progress: Progress(settings.prefs),
        settings: settings,
      ),
    );
    final game = tester
        .widget<GameWidget<ColorFlowGame>>(
          find.byType(GameWidget<ColorFlowGame>),
        )
        .game!;
    expect(game.pace, 0.75);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('it is chosen in Settings and goes in the backup', (
    tester,
  ) async {
    final settings = await _settings();
    await _pump(tester, SettingsScreen(settings: settings));
    await tester.scrollUntilVisible(find.text('Relaxed'), 100);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Relaxed'));
    await tester.pump();
    expect(settings.gameSpeed, GameSpeed.relaxed);
    final backup = parseBackup(exportBackupJson(settings.prefs));
    expect(backup.data['setting_game_speed'], 'relaxed');
  });

  test('something unknown counts as full speed', () async {
    final settings = await _settings({'setting_game_speed': 'warp'});
    expect(settings.gameSpeed, GameSpeed.full);
    await settings.setSoundVolume(3);
    expect(settings.soundVolume, 1);
  });
}
