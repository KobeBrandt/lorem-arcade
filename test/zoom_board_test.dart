import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/zoom_board.dart';
import 'package:lorem_arcade/games/kings/kings_game.dart';
import 'package:lorem_arcade/games/shikaku/shikaku_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/finders.dart';

final Finder _board = find.byType(GameWidget<ArcadeLevelGame>);

ArcadeLevelGame _game(WidgetTester tester) =>
    tester.widget<GameWidget<ArcadeLevelGame>>(_board).game!;

/// Opens [level] of [game] on a phone of 360 dp wide.
Future<ArcadeLevelGame> _open(
  WidgetTester tester,
  ArcadeGame game, {
  int level = 12,
}) async {
  tester.view
    ..physicalSize = const Size(360, 780)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'hint_seen_${game.id}': true,
    'level_${game.id}': level,
  });
  final prefs = await SharedPreferences.getInstance();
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
  for (var i = 0; i < 5; i++) {
    final cards = find.text('Got it');
    if (cards.evaluate().isEmpty) break;
    await tester.tap(cards.first);
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 100));
  return _game(tester);
}

/// Puts two fingers around [center] and spreads them to [times] as far.
Future<void> _pinch(
  WidgetTester tester,
  Offset center, {
  double times = 2,
  Duration between = Duration.zero,
}) async {
  const span = Offset(30, 0);
  final one = await tester.startGesture(center - span, pointer: 11);
  await tester.pump(between);
  final two = await tester.startGesture(center + span, pointer: 12);
  await tester.pump(const Duration(milliseconds: 16));
  for (var i = 1; i <= 4; i++) {
    final reach = span * (1 + (times - 1) * i / 4);
    await one.moveTo(center - reach);
    await two.moveTo(center + reach);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await one.up();
  await two.up();
  await tester.pump(const Duration(milliseconds: 500));
}

/// How much larger the board is drawn.
double _zoom(WidgetTester tester) =>
    tester.getRect(_board).width / tester.getSize(find.byType(ZoomBoard)).width;

void main() {
  for (final type in ArcadeGame.values) {
    testWidgets('${type.title}: a slow pinch plays nothing', (tester) async {
      final game = await _open(tester, type, level: 4);
      if (game.isRealTime) return;
      final before = game.semanticsSummary;
      final center = tester.getCenter(_board);
      for (final wait in [0, 60, 300]) {
        for (final at in [const Offset(0, -90), Offset.zero]) {
          await _pinch(
            tester,
            center + at,
            times: 1.2,
            between: Duration(milliseconds: wait),
          );
        }
      }
      expect(game.hasProgress, isFalse);
      expect(game.semanticsSummary, before);
      expect(_zoom(tester), greaterThan(1));
    });
  }

  testWidgets('a Kings cell is 60 dp at twice the size, and a tap finds it', (
    tester,
  ) async {
    final game = await _open(tester, ArcadeGame.kings, level: 40) as KingsGame;
    expect(game.board.size, 9);
    await _pinch(tester, tester.getCenter(_board));
    expect(_zoom(tester), closeTo(2, 0.01));
    expect(game.cell * _zoom(tester), greaterThanOrEqualTo(60));

    final box = tester.renderObject<RenderBox>(_board);
    final cell = game.semanticsNodes.firstWhere(
      (node) =>
          (Offset.zero & const Size(360, 780)).contains(
            box.localToGlobal(node.rect.center),
          ) &&
          box.localToGlobal(node.rect.center).dy > 300,
    );
    final label = cell.label;
    await tester.tapAt(box.localToGlobal(cell.rect.center));
    await tester.pump();
    final changed = [
      for (final node in game.semanticsNodes)
        if (node.rect == cell.rect) node.label,
    ];
    // Lets the tap recognizer finish.
    await tester.pump(const Duration(seconds: 1));
    expect(changed, isNot([label]));
    expect(game.hasProgress, isTrue);
  });

  testWidgets('the zoom stops at 2.5 and the button shows the whole board', (
    tester,
  ) async {
    await _open(tester, ArcadeGame.kings);
    expect(byTooltip('Whole board'), findsNothing);
    await _pinch(tester, tester.getCenter(_board), times: 5);
    expect(_zoom(tester), closeTo(ZoomBoard.maxZoom, 0.01));
    await tester.tap(byTooltip('Whole board'));
    await tester.pump();
    expect(_zoom(tester), 1);
    await _pinch(tester, tester.getCenter(_board), times: 0.5);
    expect(_zoom(tester), 1);
  });

  testWidgets('a new level starts with the whole board', (tester) async {
    final game = await _open(tester, ArcadeGame.kings);
    await _pinch(tester, tester.getCenter(_board));
    game.result.value = const ArcadeResult.won(3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Next level'));
    await tester.pump();
    await tester.pump();
    expect(_game(tester), isNot(same(game)));
    expect(_zoom(tester), 1);
  });

  testWidgets('a second finger takes back a drag, one finger draws', (
    tester,
  ) async {
    final game = await _open(tester, ArcadeGame.shikaku) as ShikakuGame;
    final at = tester.getCenter(_board) - const Offset(80, 80);
    final one = await tester.startGesture(at, pointer: 21);
    await tester.pump(const Duration(milliseconds: 100));
    await one.moveBy(const Offset(60, 0));
    await one.moveBy(const Offset(10, 40));
    await tester.pump();
    expect(game.preview, isNotNull);
    final two = await tester.startGesture(
      at + const Offset(0, 120),
      pointer: 22,
    );
    await tester.pump();
    expect(game.preview, isNull);
    await one.up();
    await two.up();
    await tester.pump();
    expect(game.hasProgress, isFalse);

    await tester.dragFrom(at, const Offset(70, 40));
    await tester.pump();
    expect(game.hasProgress, isTrue);
    // Lets the tap recognizer finish.
    await tester.pump(const Duration(seconds: 1));
  });

  for (final type in [
    ArcadeGame.bankShot,
    ArcadeGame.beamBend,
    ArcadeGame.diceForge,
    ArcadeGame.isleLink,
    ArcadeGame.mergeMuster,
    ArcadeGame.shikaku,
    ArcadeGame.totterTower,
  ]) {
    testWidgets('${type.title}: a drag the phone takes away plays nothing', (
      tester,
    ) async {
      final game = await _open(tester, type, level: 9);
      final area = tester.getRect(_board).deflate(20);
      for (var x = 0; x < 6; x++) {
        for (var y = 0; y < 8; y++) {
          final finger = await tester.startGesture(
            area.topLeft + Offset(area.width * x / 6, area.height * y / 8),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await finger.moveBy(const Offset(20, 0));
          await finger.moveBy(const Offset(40, 0));
          await finger.cancel();
          await tester.pump();
          expect(game.hasProgress, isFalse, reason: '$x, $y');
        }
      }
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
