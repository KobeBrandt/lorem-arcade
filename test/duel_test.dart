import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/duel_catalog.dart';
import 'package:lorem_arcade/arcade/duel_screen.dart';
import 'package:lorem_arcade/arcade/level_cache.dart';
import 'package:lorem_arcade/arcade/level_spinner.dart';
import 'package:lorem_arcade/arcade/play_clock.dart';
import 'package:lorem_arcade/arcade/puzzle_tools.dart';
import 'package:lorem_arcade/games/glow_town/glow_town_game.dart';
import 'package:lorem_arcade/games/kings/kings_game.dart';
import 'package:lorem_arcade/games/loop_turn/loop_turn_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/arcade_mode_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/english.dart';
import 'support/finders.dart';

Future<SharedPreferences> _prefs() {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

ArcadeLevelGame _game(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

Future<void> _openDuel(
  WidgetTester tester,
  SharedPreferences prefs,
  ArcadeGame game, {
  int seed = 7,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DuelScreen(
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
        random: Random(seed),
      ),
    ),
  );
  await tester.pump();
}

/// Taps the hand-over card and lets the game load.
Future<void> _startTurn(WidgetTester tester) async {
  await tester.tap(find.text('Tap to start'));
  await tester.pump();
  await tester.pump();
}

/// Frames the screen draws in [seconds] without a touch.
Future<int> _framesIn(WidgetTester tester, int seconds) async {
  var frames = 0;
  for (var i = 0; i < seconds * 10; i++) {
    if (tester.binding.hasScheduledFrame) frames++;
    await tester.pump(const Duration(milliseconds: 100));
  }
  return frames;
}

const List<ArcadeGame> _logicGames = [
  ArcadeGame.kings,
  ArcadeGame.shikaku,
  ArcadeGame.isleLink,
  ArcadeGame.loopTurn,
];

/// Plays [seconds] without a touch, then solves the board.
Future<void> _solveAfter(WidgetTester tester, int seconds) async {
  await _startTurn(tester);
  await _framesIn(tester, seconds);
  _game(tester)
    ..wake()
    ..result.value = const ArcadeResult.won(3);
  await tester.pump();
}

void main() {
  test('the logic games, Glow Town and Spoke Spin have a two-player mode', () {
    expect(
      [
        for (final g in ArcadeGame.values)
          if (g.hasDuel) g,
      ],
      unorderedEquals([
        ..._logicGames,
        ArcadeGame.glyphGlow,
        ArcadeGame.spokeSpin,
        ArcadeGame.glowTown,
      ]),
    );
  });

  testWidgets('the mode list offers 2 players and opens the hand-over', (
    tester,
  ) async {
    final prefs = await _prefs();
    await tester.pumpWidget(
      MaterialApp(
        home: ArcadeModeScreen(
          game: ArcadeGame.glowTown,
          progress: Progress(prefs),
          settings: Settings(prefs),
        ),
      ),
    );
    expect(find.text('Levels'), findsOneWidget);
    expect(find.text('Endless'), findsNothing);
    await tester.ensureVisible(find.text('2 players'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 players'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Pass the phone to Player 1'), findsOneWidget);
    expect(find.text('Glow Town · 2 players'), findsOneWidget);
  });

  testWidgets('Glow Town: two turns on one level, then the result card', (
    tester,
  ) async {
    final prefs = await _prefs();
    await _openDuel(tester, prefs, ArcadeGame.glowTown);
    await _startTurn(tester);
    final first = _game(tester) as GlowTownGame;
    final level = first.level;
    for (final move in level.best) {
      first.build(move.piece, move.cell);
    }
    await tester.pump();
    expect(find.text('Pass the phone to Player 2'), findsOneWidget);
    expect(
      find.textContaining('Player 1 is done: Score ${level.goals.last}'),
      findsOneWidget,
    );

    await _startTurn(tester);
    final second = _game(tester) as GlowTownGame;
    expect(second.level.goals, level.goals, reason: 'the same level');
    expect(second, isNot(same(first)));
    final move = level.best.first;
    second.build(move.piece, move.cell);
    second.result.value = const ArcadeResult.lost('Gave up');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Player 1 wins'), findsOneWidget);
    expect(find.text('Rematch'), findsOneWidget);

    await tester.tap(find.text('Rematch'));
    await tester.pump();
    // Player 2 played second, so the rematch lets them start.
    expect(find.text('Pass the phone to Player 2'), findsOneWidget);
    // Two-player matches save nothing.
    expect(prefs.getKeys(), isEmpty);
  });

  testWidgets('a level that is not built yet shows the loading picture', (
    tester,
  ) async {
    LevelCache.background = true;
    addTearDown(() => LevelCache.background = false);
    await _openDuel(tester, await _prefs(), ArcadeGame.glowTown, seed: 9);
    await tester.tap(find.text('Tap to start'));
    await tester.pump();
    expect(find.byType(LevelSpinner), findsOneWidget);
    for (var i = 0; i < 50; i++) {
      if (find.byType(LevelSpinner).evaluate().isEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    expect(find.byType(LevelSpinner), findsNothing);
    expect(_game(tester), isA<GlowTownGame>());
  });

  testWidgets('Spoke Spin: best of three cores, the bouncer loses', (
    tester,
  ) async {
    final prefs = await _prefs();
    await _openDuel(tester, prefs, ArcadeGame.spokeSpin);
    expect(find.text('Pass the phone to Player 1'), findsOneWidget);
    // No spoke sticks: each core's starter bounces the first shot.
    for (final starter in ['Player 1', 'Player 2', 'Player 1']) {
      expect(find.text('Pass the phone to $starter'), findsOneWidget);
      await _startTurn(tester);
      final game = _game(tester);
      game.result.value = const ArcadeResult.lost('A spoke bounced off');
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Player 2 wins'), findsOneWidget);
    expect(find.textContaining('Player 1 1, Player 2 2'), findsOneWidget);
    expect(prefs.getKeys(), isEmpty);
  });

  for (final game in [ArcadeGame.glyphGlow, ArcadeGame.glowTown]) {
    testWidgets('${game.title}: a match rests, and hides the solved board', (
      tester,
    ) async {
      await _openDuel(tester, await _prefs(), game);
      await _startTurn(tester);
      await _framesIn(tester, 12);
      expect(await _framesIn(tester, 3), 0, reason: 'nobody touches it');

      await tester.tapAt(
        tester.getCenter(find.byType(GameWidget<ArcadeLevelGame>)),
      );
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump();

      _game(tester).result.value = const ArcadeResult.won(3);
      await tester.pump();
      expect(find.text('Tap to start'), findsOneWidget);
      expect(find.byType(GameWidget<ArcadeLevelGame>), findsNothing);
      await _framesIn(tester, 5);
      expect(await _framesIn(tester, 3), 0, reason: 'the card is open');

      await _startTurn(tester);
      _game(tester).result.value = const ArcadeResult.won(3);
      await tester.pump();
      expect(find.text('Rematch'), findsOneWidget);
      expect(find.byType(GameWidget<ArcadeLevelGame>), findsOneWidget);
      await _framesIn(tester, 5);
      expect(await _framesIn(tester, 3), 0, reason: 'the match is over');
      // A screen reader keeps the game awake.
    }, semanticsEnabled: false);
  }

  for (final game in _logicGames) {
    testWidgets('${game.title}: as many slips, so the quicker one wins', (
      tester,
    ) async {
      final prefs = await _prefs();
      await _openDuel(tester, prefs, game);
      await _startTurn(tester);
      final first = _game(tester);
      expect(find.textContaining('Hint'), findsNothing);
      (first as PuzzleTools).hint();
      expect(first.hintsUsed, 0);
      first.result.value = const ArcadeResult.won(3);
      await tester.pump();
      // The board rests while player 2 thinks, but the clock goes on.
      await _solveAfter(tester, 30);
      expect(_game(tester).setup.level, first.setup.level);
      final time = (_game(tester) as PlayClock).playTime;
      expect(time, closeTo(30, 1));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Player 1 wins'), findsOneWidget);
      expect(find.textContaining('Player 2: 0 '), findsOneWidget);
      expect(prefs.getKeys(), isEmpty);
    }, semanticsEnabled: false);
  }

  testWidgets('time in a pause does not count', (tester) async {
    await _openDuel(tester, await _prefs(), ArcadeGame.kings);
    await _startTurn(tester);
    await _framesIn(tester, 5);
    final game = _game(tester) as KingsGame;
    expect(game.isResting, isTrue);
    game.pauseEngine();
    final before = game.playTime;
    await _framesIn(tester, 20);
    game.resumeEngine();
    expect(game.playTime, before);
    expect(before, closeTo(5, 1));
  }, semanticsEnabled: false);

  test('taps count against a player in Loop Turn', () {
    final game = LoopTurnGame(
      ArcadeSetup(level: 9, style: BlockTheme.values.first.style),
    )..tapCell(0, 0);
    expect(game.turnScore.summary, startsWith('${game.board.taps} tap'));
  });

  testWidgets('leaving a running match asks first', (tester) async {
    final prefs = await _prefs();
    await _openDuel(tester, prefs, ArcadeGame.glyphGlow);
    await _startTurn(tester);
    await tester.tap(byTooltip('Home'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Leave this match?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(DuelScreen), findsOneWidget);
  });
}
