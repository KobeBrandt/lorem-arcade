import 'dart:math';
import 'dart:ui' show Canvas, Offset, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/totter_tower/totter_levels.dart';
import 'package:lorem_arcade/games/totter_tower/totter_model.dart';
import 'package:lorem_arcade/games/totter_tower/totter_physics.dart';
import 'package:lorem_arcade/games/totter_tower/totter_tower_game.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import '../support/zen.dart';

ArcadeSetup _setup(int level, [GameSounds sounds = const SilentSounds()]) =>
    ArcadeSetup(
      level: level,
      style: const BlockStyle(palette: AppColors.blocks),
      sounds: sounds,
      haptics: false,
    );

List<V> _rect(double w, double h) => [
  V(-w / 2, -h / 2),
  V(w / 2, -h / 2),
  V(w / 2, h / 2),
  V(-w / 2, h / 2),
];

// ---------------------------------------------------------------------------
// A smart player: it tries every turn and a row of spots for the hanging
// block on a copy of the world, looks one block ahead, and picks the
// tower that stands best, reaches highest and has the flattest top.

double _surfaceAt(TotterPlay play, double x) {
  var top = play.baseTop;
  for (final body in play.pieces) {
    for (final part in body.worldParts()) {
      for (var i = 0; i < part.length; i++) {
        final p = part[i];
        final q = part[(i + 1) % part.length];
        if ((p.x - x) * (q.x - x) > 0 || p.x == q.x) continue;
        top = max(top, p.y + (q.y - p.y) * (x - p.x) / (q.x - p.x));
      }
    }
  }
  return top;
}

double _roughness(TotterPlay play) {
  Body? high;
  for (final body in play.pieces) {
    if (high == null || body.top > high.top) high = body;
  }
  if (high == null) return 0;
  final ys = [
    for (var k = -2; k <= 2; k++) _surfaceAt(play, high.position.x + k * 0.25),
  ];
  return ys.reduce(max) - ys.reduce(min);
}

List<(int, double)> _moves(TotterPlay play) {
  var anchor = 0.0;
  var top = -double.infinity;
  for (final body in play.pieces) {
    if (body.top > top) {
      top = body.top;
      anchor = body.position.x;
    }
  }
  final xs = <double>{
    for (var k = -4; k <= 4; k++) k * 0.25,
    for (var k = -2; k <= 2; k++) anchor + k * 0.15,
  };
  return [
    for (var t = 0; t < play.hanging!.distinctTurns; t++)
      for (final x in xs) (t, x),
  ];
}

/// Runs [play] until a new block hangs, the run ends, or [limit] seconds.
void _settle(TotterPlay play, double limit) {
  for (var t = 0.0; t < limit; t += TotterPlay.stepTime) {
    if (play.hanging != null || play.outcome != null) return;
    play.step();
  }
}

TotterPlay _try(TotterPlay play, (int, double) move) {
  final sim = play.copy()
    ..turns = move.$1
    ..moveTo(move.$2)
    ..drop();
  _settle(sim, 3.5);
  for (var i = 0; i < 150 && sim.outcome == null; i++) {
    sim.step();
  }
  return sim;
}

double _score(TotterPlay sim, TotterPlay before) {
  var score = -1000.0 * sim.livesLost;
  final n = min(before.pieces.length, sim.pieces.length);
  for (var i = 0; i < n; i++) {
    final a = before.pieces[i];
    final b = sim.pieces[i];
    if (a.tag != b.tag) break;
    score -=
        25 *
        ((a.position - b.position).length + 0.5 * (a.angle - b.angle).abs());
  }
  for (final body in sim.pieces) {
    if (body.tag == PieceKind.stone.index) continue;
    final q = body.angle / (pi / 2);
    score -= 6 * (q - q.round()).abs();
  }
  final outcome = sim.outcome;
  if (outcome != null) {
    score += outcome.won ? 5000 + outcome.stars * 100 : -5000;
  }
  score += 10 * min(sim.height, sim.goal + 0.3);
  if (sim.hold > 0) {
    score += 300 + sim.hold * 100;
  } else {
    score -= 6 * _roughness(sim);
  }
  var mx = 0.0;
  var mass = 0.0;
  for (final body in sim.pieces) {
    mx += body.position.x * body.area;
    mass += body.area;
    score -= 3 * body.speed;
  }
  if (mass > 0) score -= 3 * (mx / mass).abs();
  return score;
}

