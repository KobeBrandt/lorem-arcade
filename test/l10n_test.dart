import 'dart:convert';
import 'dart:io';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_hints.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/duel_catalog.dart';
import 'package:lorem_arcade/arcade/how_to_play_card.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/l10n/l10n.dart';
import 'package:lorem_arcade/main.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/achievements_screen.dart';
import 'package:lorem_arcade/ui/arcade_mode_screen.dart';
import 'package:lorem_arcade/ui/home_screen.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:lorem_arcade/ui/settings_screen.dart';
import 'package:lorem_arcade/ui/star_road_screen.dart';
import 'package:lorem_arcade/ui/stats_screen.dart';
import 'package:lorem_arcade/ui/themes_screen.dart';
import 'package:lorem_arcade/ui/tutorial_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/finders.dart';

/// A small phone, very long so that lists build every row.
const Size _narrow = Size(360, 6000);

Map<String, String> _arb(String language) => {
  for (final MapEntry(:key, :value) in (jsonDecode(
    File('lib/l10n/app_$language.arb').readAsStringSync(),
  ) as Map<String, Object?>).entries)
    if (!key.startsWith('@')) key: value! as String,
};

final Map<String, String> _english = _arb('en');
final Map<String, String> _dutch = _arb('nl');

/// The values in [text], such as 'count' in '{count} taps'. The words of a
/// plural follow a name, as in 'other{taps}', so they do not count.
Set<String> _placeholders(String text) => {
  for (final match in RegExp(r'(?<!\w)\{(\w+)[},]').allMatches(text)) match[1]!,
};

/// English texts that must not show in Dutch: those with another
/// translation, except words that are also the translation of another text.
final Set<String> _onlyEnglish = {
  for (final MapEntry(:key, :value) in _english.entries)
    if (!value.contains('{') && _dutch[key] != value) value,
}..removeAll(_dutch.values);

Iterable<String> _shown(WidgetTester tester) => tester
    .widgetList<RichText>(find.byType(RichText))
    .map((text) => text.text.toPlainText());

