import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/daily_puzzle.dart';
import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/arcade_mode_screen.dart';
import 'package:lorem_arcade/ui/day_list_screen.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:lorem_arcade/ui/home_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/english.dart';

Future<SharedPreferences> _prefs() {
  SharedPreferences.setMockInitialValues({
    for (final mode in GameMode.values) 'tutorial_seen_${mode.name}': true,
    'hint_seen_kings': true,
  });
  return SharedPreferences.getInstance();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  test('the date alone picks the level', () {
    final day = DateTime(2026, 12, 26);
    // Fixed: another number would change the puzzle between versions.
    expect(ArcadeGame.kings.dailyLevel(day), 20);
    expect(ArcadeGame.kings.dailyLevel(day.add(const Duration(hours: 23))), 20);
  });

  test('16 days in a row give 16 levels from 9 to 24', () {
    expect(
      {
        for (var d = 1; d <= 16; d++)
          ArcadeGame.kings.dailyLevel(DateTime(2026, 3, 20 + d)),
      },
      {for (var level = 9; level <= 24; level++) level},
    );
  });

  testWidgets('the list goes back one calendar day at a time', (tester) async {
    DateTime? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: DayListScreen(
          title: 'Daily puzzles',
          today: DateTime(2026, 3, 30, 23, 30),
          starsOf: (day) => day.day == 29 ? 2 : 0,
          onOpen: (day) async => opened = day,
        ),
      ),
    );
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('29 March 2026'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('2 of 3 stars')), findsOneWidget);
    await tester.tap(find.text('28 March 2026'));
    expect(opened, DateTime(2026, 3, 28));
  });

  testWidgets('the oldest day is 1 January 2024', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DayListScreen(
          title: 'Daily puzzles',
          today: DateTime(2024, 1, 3),
          onOpen: (_) async {},
        ),
      ),
    );
    expect(find.text('1 January 2024'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(3));
  });

  testWidgets('Kings opens the puzzle of an earlier day', (tester) async {
    final prefs = await _prefs();
    await tester.pumpWidget(
      MaterialApp(
        home: ArcadeModeScreen(
          game: ArcadeGame.kings,
          progress: Progress(prefs),
          settings: Settings(prefs),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Daily puzzle'), 100);
    await _settle(tester);
    await tester.tap(find.text('Daily puzzle'), warnIfMissed: false);
    await _settle(tester);
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day - 2);
    await tester.tap(find.text(englishTexts.dayName(day)));
    await _settle(tester);
    final game = tester
        .widget<GameWidget<ArcadeLevelGame>>(
          find.byType(GameWidget<ArcadeLevelGame>),
        )
        .game!;
    expect(game.setup.level, ArcadeGame.kings.dailyLevel(day));
    expect(find.text(englishTexts.dayName(day)), findsOneWidget);
    game.result.value = const ArcadeResult.won(3);
    await _settle(tester);
    expect(Progress(prefs).gameLevel('kings'), 1);
  });

  testWidgets('Color Flow lists the earlier days', (tester) async {
    final prefs = await _prefs();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          progress: Progress(prefs),
          settings: Settings(prefs),
          sounds: const SilentSounds(),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Earlier days'), 100);
    await _settle(tester);
    await tester.tap(find.text('Earlier days'));
    await _settle(tester);
    expect(find.byType(DayListScreen), findsOneWidget);
  });

  testWidgets('an earlier day saves its stars and leaves today alone', (
    tester,
  ) async {
    final prefs = await _prefs();
    final progress = Progress(prefs);
    final today = DateTime.now();
    await progress.saveGameState(GameMode.daily, {'a': 1}, today);
    final day = DateTime(2026, 2, 3);
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          mode: GameMode.daily,
          earlierDay: day,
          progress: progress,
          settings: Settings(prefs),
          sounds: const SilentSounds(),
        ),
      ),
    );
    await _settle(tester);
    final game = tester
        .widget<GameWidget<ColorFlowGame>>(
          find.byType(GameWidget<ColorFlowGame>),
        )
        .game!;
    expect(game.initialLevel, dailyLevelFor(day));
    expect(game.seed, dayKey(day));
    game.onWon!(const LevelResult(taps: 9, solutionLength: 9, seconds: 30));
    await _settle(tester);
    await tester.pumpWidget(const SizedBox());
    expect(progress.dailyStars(day), 3);
    expect(progress.bestTime(GameMode.daily), 30);
    expect(progress.dailySolved(day), isFalse);
    expect(progress.dailySolved(today), isFalse);
    expect(progress.savedState(GameMode.daily, today), {'a': 1});
  });
}