(int, double) _plan(TotterPlay play) {
  final scored = [
    for (final move in _moves(play))
      () {
        final sim = _try(play, move);
        return (move, sim, _score(sim, play) - 0.3 * move.$2.abs());
      }(),
  ]..sort((a, b) => b.$3.compareTo(a.$3));
  var best = -double.infinity;
  var choice = scored.first.$1;
  for (final (move, sim, score) in scored.take(4)) {
    var total = score * 1.3;
    if (sim.outcome == null && sim.hanging != null && sim.hold <= 0) {
      var second = -double.infinity;
      for (final next in _moves(sim)) {
        second = max(second, _score(_try(sim, next), sim));
      }
      total = score * 0.3 + second;
    }
    if (total > best) {
      best = total;
      choice = move;
    }
  }
  return choice;
}

/// Plays [play] to its end: [pick] chooses each move; while the tower
/// stands above the goal the player waits.
TotterOutcome? _playOut(
  TotterPlay play,
  (int, double) Function(TotterPlay) pick,
) {
  for (var i = 0; i < 60 * 600 && play.outcome == null; i++) {
    if (play.hanging != null && play.hold <= 0) {
      final (turns, x) = pick(play);
      play
        ..turns = turns
        ..moveTo(x)
        ..drop();
    }
    play.step();
  }
  return play.outcome;
}

TotterOutcome? _centred(int level) =>
    _playOut(TotterPlay.level(buildTotterLevel(level)), (_) => (0, 0));

