import 'dart:math';
import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/pass_and_play.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/spoke_spin/spoke_duel.dart';
import 'package:lorem_arcade/games/spoke_spin/spoke_levels.dart';
import 'package:lorem_arcade/games/spoke_spin/spoke_model.dart';
import 'package:lorem_arcade/games/spoke_spin/spoke_spin_game.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import '../support/zen.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

const double _frame = 1 / 60;

/// Seconds the auto player waits for a shot that takes a spark before it
/// settles for any shot that sticks.
const double _patience = 12;

/// Plays [play] at 60 frames per second until it ends or [seconds] pass.
/// It fires only shots that stick, and takes the sparks first.
void _autoPlay(SpokePlay play, {double seconds = 300}) {
  var waited = 0.0;
  for (var t = 0.0; t < seconds && play.outcome == null; t += _frame) {
    if (play.canFire) {
      final shot = play.previewShot();
      final wantSpark = play.sparks.isNotEmpty && waited < _patience;
      if (shot.kind.hits && (!wantSpark || shot.spark != null)) {
        play.fire();
        waited = 0;
      } else {
        waited += _frame;
      }
    }
    play.tick(_frame);
  }
}

/// Fires whenever it can, without looking.
void _spamPlay(SpokePlay play, {double seconds = 120}) {
  for (var t = 0.0; t < seconds && play.outcome == null; t += _frame) {
    play.fire();
    play.tick(_frame);
  }
}

/// A still core (no spin) so every shot lands at [impactAngle].
SpokeLevel _still({
  int quiver = 3,
  List<double> pinned = const [],
  List<double> sparks = const [],
  List<RimArc> armor = const [],
  List<Moon> moons = const [],
}) => SpokeLevel(
  spin: const SpinPlan(speed: 0),
  quiver: quiver,
  pinned: pinned,
  sparks: sparks,
  armor: armor,
  moons: moons,
);

/// Fires once and plays until the shot lands.
void _shoot(SpokePlay play) {
  expect(play.fire(), isTrue);
  for (var i = 0; i < 60 && play.flight != null; i++) {
    play.tick(_frame);
  }
}

