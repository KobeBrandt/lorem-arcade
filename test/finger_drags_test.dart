import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/finger_drags.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/bank_shot/bank_shot_game.dart';
import 'package:lorem_arcade/games/beam_bend/beam_bend_game.dart';
import 'package:lorem_arcade/games/dig_flow/dig_flow_game.dart';
import 'package:lorem_arcade/games/gate_drop/gate_drop_game.dart';
import 'package:lorem_arcade/games/glyph_glow/glyph_glow_game.dart';
import 'package:lorem_arcade/games/ink_ramp/ink_ramp_controls.dart';
import 'package:lorem_arcade/games/ink_ramp/ink_ramp_game.dart';
import 'package:lorem_arcade/games/isle_link/isle_link_game.dart';
import 'package:lorem_arcade/games/merge_muster/merge_muster_game.dart';
import 'package:lorem_arcade/games/shikaku/shikaku_game.dart';
import 'package:lorem_arcade/games/star_stitch/star_stitch_game.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:material_ui/material_ui.dart';

const _setup = ArcadeSetup(
  level: 1,
  style: BlockStyle(palette: AppColors.blocks),
  sounds: SilentSounds(),
  haptics: false,
);

/// How far along the way each move of a quick drag gets.
const _quick = [0.3, 1.0];
final _slow = [for (var i = 1; i <= 40; i++) i / 40];

