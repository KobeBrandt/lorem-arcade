import 'dart:ui' as ui;

import 'package:flame/game.dart' show Vector2;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/bolt_out/bolt_out_game.dart';
import 'package:lorem_arcade/games/isle_link/isle_link_game.dart';
import 'package:lorem_arcade/hub/hub_game.dart';
import 'package:lorem_arcade/main.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/achievements_screen.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:lorem_arcade/ui/color_symbol.dart';
import 'package:lorem_arcade/ui/focus_ring.dart';
import 'package:lorem_arcade/ui/home_screen.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:lorem_arcade/ui/level_complete_screen.dart';
import 'package:lorem_arcade/ui/settings_screen.dart';
import 'package:lorem_arcade/ui/star_road_screen.dart';
import 'package:lorem_arcade/ui/stats_screen.dart';
import 'package:lorem_arcade/ui/themes_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/finders.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void _window(WidgetTester tester, Size size) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
}

Future<void> _app(WidgetTester tester, SharedPreferences prefs) async {
  _window(tester, const Size(412, 915));
  await tester.pumpWidget(
    ColorFlowApp(
      progress: Progress(prefs),
      settings: Settings(prefs),
      sounds: const SilentSounds(),
    ),
  );
  await tester.pumpAndSettle();
}

Rect? _ring(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.foregroundPainter)
    .whereType<FocusRingPainter>()
    .single
    .target
    .value;

Map<String, Widget Function(Progress, Settings)> _pages() => {
  'Settings': (progress, settings) => SettingsScreen(settings: settings),
  'Themes': (progress, settings) => ThemesScreen(
    progress: progress,
    settings: settings,
    sounds: const SilentSounds(),
  ),
  'Star road': (progress, settings) => StarRoadScreen(progress: progress),
  'Stats': (progress, settings) => StatsScreen(progress: progress),
  'Achievements': (progress, settings) =>
      AchievementsScreen(progress: progress),
  'Color Flow': (progress, settings) => HomeScreen(
    progress: progress,
    settings: settings,
    sounds: const SilentSounds(),
  ),
};

ArcadeSetup _setup({bool reduceMotion = false}) => ArcadeSetup(
  level: 5,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
  reduceMotion: reduceMotion,
);