void _narrowPhone(WidgetTester tester) {
  tester.view
    ..physicalSize = _narrow
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Shows [screen] in [locale], away from the hub.
Future<void> _show(WidgetTester tester, Locale locale, Widget screen) async {
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      locale: locale,
      localizationsDelegates: textDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Material(child: screen),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

Future<SharedPreferences> _prefs() {
  SharedPreferences.setMockInitialValues({
    'stars_total': 120,
    for (final game in ArcadeGame.values) ...{
      'game_level_${game.id}': 12,
      'game_stars_${game.id}': 30,
    },
  });
  return SharedPreferences.getInstance();
}

Map<String, Widget> _screens(SharedPreferences prefs) {
  final progress = Progress(prefs);
  final settings = Settings(prefs);
  const sounds = SilentSounds();
  return {
    'hub': HubScreen(progress: progress, settings: settings, sounds: sounds),
    'Color Flow': HomeScreen(
      progress: progress,
      settings: settings,
      sounds: sounds,
    ),
    'settings': SettingsScreen(settings: settings),
    'stats': StatsScreen(progress: progress),
    'star road': StarRoadScreen(progress: progress),
    'themes': ThemesScreen(
      progress: progress,
      settings: settings,
      sounds: sounds,
    ),
    for (final game in ArcadeGame.values)
      if (game.hasModes || game.hasDuel)
        'modes of ${game.title}': ArcadeModeScreen(
          game: game,
          progress: progress,
          settings: settings,
        ),
  };
}

/// Every How to play card of [game]: the general one with all its rules,
/// and one per rule.
List<Widget> _cards(ArcadeGame game) => [
  for (final rule in [null, ...game.hint.rules])
    HowToPlayCard(
      title: game.title,
      hint: game.hint,
      rule: rule,
      rules: rule == null ? game.hint.rules : const [],
      zooms: true,
      onDone: () {},
    ),
];

Future<void> _startApp(WidgetTester tester, Settings settings) async {
  await tester.pumpWidget(
    ColorFlowApp(
      progress: Progress(settings.prefs),
      settings: settings,
      sounds: const SilentSounds(),
    ),
  );
  await tester.pump();
}

void main() {
  group('Dutch texts', () {
    test('every text has a translation with the same values', () {
      expect(_dutch.keys, unorderedEquals(_english.keys));
      for (final MapEntry(:key, :value) in _english.entries) {
        expect(_dutch[key]!.trim(), isNotEmpty, reason: key);
        expect(_placeholders(_dutch[key]!), _placeholders(value), reason: key);
      }
    });

    testWidgets('the main screens have no English and fit 360 dp', (
      tester,
    ) async {
      _narrowPhone(tester);
      final screens = _screens(await _prefs());
      for (final MapEntry(:key, :value) in screens.entries) {
        await _show(tester, const Locale('nl'), value);
        expect(tester.takeException(), isNull, reason: key);
        expect(_shown(tester), isNotEmpty, reason: key);
        expect(
          _shown(tester).toSet().intersection(_onlyEnglish),
          isEmpty,
          reason: key,
        );
      }
    });

    testWidgets('every How to play card has no English and fits 360 dp', (
      tester,
    ) async {
      _narrowPhone(tester);
      final cards = [
        for (final game in ArcadeGame.values) ..._cards(game),
        for (final mode in GameMode.values)
          TutorialCard(mode: mode, onDone: () {}),
      ];
      final words = [
        for (final text in _onlyEnglish)
          if (text.contains(' ')) text,
      ];
      for (final card in cards) {
        await _show(tester, const Locale('nl'), card);
        expect(tester.takeException(), isNull);
        final shown = _shown(tester).join('\n');
        expect(words.where(shown.contains), isEmpty);
      }
    });
  });

  testWidgets('the achievements screen fits 360 dp in Dutch', (tester) async {
    _narrowPhone(tester);
    final progress = Progress(await _prefs());
    await _show(
      tester,
      const Locale('nl'),
      AchievementsScreen(progress: progress),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Prestaties'), findsOneWidget);
  });

  for (final result in const [
    ArcadeResult.won(2),
    ArcadeResult.lost('Geen zetten meer'),
  ]) {
    testWidgets('the card of a ${result.won ? 'win' : 'loss'} fits 360 dp', (
      tester,
    ) async {
      _narrowPhone(tester);
      tester.view.physicalSize = const Size(360, 640);
      final prefs = await _prefs();
      final level = ArcadeLevelScreen(
        game: ArcadeGame.beamBend,
        progress: Progress(prefs),
        settings: Settings(prefs),
      );
      await _show(tester, const Locale('nl'), level);
      final title = _shown(tester).contains('Begrepen')
          ? find.text('Begrepen')
          : null;
      if (title != null) await tester.tap(title);
      await tester.pump(const Duration(seconds: 1));
      final widget = tester.widget<GameWidget<ArcadeLevelGame>>(
        find.byType(GameWidget<ArcadeLevelGame>),
      );
      widget.game!.result.value = result;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(
        find.text(result.won ? 'Level voltooid' : 'Level niet gehaald'),
        findsOneWidget,
      );
      expect(_shown(tester).toSet().intersection(_onlyEnglish), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  }

  group('the language', () {
    testWidgets('follows the phone', (tester) async {
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      tester.platformDispatcher.localesTestValue = const [Locale('nl', 'BE')];
      await _startApp(tester, Settings(await _prefs()));
      expect(byTooltip('Instellingen'), findsOneWidget);
    });

    testWidgets('is English on a phone in another language', (tester) async {
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      tester.platformDispatcher.localesTestValue = const [Locale('fr')];
      await _startApp(tester, Settings(await _prefs()));
      expect(byTooltip('Settings'), findsOneWidget);
    });

    testWidgets('changes at once in Settings and is kept', (tester) async {
      _narrowPhone(tester);
      final settings = Settings(await _prefs());
      await _startApp(tester, settings);
      await tester.tap(byTooltip('Settings'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Nederlands'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Instellingen'), findsOneWidget);
      expect(Settings(settings.prefs).language, AppLanguage.dutch);
    });

    test('an unknown saved language counts as that of the phone', () async {
      SharedPreferences.setMockInitialValues({'setting_language': 'klingon'});
      final settings = Settings(await SharedPreferences.getInstance());
      expect(settings.language, AppLanguage.system);
      expect(localeOf(settings.language), isNull);
    });
  });
}
