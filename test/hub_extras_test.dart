import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

void main() {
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
      expect(find.byType(HubContinueCard), findsOneWidget);
    });

    testWidgets('continue card opens the last game at its level', (
      tester,
    ) async {
      final prefs = await _prefs({'level_gateDrop': 3});
      final progress = Progress(prefs);
      await pumpHub(tester, progress, Settings(prefs));
      expect(find.byType(HubContinueCard), findsNothing);

      await progress.markPlayed('gateDrop', DateTime(2026, 7, 7));
      await pumpHub(tester, progress, Settings(prefs));
      expect(find.byType(HubContinueCard), findsOneWidget);
      expect(frontierLevel(progress, HubGame.gateDrop), 3);
      expect(find.textContaining('Level 3'), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('^Continue Gate Drop')), findsOne);
    });
  });
}
