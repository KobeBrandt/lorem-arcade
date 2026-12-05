import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/hub/hub_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:lorem_arcade/ui/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Future<void> _pumpHub(WidgetTester tester, SharedPreferences prefs) async {
  tester.view.physicalSize = const Size(1080, 16000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: HubScreen(progress: Progress(prefs), settings: Settings(prefs)),
    ),
  );
  await tester.pumpAndSettle();
}

List<String> _cardTitles(WidgetTester tester) => [
  for (final card in tester.widgetList<HubCard>(find.byType(HubCard)))
    card.title,
];

/// Games on a fresh hub: every game but the secret ones.
final int _hubGames = HubGame.values.where((g) => !g.isSecret).length;

void main() {
  group('Just some games settings', () {
    test('off by default, every game counts', () async {
      final settings = Settings(await _prefs());
      expect(settings.justSome, isFalse);
      expect(settings.justSomeActive, isFalse);
      expect(HubGame.values.every(settings.inJustSome), isTrue);
    });

    test('on with no picks is not active yet', () async {
      final settings = Settings(await _prefs());
      await settings.setJustSome(true);
      expect(settings.justSomeActive, isFalse);
      expect(settings.inJustSome(HubGame.kings), isTrue);
    });

    test('on with picks keeps only the picked games', () async {
      final settings = Settings(await _prefs());
      await settings.setJustSome(true);
      await settings.setPicked(HubGame.kings, true);
      await settings.setPicked(HubGame.douse, true);
      expect(settings.justSomeActive, isTrue);
      expect(settings.inJustSome(HubGame.kings), isTrue);
      expect(settings.inJustSome(HubGame.shikaku), isFalse);
      expect(settings.pickedGames.toSet(), {HubGame.kings, HubGame.douse});
    });

    test('picks stay saved while the setting is off', () async {
      final settings = Settings(await _prefs());
      await settings.setJustSome(true);
      await settings.setPicked(HubGame.kings, true);
      await settings.setJustSome(false);
      expect(settings.justSomeActive, isFalse);
      expect(settings.isPicked(HubGame.kings), isTrue);
      await settings.setJustSome(true);
      expect(settings.justSomeActive, isTrue);
    });

    test('picking a hidden game shows it again', () async {
      final settings = Settings(await _prefs());
      await settings.setHidden(HubGame.kings, true);
      await settings.setPicked(HubGame.kings, true);
      expect(settings.isHidden(HubGame.kings), isFalse);
    });

    test('unpicking the last game turns the setting off', () async {
      final settings = Settings(await _prefs());
      await settings.setJustSome(true);
      await settings.setPicked(HubGame.kings, true);
      await settings.setPicked(HubGame.kings, false);
      expect(settings.justSome, isFalse);
    });
  });

  group('Just some games on the hub', () {
    testWidgets('the hub shows only the picked games', (tester) async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      await settings.setPicked(HubGame.kings, true);
      await settings.setPicked(HubGame.douse, true);
      await settings.setJustSome(true);
      await _pumpHub(tester, prefs);
      expect(_cardTitles(tester).toSet(), {'Kings', 'Douse'});
      expect(find.text('Just your 2 games'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Filter: All')), findsNothing);
    });

    testWidgets('a saved filter does not hide picked games', (tester) async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      await settings.setHubFilter(HubCategory.strategy);
      await settings.setPicked(HubGame.kings, true);
      await settings.setJustSome(true);
      await _pumpHub(tester, prefs);
      expect(_cardTitles(tester), ['Kings']);
    });

    testWidgets('Show all brings every game back', (tester) async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      await settings.setPicked(HubGame.kings, true);
      await settings.setJustSome(true);
      await _pumpHub(tester, prefs);
      await tester.tap(find.bySemanticsLabel('Show all games'));
      await tester.pumpAndSettle();
      expect(find.byType(HubCard), findsNWidgets(_hubGames));
      expect(Settings(prefs).isPicked(HubGame.kings), isTrue);
    });

    testWidgets('long-press removes a game from the list, not hides it', (
      tester,
    ) async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      await settings.setPicked(HubGame.kings, true);
      await settings.setPicked(HubGame.douse, true);
      await settings.setJustSome(true);
      await _pumpHub(tester, prefs);
      await tester.longPress(
        find.ancestor(of: find.text('Kings'), matching: find.byType(HubCard)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hide game'), findsNothing);
      await tester.tap(find.text('Remove from my games'));
      await tester.pumpAndSettle();
      final after = Settings(prefs);
      expect(after.isPicked(HubGame.kings), isFalse);
      expect(after.isHidden(HubGame.kings), isFalse);
      expect(_cardTitles(tester), ['Douse']);
    });

    testWidgets('removing the last game does not wake the cow', (tester) async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      await settings.setPicked(HubGame.kings, true);
      await settings.setJustSome(true);
      await _pumpHub(tester, prefs);
      await tester.longPress(
        find.ancestor(of: find.text('Kings'), matching: find.byType(HubCard)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from my games'));
      await tester.pumpAndSettle();
      expect(Progress(prefs).mooMunchUnlocked, isFalse);
      expect(find.byType(HubCard), findsNWidgets(_hubGames));
    });
  });

  group('Just some games in Settings', () {
    testWidgets('turning it on shows a check list to pick games', (
      tester,
    ) async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      tester.view.physicalSize = const Size(1080, 16000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: SettingsScreen(settings: settings)),
      );
      expect(find.byType(CheckboxListTile), findsNothing);
      await tester.tap(find.text('Just some games').last);
      await tester.pumpAndSettle();
      expect(settings.justSome, isTrue);
      expect(find.byType(CheckboxListTile), findsNWidgets(_hubGames));
      expect(find.text('Moo Munch'), findsNothing);
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Kings'));
      await tester.pumpAndSettle();
      expect(settings.isPicked(HubGame.kings), isTrue);
      expect(
        find.text('The home screen shows 1 of your games.'),
        findsOneWidget,
      );
    });
  });
}
