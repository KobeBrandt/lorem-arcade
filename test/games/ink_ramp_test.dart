import 'dart:ui' show Canvas, Offset, PictureRecorder, Rect;

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, Scaffold;
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/ink_ramp/ink_ramp_controls.dart';
import 'package:lorem_arcade/games/ink_ramp/ink_ramp_game.dart';
import 'package:lorem_arcade/games/ink_ramp/ink_ramp_levels.dart';
import 'package:lorem_arcade/games/ink_ramp/ink_ramp_model.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import '../support/zen.dart';

ArcadeSetup _setup(int level, [GameSounds sounds = const SilentSounds()]) =>
    ArcadeSetup(
      level: level,
      style: const BlockStyle(palette: AppColors.blocks),
      sounds: sounds,
      haptics: false,
    );

InkRampGame _game(int level) => InkRampGame(_setup(level));

/// Ticks [game] at 60 fps until it has a result or [seconds] pass.
void _play(InkRampGame game, {double seconds = 40}) {
  for (var t = 0.0; t < seconds && game.result.value == null; t += 1 / 60) {
    game.tick(1 / 60);
    if (game.phase.value == InkPhase.missed) break;
  }
}

void main() {
  group('Physics', () {
    test('a ball falls and leaves the board without lines', () {
      final level = InkLevel(
        level: 1,
        spouts: const [
          Spout(Offset(50, 8), [0]),
        ],
        cups: [Cup(Rect.fromLTWH(5, 140, 14, 10), anyColor, 1)],
      );
      final sim = InkSim(level, const [])..runToEnd();
      expect(sim.won, isFalse);
      expect(sim.lost, 1);
      expect(sim.done, isTrue);
    });

    test('a ramp rolls the ball sideways into the cup', () {
      final level = InkLevel(
        level: 1,
        spouts: const [
          Spout(Offset(30, 8), [0]),
        ],
        cups: [Cup(Rect.fromLTWH(68, 110, 16, 10), anyColor, 1)],
      );
      final sim = InkSim(level, const [
        [Offset(25, 20), Offset(70, 40)],
        [Offset(86, 30), Offset(86, 106)],
      ])..runToEnd();
      expect(sim.won, isTrue);
      expect(sim.caught, [1]);
    });

    test('spikes pop and wrong cups reject balls', () {
      final spiked = InkLevel(
        level: 1,
        spouts: const [
          Spout(Offset(50, 8), [0]),
        ],
        cups: [Cup(Rect.fromLTWH(5, 140, 14, 10), anyColor, 1)],
        spikes: const [Strip(Offset(44, 60), Offset(56, 60))],
      );
      final popped = InkSim(spiked, const [])..runToEnd();
      expect(popped.events.map((e) => e.kind), contains(SimEventKind.pop));
      final colored = InkLevel(
        level: 1,
        spouts: const [
          Spout(Offset(50, 8), [2]),
        ],
        cups: [Cup(Rect.fromLTWH(42, 140, 16, 10), 0, 1)],
      );
      final wrong = InkSim(colored, const [])..runToEnd();
      expect(wrong.won, isFalse);
      expect(wrong.events.map((e) => e.kind), contains(SimEventKind.wrong));
    });

    test('runs are deterministic', () {
      final level = buildInkLevel(12);
      final a = InkSim(level, level.solution);
      final b = InkSim(level, level.solution);
      for (var i = 0; i < 600; i++) {
        a.step();
        b.step();
      }
      expect(
        a.balls.map((x) => x.pos).toList(),
        b.balls.map((x) => x.pos).toList(),
      );
    });

    test('stars by ink against par and budget, missed stars cost', () {
      expect(inkStars(50, 60, 120), 3);
      expect(inkStars(80, 60, 120), 2);
      expect(inkStars(110, 60, 120), 1);
      expect(inkStars(50, 60, 120, missed: 1), 2);
      expect(inkStars(110, 60, 120, missed: 2), 1);
    });

    test('segments and rectangles', () {
      const r = Rect.fromLTWH(10, 10, 10, 10);
      expect(
        segmentHitsRect(const Offset(0, 15), const Offset(30, 15), r),
        isTrue,
      );
      expect(
        segmentHitsRect(const Offset(0, 0), const Offset(30, 5), r),
        isFalse,
      );
      expect(
        distanceToSegment(const Offset(5, 5), Offset.zero, const Offset(10, 0)),
        5,
      );
    });
  });

  group('Levels', () {
    test('the same level gives the same board', () {
      final a = buildInkLevel(17);
      final b = buildInkLevel(17);
      expect(a.solution, b.solution);
      expect(a.budget, b.budget);
    });

    test('levels 1 to 30: the stored lines are drawable and win', () {
      for (var n = 1; n <= 30; n++) {
        final level = buildInkLevel(n);
        for (final line in level.solution) {
          for (var i = 1; i < line.length; i++) {
            expect(
              level.canDrawSegment(line[i - 1], line[i]),
              isTrue,
              reason: 'level $n',
            );
          }
        }
        expect(inkOf(level.solution), lessThanOrEqualTo(level.par));
        expect(level.par, lessThan(level.budget));
        final sim = InkSim(level, level.solution)..runToEnd();
        expect(sim.won, isTrue, reason: 'level $n');
        expect(sim.pickedUp.length, level.pickups.length, reason: 'level $n');
        final bare = InkSim(level, const [])..runToEnd();
        expect(bare.won, isFalse, reason: 'level $n needs lines');
      }
    });

    test('the first levels bring in one rule at a time', () {
      final l = [for (var n = 1; n <= 10; n++) buildInkLevel(n)];
      bool plain(InkLevel x) =>
          x.noDraw.isEmpty &&
          x.solids.isEmpty &&
          x.spikes.isEmpty &&
          x.pads.isEmpty &&
          x.fans.isEmpty &&
          x.gates.isEmpty &&
          x.pickups.isEmpty &&
          x.cups.length == 1;
      expect(plain(l[0]) && plain(l[1]), isTrue);
      expect(l[2].noDraw, isNotEmpty);
      expect(l[3].solids, isNotEmpty);
      expect(l[4].spikes, isNotEmpty);
      expect(l[5].pads, isNotEmpty);
      expect(l[6].fans, isNotEmpty);
      expect(l[7].gates, isNotEmpty);
      expect(l[8].cups.length, 2);
      expect(l[9].pickups, isNotEmpty);
      expect(l[0].cups.single.need, 1);
    });

    test('later levels ask for more balls and allow less spare ink', () {
      final early = buildInkLevel(2);
      final late = buildInkLevel(30);
      int need(InkLevel x) => x.cups.fold(0, (a, c) => a + c.need);
      expect(need(late), greaterThan(need(early)));
      expect(
        late.budget / inkOf(late.solution),
        lessThan(early.budget / inkOf(early.solution)),
      );
    });
  });

  group('Game', () {
    test('the stored lines win levels 1 to 30 with 3 stars', () {
      for (var n = 1; n <= 30; n++) {
        final game = _game(n);
        game.drawLines(game.board.solution);
        game.go();
        _play(game);
        final result = game.result.value;
        expect(result?.won, isTrue, reason: 'level $n');
        expect(result!.stars, 3, reason: 'level $n');
      }
    });

    test('drawing spends ink and stops at no-ink zones', () {
      final game = _game(3);
      final zone = game.board.noDraw.first;
      expect(game.beginStroke(zone.center), isFalse);
      expect(game.hasProgress, isFalse);
      final start = Offset(zone.left - 12, zone.center.dy);
      if (game.beginStroke(start)) {
        for (var x = start.dx; x < zone.right + 10; x += 2.5) {
          game.extendStroke(Offset(x, zone.center.dy));
        }
        game.endStroke();
      }
      for (final line in game.strokes) {
        for (final p in line) {
          expect(zone.contains(p), isFalse);
        }
      }
      expect(game.inkUsed, greaterThan(0));
      expect(game.status.value, startsWith('Ink '));
    });

    test('ink runs out at the budget', () {
      final game = _game(1);
      expect(game.beginStroke(const Offset(5, 30)), isTrue);
      var y = 30.0;
      for (var i = 0; i < 400; i++) {
        final x = i.isEven ? 5.0 : 95.0;
        y += 0.05;
        game.extendStroke(Offset(x, y));
      }
      game.endStroke();
      expect(game.inkUsed, closeTo(game.board.budget, 0.5));
    });

    test('a miss can be reset with the lines kept, or cleared', () {
      final sounds = _FakeSounds();
      final game = InkRampGame(_setup(1, sounds));
      game.drawLines(const [
        [Offset(10, 60), Offset(20, 62)],
      ]);
      game.go();
      expect(game.phase.value, InkPhase.running);
      _play(game);
      expect(game.phase.value, InkPhase.missed);
      expect(game.result.value, isNull);
      expect(game.status.value, contains('Reset'));
      expect(sounds.events, contains('fail'));
      game.reset();
      expect(game.phase.value, InkPhase.drawing);
      expect(game.strokes, hasLength(1));
      game.undo();
      expect(game.strokes, isEmpty);
      game.drawLines(const [
        [Offset(10, 60), Offset(20, 62)],
      ]);
      game.clear();
      expect(game.strokes, isEmpty);
    });

    test('wasting ink costs stars', () {
      final game = _game(2);
      game.drawLines(game.board.solution);
      final extra = game.board.budget - inkOf(game.board.solution) - 1;
      // A long line far from the balls' way, along the left edge.
      game.drawLines([
        [const Offset(1.5, 20), Offset(1.5, 20 + extra)],
      ]);
      game.go();
      _play(game);
      expect(game.result.value?.won, isTrue);
      expect(game.result.value!.stars, lessThan(3));
    });

    test('two taps on spots draw a line', () {
      final game = _game(1)..onGameResize(Vector2(400, 700));
      game.tapSpot(5, 1);
      expect(game.strokes, isEmpty);
      expect(
        game.semanticsNodes.where((n) => n.label.contains('line starts here')),
        hasLength(1),
      );
      game.tapSpot(6, 4);
      expect(game.strokes, hasLength(1));
      expect(game.strokes.single.first, InkRampGame.spotCenter(5, 1));
      expect(game.strokes.single.last, InkRampGame.spotCenter(6, 4));
      expect(game.lineStart, isNull);
    });

    test('lines by taps win a level', () {
      final game = _game(1)..onGameResize(Vector2(400, 700));
      const size = worldWidth / InkRampGame.spotCols;
      for (final line in game.board.solution) {
        for (final p in [line.first, line.last]) {
          game.tapSpot(p.dy ~/ size, p.dx ~/ size);
        }
      }
      game.go();
      _play(game);
      expect(game.result.value?.won, isTrue);
    });

    testWithGame<InkRampGame>('renders without errors', () => _game(20), (
      game,
    ) async {
      game.onGameResize(Vector2(400, 700));
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      game.render(canvas);
      game.drawLines(game.board.solution);
      game.go();
      for (var i = 0; i < 90; i++) {
        game.tick(1 / 60);
      }
      game.render(canvas);
      _play(game);
      game.render(canvas);
      recorder.endRecording();
    });
  });

  testWidgets('a drag draws a line', (tester) async {
    final game = _game(1);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    final from = game.toScreen(const Offset(20, 60));
    final gesture = await tester.startGesture(from);
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(game.scale * 3, game.scale));
      await tester.pump();
    }
    await gesture.up();
    await tester.pump();
    expect(game.strokes, hasLength(1));
    expect(game.hasProgress, isTrue);
  });

  testWidgets('the controls switch between Go and Reset', (tester) async {
    final game = _game(1);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: InkRampControls(game: game)),
      ),
    );
    expect(find.text('Go'), findsOneWidget);
    await tester.tap(find.text('Go'));
    await tester.pump();
    expect(find.text('Reset'), findsOneWidget);
    for (var i = 0; i < 10; i++) {
      game.tick(0.05);
    }
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.text('Go'), findsOneWidget);
  });

  group('Zen', () {
    test('ink never runs out', () {
      final game = InkRampGame(zenSetup(1));
      expect(game.beginStroke(const Offset(5, 30)), isTrue);
      var y = 30.0;
      for (var i = 0; i < 400; i++) {
        final x = i.isEven ? 5.0 : 95.0;
        y += 0.05;
        game.extendStroke(Offset(x, y));
      }
      game.endStroke();
      expect(game.inkUsed, greaterThan(game.board.budget * 2));
      expect(game.status.value, isNot(contains('Ink')));
      expect(game.result.value, isNull);
    });
  });
}

class _FakeSounds implements GameSounds {
  final List<String> events = [];

  @override
  void tap() => events.add('tap');

  @override
  void whoosh() => events.add('whoosh');

  @override
  void blocked() => events.add('blocked');

  @override
  void complete(int combo) => events.add('complete $combo');

  @override
  void win() => events.add('win');

  @override
  void fail() => events.add('fail');
}
