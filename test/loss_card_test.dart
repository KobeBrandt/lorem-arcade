import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/games/arrow_out/arrow_out_game.dart';
import 'package:lorem_arcade/games/tile_tray/tile_tray_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const int _mostTaps = 5000;
const int _stepsAfterTap = 20;
const int _mostSteps = 100;

const String _takeBack = 'Take back last move · 1 star';

ArcadeLevelGame _game(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

Future<SharedPreferences> _prefs(ArcadeGame game, [int level = 1]) {
  SharedPreferences.setMockInitialValues({
    'hint_seen_${game.id}': true,
    'level_${game.id}': level,
  });
  return SharedPreferences.getInstance();
}

Future<void> _open(
  WidgetTester tester,
  SharedPreferences prefs,
  ArcadeGame game, {
  bool endless = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ArcadeLevelScreen(
        key: UniqueKey(),
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
        endless: endless,
      ),
    ),
  );
  await tester.pump();
  while (find.text('Got it').evaluate().isNotEmpty) {
    await tester.tap(find.text('Got it').first);
    await tester.pump();
  }
}

Future<void> _finish(WidgetTester tester, ArcadeResult result) async {
  _game(tester).result.value = result;
  await tester.pump();
  await tester.pump();
}

Future<void> _pastLoss(WidgetTester tester) async {
  await tester.pump(ArcadeLevelScreen.lossTime);
  await tester.pump();
}

/// Taps at random until the level is lost. Returns what the board said
/// before the last move that counted.
Future<String> _playToLoss(WidgetTester tester, Random random) async {
  final game = _game(tester);
  var before = _board(game);
  for (var tap = 0; game.result.value == null; tap++) {
    if (tap > _mostTaps) fail('The level never ends');
    final taps = [
      for (final node in game.semanticsNodes)
        if (node.onTap != null) node.onTap!,
    ];
    final now = _board(game);
    final moves = game.moves.length;
    if (game case final TileTrayGame tray when tray.board.stuck) {
      if (!tray.useSendBack()) tray.useUndo();
    } else {
      taps[random.nextInt(taps.length)]();
    }
    if (game.moves.length > moves) before = now;
    for (var i = 0; i < _stepsAfterTap || game.isMoving; i++) {
      if (i > _mostSteps) break;
      game.update(0.1);
    }
  }
  await tester.pump();
  await tester.pump();
  return before;
}

/// What a screen reader finds, without what is only picked up and not
/// played yet.
String _board(ArcadeLevelGame game) => [
  game.status.value,
  for (final node in game.semanticsNodes)
    node.label.replaceAll(
      RegExp(
        r', (picked|moves next|lit, tap to move here)|'
        r', tap to put the picked die in| In hand\.| Chosen\.|'
        r', [A-Za-z ]+ here scores -?\d+',
      ),
      '',
    ),
].join('\n');

