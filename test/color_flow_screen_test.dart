import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

ColorFlowGame _gameOf(WidgetTester tester) => tester
    .widget<GameWidget<ColorFlowGame>>(find.byType(GameWidget<ColorFlowGame>))
    .game!;

/// Waits until the level is built and its tubes have slid in.
Future<void> _settle(WidgetTester tester) async {
  final game = _gameOf(tester);
  for (var i = 0; i < 100 && game.status == GameStatus.loading; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Opens [mode] over an empty page, with the rules already seen.
Future<ColorFlowGame> _open(
  WidgetTester tester,
  GameMode mode, {
  Map<String, Object> saved = const {},
}) async {
  SharedPreferences.setMockInitialValues({
    'tutorial_seen_${mode.name}': true,
    ...saved,
  });
  final prefs = await SharedPreferences.getInstance();
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(navigatorKey: navigator, home: const SizedBox()),
  );
  navigator.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => GameScreen(
        mode: mode,
        progress: Progress(prefs),
        settings: Settings(prefs),
        sounds: const SilentSounds(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await _settle(tester);
  return _gameOf(tester);
}

/// Taps the first tube that takes a tap.
void _play(ColorFlowGame game) {
  final before = game.taps;
  for (var i = 0; i < game.tubeCount && game.taps == before; i++) {
    game.tapTube(i);
  }
  expect(game.taps, before + 1);
}

Future<void> _pick(WidgetTester tester, int from, int to) async {
  await tester.tap(find.text('Level $from'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.text('$to'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  final confirm = find.widgetWithText(InkWell, 'Play level $to');
  if (confirm.evaluate().isNotEmpty) {
    await tester.tap(confirm.last);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  await _settle(tester);
}

void main() {
  group('the unfinished level', () {
    testWidgets('goes on when it is picked again', (tester) async {
      final game = await _open(tester, GameMode.levels, saved: {'level': 9});
      _play(game);
      await _pick(tester, 9, 2);
      expect((game.level, game.taps), (2, 0));
      await _pick(tester, 2, 9);
      expect((game.level, game.taps), (9, 1));
    });

    testWidgets('goes on when Continue reaches it', (tester) async {
      final game = await _open(tester, GameMode.levels, saved: {'level': 3});
      _play(game);
      await _pick(tester, 3, 2);
      await game.nextLevel();
      await _settle(tester);
      expect((game.level, game.taps), (3, 1));
      game.retryLevel();
      expect(game.taps, 0);
    });

    testWidgets('starts over when it is picked while it plays', (tester) async {
      final game = await _open(tester, GameMode.levels, saved: {'level': 3});
      _play(game);
      await _pick(tester, 3, 2);
      await _pick(tester, 2, 3);
      await _pick(tester, 3, 3);
      expect((game.level, game.taps), (3, 0));
    });
  });
}
