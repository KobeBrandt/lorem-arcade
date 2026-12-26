import 'package:flame/game.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:lorem_arcade/ui/hud.dart';
import 'package:lorem_arcade/ui/tutorial_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/finders.dart';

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

void _phone(WidgetTester tester, Size size, double textScale) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Ends the level on screen as won.
Future<void> _win(WidgetTester tester, ColorFlowGame game) async {
  game.onWon!(const LevelResult(taps: 10, solutionLength: 10, seconds: 20));
  // The game itself still plays and would say so.
  game.pauseEngine();
  final hud = game.hud.value;
  game.hud.value = HudState(
    level: hud.level,
    loopCount: hud.loopCount,
    loopCapacity: hud.loopCapacity,
    status: GameStatus.won,
    blockedTaps: hud.blockedTaps,
  );
  game.overlays.add('won');
  await _settle(tester);
}

void main() {
  /// Frames the screen draws in 3 seconds.
  Future<int> frames(WidgetTester tester) async {
    var count = 0;
    for (var i = 0; i < 30; i++) {
      if (tester.binding.hasScheduledFrame) count++;
      await tester.pump(const Duration(milliseconds: 100));
    }
    return count;
  }

  group('drawing', () {
    for (final mode in GameMode.values) {
      final clock = mode == GameMode.timed || mode == GameMode.rush;
      testWidgets(
        '${mode.title} ${clock ? 'goes on' : 'stops'} without a touch',
        (tester) async {
          final game = await _open(tester, mode);
          // Counts from the last block of a belt-full start that landed.
          var quiet = 0;
          for (var i = 0; i < 600 && quiet < 130; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            quiet = game.isSettled ? quiet + 1 : 0;
          }
          final moves = clock || !game.isSettled;
          expect(await frames(tester), moves ? greaterThan(0) : 0);
          _play(game);
          await tester.pump();
          expect(tester.binding.hasScheduledFrame, isTrue);
          await tester.pumpWidget(const SizedBox());
        },
        semanticsEnabled: false,
      );
    }

    testWidgets('stops behind a result card and goes on after Retry', (
      tester,
    ) async {
      final game = await _open(tester, GameMode.moves);
      game.status = GameStatus.failed;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(await frames(tester), 0);
      expect(game.paused, isTrue);
      game.retryLevel();
      expect(game.paused, isFalse);
    }, semanticsEnabled: false);
  });

  group('the win card', () {
    testWidgets('names a new mastery tier and achievement', (tester) async {
      final game = await _open(
        tester,
        GameMode.levels,
        saved: {
          'level': 14,
          for (var level = 1; level <= 13; level++) 'stars_levels_$level': 3,
        },
      );
      await _win(tester, game);
      expect(find.textContaining('Silver mastery!'), findsOneWidget);
      expect(find.textContaining('Achievement unlocked: '), findsOneWidget);
    });

    testWidgets('says nothing extra when nothing is new', (tester) async {
      final game = await _open(
        tester,
        GameMode.levels,
        saved: {
          'level': 14,
          for (var level = 1; level <= 14; level++) 'stars_levels_$level': 3,
        },
      );
      await _win(tester, game);
      expect(find.text('Every tube is sorted.'), findsOneWidget);
    });
  });

  group('the top bar', () {
    for (final mode in GameMode.values) {
      testWidgets('of ${mode.title} fits with large text', (tester) async {
        _phone(tester, const Size(360, 800), 2);
        final levelKey = mode == GameMode.levels
            ? 'level'
            : 'level_${mode.name}';
        final game = await _open(
          tester,
          mode,
          saved: {if (mode.hasLevels) levelKey: 20},
        );
        expect(tester.takeException(), isNull);
        final title = switch (mode) {
          GameMode.daily => weekdayNames[DateTime.now().weekday - 1],
          GameMode.endless => 'Board 1',
          GameMode.rush => 'Rush',
          _ => 'Level 20',
        };
        final text = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.byType(Hud), matching: find.text(title)),
        );
        expect(text.didExceedMaxLines, isFalse);
        final restart = tester.getRect(find.byType(RoundIconButton).last);
        expect(restart.right, lessThanOrEqualTo(360));
        expect(
          tester.getRect(find.text(title)).right,
          lessThan(tester.getRect(find.byType(RoundIconButton).at(1)).left),
        );
        // Wide enough for the shapes on the blocks.
        expect(game.tubeTapRect(0).height, greaterThan(150));
      });

      testWidgets('of ${mode.title} opens the rules by touch', (tester) async {
        final game = await _open(tester, mode);
        if (mode.isRealTime) {
          final pause = byTooltip('Pause');
          expect(tester.getSize(pause), const Size(48, 48));
          await tester.tap(pause);
          await tester.pump();
          expect(find.text('Paused'), findsOneWidget);
          await tester.tap(find.text('How to play'));
        } else {
          await tester.tap(byTooltip('How to play'));
        }
        await tester.pump();
        expect(find.text(tutorialText(mode)), findsOneWidget);
        expect(game.isPaused, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(find.text(tutorialText(mode)), findsNothing);
        expect(game.isPaused, mode.isRealTime);
        if (!mode.isRealTime) return;
        await tester.tap(find.text('Resume'));
        await tester.pump();
        expect(game.isPaused, isFalse);
      });
    }

    testWidgets('says the time at set moments only', (tester) async {
      final handle = tester.ensureSemantics();
      final game = await _open(tester, GameMode.timed);
      tester.takeAnnouncements();
      while (game.hud.value.secondsLeft! > 1) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(
        [for (final said in tester.takeAnnouncements()) said.message],
        ['60 seconds left', '30 seconds left', '10 seconds left'],
      );
      expect(find.bySemanticsLabel('0:01'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Loop \d of 3$')), findsOneWidget);
      handle.dispose();
    });
  });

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