void main() {
  testWidgets('a loss shows the board first, then the card with its numbers', (
    tester,
  ) async {
    final prefs = await _prefs(ArcadeGame.gridGuard);
    await _open(tester, prefs, ArcadeGame.gridGuard);
    final numbers = _game(tester).status.value;
    await _finish(tester, const ArcadeResult.lost('A guard fell'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Level failed'), findsNothing);
    await _pastLoss(tester);
    expect(find.text('Level failed'), findsOneWidget);
    expect(find.text('A guard fell\n$numbers'), findsOneWidget);
  });

  testWidgets('a game that waited itself shows the card at once', (
    tester,
  ) async {
    final prefs = await _prefs(ArcadeGame.powerClimb);
    await _open(tester, prefs, ArcadeGame.powerClimb);
    await _finish(tester, const ArcadeResult.lost('Too strong'));
    expect(find.text('Level failed'), findsOneWidget);
  });

  testWidgets('leaving while the lost board shows is safe', (tester) async {
    final prefs = await _prefs(ArcadeGame.gridGuard);
    await _open(tester, prefs, ArcadeGame.gridGuard);
    await _finish(tester, const ArcadeResult.lost('A guard fell'));
    await tester.pumpWidget(const SizedBox());
    await _pastLoss(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('See the board hides the card until the next tap', (
    tester,
  ) async {
    final prefs = await _prefs(ArcadeGame.gridGuard);
    await _open(tester, prefs, ArcadeGame.gridGuard);
    await _finish(tester, const ArcadeResult.lost('A guard fell'));
    await _pastLoss(tester);
    await tester.tap(find.text('See the board'));
    await tester.pump();
    expect(find.text('Level failed'), findsNothing);
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    expect(find.text('Level failed'), findsOneWidget);
  });

  for (final game in ArcadeGame.values.where((g) => g.takesMovesBack)) {
    testWidgets('${game.title}: the last move can be taken back', (
      tester,
    ) async {
      const level = 6;
      final prefs = await _prefs(game, level);
      await _open(tester, prefs, game);
      final random = Random(3);
      String before;
      do {
        before = await _playToLoss(tester, random);
        if (!_game(tester).result.value!.won) break;
        await tester.tap(find.text('Next level'));
        await tester.pump();
        await tester.pump();
      } while (true);
      await _pastLoss(tester);
      final label = game.hasFreeUndo ? 'Undo last building' : _takeBack;
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump();
      expect(_game(tester).result.value, isNull);
      expect(_board(_game(tester)), before);
    });
  }

  testWidgets('a win after taking back gives one star, also later on', (
    tester,
  ) async {
    const game = ArcadeGame.arrowOut;
    const level = 6;
    final prefs = await _prefs(game, level);
    await _open(tester, prefs, game);
    await _playToLoss(tester, Random(3));
    await _pastLoss(tester);
    await tester.tap(find.text(_takeBack));
    await tester.pump();
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(Progress(prefs).savedGameLevel(game.id, level)!.tookBack, isTrue);
    await _open(tester, prefs, game);
    await _finish(tester, const ArcadeResult.won(3));
    expect(Progress(prefs).gameLevelStars(game.id, level), 1);
    expect(find.textContaining('it is 1 star'), findsOneWidget);
  });

  testWidgets('losing again at the same move goes one move further back', (
    tester,
  ) async {
    const game = ArcadeGame.arrowOut;
    final prefs = await _prefs(game, 6);
    await _open(tester, prefs, game);
    await _playToLoss(tester, Random(3));
    final lostAfter = _game(tester).moves.length;
    final lastMove = _game(tester).moves.last;
    await _pastLoss(tester);
    await tester.tap(find.text(_takeBack));
    await tester.pump();
    expect(_game(tester).moves, hasLength(lostAfter - 1));
    (_game(tester) as ArrowOutGame).tapBlock(int.parse(lastMove));
    await tester.pump();
    await tester.pump();
    await _pastLoss(tester);
    await tester.tap(find.text(_takeBack));
    await tester.pump();
    expect(_game(tester).moves, hasLength(lostAfter - 2));
  });

  testWidgets('Rail Lay and endless runs offer no move back', (tester) async {
    final rail = await _prefs(ArcadeGame.railLay);
    await _open(tester, rail, ArcadeGame.railLay);
    await _finish(tester, const ArcadeResult.lost('Out of track'));
    await _pastLoss(tester);
    expect(find.text(_takeBack), findsNothing);
    final cog = await _prefs(ArcadeGame.cogClash);
    await _open(tester, cog, ArcadeGame.cogClash, endless: true);
    await _finish(tester, const ArcadeResult.ended(3, 'The wall fell'));
    await _pastLoss(tester);
    expect(find.text('Run over'), findsOneWidget);
    expect(find.text(_takeBack), findsNothing);
  });

  testWidgets('an endless run names the achievement it unlocked', (
    tester,
  ) async {
    final prefs = await _prefs(ArcadeGame.cogClash);
    await _open(tester, prefs, ArcadeGame.cogClash, endless: true);
    await _finish(tester, const ArcadeResult.ended(500, 'The wall fell'));
    await _pastLoss(tester);
    expect(find.textContaining('Achievement unlocked: '), findsOneWidget);
  });
}