void main() {
  group('Angles and spin', () {
    test('wrap and distance', () {
      expect(wrapAngle(-0.5), closeTo(fullTurn - 0.5, 1e-9));
      expect(wrapAngle(fullTurn + 1), closeTo(1, 1e-9));
      expect(angleBetween(0.1, fullTurn - 0.1), closeTo(0.2, 1e-9));
    });

    test('armor wraps around zero', () {
      const arc = RimArc(fullTurn - 0.2, 0.4);
      expect(arc.contains(0.1), isTrue);
      expect(arc.contains(0.3), isFalse);
      expect(arc.near(0.3, 0.15), isTrue);
    });

    test('the closed form angle matches the summed speed', () {
      const plan = SpinPlan(
        speed: 2,
        base: 0.35,
        swing: 1,
        period: 4,
        phase: 1,
      );
      var sum = 0.0;
      const step = 1e-4;
      for (var t = 0.0; t < 3; t += step) {
        sum += plan.velocityAt(t + step / 2) * step;
      }
      expect(plan.angleAt(3), closeTo(sum, 1e-3));
    });

    test('a sway turns back, a surge stops but never turns back', () {
      const sway = SpinPlan(speed: 2, base: 0.35, swing: 1);
      const surge = SpinPlan(speed: 2, swing: 1);
      final ts = [for (var i = 0; i < 400; i++) i * 0.01];
      expect(sway.sways, isTrue);
      expect(ts.map(sway.velocityAt).reduce(min), lessThan(0));
      expect(ts.map(surge.velocityAt).reduce(min), greaterThanOrEqualTo(0));
      expect(ts.map(surge.velocityAt).reduce(min), closeTo(0, 0.01));
    });
  });

  group('Shots', () {
    test('a free spot sticks and takes the spark there', () {
      final play = SpokePlay.level(_still(sparks: [impactAngle]));
      expect(play.previewShot().spark, 0);
      _shoot(play);
      expect(play.placed, 1);
      expect(play.sparksTaken, 1);
      expect(play.sparks, isEmpty);
      expect(play.quiver, 2);
    });

    test('too close to a spoke clashes, a gap away sticks', () {
      expect(
        SpokePlay.level(_still(pinned: [impactAngle + minGap * 0.9]))
            .previewShot()
            .kind,
        ShotKind.clash,
      );
      expect(
        SpokePlay.level(_still(pinned: [impactAngle + minGap * 1.1]))
            .previewShot()
            .kind,
        ShotKind.stuck,
      );
    });

    test('armor and moons throw spokes off', () {
      final armored = SpokePlay.level(
        _still(armor: const [RimArc(impactAngle - 0.2, 0.4)]),
      );
      expect(armored.previewShot().kind, ShotKind.armor);
      final mooned = SpokePlay.level(
        _still(moons: const [Moon(phase: impactAngle, speed: 0)]),
      );
      expect(mooned.previewShot().kind, ShotKind.moon);
      final away = SpokePlay.level(
        _still(moons: const [Moon(phase: -impactAngle, speed: 0)]),
      );
      expect(away.previewShot().kind, ShotKind.stuck);
    });

    test('one spoke in the air at a time', () {
      final play = SpokePlay.level(_still());
      expect(play.fire(), isTrue);
      expect(play.fire(), isFalse);
      expect(play.fired, 1);
    });

    test('a bounce costs a life and the spoke stays in the quiver', () {
      final play = SpokePlay.level(_still(pinned: [impactAngle]));
      _shoot(play);
      expect(play.lives, startLives - 1);
      expect(play.misses, 1);
      expect(play.quiver, 3);
      expect(play.events.map((e) => e.kind), contains(SpokeEventKind.bounce));
    });

    test('three bounces lose the level', () {
      final play = SpokePlay.level(_still(pinned: [impactAngle]));
      for (var i = 0; i < startLives; i++) {
        _shoot(play);
      }
      expect(play.outcome, isNotNull);
      expect(play.outcome!.won, isFalse);
      expect(play.canFire, isFalse);
    });

    test('placing the whole quiver wins', () {
      final play = SpokePlay.level(
        const SpokeLevel(spin: SpinPlan(speed: 2), quiver: 4),
      );
      _autoPlay(play);
      expect(play.outcome?.won, isTrue);
      expect(play.outcome?.stars, 3);
    });

    test('stars drop per bounce and for a spark left', () {
      expect(spokeStars(0, 0), 3);
      expect(spokeStars(1, 0), 2);
      expect(spokeStars(0, 2), 2);
      expect(spokeStars(1, 1), 1);
      expect(spokeStars(2, 1), 1);
    });
  });

  group('Levels', () {
    const levels = 40;

    test('the same level always gives the same core', () {
      for (var l = 1; l <= levels; l++) {
        final a = buildSpokeLevel(l);
        final b = buildSpokeLevel(l);
        expect(a.pinned, b.pinned);
        expect(a.sparks, b.sparks);
        expect(a.quiver, b.quiver);
        expect(a.spin.angleAt(7), b.spin.angleAt(7));
        expect(a.moons.length, b.moons.length);
      }
    });

    test('every core has room for its spokes, however they land', () {
      for (var l = 1; l <= levels; l++) {
        final level = buildSpokeLevel(l);
        final total = level.pinned.length + level.quiver;
        expect(level.quiver, greaterThanOrEqualTo(minQuiver), reason: '$l');
        expect(
          total,
          lessThanOrEqualTo(rimCapacity(armorWidthOf(level.armor))),
          reason: 'level $l',
        );
        for (final spark in level.sparks) {
          expect(level.armor.any((a) => a.contains(spark)), isFalse);
          for (final pin in level.pinned) {
            expect(angleBetween(spark, pin), greaterThan(minGap));
          }
        }
        expect(level.sparks.length, lessThanOrEqualTo(level.quiver));
      }
    });

    test('each new thing arrives on its own level', () {
      bool has(int l, bool Function(SpokeLevel) test) =>
          test(buildSpokeLevel(l));
      for (final (from, test) in <(int, bool Function(SpokeLevel))>[
        (pinnedFromLevel, (l) => l.pinned.isNotEmpty),
        (sparksFromLevel, (l) => l.sparks.isNotEmpty),
        (swayFromLevel, (l) => l.spin.sways),
        (surgeFromLevel, (l) => l.spin.swing == l.spin.base),
        (armorFromLevel, (l) => l.armor.isNotEmpty),
        (moonFromLevel, (l) => l.moons.isNotEmpty),
      ]) {
        expect(has(from - 1, test), isFalse, reason: 'before $from');
        expect(has(from, test), isTrue, reason: 'at $from');
      }
      expect(
        [
          for (var l = 1; l < twinMoonsFromLevel; l++)
            buildSpokeLevel(l).moons.length,
        ].every((n) => n <= 1),
        isTrue,
      );
      expect(
        [
          for (var l = twinMoonsFromLevel; l <= levels; l++)
            buildSpokeLevel(l).moons.length,
        ].any((n) => n == 2),
        isTrue,
      );
    });

    test('levels get faster and fuller', () {
      final first = buildSpokeLevel(1);
      final last = buildSpokeLevel(topLevel);
      expect(last.spin.speed.abs(), greaterThan(first.spin.speed.abs()));
      expect(last.quiver, greaterThan(first.quiver));
    });

    test('a careful auto player wins every level', () {
      var perfect = 0;
      for (var l = 1; l <= levels; l++) {
        final play = SpokePlay.level(buildSpokeLevel(l));
        _autoPlay(play);
        expect(play.outcome?.won, isTrue, reason: 'level $l');
        if (play.outcome!.stars == 3) perfect++;
      }
      expect(perfect, greaterThanOrEqualTo(levels * 9 ~/ 10));
    });

    test('firing blindly loses most levels with pinned spokes', () {
      var lost = 0;
      const from = pinnedFromLevel;
      for (var l = from; l <= levels; l++) {
        final play = SpokePlay.level(buildSpokeLevel(l));
        _spamPlay(play);
        if (play.outcome?.won == false) lost++;
      }
      expect(lost, greaterThan((levels - from) ~/ 2));
    });
  });

  group('Determinism', () {
    /// Fires at each time in [times] (multiples of 1/30 s) at [fps].
    List<double> scripted(int level, List<double> times, int fps) {
      final play = SpokePlay.level(buildSpokeLevel(level));
      var next = 0;
      for (var f = 0; f < fps * 30 && play.outcome == null; f++) {
        final now = f / fps;
        if (next < times.length && now >= times[next] - 1e-9) {
          if (play.fire()) next++;
        }
        play.tick(1 / fps);
      }
      return [...play.spokes, play.lives.toDouble()];
    }

    test('the same taps give the same core at any frame rate', () {
      final times = [for (var i = 1; i <= 12; i++) i * 0.6];
      for (final level in [3, 12, 22, 33]) {
        final a = scripted(level, times, 60);
        final b = scripted(level, times, 60);
        final c = scripted(level, times, 30);
        expect(a, b);
        expect(a.length, c.length);
        for (var i = 0; i < a.length; i++) {
          expect(a[i], closeTo(c[i], 1e-9));
        }
      }
    });

    test('an endless run with a seed is the same every time', () {
      final a = buildSpokeRound(5, 42);
      final b = buildSpokeRound(5, 42);
      expect(a.pinned, b.pinned);
      expect(a.quiver, b.quiver);
      expect(buildSpokeRound(5, 43).pinned, isNot(a.pinned));
    });

    test('a careful player clears core after core in an endless run', () {
      final play = SpokePlay.endless(7, buildSpokeRound);
      _autoPlay(play, seconds: 600);
      expect(play.score, greaterThanOrEqualTo(10));
    });

    test('three bounces end an endless run with its score', () {
      final play = SpokePlay.endless(3, buildSpokeRound);
      _spamPlay(play, seconds: 600);
      expect(play.outcome, isNotNull);
      expect(play.outcome!.won, isFalse);
      expect(play.outcome!.score, play.score);
    });
  });

  group('Game', () {
    test('reports a won level to the shell', () {
      final game = SpokeSpinGame(_setup(1));
      expect(game.isRealTime, isTrue);
      expect(game.hasProgress, isFalse);
      expect(game.hint, isNotEmpty);
      var waited = 0.0;
      while (game.result.value == null && waited < 120) {
        if (game.play.canFire && game.play.previewShot().kind.hits) {
          game.fire();
        }
        game.tick(_frame);
        waited += _frame;
      }
      expect(game.result.value?.won, isTrue);
      expect(game.hasProgress, isTrue);
      expect(game.status.value, contains('Spokes'));
    });

    test('an endless run ends with a score', () {
      final game = SpokeSpinGame.endless(_setup(1), runSeed: 5);
      for (var i = 0; i < 36000 && game.result.value == null; i++) {
        game.fire();
        game.tick(_frame);
      }
      final result = game.result.value;
      expect(result, isNotNull);
      expect(result!.won, isFalse);
      expect(result.score, game.play.score);
      expect(game.status.value, contains('Cores'));
    });

    test('the screen reader can fire and hears what a shot meets', () {
      final game = SpokeSpinGame(_setup(4));
      game.onGameResize(Vector2(400, 700));
      expect(game.semanticsSummary, contains('spokes left'));
      expect(game.semanticsSummary, contains('a shot now'));
      final nodes = game.semanticsNodes;
      expect(nodes, hasLength(2));
      nodes.last.onTap!();
      expect(game.play.fired, 1);
      expect(game.semanticsSummary, contains('flying'));
    });

    test('renders every level kind without errors', () {
      for (final level in [1, 8, 18, 30]) {
        final game = SpokeSpinGame(_setup(level));
        game.onGameResize(Vector2(400, 800));
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        game.render(canvas);
        game.fire();
        for (var i = 0; i < 20; i++) {
          game.tick(_frame);
        }
        game.render(canvas);
        recorder.endRecording();
      }
    });
  });

  group('Zen', () {
    test('a bounce costs no life and the spoke stays in the quiver', () {
      final play = SpokePlay.level(_still(pinned: [impactAngle]), zen: true);
      for (var i = 0; i < startLives + 2; i++) {
        _shoot(play);
      }
      expect(play.outcome, isNull);
      expect(play.lives, startLives);
      expect(play.misses, startLives + 2);
      expect(play.quiver, 3);
      expect(play.canFire, isTrue);
    });

    test('the game passes Zen to the play and drops the lives', () {
      final game = SpokeSpinGame(zenSetup(1));
      expect(game.play.zen, isTrue);
      expect(game.status.value, isNot(contains('Lives')));
    });
  });

  group('Duel', () {
    test('the shot changes hands with every spoke that sticks', () {
      expect(duelShooter(Seat.one, 0), Seat.one);
      expect(duelShooter(Seat.one, 1), Seat.two);
      expect(duelShooter(Seat.one, 2), Seat.one);
      expect(duelShooter(Seat.two, 0), Seat.two);
      expect(duelShooter(Seat.two, 3), Seat.one);
    });

    test('duel cores have no sparks and more spokes than the rim holds', () {
      for (var round = 1; round <= 3; round++) {
        final core = buildDuelCore(round, 99);
        expect(core.sparks, isEmpty);
        expect(core.quiver, duelQuiver);
        expect(duelQuiver * minGap, greaterThan(fullTurn));
      }
      expect(buildDuelCore(1, 5).spin.speed, buildDuelCore(1, 5).spin.speed);
    });

    test('the first bounce ends a duel core', () {
      final play = SpokePlay.duel(_still(quiver: duelQuiver));
      _shoot(play);
      expect(play.placed, 1);
      expect(play.outcome, isNull);
      // A still core: the next spoke lands on the first one.
      _shoot(play);
      expect(play.outcome, isNotNull);
      expect(play.outcome!.won, isFalse);
      expect(play.outcome!.reason, 'A spoke bounced off');
    });

    test('a duel core always ends in a bounce, never in a clear', () {
      for (var seed = 0; seed < 5; seed++) {
        final play = SpokePlay.duel(buildDuelCore(1 + seed % 3, seed));
        // Careful players: only shots that stick, until none has stuck
        // for a while (the rim is full), then any shot.
        var waited = 0.0;
        for (var t = 0.0; t < 900 && play.outcome == null; t += _frame) {
          if (play.canFire &&
              (play.previewShot().kind.hits || waited > _patience)) {
            play.fire();
            waited = 0;
          } else {
            waited += _frame;
          }
          play.tick(_frame);
        }
        expect(play.outcome, isNotNull, reason: 'seed $seed');
        expect(play.outcome!.won, isFalse, reason: 'seed $seed');
        expect(play.quiver, greaterThan(0), reason: 'seed $seed');
      }
    });

    test('the game names whose shot it is and who lost the core', () {
      final game = SpokeSpinGame.duel(_setup(1), starter: Seat.two, seed: 3);
      game.onGameResize(Vector2(400, 700));
      expect(game.shooter, Seat.two);
      expect(game.hint, 'Player 2, your shot');
      expect(game.status.value, startsWith('Player 2 to shoot'));
      expect(game.roundLoser, isNull);
      // Wait for a shot that sticks, then the shot is Player 1's.
      for (var i = 0; i < 2000 && game.play.placed == 0; i++) {
        if (game.play.canFire && game.play.previewShot().kind.hits) {
          game.fire();
        }
        game.tick(_frame);
      }
      expect(game.shooter, Seat.one);
      // Fire blindly until a spoke bounces: its shooter lost.
      for (var i = 0; i < 20000 && game.result.value == null; i++) {
        game.fire();
        game.tick(_frame);
      }
      expect(game.result.value?.won, isFalse);
      expect(game.roundLoser, game.shooter);
      expect(game.hint, isEmpty);
    });
  });
}
