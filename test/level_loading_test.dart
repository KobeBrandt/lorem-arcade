import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/level_cache.dart';
import 'package:lorem_arcade/arcade/loading_game.dart';
import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

int _builds = 0;

String _count(int level) {
  _builds++;
  return 'level $level';
}

String _broken(int level) => throw StateError('no level');

ArcadeLevelGame _game(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

Future<void> _pump(WidgetTester tester, ArcadeGame game, {int? level}) async {
  SharedPreferences.setMockInitialValues({
    'hint_seen_${game.id}': true,
    'level_${game.id}': ?level,
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    MaterialApp(
      home: ArcadeLevelScreen(
        key: UniqueKey(),
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
      ),
    ),
  );
  await tester.pump();
  // A rule card may cover the level.
  if (find.text('Got it').evaluate().isNotEmpty) {
    await tester.tap(find.text('Got it').first);
    await tester.pump();
  }
}

void main() {
  tearDown(() => LevelCache.background = false);

  group('LevelCache', () {
    test('builds a level once and drops the oldest', () {
      _builds = 0;
      final cache = LevelCache<int, String>(_count);
      expect(cache.of(1), 'level 1');
      expect(cache.of(1), 'level 1');
      expect(_builds, 1);
      for (var level = 2; level <= LevelCache.size; level++) {
        cache.of(level);
      }
      cache.of(1); // The last one used again.
      cache.of(100);
      expect(cache.has(1), isTrue);
      expect(cache.has(2), isFalse);
    });

    test('prepares in the background', () async {
      LevelCache.background = true;
      _builds = 0;
      final cache = LevelCache<int, String>(_count);
      final pending = cache.prepare(3);
      expect(pending, isNotNull);
      expect(cache.prepare(3), same(pending));
      await pending;
      expect(cache.has(3), isTrue);
      expect(_builds, 0, reason: 'it was built in another isolate');
      expect(cache.prepare(3), isNull);
    });

    test('a broken background build does not throw', () async {
      LevelCache.background = true;
      final cache = LevelCache<int, String>(_broken);
      await cache.prepare(1);
      expect(cache.has(1), isFalse);
      expect(() => cache.of(1), throwsStateError);
    });

    // Every slow level must survive the trip between isolates.
    for (final game in ArcadeGame.values) {
      test('${game.title} levels come back from the background', () async {
        LevelCache.background = true;
        final pending = game.prepare(31);
        if (pending == null) return;
        await pending;
        expect(game.prepare(31), isNull);
      });
    }
  });

  testWidgets('shows a loading game first, then the level', (tester) async {
    LevelCache.background = true;
    await _pump(tester, ArcadeGame.bankShot, level: 6);
    expect(_game(tester), isA<LoadingGame>());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    for (var i = 0; i < 50 && _game(tester) is LoadingGame; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    expect(_game(tester), isNot(isA<LoadingGame>()));
    expect(_game(tester).setup.level, 6);
    expect(_game(tester).paused, isFalse);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('the level is safe to leave while it loads', (tester) async {
    LevelCache.background = true;
    await _pump(tester, ArcadeGame.bankShot, level: 7);
    expect(_game(tester), isA<LoadingGame>());
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1500)),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  /// Their board moves all the time, also while the player thinks.
  const alwaysMoving = {
    ArcadeGame.beadBelt,
    ArcadeGame.cogClash,
    ArcadeGame.spokeSpin,
  };

  group('rest', () {
    for (final game in ArcadeGame.values) {
      testWidgets('${game.title} rests while it waits for the player', (
        tester,
      ) async {
        await _pump(tester, game);
        final live = _game(tester);
        // A frame counts as at most 0.1 s, and sand settles in 2.5 s.
        for (var s = 0; s < 45; s++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(live.isResting, !alwaysMoving.contains(game));
        if (!live.isResting) return;
        final touch = await tester.startGesture(
          tester.getTopLeft(find.byType(GameWidget<ArcadeLevelGame>)) +
              const Offset(2, 2),
        );
        expect(live.isResting, isFalse);
        expect(live.paused, isFalse);
        await touch.up();
        // Lets the tap recognizers finish.
        await tester.pump(const Duration(seconds: 1));
      }, semanticsEnabled: false);
    }

    testWidgets('a rest does not undo a pause', (tester) async {
      await _pump(tester, ArcadeGame.shikaku);
      final live = _game(tester);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(live.isResting, isTrue);
      live.pauseEngine();
      live.wake();
      expect(live.paused, isTrue);
    }, semanticsEnabled: false);

    test('a paused Color Flow stops drawing until it resumes', () {
      final flow = ColorFlowGame();
      flow.pause();
      for (var i = 0; i < 40; i++) {
        flow.update(1 / 60);
      }
      expect(flow.paused, isTrue);
      flow.resume();
      expect(flow.paused, isFalse);
    });

    testWidgets('a game never rests with a screen reader', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _pump(tester, ArcadeGame.shikaku);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(_game(tester).isResting, isFalse);
    });

    // An auto clicker or password manager turns on semantics as well.
    for (final game in [ArcadeGame.shikaku, ArcadeGame.railLay]) {
      testWidgets('${game.title} rests with another accessibility service', (
        tester,
      ) async {
        await _pump(tester, game);
        for (var i = 0; i < 14; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(_game(tester).isResting, isTrue);
      });
    }

    testWidgets('an accessibility tap wakes the game', (tester) async {
      await _pump(tester, ArcadeGame.kings);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      final live = _game(tester);
      expect(live.isResting, isTrue);
      tester.semantics.tap(
        find.semantics.byLabel(RegExp('^Row 1, column 1')).first,
      );
      expect(live.isResting, isFalse);
      expect(live.paused, isFalse);
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
