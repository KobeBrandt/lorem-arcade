import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/orientation_lock.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:lorem_arcade/ui/backgrounds.dart';
import 'package:lorem_arcade/ui/confirm_dialog.dart';
import 'package:lorem_arcade/ui/home_screen.dart';
import 'package:lorem_arcade/ui/about_section.dart';
import 'package:lorem_arcade/ui/settings_screen.dart';
import 'package:lorem_arcade/ui/stats_screen.dart';
import 'package:lorem_arcade/ui/themes_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/english.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  testWidgets('settings screen toggles sound', (tester) async {
    final settings = Settings(await _prefs());
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(settings: settings)),
    );
    expect(settings.sound, isTrue);
    await tester.tap(find.text('Sound'));
    await tester.pumpAndSettle();
    expect(settings.sound, isFalse);
  });

  testWidgets('settings screen opens the privacy policy', (tester) async {
    final settings = Settings(await _prefs());
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          settings: settings,
          openUrl: (url) async {
            opened.add(url);
            return true;
          },
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Privacy policy'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();
    expect(opened, [privacyPolicyUrl]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('settings screen shows the privacy URL when no browser opens', (
    tester,
  ) async {
    final settings = Settings(await _prefs());
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          settings: settings,
          openUrl: (_) async => throw Exception('no browser'),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Privacy policy'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('$privacyPolicyUrl'), findsOneWidget);
  });

  testWidgets('themes screen selects unlocked and ignores locked', (
    tester,
  ) async {
    // 30 stars: 10 levels with 3 stars each.
    final prefs = await _prefs({
      for (var i = 1; i <= 10; i++) 'stars_levels_$i': 3,
    });
    final settings = Settings(prefs);
    await tester.pumpWidget(
      MaterialApp(
        home: ThemesScreen(progress: Progress(prefs), settings: settings),
      ),
    );
    await tester.tap(find.text('Pastel'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(settings.theme, BlockTheme.standard);
    await tester.tap(find.text('Neon'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(settings.theme, BlockTheme.neon);
    // Locked themes show their cost.
    expect(find.text('75'), findsOneWidget);
    expect(find.text('150'), findsOneWidget);
  });

  testWidgets('themes screen shows blocks and backgrounds with locks', (
    tester,
  ) async {
    // 60 stars: Aurora (50) is open, Starfield (110) is locked.
    final prefs = await _prefs({
      for (var i = 1; i <= 20; i++) 'stars_levels_$i': 3,
    });
    final settings = Settings(prefs);
    await tester.pumpWidget(
      MaterialApp(
        home: ThemesScreen(progress: Progress(prefs), settings: settings),
      ),
    );
    expect(find.text('Next unlock at 75 stars.'), findsOneWidget);
    expect(find.text('Blocks'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Backgrounds'), 200);
    await tester.scrollUntilVisible(find.text('Starfield'), 200);
    await tester.pumpAndSettle();
    expect(find.text('110'), findsOneWidget);
    await tester.tap(find.text('Starfield'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(settings.backgroundTheme, BackgroundTheme.standard);
    await tester.scrollUntilVisible(find.text('Aurora'), -200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aurora'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(settings.backgroundTheme, BackgroundTheme.aurora);
    // Selected shows a check; Glow (no longer selected) does not.
    final auroraCard = find.ancestor(
      of: find.text('Aurora'),
      matching: find.byType(UnlockCard),
    );
    expect(
      find.descendant(
        of: auroraCard,
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsOneWidget,
    );
    final starfieldCard = find.ancestor(
      of: find.text('Starfield'),
      matching: find.byType(UnlockCard),
    );
    expect(
      find.descendant(
        of: starfieldCard,
        matching: find.byIcon(Icons.lock_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('glow background follows the unlocked selection', (tester) async {
    final prefs = await _prefs({'setting_background': 'grid'});
    final settings = Settings(prefs);
    var stars = 0;
    await tester.pumpWidget(
      BackgroundScope(
        settings: settings,
        stars: () => stars,
        child: const GlowBackground(),
      ),
    );
    AppBackground drawn() =>
        tester.widget<AppBackground>(find.byType(AppBackground));
    // Grid is saved but not unlocked: the default glow is drawn.
    expect(drawn().theme, BackgroundTheme.standard);
    stars = 600;
    await settings.selectBackground(BackgroundTheme.grid, stars);
    await tester.pump();
    expect(drawn().theme, BackgroundTheme.grid);
  });

  testWidgets('every background draws, moving or still', (tester) async {
    for (final background in BackgroundTheme.values) {
      for (final reduceMotion in [false, true]) {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: AppBackground(theme: background),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: background.title);
        if (reduceMotion) {
          // Nothing is left ticking with reduced motion.
          expect(tester.hasRunningAnimations, isFalse);
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  group('Leave dialog', () {
    test('asks only with progress and no result card', () {
      expect(
        leaveNeedsConfirm(status: GameStatus.playing, hasProgress: true),
        isTrue,
      );
      expect(
        leaveNeedsConfirm(status: GameStatus.stuck, hasProgress: true),
        isTrue,
      );
      expect(
        leaveNeedsConfirm(status: GameStatus.playing, hasProgress: false),
        isFalse,
      );
      expect(
        leaveNeedsConfirm(status: GameStatus.won, hasProgress: true),
        isFalse,
      );
      expect(
        leaveNeedsConfirm(status: GameStatus.failed, hasProgress: true),
        isFalse,
      );
    });

    test('level modes keep progress, runs end', () {
      expect(
        leaveMessage(englishTexts, GameMode.levels),
        'Your progress on this level is kept.',
      );
      expect(
        leaveMessage(englishTexts, GameMode.daily),
        'Your progress on this level is kept.',
      );
      expect(leaveMessage(englishTexts, GameMode.rush), 'This run will end.');
      expect(
        leaveMessage(englishTexts, GameMode.endless),
        'This run will end.',
      );
      expect(
        restartTitle(englishTexts, GameMode.levels),
        'Restart this level?',
      );
      expect(restartTitle(englishTexts, GameMode.endless), 'Skip this board?');
      expect(restartTitle(englishTexts, GameMode.rush), 'Start a new run?');
    });

    testWidgets('Leave returns true, Stay returns false', (tester) async {
      final results = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await showConfirmDialog(
                  context,
                  title: 'Leave this run?',
                  message: leaveMessage(englishTexts, GameMode.levels),
                  confirmLabel: 'Leave',
                  cancelLabel: 'Stay',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Leave this run?'), findsOneWidget);
      expect(find.text('Your progress on this level is kept.'), findsOneWidget);
      await tester.tap(find.text('Stay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(results, [false, true]);
      expect(find.text('Leave this run?'), findsNothing);
    });
  });

  group('Stats', () {
    testWidgets('empty state pops with Levels mode', (tester) async {
      final progress = Progress(await _prefs());
      GameMode? popped;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                popped = await Navigator.of(context).push<GameMode>(
                  MaterialPageRoute(
                    builder: (_) => StatsScreen(progress: progress),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Play a level to see your stats here.'), findsOneWidget);
      expect(find.text('Levels solved'), findsNothing);
      await tester.tap(find.text('Play Levels'));
      await tester.pumpAndSettle();
      expect(popped, GameMode.levels);
    });

    testWidgets('shows stats once something is played', (tester) async {
      final progress = Progress(await _prefs({'stars_levels_1': 3}));
      await tester.pumpWidget(
        MaterialApp(home: StatsScreen(progress: progress)),
      );
      expect(find.text('Levels solved'), findsOneWidget);
      expect(find.text('Play Levels'), findsNothing);
    });
  });

  group('Home', () {
    testWidgets('mode cards are one button with title and status', (
      tester,
    ) async {
      final today = DateTime.now();
      final prefs = await _prefs({'level': 4});
      final progress = Progress(prefs);
      await progress.saveGameState(GameMode.levels, const {'level': 4}, today);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(progress: progress, settings: Settings(prefs)),
        ),
      );
      expect(
        find.bySemanticsLabel('Levels, Level 4 · in progress'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Move limit, Level 1'), findsOneWidget);
      final node = tester.getSemantics(
        find.bySemanticsLabel('Move limit, Level 1'),
      );
      expect(node.flagsCollection.isButton, isTrue);
      handle.dispose();
    });
  });

  test('portrait only on phones', () {
    expect(orientationsFor(411), [DeviceOrientation.portraitUp]);
    expect(orientationsFor(800), DeviceOrientation.values);
  });
}
