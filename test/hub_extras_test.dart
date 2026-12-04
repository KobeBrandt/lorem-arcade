import 'package:material_ui/material_ui.dart';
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

/// Games on a fresh hub: every game but the secret Moo Munch.
final int _hubGames = HubGame.values.length - 1;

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

    test('search keeps titles that contain the words, case ignored', () {
      expect(arrangeHub(HubGame.values, query: '  ICE '), [HubGame.icePush]);
      expect(arrangeHub(HubGame.values, query: 'flow'), [
        HubGame.colorFlow,
        HubGame.digFlow,
      ]);
      expect(arrangeHub(HubGame.values, query: 'zzz'), isEmpty);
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
      // The chips scroll sideways; Strategy may start off screen.
      final strategy = find.bySemanticsLabel(RegExp('^Filter: Strategy'));
      await tester.ensureVisible(strategy);
      await tester.pumpAndSettle();
      await tester.tap(strategy);
      await tester.pumpAndSettle();
      expect(settings.hubFilter, HubCategory.strategy);
      expect(cardTitles(tester), [
        for (final g in HubGame.values)
          if (g.category == HubCategory.strategy) g.title,
      ]);
      final all = find.bySemanticsLabel(RegExp('^Filter: All'));
      await tester.ensureVisible(all);
      await tester.pumpAndSettle();
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.byType(HubCard), findsNWidgets(_hubGames));
    });

    testWidgets('the search field narrows the hub and can be cleared', (
      tester,
    ) async {
      final prefs = await _prefs();
      await pumpHub(tester, Progress(prefs), Settings(prefs));
      await tester.enterText(find.byType(TextField), 'tower');
      await tester.pumpAndSettle();
      expect(cardTitles(tester), ['Totter Tower']);
      await tester.enterText(find.byType(TextField), 'nothing like it');
      await tester.pumpAndSettle();
      expect(find.byType(HubCard), findsNothing);
      await tester.tap(find.text('Clear search').last);
      await tester.pumpAndSettle();
      expect(find.byType(HubCard), findsWidgets);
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
    });
  });
}
