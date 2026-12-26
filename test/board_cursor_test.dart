import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_hints.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/board_cursor.dart';
import 'package:lorem_arcade/arcade/game_keys.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/beam_bend/beam_bend_game.dart';
import 'package:lorem_arcade/games/isle_link/isle_link_game.dart';
import 'package:lorem_arcade/games/kings/kings_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/english.dart';

final _arrows = {
  LogicalKeyboardKey.arrowUp: Offset(0, -1),
  LogicalKeyboardKey.arrowDown: Offset(0, 1),
  LogicalKeyboardKey.arrowLeft: Offset(-1, 0),
  LogicalKeyboardKey.arrowRight: Offset(1, 0),
};

ArcadeLevelGame _build(ArcadeGame kind, int level) => kind.create(
  ArcadeSetup(
    level: level,
    style: const BlockStyle(palette: AppColors.blocks),
    haptics: false,
  ),
)..onGameResize(Vector2(380, 640));

Future<void> _open(WidgetTester tester, ArcadeGame kind) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(412, 915);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'level_${kind.id}': 5,
    'hint_seen_${kind.id}': true,
    for (final rule in kind.hint.rulesUpTo(5))
      'hint_seen_${kind.id}_${rule.id}': true,
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    MaterialApp(
      home: ArcadeLevelScreen(
        game: kind,
        progress: Progress(prefs),
        settings: Settings(prefs),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

ArcadeLevelGame _game(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

Rect? _spot(WidgetTester tester) => tester
    .widget<BoardCursorView>(find.byType(BoardCursorView))
    .cursor
    .spot
    .value;

List<ArcadeSemanticsNode> _tappable(ArcadeLevelGame game) => [
  for (final node in game.semanticsNodes)
    if (node.onTap != null) node,
];

/// The arrow keys from spot [start] to every spot they reach.
Map<int, List<LogicalKeyboardKey>> _routes(
  List<ArcadeSemanticsNode> spots,
  int start,
) {
  final routes = <int, List<LogicalKeyboardKey>>{start: []};
  final queue = [start];
  while (queue.isNotEmpty) {
    final at = queue.removeAt(0);
    for (final MapEntry(key: key, value: direction) in _arrows.entries) {
      final next = spots.indexOf(
        BoardCursor.nextSpot(spots, spots[at], direction),
      );
      if (routes.containsKey(next)) continue;
      routes[next] = [...routes[at]!, key];
      queue.add(next);
    }
  }
  return routes;
}

/// Walks to the spot at [rect] with the arrows and taps it with Enter.
Future<void> _enter(WidgetTester tester, Rect rect) async {
  if (_spot(tester) == null) {
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
  }
  final spots = _tappable(_game(tester));
  final at = spots.indexWhere((node) => node.rect == _spot(tester));
  final to = spots.indexWhere((node) => node.rect == rect);
  for (final key in _routes(spots, at)[to]!) {
    await tester.sendKeyEvent(key);
  }
  expect(_spot(tester), rect);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  for (final kind in ArcadeGame.values) {
    final sample = _build(kind, 1);
    if (!sample.hasBoardCursor) continue;
    test('${kind.title}: the arrows reach every spot from every spot', () {
      for (var level = 1; level <= 60; level++) {
        final spots = _tappable(_build(kind, level));
        expect(spots, isNotEmpty, reason: 'level $level');
        for (var start = 0; start < spots.length; start++) {
          final reached = _routes(spots, start).keys.toSet();
          final missed = [
            for (final (i, node) in spots.indexed)
              if (!reached.contains(i)) node.label,
          ];
          expect(missed, isEmpty, reason: 'level $level from $start');
        }
      }
    });
  }

  test('the cursor plays every turn-based game without arrows of its own', () {
    for (final kind in ArcadeGame.values) {
      final game = _build(kind, 1);
      expect(
        game.hasBoardCursor,
        !game.isRealTime && kind != ArcadeGame.icePush,
        reason: kind.title,
      );
    }
  });

  testWidgets('Kings is won with only arrows and Enter', (tester) async {
    await _open(tester, ArcadeGame.kings);
    final game = _game(tester) as KingsGame;
    final size = game.board.size;
    final kings = [
      for (var row = 0; row < size; row++)
        row * size + game.board.puzzle.solution[row],
    ];
    for (final cell in kings) {
      for (var i = 0; i < 2 && game.result.value == null; i++) {
        if (game.semanticsNodes[cell].label.contains('king')) break;
        await _enter(tester, game.semanticsNodes[cell].rect);
      }
    }
    await tester.pump(const Duration(seconds: 1));
    expect(game.result.value?.won, isTrue);
    await _close(tester);
  });

  testWidgets('Isle Link is won with only arrows and Enter', (tester) async {
    await _open(tester, ArcadeGame.isleLink);
    final game = _game(tester) as IsleLinkGame;
    for (final (edge, bridges) in game.puzzle.solution.indexed) {
      for (var i = 0; i < bridges; i++) {
        await _enter(tester, _tappable(game)[edge].rect);
      }
    }
    await tester.pump(const Duration(seconds: 1));
    expect(game.result.value?.won, isTrue);
    await _close(tester);
  });

  testWidgets('Backspace takes a piece off in Beam Bend', (tester) async {
    await _open(tester, ArcadeGame.beamBend);
    final game = _game(tester) as BeamBendGame;
    final free = game.semanticsNodes.firstWhere(
      (n) => n.label.endsWith('open'),
    );
    await _enter(tester, _tappable(game).last.rect);
    if (game.selected == null) await _enter(tester, _tappable(game).last.rect);
    await _enter(tester, free.rect);
    expect(game.board.placed, hasLength(1));
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    expect(game.board.placed, isEmpty);
    await _close(tester);
  });

  testWidgets('Tab goes round over the buttons and the board', (tester) async {
    await _open(tester, ArcadeGame.kings);
    var stops = 0;
    while (_spot(tester) == null && stops < 12) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      stops++;
    }
    expect(_spot(tester), isNotNull);
    final before = _spot(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(_spot(tester), isNot(before));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_spot(tester), isNull);
    await _close(tester);
  });

  testWidgets('a touch hides the cursor and a card blocks it', (tester) async {
    await _open(tester, ArcadeGame.kings);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    final spot = _spot(tester);
    expect(spot, isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    final before = _game(tester).semanticsNodes.first.label;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(_game(tester).semanticsNodes.first.label, before);
    expect(_spot(tester), spot);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    await tester.tapAt(tester.getCenter(find.byType(BoardCursorView)));
    await tester.pump(const Duration(milliseconds: 50));
    expect(_spot(tester), isNull);
    await _close(tester);
  });

  testWidgets('a wide window lists the keys', (tester) async {
    await _open(tester, ArcadeGame.kings);
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pump();
    for (final KeyHelp(:action) in BoardCursor.help) {
      expect(find.text(action(englishTexts)), findsOneWidget);
    }
    await _close(tester);
  });
}
