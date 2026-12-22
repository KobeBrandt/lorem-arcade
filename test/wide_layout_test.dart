import 'dart:ui' show PointerDeviceKind;

import 'package:flame/game.dart';
import 'package:flutter/gestures.dart' show kPressTimeout;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/duel_catalog.dart';
import 'package:lorem_arcade/arcade/duel_screen.dart';
import 'package:lorem_arcade/arcade/game_frame.dart';
import 'package:lorem_arcade/arcade/how_to_play_card.dart';
import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/games/douse/douse_game.dart';
import 'package:lorem_arcade/games/gate_drop/gate_drop_game.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_game.dart';
import 'package:lorem_arcade/games/kings/kings_game.dart';
import 'package:lorem_arcade/games/spoke_spin/spoke_model.dart';
import 'package:lorem_arcade/games/spoke_spin/spoke_spin_game.dart';
import 'package:lorem_arcade/games/totter_tower/totter_tower_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:lorem_arcade/ui/wide_layout.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Size _pc = Size(1440, 810);
const Size _phone = Size(390, 844);

const Duration _frame = Duration(milliseconds: 16);

void _setWindow(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<SharedPreferences> _prefs([Map<String, Object> more = const {}]) {
  SharedPreferences.setMockInitialValues({
    for (final game in ArcadeGame.values) 'hint_seen_${game.id}': true,
    for (final mode in GameMode.values) 'tutorial_${mode.name}': true,
    ...more,
  });
  return SharedPreferences.getInstance();
}

ArcadeLevelGame _gameOf(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

Future<ArcadeLevelGame> _openLevel(
  WidgetTester tester,
  ArcadeGame game, {
  Size window = _pc,
  Map<String, Object> prefs = const {},
}) async {
  _setWindow(tester, window);
  final stored = await _prefs(prefs);
  await tester.pumpWidget(
    MaterialApp(
      home: ArcadeLevelScreen(
        key: UniqueKey(),
        game: game,
        progress: Progress(stored),
        settings: Settings(stored),
      ),
    ),
  );
  await tester.pump(_frame);
  await tester.pump(_frame);
  return _gameOf(tester);
}

Future<void> _close(WidgetTester tester) => tester.pumpWidget(const SizedBox());

Rect _boardOf(WidgetTester tester) =>
    tester.getRect(find.byType(GameWidget<ArcadeLevelGame>));

void main() {
  group('window size', () {
    test('a PC window and a tablet in landscape are wide', () {
      expect(isWideWindow(_pc), isTrue);
      expect(isWideWindow(const Size(1280, 800)), isTrue);
    });

    test('phones, portrait tablets and narrow windows are not', () {
      expect(isWideWindow(_phone), isFalse);
      expect(isWideWindow(const Size(932, 430)), isFalse);
      expect(isWideWindow(const Size(900, 1200)), isFalse);
      expect(isWideWindow(const Size(800, 600)), isFalse);
    });

    test('a board zooms to fill the area, within limits', () {
      expect(boardScale(const Size(900, 750), const Size(500, 500)), 1.5);
      expect(boardScale(const Size(300, 300), const Size(500, 500)), 1);
      expect(
        boardScale(const Size(2000, 2000), const Size(100, 100)),
        maxBoardScale,
      );
    });
  });

  group('level screen', () {
    testWidgets('a wide window has the board at full height beside a panel', (
      tester,
    ) async {
      await _openLevel(tester, ArcadeGame.kings);
      expect(find.byType(SidePanel), findsOneWidget);
      final board = _boardOf(tester);
      expect(board.height, moreOrLessEquals(_pc.height));
      expect(board.left, 0);
      expect(board.width, moreOrLessEquals(_pc.width - sidePanelWidth));
      expect(find.text('How to play'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('left-handed players get the panel on the left', (
      tester,
    ) async {
      await _openLevel(
        tester,
        ArcadeGame.kings,
        prefs: {'setting_left_handed': true, 'left_handed': true},
      );
      expect(_boardOf(tester).right, moreOrLessEquals(_pc.width));
      await _close(tester);
    });

    testWidgets('a phone keeps the bar above the board', (tester) async {
      await _openLevel(tester, ArcadeGame.kings, window: _phone);
      expect(find.byType(SidePanel), findsNothing);
      expect(_boardOf(tester).width, _phone.width);
      await _close(tester);
    });

    testWidgets('resizing the window keeps the running game', (tester) async {
      final game = await _openLevel(tester, ArcadeGame.kings) as KingsGame;
      await tester.tapAt(_cellOnScreen(tester, game));
      await tester.pump(kPressTimeout);
      tester.view.physicalSize = _phone;
      await tester.pump();
      await tester.pump(_frame);
      expect(_gameOf(tester), same(game));
      expect(game.isAttached, isTrue);
      expect(game.canUndo, isTrue);
      expect(tester.takeException(), isNull);
      await _close(tester);
    });

    testWidgets('a mouse click hits the cell under it on a zoomed board', (
      tester,
    ) async {
      final game = await _openLevel(tester, ArcadeGame.kings) as KingsGame;
      expect(_boardOf(tester).height / game.size.y, greaterThan(1.2));
      expect(game.canUndo, isFalse);
      await tester.tapAt(
        _cellOnScreen(tester, game),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(kPressTimeout);
      expect(game.canUndo, isTrue);
      await _close(tester);
    });

    for (final game in ArcadeGame.values) {
      testWidgets('${game.title} fits a PC, a laptop and a tablet', (
        tester,
      ) async {
        for (final window in const [_pc, Size(1024, 600), Size(1280, 800)]) {
          await _openLevel(tester, game, window: window);
          await tester.pump(_frame);
          expect(tester.takeException(), isNull, reason: '$window');
          final full = _gameOf(tester).fullSize;
          if (full != null) expect(full.width, lessThan(1000));
          await _close(tester);
        }
      });
    }
  });

  group('shortcuts', () {
    testWidgets('Z takes a move back and H plays a hint', (tester) async {
      final game = await _openLevel(tester, ArcadeGame.kings) as KingsGame;
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      expect(game.hintsUsed, 1);
      expect(game.canUndo, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      expect(game.canUndo, isFalse);
      await _close(tester);
    });

    testWidgets('they also work on a phone with a keyboard', (tester) async {
      final game = await _openLevel(
        tester,
        ArcadeGame.kings,
        window: _phone,
      ) as KingsGame;
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      expect(game.hintsUsed, 1);
      await _close(tester);
    });

    testWidgets('Ctrl+Z and Ctrl+R stay with the browser', (tester) async {
      final game = await _openLevel(tester, ArcadeGame.kings) as KingsGame;
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(game.canUndo, isTrue);
      expect(find.text('Restart this level?'), findsNothing);
      await _close(tester);
    });

    testWidgets('R asks first when there is progress to lose', (tester) async {
      final game = await _openLevel(tester, ArcadeGame.kings);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pump(_frame);
      final fresh = _gameOf(tester);
      expect(fresh, isNot(same(game)));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      expect((fresh as KingsGame).hintsUsed, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Restart this level?'), findsOneWidget);
      expect(_gameOf(tester), same(fresh));
      await _close(tester);
    });

    testWidgets('? opens the rules and Escape closes them', (tester) async {
      await _openLevel(tester, ArcadeGame.kings);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
      await tester.pump();
      expect(find.byType(HowToPlayCard), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byType(HowToPlayCard), findsNothing);
      await _close(tester);
    });

    testWidgets('Escape pauses a real-time game and resumes it', (
      tester,
    ) async {
      final game = await _openLevel(tester, ArcadeGame.spokeSpin);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('Paused'), findsOneWidget);
      expect(game.paused, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('Paused'), findsNothing);
      expect(game.paused, isFalse);
      await _close(tester);
    });

    testWidgets('a game takes no keys behind the Paused card', (tester) async {
      final game =
          await _openLevel(tester, ArcadeGame.spokeSpin) as SpokeSpinGame;
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(game.play.fired, 0);
      await _close(tester);
    });
  });

  group('focus', () {
    testWidgets('a click on the board takes the keys back from a button', (
      tester,
    ) async {
      final game = await _openLevel(tester, ArcadeGame.douse) as DouseGame;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      expect(game.sideways, 0);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.tapAt(_boardOf(tester).center);
      await tester.pump(kPressTimeout);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      expect(game.sideways, 1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await _close(tester);
    });

    testWidgets('Resume with the keyboard gives the keys to the game', (
      tester,
    ) async {
      final game =
          await _openLevel(tester, ArcadeGame.spokeSpin) as SpokeSpinGame;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('Paused'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(game.play.fired, 1);
      expect(_gameOf(tester), same(game));
      await _close(tester);
    });
  });

  testWidgets('two quick Escapes leave the level but not the hub', (
    tester,
  ) async {
    _setWindow(tester, _pc);
    final stored = await _prefs();
    await tester.pumpWidget(const MaterialApp(home: Text('hub')));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => ArcadeLevelScreen(
              game: ArcadeGame.kings,
              progress: Progress(stored),
              settings: Settings(stored),
            ),
          ),
        );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ArcadeLevelScreen), findsNothing);
    expect(find.text('hub'), findsOneWidget);
  });

  testWidgets('R while a result is saved starts no new level', (tester) async {
    final game = await _openLevel(tester, ArcadeGame.loopTurn);
    game.result.value = const ArcadeResult.won(3);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    await tester.pump(_frame);
    expect(_gameOf(tester), same(game));
    expect(find.text('Level complete'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a low wide window shows the whole Spoke Spin launcher', (
    tester,
  ) async {
    for (final height in const [480.0, 560.0, 600.0, 810.0]) {
      final game = await _openLevel(
        tester,
        ArcadeGame.spokeSpin,
        window: Size(1024, height),
      ) as SpokeSpinGame;
      final base = game.toScreen(0, launchY + spokeLength).dy;
      expect(base + 9, lessThanOrEqualTo(game.size.y), reason: '$height');
      await _close(tester);
    }
  });

  group('game keys', () {
    testWidgets('Space fires once in Spoke Spin, also when held', (
      tester,
    ) async {
      final game =
          await _openLevel(tester, ArcadeGame.spokeSpin) as SpokeSpinGame;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      expect(game.play.fired, 1);
      await _close(tester);
    });

    testWidgets('Space presses a focused button, not the game', (tester) async {
      final game =
          await _openLevel(tester, ArcadeGame.spokeSpin) as SpokeSpinGame;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(game.play.fired, 0);
      await _close(tester);
    });

    testWidgets('the arrows steer Douse while held', (tester) async {
      final game = await _openLevel(tester, ArcadeGame.douse) as DouseGame;
      final start = game.steerX;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(_frame);
      await tester.pump(_frame);
      expect(game.started, isTrue);
      expect(game.steerX, greaterThan(start));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      final there = game.steerX;
      await tester.pump(_frame);
      expect(game.steerX, there);
      await _close(tester);
    });

    testWidgets('a pause lets go of the arrows', (tester) async {
      final game = await _openLevel(tester, ArcadeGame.douse) as DouseGame;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
      expect(game.sideways, -1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(game.sideways, 0);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
      await _close(tester);
    });

    testWidgets('Gate Drop moves the cup and pours while Space is down', (
      tester,
    ) async {
      final game =
          await _openLevel(tester, ArcadeGame.gateDrop) as GateDropGame;
      final start = game.cupX;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(_frame);
      await tester.pump(_frame);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
      expect(game.cupX, lessThan(start));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      expect(game.pouring, isTrue);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      expect(game.pouring, isFalse);
      await _close(tester);
    });

    testWidgets('Totter Tower moves, turns and drops', (tester) async {
      final game =
          await _openLevel(tester, ArcadeGame.totterTower) as TotterTowerGame;
      final start = game.play.hangX;
      final turns = game.play.turns;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(_frame);
      await tester.pump(_frame);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      expect(game.play.hangX, greaterThan(start));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(game.play.turns, isNot(turns));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(game.play.falling, isNotNull);
      await _close(tester);
    });

    testWidgets('Ice Push slides with the arrows, Z undoes once', (
      tester,
    ) async {
      final game = await _openLevel(tester, ArcadeGame.icePush) as IcePushGame;
      for (final key in const [
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowLeft,
      ]) {
        await tester.sendKeyEvent(key);
      }
      final moves = game.moves.length;
      expect(moves, greaterThan(0));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      expect(game.moves.where((move) => move == 'z'), hasLength(1));
      await _close(tester);
    });
  });

  testWidgets('a two-player match has the panel and the keys', (tester) async {
    _setWindow(tester, _pc);
    final stored = await _prefs();
    await tester.pumpWidget(
      MaterialApp(
        home: DuelScreen(
          game: ArcadeGame.values.firstWhere((game) => game.hasDuel),
          progress: Progress(stored),
          settings: Settings(stored),
        ),
      ),
    );
    expect(find.byType(SidePanel), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pump();
    expect(find.byType(HowToPlayCard), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byType(HowToPlayCard), findsNothing);
    await tester.tap(find.text('Tap to start'));
    await tester.pump(_frame);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('Color Flow has the panel, zoomed tubes and the keys', (
    tester,
  ) async {
    _setWindow(tester, _pc);
    final stored = await _prefs();
    await tester.runAsync(
      () => tester.pumpWidget(
        MaterialApp(
          home: GameScreen(
            mode: GameMode.levels,
            progress: Progress(stored),
            settings: Settings(stored),
            sounds: const SilentSounds(),
          ),
        ),
      ),
    );
    final game = tester
        .widget<GameWidget<ColorFlowGame>>(
          find.byType(GameWidget<ColorFlowGame>),
        )
        .game!;
    for (var i = 0; i < 100 && game.status != GameStatus.playing; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(_frame);
    }
    expect(game.status, GameStatus.playing);
    if (find.text('Got it').evaluate().isNotEmpty) {
      await tester.tap(find.text('Got it'));
      await tester.pump();
    }
    expect(find.byType(SidePanel), findsOneWidget);
    for (var i = 0; i < game.tubeCount; i++) {
      final tube = game.tubeTapRect(i);
      expect(tube.right, lessThanOrEqualTo(_pc.width - sidePanelWidth));
      expect(tube.bottom, lessThanOrEqualTo(_pc.height));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
    expect(game.isPaused, isTrue);
    for (var i = 0; i < 60; i++) {
      await tester.pump(_frame);
    }
    expect(game.paused, isTrue);
    tester.view.physicalSize = _phone;
    await tester.pump();
    expect(game.paused, isFalse, reason: 'draws the moved board');
    await tester.pump(_frame);
    expect(game.tubeTapRect(0).right, lessThan(_phone.width));
    expect(find.text('Paused'), findsOneWidget);
    tester.view.physicalSize = _pc;
    await tester.pump();
    await tester.pump(_frame);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Paused'), findsNothing);
    expect(game.isPaused, isFalse);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });
}

/// The middle of the first cell of [game] on the screen.
Offset _cellOnScreen(WidgetTester tester, KingsGame game) {
  final box = tester.renderObject<RenderBox>(
    find.byType(GameWidget<ArcadeLevelGame>),
  );
  final cell = game.gridRect.topLeft + Offset(game.cell / 2, game.cell / 2);
  return box.localToGlobal(cell);
}