void main() {
  group('Physics', () {
    test('a stack of boxes stands still', () {
      final world = PhysicsWorld()
        ..add(Body([_rect(6, 1)], position: const V(0, -0.5), isStatic: true));
      for (var i = 0; i < 6; i++) {
        world.add(Body([_rect(1, 1)], position: V(i * 0.05, 0.5 + i * 1.0)));
      }
      for (var s = 0; s < 600; s++) {
        world.step(1 / 60);
      }
      for (final body in world.bodies.skip(1)) {
        expect(body.speed, lessThan(0.05));
        expect(body.angle.abs(), lessThan(0.05));
      }
      expect(world.bodies.last.top, closeTo(6, 0.1));
    });

    test('a box far over the edge tips off', () {
      final world = PhysicsWorld()
        ..add(Body([_rect(2, 1)], position: const V(0, -0.5), isStatic: true));
      final box = Body([_rect(1, 1)], position: const V(1.4, 0.5));
      world.add(box);
      for (var s = 0; s < 120; s++) {
        world.step(1 / 60);
      }
      expect(box.position.y, lessThan(0));
    });

    test('a copy runs exactly like the original', () {
      final play = TotterPlay.level(buildTotterLevel(9));
      play
        ..moveTo(0.6)
        ..drop();
      for (var i = 0; i < 20; i++) {
        play.step();
      }
      final copy = play.copy();
      for (var i = 0; i < 200; i++) {
        play.step();
        copy.step();
      }
      for (var i = 0; i < play.world.bodies.length; i++) {
        expect(
          copy.world.bodies[i].position.x,
          play.world.bodies[i].position.x,
        );
        expect(copy.world.bodies[i].angle, play.world.bodies[i].angle);
      }
    });
  });

  group('Levels', () {
    test('the same level gives the same tower', () {
      final a = buildTotterLevel(17);
      final b = buildTotterLevel(17);
      expect(a.pieces, b.pieces);
      expect(a.base, b.base);
      expect(a.goal, b.goal);
      expect(a.wind, b.wind);
    });

    test('the first levels bring one new thing at a time', () {
      Set<PieceKind> kinds(int l) => buildTotterLevel(l).pieces.toSet();
      expect(kinds(1), {PieceKind.box});
      expect(kinds(2), contains(PieceKind.plank));
      expect(kinds(2), isNot(contains(PieceKind.wedge)));
      expect(kinds(3), contains(PieceKind.wedge));
      expect(kinds(4), contains(PieceKind.ell));
      for (var l = 1; l < 10; l++) {
        expect(kinds(l), isNot(contains(PieceKind.stone)), reason: 'level $l');
      }
      expect(kinds(10), contains(PieceKind.stone));
      for (var l = 1; l <= 6; l++) {
        expect(buildTotterLevel(l).wind, 0, reason: 'level $l');
      }
      expect(buildTotterLevel(7).wind, greaterThan(0));
      expect(buildTotterLevel(6).base, BaseKind.pillar);
      expect(buildTotterLevel(8).base, BaseKind.slope);
      expect(buildTotterLevel(9).base, BaseKind.seesaw);
      for (var l = 1; l <= 5; l++) {
        expect(buildTotterLevel(l).base, BaseKind.slab);
      }
    });

    test('goals rise and bases shrink with the levels', () {
      expect(buildTotterLevel(30).goal, greaterThan(buildTotterLevel(1).goal));
      expect(
        buildTotterLevel(5).baseWidth,
        lessThan(buildTotterLevel(1).baseWidth),
      );
      for (var l = 1; l <= 40; l++) {
        final level = buildTotterLevel(l);
        expect(level.par, lessThanOrEqualTo(level.pieces.length));
        expect(level.pieces.length - level.par, greaterThanOrEqualTo(3));
      }
    });

    test('stars by lost blocks and par', () {
      expect(totterStars(livesLost: 0, used: 5, par: 6), 3);
      expect(totterStars(livesLost: 0, used: 7, par: 6), 2);
      expect(totterStars(livesLost: 1, used: 5, par: 6), 2);
      expect(totterStars(livesLost: 2, used: 9, par: 6), 1);
    });

    test('gusts come with a warning and blow both ways', () {
      expect(windAt(1, 1.5, 6, 3), 0);
      final gust = nextGust(4.5, 1.5, 6, 3)!;
      expect(gust.$1, closeTo(1.5, 1e-9));
      expect(windAt(7, 1.5, 6, 3).abs(), 1.5);
      final directions = {for (var k = 1; k < 20; k++) gustDirection(k, 3)};
      expect(directions, {-1, 1});
    });
  });

  group('Play', () {
    test('a centred player wins the first levels', () {
      for (final level in [1, 2]) {
        final outcome = _centred(level);
        expect(outcome?.won, isTrue, reason: 'level $level');
        expect(outcome!.stars, 3, reason: 'level $level');
      }
    });

    test('a centred player fails once wedges come', () {
      expect(_centred(3)?.won, isFalse);
    });

    for (var level = 1; level <= 30; level++) {
      test('a smart player wins level $level', () {
        final outcome = _playOut(
          TotterPlay.level(buildTotterLevel(level)),
          _plan,
        );
        expect(outcome?.won, isTrue, reason: outcome?.reason);
      });
    }

    test('blocks dropped beside the base cost lives', () {
      final play = TotterPlay.level(buildTotterLevel(6));
      final outcome = _playOut(play, (_) => (0, -4.5));
      expect(outcome?.won, isFalse);
      expect(outcome?.reason, 'Three blocks fell');
      expect(play.lives, 0);
      expect(play.events, contains(TotterEvent.lost));
    });

    test('turning cycles and keeps the block inside', () {
      final play = TotterPlay.level(buildTotterLevel(2));
      play.moveTo(99);
      expect(
        play.hangX + TotterPlay.widthOf(play.hanging!, play.turns) / 2,
        closeTo(TotterPlay.halfWidth, 1e-9),
      );
      for (var i = 0; i < 4; i++) {
        play.rotate();
      }
      expect(play.turns, 0);
      expect(play.events.where((e) => e == TotterEvent.rotate).length, 4);
    });

    test('the queue runs out', () {
      final level = buildTotterLevel(1);
      final play = TotterPlay.level(level);
      // Stack nothing: drop everything far apart on a wide slab, flat.
      var i = 0;
      final outcome = _playOut(play, (_) => (0, (i++ % 2) * 2.0 - 1.0));
      // Two short piles can still reach a low goal; either way it ends.
      expect(outcome, isNotNull);
      expect(play.used, lessThanOrEqualTo(level.pieces.length));
    });

    test('endless keeps stacking and scores the height', () {
      final play = TotterPlay.endless(7);
      for (var n = 0; n < 6; n++) {
        play
          ..moveTo(0)
          ..drop();
        _settle(play, 4);
      }
      for (var i = 0; i < 60; i++) {
        play.step();
      }
      expect(play.score, greaterThan(20));
      expect(play.outcome, isNull);
      final lost = TotterPlay.endless(7);
      _playOut(lost, (_) => (0, 4.5));
      expect(lost.outcome?.won, isFalse);
      expect(lost.outcome?.score, lost.score);
    });
  });

  group('Game', () {
    test('wins a level and reports stars', () {
      final game = TotterTowerGame(_setup(1));
      for (var i = 0; i < 60 * 120 && game.result.value == null; i++) {
        if (game.play.hanging != null && game.play.hold <= 0) game.drop();
        game.tick(1 / 60);
      }
      expect(game.result.value?.won, isTrue);
      expect(game.result.value?.stars, 3);
      expect(game.hasProgress, isTrue);
      expect(game.status.value, startsWith('Blocks '));
    });

    test('endless ends with a score', () {
      final game = TotterTowerGame.endless(_setup(1), runSeed: 4);
      expect(game.status.value, startsWith('Height '));
      for (var i = 0; i < 60 * 120 && game.result.value == null; i++) {
        if (game.play.hanging != null) {
          game.play.moveTo(4.5);
          game.drop();
        }
        game.tick(1 / 60);
      }
      expect(game.result.value?.reason, isNotEmpty);
      expect(game.result.value?.score, game.play.score);
    });

    test('plays sounds for turns, drops, landings and falls', () {
      final sounds = _FakeSounds();
      final game = TotterTowerGame(_setup(2, sounds));
      game.rotate();
      game.drop();
      for (var i = 0; i < 120; i++) {
        game.tick(1 / 60);
      }
      game.play.moveTo(-4.5);
      game.drop();
      for (var i = 0; i < 240; i++) {
        game.tick(1 / 60);
      }
      expect(sounds.events, contains('tap'));
      expect(sounds.events, contains('whoosh'));
      expect(sounds.events, contains('complete 1'));
      expect(sounds.events, contains('fail'));
    });

    testWithGame<TotterTowerGame>(
      'renders without errors',
      () => TotterTowerGame(_setup(9)),
      (game) async {
        game.onGameResize(Vector2(400, 800));
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        game.render(canvas);
        for (var n = 0; n < 4; n++) {
          game.drop();
          for (var i = 0; i < 90; i++) {
            game.tick(1 / 60);
          }
          game.render(canvas);
        }
        final windy = TotterTowerGame(_setup(7))
          ..onGameResize(Vector2(400, 800));
        for (var i = 0; i < 60 * 8; i++) {
          windy.tick(1 / 60);
          if (i % 30 == 0) windy.render(canvas);
        }
        recorder.endRecording();
      },
    );
  });

  testWidgets('a drag moves the block and letting go keeps it hanging', (
    tester,
  ) async {
    final game = TotterTowerGame(_setup(1));
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    final start = Offset(game.toScreenX(0), game.viewRect.center.dy);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(-60, 0));
    await tester.pump();
    expect(game.play.hangX, lessThan(0));
    await gesture.up();
    await tester.pump();
    expect(game.play.used, 0);
    expect(game.play.hanging, isNotNull);
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('a quick swipe down drops the block', (tester) async {
    final game = TotterTowerGame(_setup(1));
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    await tester.flingFrom(
      game.viewRect.center,
      const Offset(0, 200),
      TotterTowerGame.swipeSpeed * 2,
    );
    await tester.pump();
    expect(game.play.used, 1);
    expect(game.play.hanging, isNull);
    await tester.pump(const Duration(milliseconds: 100));
  });

  test('only a fast, mostly downward flick counts as a drop swipe', () {
    const fast = TotterTowerGame.swipeSpeed;
    expect(TotterTowerGame.isDropSwipe(0, fast), isTrue);
    expect(TotterTowerGame.isDropSwipe(0, fast / 2), isFalse);
    expect(TotterTowerGame.isDropSwipe(fast, fast), isFalse);
    expect(TotterTowerGame.isDropSwipe(0, -fast * 2), isFalse);
  });

  testWidgets('a tap turns the block', (tester) async {
    final game = TotterTowerGame(_setup(2));
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    await tester.tapAt(game.viewRect.center);
    await tester.pump();
    expect(game.play.turns, isNot(0));
    expect(game.play.used, 0);
    await tester.pump(const Duration(milliseconds: 100));
  });

  group('Zen', () {
    test('fallen blocks cost nothing and the blocks keep coming', () {
      final level = buildTotterLevel(1);
      final play = TotterPlay.level(level, zen: true);
      for (var i = 0; i < 60 * 120 && play.outcome == null; i++) {
        // Drop every block off the right edge.
        if (play.hanging != null) {
          play
            ..moveTo(4.5)
            ..drop();
        }
        play.step();
      }
      expect(play.outcome, isNull);
      expect(play.lives, TotterPlay.startLives);
      expect(play.used, greaterThan(level.pieces.length));
    });

    test('the game passes Zen to the play and drops the lives', () {
      final game = TotterTowerGame(zenSetup(1));
      expect(game.play.zen, isTrue);
      expect(game.status.value, isNot(contains('Lives')));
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
