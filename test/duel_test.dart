import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/duel_catalog.dart';
import 'package:lorem_arcade/arcade/duel_screen.dart';
import 'package:lorem_arcade/games/glow_town/glow_town_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/arcade_mode_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  ArcadeGame game,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DuelScreen(
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
        random: Random(7),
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

void main() {
  test('Glow Town, Glyph Glow and Spoke Spin have a two-player mode', () {
    expect(
      [
        for (final g in ArcadeGame.values)
          if (g.hasDuel) g,
      ],
      [ArcadeGame.glyphGlow, ArcadeGame.spokeSpin, ArcadeGame.glowTown],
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
