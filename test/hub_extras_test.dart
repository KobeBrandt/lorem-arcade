import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/hub/daily_three.dart';
import 'package:lorem_arcade/hub/hub_arrange.dart';
import 'package:lorem_arcade/hub/hub_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// Starts the Daily 3 of [day] and wins every pick at its target level.
Future<void> _winAll(Progress p, DateTime day) async {
  final picks = await DailyThree.ensure(p, day);
  for (final pick in picks) {
    await p.noteDailyThreeWin(pick.game.id, pick.level, day);
  }
}

void main() {
  group('Daily 3 picks', () {
    test('same date gives the same three different games', () {
      final day = DateTime(2026, 12, 4);
      final a = DailyThree.pick(day);
      final b = DailyThree.pick(DateTime(2026, 12, 4, 23, 59));
      expect(a, b);
      expect(a.toSet(), hasLength(3));
    });

    test('never picks Moo Munch and changes from day to day', () {
      final seen = <List<HubGame>>{};
      for (var d = 0; d < 60; d++) {
        final picks = DailyThree.pick(DateTime(2026, 1, 1 + d));
        expect(picks, isNot(contains(HubGame.mooMunch)));
        expect(picks.toSet(), hasLength(3));
        seen.add(picks);
      }
      // Not one fixed set: many different days come out.
      expect(seen.length, greaterThan(30));
    });

    test('skips hidden games unless fewer than three are left', () {
      final day = DateTime(2026, 3, 9);
      final hidden = DailyThree.pick(day).toSet();
      final picks = DailyThree.pick(day, hidden: hidden);
      expect(picks.toSet().intersection(hidden), isEmpty);

      final almostAll = {...HubGame.values}
        ..removeAll([HubGame.kings, HubGame.douse]);
      expect(DailyThree.pool(hidden: almostAll), hasLength(24));
    });

    test('targets are the level reached when the day starts', () async {
      final p = Progress(await _prefs());
      final day = DateTime(2026, 5, 5);
      for (final game in DailyThree.pick(day)) {
        if (game.arcade == null) {
          await p.setLevel(GameMode.levels, 7);
        } else {
          await p.setGameLevel(game.id, 7);
        }
      }
      final picks = await DailyThree.ensure(p, day);
      expect(picks.map((p) => p.level), [7, 7, 7]);
      // Saved for the day: hiding or progress later changes nothing.
      expect(await DailyThree.ensure(p, day, hidden: {picks.first.game}), [
        ...picks,
      ]);
    });
  });

  group('Daily 3 progress', () {
    test('wins below the target or in other games do not count', () async {
      final p = Progress(await _prefs());
      final day = DateTime(2026, 5, 5);
      await p.startDailyThree(day, [('gateDrop', 4), ('kings', 2)]);
      await p.noteDailyThreeWin('gateDrop', 3, day);
      await p.noteDailyThreeWin('shikaku', 9, day);
      expect(p.dailyThreeDone(day), isEmpty);
      await p.noteDailyThreeWin('gateDrop', 5, day);
      expect(p.dailyThreeDone(day), {'gateDrop'});
      // A win another day does not count for this one.
      await p.noteDailyThreeWin('kings', 2, DateTime(2026, 5, 6));
      expect(p.dailyThreeComplete(day), isFalse);
    });

    test('recordGameStars and Color Flow levels check picks off', () async {
      final p = Progress(await _prefs());
      final day = DateTime(2026, 5, 5);
      p.clock = () => day;
      await p.startDailyThree(day, [
        ('gateDrop', 1),
        (Progress.colorFlowId, 3),
        ('kings', 1),
      ]);
      await p.recordGameStars('gateDrop', 1, 2);
      await p.recordStars(GameMode.moves, 3, 3); // not the Levels mode
      expect(p.dailyThreeDone(day), {'gateDrop'});
      await p.recordStars(GameMode.levels, 3, 1);
      await p.recordGameStars('kings', 1, 3);
      expect(p.dailyThreeComplete(day), isTrue);
      expect(p.dailyThreeStreak(day), 1);
    });

    test('streak: same day once, next day grows, missed day resets', () async {
      final p = Progress(await _prefs());
      final d1 = DateTime(2026, 2, 27);
      await _winAll(p, d1);
      expect(p.dailyThreeStreak(d1), 1);
      // Winning again the same day does not add.
      await _winAll(p, d1);
      expect(p.dailyThreeStreak(d1), 1);

      // Next day: still shown, then grows (across a month end).
      final d2 = DateTime(2026, 2, 28);
      final d3 = DateTime(2026, 3, 1);
      await _winAll(p, d2);
      await _winAll(p, d3);
      expect(p.dailyThreeStreak(d3), 3);
      expect(p.dailyThreeStreak(DateTime(2026, 3, 2)), 3);

      // A missed day shows 0 and the next win starts over.
      final d5 = DateTime(2026, 3, 3);
      expect(p.dailyThreeStreak(d5), 0);
      await _winAll(p, d5);
      expect(p.dailyThreeStreak(d5), 1);
      expect(p.dailyThreeLongestStreak, 3);
    });
  });

  group('favorites and filter', () {
    test('favorites come first, both groups keep the sort', () {
      const sorted = [
        HubGame.colorFlow,
        HubGame.beadBelt,
        HubGame.cogClash,
        HubGame.kings,
      ];
      expect(arrangeHub(sorted, favorites: {HubGame.kings, HubGame.beadBelt}), [
        HubGame.beadBelt,
        HubGame.kings,
        HubGame.colorFlow,
        HubGame.cogClash,
      ]);
    });

    test('filter keeps one kind, favorites still first', () {
      final shown = arrangeHub(
        HubGame.values,
        favorites: {HubGame.kings},
        filter: HubCategory.puzzle,
      );
      expect(shown.first, HubGame.kings);
      expect(shown.every((g) => g.category == HubCategory.puzzle), isTrue);
      expect(shown, contains(HubGame.colorFlow));
      expect(shown, isNot(contains(HubGame.gateDrop)));
    });

    test('every kind has games', () {
      for (final category in HubCategory.values) {
        expect(HubGame.values.where((g) => g.category == category), isNotEmpty);
      }
    });

    test('favorites and filter are saved', () async {
      final prefs = await _prefs();
      final s = Settings(prefs);
      await s.setFavorite(HubGame.douse, true);
      await s.setHubFilter(HubCategory.arcade);
      final reloaded = Settings(prefs);
      expect(reloaded.favorites, {HubGame.douse});
      expect(reloaded.isFavorite(HubGame.douse), isTrue);
      expect(reloaded.hubFilter, HubCategory.arcade);
      await reloaded.setFavorite(HubGame.douse, false);
      await reloaded.setHubFilter(null);
      expect(reloaded.favorites, isEmpty);
      expect(reloaded.hubFilter, isNull);
    });

    test('continue picks the most recently played game', () {
      final times = {
        HubGame.kings: DateTime(2026, 1, 2),
        HubGame.douse: DateTime(2026, 1, 3),
      };
      expect(continueGame(HubGame.values, (g) => times[g]), HubGame.douse);
      expect(continueGame([HubGame.kings], (g) => times[g]), HubGame.kings);
      expect(continueGame(HubGame.values, (_) => null), isNull);
    });
  });

  group('hub screen', () {
    Future<void> pumpHub(
      WidgetTester tester,
      Progress progress,
      Settings settings,
    ) async {
      tester.view.physicalSize = const Size(1080, 16000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: HubScreen(progress: progress, settings: settings),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<String> cardTitles(WidgetTester tester) => [
      for (final card in tester.widgetList<HubCard>(find.byType(HubCard)))
        card.title,
    ];

    testWidgets('long-press star moves a game to the top', (tester) async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      await pumpHub(tester, Progress(prefs), settings);
      final kings = find.ancestor(
        of: find.text('Kings'),
        matching: find.byType(HubCard),
      );
      await tester.longPress(kings);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to favorites'));
      await tester.pumpAndSettle();
      expect(settings.isFavorite(HubGame.kings), isTrue);
      expect(cardTitles(tester).first, 'Kings');
      expect(
        find.bySemanticsLabel(RegExp(r'^Kings, .*favorite$')),
        findsOneWidget,
      );
    });

    testWidgets('filter chips narrow the hub', (tester) async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      await pumpHub(tester, Progress(prefs), settings);
      await tester.tap(find.bySemanticsLabel('Filter: Strategy'));
      await tester.pumpAndSettle();
      expect(settings.hubFilter, HubCategory.strategy);
      expect(cardTitles(tester), [
        for (final g in HubGame.values)
          if (g.category == HubCategory.strategy) g.title,
      ]);
      await tester.tap(find.bySemanticsLabel('Filter: All'));
      await tester.pumpAndSettle();
      expect(find.byType(HubCard), findsNWidgets(24));
    });

    testWidgets('small screen with large text does not overflow', (
      tester,
    ) async {
      final prefs = await _prefs();
      final progress = Progress(prefs);
      await progress.markPlayed('mergeMuster', DateTime(2026, 1, 1));
      final settings = Settings(prefs);
      await settings.setFavorite(HubGame.totterTower, true);
      tester.view.physicalSize = const Size(320, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final view in HubView.values) {
        await settings.setHubView(view);
        await tester.pumpWidget(
          MaterialApp(
            home: HubScreen(progress: progress, settings: settings),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.byType(DailyThreeCard), findsOneWidget);
      expect(find.byType(HubContinueCard), findsOneWidget);
    });

    testWidgets('continue card and Daily 3 card', (tester) async {
      final prefs = await _prefs();
      final progress = Progress(prefs);
      final day = DateTime(2026, 7, 7, 10);
      progress.clock = () => day;
      await pumpHub(tester, progress, Settings(prefs));
      expect(find.byType(HubContinueCard), findsNothing);
      expect(find.byType(DailyThreeCard), findsOneWidget);
      expect(find.text('No streak yet'), findsOneWidget);
      final picks = DailyThree.load(progress, DateTime(2026, 7, 7))!;
      expect(picks.map((p) => p.game), DailyThree.pick(day));

      // Win all three: checks and a streak.
      for (final pick in picks) {
        await progress.noteDailyThreeWin(pick.game.id, pick.level);
      }
      await progress.markPlayed('gateDrop', day);
      await pumpHub(tester, progress, Settings(prefs));
      expect(find.text('1-day streak'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(3));
      expect(find.bySemanticsLabel(RegExp('^Continue Gate Drop')), findsOne);
    });
  });
}
