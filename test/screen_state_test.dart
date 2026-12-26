import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/achievements/achievement_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_hints.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/duel_screen.dart';
import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/games/cog_clash/cog_clash_game.dart';
import 'package:lorem_arcade/games/dice_forge/dice_forge_game.dart';
import 'package:lorem_arcade/games/ink_ramp/ink_ramp_game.dart';
import 'package:lorem_arcade/hub/hub_game.dart';
import 'package:lorem_arcade/hub/hub_secrets.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:lorem_arcade/ui/glass_page.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:lorem_arcade/ui/result_banner.dart';
import 'package:lorem_arcade/ui/settings_screen.dart';
import 'package:lorem_arcade/ui/star_road_screen.dart';
import 'package:lorem_arcade/ui/tutorial_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/finders.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

ArcadeLevelGame _game(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

Future<ArcadeLevelGame> _pumpLevel(
  WidgetTester tester,
  SharedPreferences prefs,
  ArcadeGame game,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ArcadeLevelScreen(
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return _game(tester);
}

ArcadeSetup _setup(int level, {bool leftHanded = false}) => ArcadeSetup(
  level: level,
  style: BlockTheme.values.first.style,
  sounds: const SilentSounds(),
  haptics: false,
  leftHanded: leftHanded,
);

void _tapNode(WidgetTester tester, Pattern label) {
  tester.semantics.tap(find.semantics.byLabel(label).first);
}

void main() {
  testWidgets('screen reader taps after a restart reach the new game', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final prefs = await _prefs({'hint_seen_kings': true});
    final old = await _pumpLevel(tester, prefs, ArcadeGame.kings);
    await tester.tap(byTooltip('Restart level'));
    await tester.pump();
    await tester.pump();
    final fresh = _game(tester);
    expect(fresh, isNot(same(old)));
    _tapNode(tester, RegExp('^Row 1, column 1'));
    await tester.pump();
    expect(fresh.hasProgress, isTrue);
    handle.dispose();
  });

  testWidgets('leaving an endless run saves its score once', (tester) async {
    final prefs = await _prefs({'hint_seen_cogClash': true});
    await tester.pumpWidget(
      MaterialApp(
        home: ArcadeLevelScreen(
          game: ArcadeGame.cogClash,
          progress: Progress(prefs),
          settings: Settings(prefs),
          endless: true,
        ),
      ),
    );
    await tester.pump();
    if (find.text('Got it').evaluate().isNotEmpty) {
      await tester.tap(find.text('Got it'));
      await tester.pump();
    }
    final game = _game(tester) as CogClashGame;
    game.battle.waveIndex = 1;
    game.battle.wavesCleared = 7;
    await tester.tap(byTooltip('Home'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your score is saved'), findsOneWidget);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    final progress = Progress(prefs);
    expect(progress.gameBest('cogClash'), 7);
    expect(progress.gamePoints('cogClash'), 7);
  });

  testWidgets('Totter Tower runs pay a tenth of the score', (tester) async {
    final prefs = await _prefs({'hint_seen_totterTower': true});
    await tester.pumpWidget(
      MaterialApp(
        home: ArcadeLevelScreen(
          game: ArcadeGame.totterTower,
          progress: Progress(prefs),
          settings: Settings(prefs),
          endless: true,
        ),
      ),
    );
    await tester.pump();
    _game(tester).result.value = const ArcadeResult.ended(57, 'It fell');
    await tester.pump();
    await tester.pump();
    expect(Progress(prefs).gameBest('totterTower'), 57);
    expect(Progress(prefs).gamePoints('totterTower'), 5);
    expect(ArcadeGame.gateDrop.endlessPoints(57), 57);
  });

  testWidgets('the game stops drawing behind the result card', (tester) async {
    final prefs = await _prefs({'hint_seen_kings': true});
    final game = await _pumpLevel(tester, prefs, ArcadeGame.kings);
    game.result.value = const ArcadeResult.won(3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(game.paused, isFalse);
    await tester.pump(ArcadeLevelScreen.endEffectsTime);
    expect(game.paused, isTrue);
    await tester.tap(find.text('Next level'));
    await tester.pump();
    expect(_game(tester).paused, isFalse);
  });

  testWidgets('a two-player match follows the access settings', (tester) async {
    final settings = Settings(await _prefs());
    await settings.setMotion(MotionSetting.reduce);
    await settings.setLeftHanded(true);
    await tester.pumpWidget(
      MaterialApp(
        home: DuelScreen(
          game: ArcadeGame.spokeSpin,
          progress: Progress(settings.prefs),
          settings: settings,
          random: Random(7),
        ),
      ),
    );
    await tester.tap(find.text('Tap to start'));
    await tester.pump();
    expect(_game(tester).setup.reduceMotion, isTrue);
    expect(_game(tester).setup.leftHanded, isTrue);
  });

  test('a shared level marks only the shown rule as seen', () async {
    final progress = Progress(await _prefs({'hint_seen_gateDrop': true}));
    final book = ArcadeHintBook(progress, ArcadeGame.gateDrop);
    final plan = book.due(40)!;
    await book.markSeen(40, onlyRule: plan);
    expect(book.due(40)?.rule, isNot(plan.rule));
    expect(book.due(40), isNotNull);
  });

  test('missed pours in Ink Ramp count toward the skip offer', () {
    final game = InkRampGame(_setup(1));
    for (var i = 1; i <= 3; i++) {
      game.go();
      for (var t = 0; t < 60 * 60; t++) {
        if (game.phase.value != InkPhase.running) break;
        game.update(1 / 60);
      }
      expect(game.phase.value, InkPhase.missed);
      expect(game.failedTries, i);
      game.reset();
    }
  });

  group('Color Flow', () {
    testWidgets('playing an earlier level keeps the saved current level', (
      tester,
    ) async {
      const saved = '{"day":20261221,"state":{"level":9}}';
      final prefs = await _prefs({
        'level': 9,
        'saved_levels': saved,
        'tutorial_seen_levels': true,
      });
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const SizedBox()),
      );
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => GameScreen(
            mode: GameMode.levels,
            progress: Progress(prefs),
            settings: Settings(prefs),
            sounds: const SilentSounds(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final game = tester
          .widget<GameWidget<ColorFlowGame>>(
            find.byType(GameWidget<ColorFlowGame>),
          )
          .game!;
      Future<void> settle() async {
        for (var i = 0; i < 100 && game.status != GameStatus.playing; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        expect(game.status, GameStatus.playing);
      }

      await settle();
      unawaited(game.startLevel(2));
      await tester.pump();
      await settle();
      expect(game.level, 2);
      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(prefs.getString('saved_levels'), saved);
    });

    for (final (name, card) in <(String, Widget)>[
      ('tutorial', TutorialCard(mode: GameMode.rush, onDone: () {})),
      (
        'stuck',
        ResultBanner(
          title: 'Stuck',
          message: 'No tube fits the loop and no block can land.',
          actionLabel: 'Retry',
          onAction: () {},
          onHome: () {},
          secondaryLabel: 'Skip level',
          onSecondary: () {},
        ),
      ),
    ]) {
      testWidgets('the $name card scrolls at 2x text on a small phone', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(body: card),
          ),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('hub', () {
    Future<void> pumpHub(WidgetTester tester, SharedPreferences prefs) async {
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

    testWidgets('a star tap does not open over a game opened after it', (
      tester,
    ) async {
      await pumpHub(tester, await _prefs({'hint_seen_beamBend': true}));
      await tester.tap(find.byType(StarCountPill));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.text('Beam Bend'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(secretTapGap);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ArcadeLevelScreen), findsOneWidget);
      expect(find.byType(StarRoadScreen, skipOffstage: false), findsNothing);
    });

    testWidgets('the star pill is a full size tap target', (tester) async {
      await pumpHub(tester, await _prefs());
      final size = tester.getSize(find.byType(StarCountPill));
      expect(size.height, greaterThanOrEqualTo(48));
    });

    test('Just some games shows a picked game that was hidden', () async {
      final settings = Settings(await _prefs());
      await settings.setPicked(HubGame.kings, true);
      await settings.setJustSome(false);
      await settings.setHidden(HubGame.kings, true);
      await settings.setJustSome(true);
      expect(settings.isHidden(HubGame.kings), isFalse);
    });
  });

  testWidgets('backup and music rows have a screen reader tap', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1080, 8000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final settings = Settings(await _prefs());
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(settings: settings)),
    );
    for (final label in ['Share backup', 'Copy code', 'Restore backup']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^$label'))),
        isSemantics(isButton: true, hasTapAction: true),
      );
    }
    expect(
      tester.getSemantics(find.bySemanticsLabel('Music off')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('music, locked')).first),
      isSemantics(isButton: true, hasTapAction: false),
    );
    handle.dispose();
  });

  group('short phones', () {
    // A 360 x 640 dp phone leaves about this much under the top bar.
    final small = Vector2(328, 470);

    test('the Cog Clash shop fits and takes screen reader taps', () {
      final game = CogClashGame(_setup(4))..onGameResize(small);
      for (final node in game.semanticsNodes) {
        expect(
          node.rect.bottom,
          lessThanOrEqualTo(small.y),
          reason: node.label,
        );
      }
      game.disposeNotifiers();
    });

    test('every Dice Forge part and button fits without overlap', () {
      final game = DiceForgeGame(_setup(10))..onGameResize(small);
      void check() {
        final nodes = game.semanticsNodes;
        for (final node in nodes) {
          final reason = node.label;
          expect(node.rect.bottom, lessThanOrEqualTo(small.y), reason: reason);
        }
        final parts = game.battle.machine.length;
        for (var s = 0; s < parts; s++) {
          final part = game.slotRect(s);
          expect(
            part.height,
            greaterThanOrEqualTo(DiceForgeGame.minSlotHeight),
          );
          expect(part.bottom, lessThan(game.playerRect.top));
        }
      }

      check();
      game.disposeNotifiers();
    });

    test('left-handed puts Fire on the left', () {
      final game = DiceForgeGame(_setup(1, leftHanded: true))
        ..onGameResize(Vector2(411, 780));
      expect(game.fireRect.left, lessThan(game.rerollRect.left));
      expect(game.fireRect.overlaps(game.rerollRect), isFalse);
      game.disposeNotifiers();
    });
  });

  test('frozen progress answers like the live one', () async {
    final progress = Progress(
      await _prefs({
        'stars_kings_1': 3,
        'stars_kings_2': 1,
        'stars_levels_1': 2,
        'stars_daily_20261203': 3,
        'daily': '20261203:4',
        'points_mooMunch': 27,
        'endless_points': 11,
      }),
    );
    final frozen = progress.frozen();
    expect(frozen.totalStars, progress.totalStars);
    expect(frozen.levelsSolved, progress.levelsSolved);
    expect(frozen.dailiesSolved, progress.dailiesSolved);
    expect(frozen.gameStars('kings'), 4);
    for (final a in allAchievements) {
      expect(a.measure(frozen), a.measure(progress), reason: a.id);
    }
  });
}
