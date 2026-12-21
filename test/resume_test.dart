import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/puzzle_tools.dart';
import 'package:lorem_arcade/games/glyph_glow/glyph_glow_game.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_board.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_game.dart';
import 'package:lorem_arcade/games/kings/kings_game.dart';
import 'package:lorem_arcade/games/tile_tray/tile_tray_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/finders.dart';

final List<ArcadeGame> _turnBased = [
  for (final game in ArcadeGame.values)
    if (!game.hasZen) game,
];

const List<ArcadeGame> _puzzles = [
  ArcadeGame.shikaku,
  ArcadeGame.kings,
  ArcadeGame.isleLink,
  ArcadeGame.loopTurn,
  ArcadeGame.beamBend,
];

ArcadeLevelGame _open(ArcadeGame game, int level) => game.create(
  ArcadeSetup(
    level: level,
    style: BlockTheme.values.first.style,
    haptics: false,
  ),
)..onGameResize(Vector2(400, 700));

void _settle(ArcadeLevelGame game) {
  for (var i = 0; i < 100 && game.isMoving; i++) {
    game.update(0.1);
  }
}

/// One random move, the way a player could make it.
void _randomMove(ArcadeLevelGame game, Random random) {
  final roll = random.nextInt(12);
  switch (game) {
    case PuzzleTools() when roll == 0:
      return game.undo();
    case PuzzleTools() when roll == 1:
      return game.hint();
    case IcePushGame() when roll == 0:
      return game.undo();
    case IcePushGame():
      return game.slide(Slide.values[random.nextInt(4)]);
    case TileTrayGame() when roll == 0:
      game.useUndo();
      return;
    case TileTrayGame() when roll == 1:
      game.useSendBack();
      return;
    case GlyphGlowGame() when roll < 3:
      return game.pickTool(random.nextInt(game.puzzle.inks + 1));
    default:
      final taps = [
        for (final n in game.semanticsNodes)
          if (n.onTap != null) n,
      ];
      if (taps.isEmpty) return;
      // Grid Guard: a chosen card lights the squares it can reach.
      final lit = taps.where((n) => n.label.contains('lit, tap')).toList();
      final from = lit.isNotEmpty && roll < 8 ? lit : taps;
      from[random.nextInt(from.length)].onTap!();
  }
}

/// Everything a player can read off the board, without what is only
/// picked up and not played yet.
List<String> _picture(ArcadeLevelGame game) => [
  game.status.value,
  if (game is! PuzzleTools) '' else 'hints ${game.hintsUsed}',
  for (final node in game.semanticsNodes)
    node.label.replaceAll(
      RegExp(
        r', (picked|corner|moves next|lit, tap to move here)|'
        r', tap to put the picked die in| In hand\.| Chosen\.|'
        r', [A-Za-z ]+ here scores -?\d+',
      ),
      '',
    ),
];

Future<ArcadeLevelGame> _pump(
  WidgetTester tester,
  SharedPreferences prefs,
  ArcadeGame game,
) async {
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      home: ArcadeLevelScreen(
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
      ),
    ),
  );
  await tester.pump();
  return _live(tester);
}

