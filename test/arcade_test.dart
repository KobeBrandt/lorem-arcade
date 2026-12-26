import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:lorem_arcade/ui/arcade_mode_screen.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:lorem_arcade/ui/level_picker.dart';
import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/english.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// The level picker pill under the title, showing 'Level [level]'.
Finder _levelPill(int level) => find.descendant(
  of: find.byKey(const ValueKey('levelPicker')),
  matching: find.text('Level $level'),
);

void main() {
  group('Progress for hub games', () {
    test('levels and best stars per game; stars count in the total', () async {
      final progress = Progress(await _prefs({'stars_levels_1': 2}));
      expect(progress.gameLevel('beadBelt'), 1);
      await progress.setGameLevel('beadBelt', 4);
      expect(progress.gameLevel('beadBelt'), 4);
      expect(progress.gameLevel('gateDrop'), 1);

      await progress.recordGameStars('beadBelt', 1, 2);
      await progress.recordGameStars('beadBelt', 1, 1); // keeps the best
      await progress.recordGameStars('beadBelt', 2, 3);
      await progress.recordGameStars('cogClash', 1, 1);
      expect(progress.gameLevelStars('beadBelt', 1), 2);
      expect(progress.gameStars('beadBelt'), 5);
      expect(progress.gameStars('cogClash'), 1);
      expect(progress.totalStars, 2 + 5 + 1);
    });
  });

  testWidgets('hub shows Color Flow and every hub game as one button', (
    tester,
  ) async {
    final prefs = await _prefs({'level_gateDrop': 3, 'stars_gateDrop_1': 3});
    // A tall phone, so every card is built.
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: HubScreen(progress: Progress(prefs), settings: Settings(prefs)),
      ),
    );
    expect(find.bySemanticsLabel('Color Flow, Level 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Bead Belt, Level 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Cog Clash, Level 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Gate Drop, Level 3 · 3 ★'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a won level saves stars and the next level', (tester) async {
    final prefs = await _prefs();
    final progress = Progress(prefs);
    await tester.pumpWidget(
      MaterialApp(
        home: ArcadeLevelScreen(
          game: ArcadeGame.beadBelt,
          progress: progress,
          settings: Settings(prefs),
        ),
      ),
    );
    await tester.pump();
    expect(_levelPill(1), findsOneWidget);
    final game = tester
        .widget<GameWidget<ArcadeLevelGame>>(
          find.byType(GameWidget<ArcadeLevelGame>),
        )
        .game!;
    game.result.value = const ArcadeResult.won(2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(progress.gameLevelStars('beadBelt', 1), 2);
    expect(progress.gameLevel('beadBelt'), 2);
    expect(find.text('Next level'), findsOneWidget);
    await tester.tap(find.text('Next level'));
    await tester.pump();
    expect(_levelPill(2), findsOneWidget);
  });

  testWidgets('a win under 3 stars offers to play the level again', (
    tester,
  ) async {
    final prefs = await _prefs();
    final progress = Progress(prefs);
    await tester.pumpWidget(
      MaterialApp(
        home: ArcadeLevelScreen(
          game: ArcadeGame.beadBelt,
          progress: progress,
          settings: Settings(prefs),
        ),
      ),
    );
    await tester.pump();
    ArcadeLevelGame game() => tester
        .widget<GameWidget<ArcadeLevelGame>>(
          find.byType(GameWidget<ArcadeLevelGame>),
        )
        .game!;
    game().result.value = const ArcadeResult.won(2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Home'), findsOneWidget);
    await tester.tap(find.text('Play again'));
    await tester.pump();
    expect(_levelPill(1), findsOneWidget);
    expect(find.text('Play again'), findsNothing);

    game().result.value = const ArcadeResult.won(3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(progress.gameLevelStars('beadBelt', 1), 3);
    expect(find.text('Play again'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  test(
    'winning or skipping an earlier level never lowers the level reached',
    () async {
      final progress = Progress(await _prefs({'level_beadBelt': 5}));
      await progress.reachGameLevel('beadBelt', 3);
      expect(progress.gameLevel('beadBelt'), 5);
      await progress.reachGameLevel('beadBelt', 6);
      expect(progress.gameLevel('beadBelt'), 6);
    },
  );

  testWidgets('the level picker plays an earlier level again', (tester) async {
    final prefs = await _prefs({
      'level_beadBelt': 5,
      'stars_beadBelt_2': 2,
      'hint_seen_beadBelt': true,
    });
    final progress = Progress(prefs);
    await tester.pumpWidget(
      MaterialApp(
        home: ArcadeLevelScreen(
          game: ArcadeGame.beadBelt,
          progress: progress,
          settings: Settings(prefs),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(_levelPill(5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LevelPicker), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(LevelPicker), matching: find.text('2')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_levelPill(2), findsOneWidget);

    tester
        .widget<GameWidget<ArcadeLevelGame>>(
          find.byType(GameWidget<ArcadeLevelGame>),
        )
        .game!
        .result
        .value = const ArcadeResult.won(
      3,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(progress.gameLevelStars('beadBelt', 2), 3);
    expect(progress.gameLevel('beadBelt'), 5);
  });

  testWidgets('three losses in a row offer to skip the level', (tester) async {
    final prefs = await _prefs({'hint_seen_beadBelt': true});
    final progress = Progress(prefs);
    await tester.pumpWidget(
      MaterialApp(
        home: ArcadeLevelScreen(
          game: ArcadeGame.beadBelt,
          progress: progress,
          settings: Settings(prefs),
        ),
      ),
    );
    await tester.pump();
    Future<void> lose() async {
      tester
          .widget<GameWidget<ArcadeLevelGame>>(
            find.byType(GameWidget<ArcadeLevelGame>),
          )
          .game!
          .result
          .value = const ArcadeResult.lost(
        'Belt full',
      );
      await tester.pump();
      await tester.pump(ArcadeLevelScreen.lossTime);
      await tester.pump(const Duration(milliseconds: 500));
    }

    for (var i = 0; i < skipAfterFails - 1; i++) {
      await lose();
      expect(find.text('Skip level'), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pump();
    }
    await lose();
    expect(find.text('Skip level'), findsOneWidget);
    await tester.tap(find.text('Skip level'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_levelPill(2), findsOneWidget);
    expect(progress.gameLevel('beadBelt'), 2);
    expect(progress.gameLevelStars('beadBelt', 1), 0);
  });

  test('ArcadeResult clamps stars and marks losses', () {
    expect(const ArcadeResult.won(5).stars, 3);
    expect(const ArcadeResult.won(0).stars, 1);
    expect(const ArcadeResult.lost('Belt full').won, isFalse);
  });

  group('Zen', () {
    test('every real-time game has Zen and a mode list, no other game', () {
      for (final game in ArcadeGame.values) {
        final setup = ArcadeSetup(
          level: 1,
          style: const BlockStyle(palette: AppColors.blocks),
          haptics: false,
        );
        final realTime = game.create(setup).isRealTime;
        expect(game.hasZen, realTime, reason: game.name);
        expect(
          zenRule(englishTexts, game).isNotEmpty,
          realTime,
          reason: game.name,
        );
        if (realTime) expect(game.hasModes, isTrue, reason: game.name);
      }
    });

    testWidgets('a Zen win saves nothing and offers the next level', (
      tester,
    ) async {
      final prefs = await _prefs({'hint_seen_spokeSpin': true});
      final progress = Progress(prefs);
      Map<String, Object?> saved() => {
        for (final key in prefs.getKeys()) key: prefs.get(key),
      };
      final before = saved();
      await tester.pumpWidget(
        MaterialApp(
          home: ArcadeLevelScreen(
            game: ArcadeGame.spokeSpin,
            progress: progress,
            settings: Settings(prefs),
            zen: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(ZenMarker), findsOneWidget);
      ArcadeLevelGame game() => tester
          .widget<GameWidget<ArcadeLevelGame>>(
            find.byType(GameWidget<ArcadeLevelGame>),
          )
          .game!;
      expect(game().setup.zen, isTrue);
      game().result.value = const ArcadeResult.won(3);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Level cleared'), findsOneWidget);
      expect(saved(), before);
      expect(progress.gameLevel('spokeSpin'), 1);
      expect(progress.gameStars('spokeSpin'), 0);
      await tester.tap(find.text('Next level'));
      await tester.pump();
      expect(_levelPill(2), findsOneWidget);
      expect(game().setup.zen, isTrue);
      expect(saved(), before);
    });

    testWidgets('the mode list of a game without endless offers Zen', (
      tester,
    ) async {
      final prefs = await _prefs({'hint_seen_bankShot': true});
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ArcadeModeScreen(
            game: ArcadeGame.bankShot,
            progress: Progress(prefs),
            settings: Settings(prefs),
          ),
        ),
      );
      expect(find.text('Levels'), findsOneWidget);
      expect(find.text('Endless'), findsNothing);
      expect(find.text('Zen'), findsOneWidget);
      await tester.tap(find.text('Zen'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ZenMarker), findsOneWidget);
    });
  });
}