void main() {
  for (final MapEntry(key: title, value: build) in _pages().entries) {
    testWidgets('$title: Back and Esc go back, the title is a heading', (
      tester,
    ) async {
      _window(tester, const Size(320, 568));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final prefs = await _prefs();
      final page = build(Progress(prefs), Settings(prefs));
      await tester.pumpWidget(const MaterialApp(home: Text('hub')));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      Future<void> open() async {
        navigator.push(MaterialPageRoute<void>(builder: (_) => page));
        await tester.pumpAndSettle();
        expect(find.text('hub'), findsNothing);
      }

      await open();
      final text = find.text(title).first;
      expect(
        tester.getSemantics(text),
        isSemantics(isHeader: true, label: title),
      );
      expect(
        tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
        isFalse,
      );
      expect(tester.getRect(text).right, lessThanOrEqualTo(320));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('hub'), findsOneWidget);

      await open();
      expect(tester.getTopLeft(byTooltip('Back')).dx, 16);
      await tester.tap(byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('hub'), findsOneWidget);
    });
  }

  testWidgets('a ring follows the keyboard focus, not a touch', (tester) async {
    await _app(tester, await _prefs());
    expect(_ring(tester), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final first = _ring(tester);
    expect(first, isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(_ring(tester), isNot(first));

    await tester.tapAt(const Offset(200, 130));
    await tester.pumpAndSettle();
    expect(_ring(tester), isNull);
  });

  test('the ring stands out on the page and around mint buttons', () {
    const minContrast = 3;
    for (final next in [AppColors.bgDeep, AppColors.bgMid, AppColors.bgGlow]) {
      final contrast = contrastRatio(AppColors.accentMint, next);
      expect(contrast, greaterThan(minContrast));
    }
  });

  testWidgets('the hub title and the stars are two items', (tester) async {
    await _app(tester, await _prefs());
    expect(
      tester.getSemantics(find.text('Lorem Arcade')),
      isSemantics(isHeader: true, isButton: false, label: 'Lorem Arcade'),
    );
    expect(find.bySemanticsLabel('0 stars'), findsOneWidget);
  });

  testWidgets('settings name the slider and the Reduce motion block', (
    tester,
  ) async {
    _window(tester, const Size(412, 3000));
    final settings = Settings(await _prefs());
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(settings: settings)),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(Slider).first),
      isSemantics(isSlider: true, label: 'Sound volume'),
    );
    expect(
      tester.getSemantics(find.byType(Slider).last),
      isSemantics(isSlider: true, label: 'Music volume'),
    );
    final motion = tester.getSemantics(find.text('Reduce motion'));
    expect(motion.label, startsWith('Reduce motion\n'));
    expect(motion.label, isNot(contains('Haptics')));
  });

  testWidgets('an old search does not filter "Just some games"', (
    tester,
  ) async {
    _window(tester, const Size(412, 3000));
    final prefs = await _prefs();
    final settings = Settings(prefs);
    await tester.pumpWidget(
      MaterialApp(
        home: HubScreen(progress: Progress(prefs), settings: settings),
      ),
    );
    await tester.enterText(find.byType(TextField), 'kin');
    await tester.pumpAndSettle();
    expect(find.byType(HubCard), findsOneWidget);

    await settings.setPicked(HubGame.douse, true);
    await settings.setPicked(HubGame.shikaku, true);
    await settings.setJustSome(true);
    await tester.pumpAndSettle();
    expect(find.byType(HubCard), findsNWidgets(2));

    await settings.setJustSome(false);
    await tester.pumpAndSettle();
    expect(find.byType(HubCard), findsOneWidget);
  });

  for (final reduce in [true, false]) {
    testWidgets('the win card moves only without Reduce motion ($reduce)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: LevelCompleteScreen(
              pill: 'Level 1',
              title: 'Solved',
              message: '',
              buttonLabel: 'Next',
              onPressed: () {},
            ),
          ),
        ),
      );
      final start = tester.getTopLeft(find.text('Solved'));
      await tester.pumpAndSettle();
      final end = tester.getTopLeft(find.text('Solved'));
      expect(end == start, reduce);
    });
  }

  test('a refused bolt draws a sign with and without motion', () {
    for (final reduce in [true, false]) {
      final game = BoltOutGame(_setup(reduceMotion: reduce))
        ..onGameResize(Vector2(400, 700))
        ..shakeBolt = 0
        ..update(0.05);
      final recorder = ui.PictureRecorder();
      game.render(Canvas(recorder));
      recorder.endRecording().dispose();
    }
  });

  test('Isle Link strips are a cell wide, or half where they cross', () {
    final game = IsleLinkGame(_setup())..onGameResize(Vector2(360, 460));
    final strips = [
      for (final node in game.semanticsNodes)
        if (node.onTap != null) node.rect,
    ];
    for (final (i, strip) in strips.indexed) {
      final crossed = game.puzzle.crossings[i].isNotEmpty;
      final edge = game.puzzle.edges[i];
      final width = edge.horizontal ? strip.height : strip.width;
      expect(width, closeTo(crossed ? game.cell / 2 : game.cell, 0.01));
      for (final node in game.semanticsNodes) {
        if (node.onTap != null) continue;
        expect(strip.deflate(0.01).overlaps(node.rect), isFalse);
      }
      for (final (j, other) in strips.indexed) {
        if (j == i || game.puzzle.crossings[i].contains(j)) continue;
        expect(strip.deflate(0.01).overlaps(other), isFalse);
      }
    }
  });
}