Future<void> _show(WidgetTester tester, ArcadeLevelGame game) async {
  // Not in the corner, so screen and game coordinates differ.
  await tester.pumpWidget(
    MaterialApp(
      home: Padding(
        padding: const EdgeInsets.only(left: 40, top: 30),
        child: GameWidget(key: UniqueKey(), game: game),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Offset _onScreen(WidgetTester tester, Offset at) =>
    tester.getTopLeft(find.byWidgetPredicate((w) => w is GameWidget)) + at;

/// Drags from [from] to [to] in game coordinates; [way] holds the share
/// done after each move. The finger stays down.
Future<TestGesture> _drag(
  WidgetTester tester,
  Offset from,
  Offset to,
  List<double> way,
) async {
  final gesture = await tester.startGesture(_onScreen(tester, from));
  await tester.pump(const Duration(milliseconds: 50));
  for (final share in way) {
    await gesture.moveTo(_onScreen(tester, Offset.lerp(from, to, share)!));
  }
  return gesture;
}

/// Checks that a quick and a slow drag of [plan] both leave [read] at
/// [expected].
Future<void> _check<G extends ArcadeLevelGame>(
  WidgetTester tester,
  G Function() create,
  (Offset, Offset) Function(G game) plan,
  Object? Function(G game) read,
  Object? Function(G game) expected,
) async {
  for (final way in [_quick, _slow]) {
    final game = create();
    await _show(tester, game);
    expect(game, isA<FingerDrags>());
    final (from, to) = plan(game);
    final gesture = await _drag(tester, from, to, way);
    expect(read(game), expected(game), reason: '${way.length} moves');
    await gesture.up();
    await tester.pump();
  }
}

void main() {
  testWidgets('Shikaku picks the cells under the finger', (tester) async {
    await _check(
      tester,
      () => ShikakuGame(_setup),
      (game) => (
        game.cellRect(0, 0).center,
        game.cellRect(0, 2).center + Offset(0, game.cell * 0.4),
      ),
      (game) => (game.preview!.width, game.preview!.height),
      (_) => (1, 3),
    );
  });

  testWidgets('Ink Ramp uses the same ink at any speed', (tester) async {
    final left = <double>[];
    for (final way in [_quick, _slow]) {
      final game = InkRampGame(_setup);
      await _show(tester, game);
      final gesture = await _drag(
        tester,
        game.toScreen(const Offset(20, 60)),
        game.toScreen(const Offset(50, 70)),
        way,
      );
      await gesture.up();
      left.add(game.inkLeft / game.board.budget);
    }
    expect(left.first, closeTo(left.last, 0.02));
  });

  testWidgets('Dig Flow digs where the finger is', (tester) async {
    Offset at(DigFlowGame game, double x, double y) =>
        game.fieldRect.topLeft + Offset(x, y) * game.cell;
    await _check(
      tester,
      () => DigFlowGame(_setup),
      (game) => (at(game, 5, 30), at(game, 5, 40)),
      (game) => (game.brush!.x.round(), game.brush!.y.round()),
      (_) => (5, 40),
    );
  });

  testWidgets('Isle Link drops the drag back on the island', (tester) async {
    await _check(
      tester,
      () => IsleLinkGame(_setup),
      (game) {
        final edge = game.puzzle.edges.first;
        return (game.islandCenter(edge.a), game.islandCenter(edge.b));
      },
      (game) => game.dragEdge,
      (_) => 0,
    );
  });

  testWidgets('Glyph Glow ends the stroke under the finger', (tester) async {
    // Three equal cells in a row, so the stroke has no slip that ends it.
    final puzzle = GlyphGlowGame(_setup).puzzle;
    final cells = puzzle.solution;
    final start = [
      for (var i = 0; i < cells.length; i++)
        if (i % puzzle.cols + 2 < puzzle.cols &&
            cells[i] == cells[i + 1] &&
            cells[i] == cells[i + 2])
          i,
    ].first;
    final (row, col) = (start ~/ puzzle.cols, start % puzzle.cols);
    await _check(
      tester,
      () => GlyphGlowGame(_setup)..pickTool(cells[start]),
      (game) => (
        game.cellRect(row, col).center,
        game.cellRect(row, col + 2).center,
      ),
      (game) => game.strokeTo,
      (_) => (row, col + 2),
    );
  });

  testWidgets('Beam Bend holds the piece at the finger', (tester) async {
    await _check(
      tester,
      () => BeamBendGame(_setup),
      (game) => (game.slotRects.first.center, game.cellRect(0).center),
      (game) => (game.dragAt! - game.cellRect(0).center).distance < 0.01,
      (_) => true,
    );
  });

  testWidgets('Merge Muster buys on the cell under the finger', (tester) async {
    for (final way in [_quick, _slow]) {
      final game = MergeMusterGame(_setup);
      await _show(tester, game);
      final kind = game.config.kinds.first;
      final gesture = await _drag(
        tester,
        game.shopRect(kind).center,
        game.cellRect(1).center,
        way,
      );
      await gesture.up();
      expect(game.run.grid[1]?.kind, kind, reason: '${way.length} moves');
    }
  });

  testWidgets('Gate Drop keeps the cup under the finger', (tester) async {
    final cups = <double>[];
    for (final way in [_quick, _slow]) {
      final game = GateDropGame(_setup);
      await _show(tester, game);
      final middle = Offset(game.size.x / 2, game.size.y / 2);
      final gesture = await _drag(
        tester,
        middle,
        middle + const Offset(60, 0),
        way,
      );
      cups.add(game.cupX);
      await gesture.up();
    }
    expect(cups.first, closeTo(cups.last, 0.01));
    expect(cups.first, greaterThan(GateDropGame(_setup).cupX));
  });

  testWidgets('Bank Shot aims with the real pull', (tester) async {
    await _check(
      tester,
      () => BankShotGame(_setup),
      (game) {
        final from = Offset(game.size.x / 2, game.size.y / 2);
        return (from, from + Offset(0, game.fullPull / 2));
      },
      (game) => (game.aimPower * 100).round(),
      (_) => 50,
    );
  });

  testWidgets('Star Stitch steps to the cell under the finger', (tester) async {
    int next(StarStitchGame game) => [
      for (var i = 0; i < game.level.cols * game.level.rows; i++)
        if (game.level.stars.contains(i) &&
            game.level.adjacent(game.board.head, i) &&
            game.board.allowedNext(i))
          i,
    ].first;
    await _check(
      tester,
      () => StarStitchGame(_setup),
      (game) => (game.cellCenter(game.board.head), game.cellCenter(next(game))),
      (game) => game.board.head,
      (_) => next(StarStitchGame(_setup)),
    );
  });

  testWidgets('Dig Flow follows one finger and stops at a pause', (
    tester,
  ) async {
    final game = DigFlowGame(_setup);
    await _show(tester, game);
    final a = game.fieldRect.topLeft + Offset(5, 30) * game.cell;
    final b = game.fieldRect.topLeft + Offset(40, 50) * game.cell;
    final first = await _drag(tester, a, a + const Offset(0, 24), _slow);
    final alone = game.dug;
    final second = await tester.startGesture(_onScreen(tester, b));
    await tester.pump(const Duration(milliseconds: 50));
    await second.moveBy(const Offset(0, 24));
    expect(game.dug, alone);
    await second.up();
    await first.moveBy(const Offset(0, 24));
    expect(game.dug, inInclusiveRange(alone + 1, alone * 3));

    final before = game.dug;
    game.pauseEngine();
    await first.moveBy(const Offset(0, 120));
    expect(game.dug, before);
    game.resumeEngine();
    await first.up();
  });

  testWidgets('a double tap on Go keeps the balls running', (tester) async {
    final game = InkRampGame(_setup);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: InkRampControls(game: game)),
      ),
    );
    await tester.tap(find.text('Go'));
    game.tick(0.05);
    await tester.pump();
    await tester.tap(find.text('Reset'));
    expect(game.phase.value, InkPhase.running);
    for (var i = 0; i < 9; i++) {
      game.tick(0.05);
    }
    await tester.tap(find.text('Reset'));
    expect(game.phase.value, InkPhase.drawing);
  });
}