ArcadeLevelGame _live(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

Future<SharedPreferences> _prefs([Map<String, Object> extra = const {}]) {
  SharedPreferences.setMockInitialValues({'hint_seen_kings': true, ...extra});
  return SharedPreferences.getInstance();
}

Future<void> _background(WidgetTester tester) async {
  tester.binding
    ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
    ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump();
}

void main() {
  test('every turn-based game can resume, no real-time game does', () {
    expect(_turnBased, hasLength(16));
    for (final game in ArcadeGame.values) {
      expect(_open(game, 1).canResume, !game.hasZen, reason: game.title);
    }
  });

  group('a saved level comes back exactly', () {
    for (final game in _turnBased) {
      test(game.title, () {
        var played = 0;
        for (final level in const [1, 7, 10, 18, 30]) {
          for (var seed = 0; seed < 3; seed++) {
            final random = Random(level * 100 + seed);
            final live = _open(game, level);
            final steps = 5 + random.nextInt(40);
            for (var i = 0; i < steps && live.result.value == null; i++) {
              _randomMove(live, random);
              _settle(live);
            }
            played += live.moves.length;
            final again = _open(game, level);
            final why = '${game.title} level $level seed $seed';
            expect(again.replay(live.moves), isTrue, reason: why);
            expect(again.moves, live.moves, reason: why);
            expect(_picture(again), _picture(live), reason: why);
            expect(
              again.result.value?.stars,
              live.result.value?.stars,
              reason: why,
            );
          }
        }
        expect(played, greaterThan(20), reason: 'the test must play');
      });
    }

    test('moves that do not fit are refused', () {
      expect(_open(ArcadeGame.kings, 3).replay(['0', '0', '9999']), isFalse);
      expect(_open(ArcadeGame.beamBend, 3).replay(['nonsense']), isFalse);
    });
  });

  group('undo and hints', () {
    for (final id in _puzzles) {
      test('${id.title}: undo goes back to the empty board', () {
        final game = _open(id, 12) as PuzzleTools;
        List<String> labels() => [for (final n in game.semanticsNodes) n.label];
        final start = labels();
        final random = Random(4);
        for (var i = 0; i < 12 && game.result.value == null; i++) {
          final taps = game.semanticsNodes.where((n) => n.onTap != null);
          taps.elementAt(random.nextInt(taps.length)).onTap!();
        }
        while (game.canUndo) {
          game.undo();
        }
        // A rectangle corner and a picked tray piece are no moves.
        String plain(String s) =>
            s.replaceAll(', corner', '').replaceAll(', picked', '');
        expect(labels().map(plain), start.map(plain));
        expect(game.moves, isNotEmpty);
      });

      test('${id.title}: hints solve any board, for 2 stars at most', () {
        for (var level = 1; level <= 40; level++) {
          final game = _open(id, level) as PuzzleTools;
          final random = Random(level);
          for (var i = 0; i < 8 && game.result.value == null; i++) {
            final taps = game.semanticsNodes.where((n) => n.onTap != null);
            taps.elementAt(random.nextInt(taps.length)).onTap!();
          }
          if (game.result.value != null) continue;
          for (var i = 0; i < 300 && game.toolsOpen; i++) {
            game.hint();
          }
          _settle(game);
          final result = game.result.value;
          expect(result?.won, isTrue, reason: '${id.title} level $level');
          expect(result!.stars, lessThanOrEqualTo(2));
        }
      });
    }

    test('a mistake stays counted after an undo', () {
      final game = _open(ArcadeGame.kings, 3) as KingsGame;
      game
        ..tapCell(0, 0)
        ..tapCell(0, 1);
      expect(game.board.mistakes, 1);
      game.undo();
      expect(game.board.kingCount, 1);
      expect(game.board.mistakes, 1);
    });

    testWidgets('the buttons work and say what a hint costs', (tester) async {
      final game = await _pump(tester, await _prefs(), ArcadeGame.kings);
      expect(find.text('Hint, max 2 stars'), findsOneWidget);
      await tester.tap(byTooltip('Hint, max 2 stars'));
      await tester.pump();
      expect((game as KingsGame).board.kingCount, 1);
      expect(find.text('Hint, 1 used'), findsOneWidget);
      await tester.tap(byTooltip('Undo'));
      await tester.pump();
      expect(game.board.kingCount, 0);
      expect(game.hintsUsed, 1);
    });
  });

  group('screen', () {
    testWidgets('leaving keeps the level, a restart does not', (tester) async {
      final prefs = await _prefs();
      final first = await _pump(tester, prefs, ArcadeGame.kings) as KingsGame;
      first.tapCell(1, 2);
      await tester.tap(byTooltip('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Your progress on this level is kept.'), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();

      final second = await _pump(tester, prefs, ArcadeGame.kings) as KingsGame;
      expect(second.board.kings, [1 * second.board.size + 2]);
      expect(second.hasProgress, isTrue);

      await tester.tap(byTooltip('Restart level'));
      await tester.pumpAndSettle();
      expect(find.textContaining('will be lost'), findsOneWidget);
      await tester.tap(find.text('Restart'));
      // The new game runs, so the screen never settles.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect((_live(tester) as KingsGame).board.kingCount, 0);
      final third = await _pump(tester, prefs, ArcadeGame.kings) as KingsGame;
      expect(third.board.kingCount, 0);
    });

    testWidgets('going to the background keeps the level', (tester) async {
      final prefs = await _prefs();
      final game = await _pump(tester, prefs, ArcadeGame.kings) as KingsGame;
      game.tapCell(0, 1);
      await _background(tester);
      // The app is closed without leaving the game first.
      final next = await _pump(tester, prefs, ArcadeGame.kings) as KingsGame;
      expect(next.board.kings, [1]);
    });

    testWidgets('an earlier level never replaces the kept one', (tester) async {
      final prefs = await _prefs({'level_kings': 5});
      final kept = await _pump(tester, prefs, ArcadeGame.kings) as KingsGame;
      kept.tapCell(0, 1);
      await _background(tester);
      final saved = prefs.getString('saved_game_kings');
      expect(saved, isNotNull);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: ArcadeLevelScreen(
            game: ArcadeGame.kings,
            progress: Progress(prefs),
            settings: Settings(prefs),
            sharedLevel: 5,
          ),
        ),
      );
      await tester.pump();
      final shared = _live(tester) as KingsGame;
      expect(shared.board.kingCount, 0, reason: 'a code starts fresh');
      shared.tapCell(2, 2);
      await _background(tester);
      expect(prefs.getString('saved_game_kings'), saved);
    });

    testWidgets('a won level is not kept', (tester) async {
      final prefs = await _prefs();
      final game = await _pump(tester, prefs, ArcadeGame.kings) as KingsGame;
      game.tapCell(0, 1);
      await _background(tester);
      expect(prefs.getString('saved_game_kings'), isNotNull);
      while (game.toolsOpen) {
        game.hint();
      }
      await tester.pump();
      await tester.pump();
      expect(prefs.getString('saved_game_kings'), isNull);
      expect(Progress(prefs).gameLevel('kings'), 2);
    });

    testWidgets('a level won just before the app closed still counts', (
      tester,
    ) async {
      final winner = _open(ArcadeGame.loopTurn, 1) as PuzzleTools;
      while (winner.toolsOpen) {
        winner.hint();
      }
      final prefs = await _prefs({'hint_seen_loopTurn': true});
      await Progress(prefs).saveGameLevel(
        'loopTurn',
        level: 1,
        moves: winner.moves,
        check: winner.status.value,
      );
      await _pump(tester, prefs, ArcadeGame.loopTurn);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Level complete'), findsOneWidget);
      expect(Progress(prefs).gameLevel('loopTurn'), 2);
    });

    for (final broken in const [
      'no json',
      '{"level":1,"moves":["9999"],"check":"x"}',
      '{"level":1,"moves":[3],"check":"x"}',
      '{"level":1,"moves":["1"],"check":"other counters"}',
    ]) {
      testWidgets('a broken save starts the level fresh: $broken', (
        tester,
      ) async {
        final prefs = await _prefs({'saved_game_kings': broken});
        final game = await _pump(tester, prefs, ArcadeGame.kings);
        expect((game as KingsGame).board.kingCount, 0);
        expect(game.moves, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
