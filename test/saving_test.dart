import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/games/totter_tower/totter_tower_game.dart';
import 'package:lorem_arcade/main.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:lorem_arcade/ui/level_picker.dart' show skipAfterFails;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/english.dart';
import 'support/fake_prefs.dart';
import 'support/finders.dart';

class _Sounds extends SilentSounds {
  final List<String> events = [];

  @override
  void win() => events.add('win');

  @override
  void fail() => events.add('fail');
}

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues({
    for (final game in ArcadeGame.values) 'hint_seen_${game.id}': true,
    ...values,
  });
  return SharedPreferences.getInstance();
}

ArcadeLevelGame _live(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

Future<void> _pumpLevel(
  WidgetTester tester,
  SharedPreferences prefs,
  ArcadeGame game, {
  bool endless = false,
  GameSounds sounds = const SilentSounds(),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ArcadeLevelScreen(
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
        endless: endless,
        sounds: sounds,
      ),
    ),
  );
  await tester.pump();
}

/// Ends the level on screen. The games' own endings have their own tests.
Future<void> _end(WidgetTester tester, ArcadeResult result) async {
  _live(tester).result.value = result;
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _twoTaps(WidgetTester tester, Finder target) async {
  final at = tester.getCenter(target);
  await tester.tapAt(at);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tapAt(at);
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _showBeamBend(WidgetTester tester) async {
  final card = find.text('Beam Bend');
  await tester.scrollUntilVisible(
    card,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
  await tester.pump();
}

FakePrefs _slow(SharedPreferences prefs) => FakePrefs(
  prefs,
  onWrite: () async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return true;
  },
);

void main() {
  group('a store that can not save', () {
    for (final (name, write) in <(String, Future<bool> Function())>[
      ('throws', () async => throw StateError('full')),
      ('answers false', () async => false),
    ]) {
      testWidgets('and $name does not stop the game', (tester) async {
        final prefs = FakePrefs(await _prefs(), onWrite: write);
        final progress = Progress(prefs);
        await tester.pumpWidget(
          ColorFlowApp(
            progress: progress,
            settings: Settings(progress.prefs),
            sounds: const SilentSounds(),
          ),
        );
        await tester.pump();
        expect(find.text(englishTexts.saveFailed), findsNothing);
        await _showBeamBend(tester);
        await tester.tap(find.text('Beam Bend'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(ArcadeLevelScreen), findsOneWidget);
        expect(find.text(englishTexts.saveFailed), findsOneWidget);

        await _end(tester, const ArcadeResult.won(3));
        expect(find.text('Level complete'), findsOneWidget);
        await tester.tap(find.text('Next level'));
        await tester.pump();
        expect(find.text('Level 2'), findsOneWidget);

        final before = _live(tester);
        await tester.tap(byTooltip('Restart level'));
        await tester.pump();
        await tester.pump();
        expect(_live(tester), isNot(same(before)));

        // One message, however many writes failed.
        await tester.pump(const Duration(seconds: 9));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(englishTexts.saveFailed), findsNothing);
      });
    }
  });

  group('a second tap while a slow phone saves', () {
    testWidgets('on Skip level skips one level', (tester) async {
      final prefs = await _prefs({'level_cogClash': 4});
      await _pumpLevel(tester, _slow(prefs), ArcadeGame.cogClash);
      for (var i = 0; i < skipAfterFails; i++) {
        await _end(tester, const ArcadeResult.lost('Beaten'));
        if (i < skipAfterFails - 1) await tester.tap(find.text('Retry'));
        await tester.pump();
      }
      await _twoTaps(tester, find.text('Skip level'));
      expect(Progress(prefs).gameLevel('cogClash'), 5);
      expect(find.text('Level 5'), findsOneWidget);
    });

    testWidgets('on a hub game opens one screen', (tester) async {
      final prefs = _slow(await _prefs());
      await tester.pumpWidget(
        MaterialApp(
          home: HubScreen(progress: Progress(prefs), settings: Settings(prefs)),
        ),
      );
      await _showBeamBend(tester);
      await _twoTaps(tester, find.text('Beam Bend'));
      expect(
        find.byType(ArcadeLevelScreen, skipOffstage: false),
        findsOneWidget,
      );
    });
  });

  group('after every write of a win', () {
    testWidgets('a hub game has the win or the unfinished level', (
      tester,
    ) async {
      final disks = <Map<String, Object>>[];
      final prefs = FakePrefs(
        await _prefs({
          'saved_game_kings': '{"level":1,"moves":["x"],"check":""}',
        }),
        onWrite: () async => true,
        afterWrite: disks.add,
      );
      await _pumpLevel(tester, prefs, ArcadeGame.kings);
      disks.clear();
      await _end(tester, const ArcadeResult.won(3));
      expect(disks, hasLength(3));
      for (final disk in disks) {
        final won = disk['stars_kings_1'] == 3 && disk['level_kings'] == 2;
        expect(won || disk.containsKey('saved_game_kings'), isTrue);
      }
      expect(disks.last.containsKey('saved_game_kings'), isFalse);
    });

    for (final mode in [GameMode.levels, GameMode.daily]) {
      testWidgets('Color Flow ${mode.title} has it too', (tester) async {
        final today = DateTime.now();
        final savedKey = 'saved_${mode.name}';
        final disks = <Map<String, Object>>[];
        final prefs = FakePrefs(
          await _prefs({'tutorial_seen_${mode.name}': true, savedKey: '{}'}),
          onWrite: () async => true,
          afterWrite: disks.add,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: GameScreen(
              mode: mode,
              progress: Progress(prefs),
              settings: Settings(prefs),
              sounds: const SilentSounds(),
            ),
          ),
        );
        final game = tester
            .widget<GameWidget<ColorFlowGame>>(
              find.byType(GameWidget<ColorFlowGame>),
            )
            .game!;
        disks.clear();
        game.onWon!(const LevelResult(taps: 3, solutionLength: 3, seconds: 20));
        await tester.pump();
        expect(disks.length, greaterThanOrEqualTo(4));
        for (final disk in disks) {
          final won = mode == GameMode.levels
              ? disk['stars_levels_1'] == 3 && disk['level'] == 2
              : disk['stars_daily_${dayKey(today)}'] == 3 &&
                    disk['daily'] == '${dayKey(today)}:1';
          expect(won || disk.containsKey(savedKey), isTrue);
        }
        expect(disks.last.containsKey(savedKey), isFalse);
      });
    }
  });

  group('an endless run in the background', () {
    Future<void> background(WidgetTester tester) async {
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    }

    testWidgets('saves every point once and still ends as a record', (
      tester,
    ) async {
      final prefs = await _prefs({'best_totterTower': 40});
      final progress = Progress(prefs);
      final sounds = _Sounds();
      await _pumpLevel(
        tester,
        prefs,
        ArcadeGame.totterTower,
        endless: true,
        sounds: sounds,
      );
      final game = _live(tester) as TotterTowerGame;
      for (final height in [15, 38, 57]) {
        game.play.bestHeight = height / 10;
        await background(tester);
        await background(tester);
      }
      expect(progress.gameBest('totterTower'), 57);
      expect(progress.gamePoints('totterTower'), 5);
      await _end(tester, const ArcadeResult.ended(61, 'It fell'));
      expect(progress.gameBest('totterTower'), 61);
      expect(progress.gamePoints('totterTower'), 6);
      expect(sounds.events, ['win']);

      await tester.tap(find.text('Play again'));
      await tester.pump();
      await _end(tester, const ArcadeResult.ended(61, 'It fell'));
      expect(progress.gamePoints('totterTower'), 12);
      expect(sounds.events, ['win', 'fail']);
    });
  });

  group('two browser tabs', () {
    test('never lower what the other one saved', () async {
      final prefs = FakePrefs(await _prefs(), onWrite: () async => true);
      final progress = Progress(prefs, sharedWithTabs: true);
      prefs.otherTab['stars_loopTurn_1'] = 3;
      await progress.recordGameStars('loopTurn', 1, 2);
      prefs.otherTab['level_loopTurn'] = 8;
      await progress.reachGameLevel('loopTurn', 2);
      prefs.otherTab.addAll({'points_cogClash': 20, 'best_cogClash': 15});
      await progress.reportGameRun('cogClash', 7);
      prefs.otherTab['level'] = 9;
      await progress.reachLevel(GameMode.levels, 3);
      prefs.otherTab['endless_points'] = 4;
      await progress.addEndlessPoints(1);
      expect(progress.gameLevel('loopTurn'), 8);
      expect(progress.gameLevelStars('loopTurn', 1), 3);
      expect(progress.gamePoints('cogClash'), 27);
      expect(progress.gameBest('cogClash'), 15);
      expect(progress.level(GameMode.levels), 9);
      expect(progress.endlessPoints, 5);
    });
  });
}
