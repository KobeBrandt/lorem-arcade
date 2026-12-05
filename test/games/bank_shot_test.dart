import 'dart:math';
import 'dart:ui' show Canvas, Offset, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/bank_shot/bank_shot_game.dart';
import 'package:lorem_arcade/games/bank_shot/bank_shot_levels.dart';
import 'package:lorem_arcade/games/bank_shot/bank_shot_model.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import '../support/zen.dart';

ArcadeSetup _setup(int level, [GameSounds sounds = const SilentSounds()]) =>
    ArcadeSetup(
      level: level,
      style: const BlockStyle(palette: AppColors.blocks),
      sounds: sounds,
      haptics: false,
    );

BankShotGame _game(int level) => BankShotGame(_setup(level));

/// An open box with the ball at the bottom middle and one far target.
BankLayout _box({
  List<BankTarget> targets = const [BankTarget(10, 10, 1)],
  List<BankWall> walls = const [],
  List<BankBumper> bumpers = const [],
  BankPortals? portals,
  List<BankSand> sands = const [],
  List<BankPit> pits = const [],
}) => BankLayout(
  startX: 50,
  startY: 140,
  targets: targets,
  walls: walls,
  bumpers: bumpers,
  portals: portals,
  sands: sands,
  pits: pits,
);

/// Plays every shot of the level's plan in the game.
void _playPlan(BankShotGame game) {
  for (final shot in game.level.plan) {
    game.shoot(shot.angle, shot.power);
    game.settle();
  }
}

void main() {
  group('Physics', () {
    test('a wall bounce turns the ball and costs speed', () {
      final t = BankTable(_box())..shoot(-pi / 2, 1);
      var bounced = false;
      while (t.moving && !bounced) {
        final before = t.speed;
        t.step();
        if (t.vy > 0) {
          bounced = true;
          expect(t.speed, lessThan(before));
        }
      }
      expect(bounced, isTrue);
      expect(t.y, greaterThanOrEqualTo(ballRadius - 1e-9));
    });

    test('the ball always stops inside the arena', () {
      for (var a = 0; a < 16; a++) {
        final t = BankTable(_box())..shoot(a * pi / 8 + 0.1, 1);
        t.settle();
        expect(t.moving, isFalse);
        expect(t.x, inInclusiveRange(0, arenaWidth));
        expect(t.y, inInclusiveRange(0, arenaHeight));
      }
    });

    test('the same shot always ends at the same spot', () {
      final layout = buildBankLevel(12).layout;
      final a = BankTable(layout)..shoot(1.234, 0.77);
      final b = BankTable(layout)..shoot(1.234, 0.77);
      a.settle();
      b.settle();
      expect(a.x, b.x);
      expect(a.y, b.y);
      expect(a.hp, b.hp);
    });

    test('a bumper sends the ball off faster than it came', () {
      final t = BankTable(_box(bumpers: const [BankBumper(50, 110, 5)]))
        ..shoot(-pi / 2, 0.5);
      var into = 0.0;
      while (t.moving && t.vy < 0) {
        into = t.speed;
        t.step();
      }
      expect(t.vy, greaterThan(0));
      expect(t.speed, greaterThan(into));
    });

    test('sand stops the ball sooner', () {
      final open = BankTable(_box())..shoot(-pi / 2, 0.6);
      final sandy = BankTable(_box(sands: const [BankSand(30, 60, 70, 135)]))
        ..shoot(-pi / 2, 0.6);
      open.settle();
      sandy.settle();
      expect(sandy.y, greaterThan(open.y + 20));
    });

    test('a portal moves the ball to its twin', () {
      final t = BankTable(_box(portals: const BankPortals(50, 110, 20, 30)))
        ..record = true
        ..shoot(-pi / 2, 0.5);
      while (t.moving && !t.events.any((e) => e.kind == BankEventKind.portal)) {
        t.step();
      }
      expect(t.x, closeTo(20, 0.01));
      expect(t.y, closeTo(30, 0.01));
    });

    test('a pit swallows the ball', () {
      final t = BankTable(_box(pits: const [BankPit(50, 100, 5)]))
        ..shoot(-pi / 2, 0.6);
      t.settle();
      expect(t.fell, isTrue);
    });

    test('plain orbs pop on touch, ringed orbs need two hits', () {
      final t = BankTable(
        _box(targets: const [BankTarget(50, 120, 1), BankTarget(50, 60, 2)]),
      )..shoot(-pi / 2, 0.6);
      t.settle();
      expect(t.hp, [0, 1]);
      t.shoot(-pi / 2, 0.6);
      t.settle();
      expect(t.hp, [0, 0]);
      expect(t.cleared, isTrue);
    });

    test('the guide stops at the first bounce', () {
      final t = BankTable(_box());
      final end = t.firstBounce(-pi / 2, 1);
      expect(end.x, closeTo(50, 0.01));
      expect(end.y, closeTo(ballRadius, 0.5));
      // A soft shot stops before it reaches the wall.
      expect(t.firstBounce(-pi / 2, 0.15).y, greaterThan(50));
    });
  });

  group('Levels', () {
    test('stars by shots against par', () {
      expect(bankStars(2, 2), 3);
      expect(bankStars(1, 2), 3);
      expect(bankStars(3, 2), 2);
      expect(bankStars(5, 2), 1);
    });

    test('the same level gives the same layout', () {
      final a = buildBankLevel(17);
      final b = buildBankLevel(17);
      String describe(BankLevel l) => [
        for (final t in l.layout.targets) '${t.x} ${t.y} ${t.hp}',
        for (final w in l.layout.walls) '${w.ax} ${w.ay}',
        l.par,
      ].join(',');
      expect(describe(a), describe(b));
    });

    test('levels 1 to 30 can be cleared within the shot budget', () {
      for (var level = 1; level <= 30; level++) {
        final built = buildBankLevel(level);
        expect(built.par, lessThan(built.shots), reason: 'level $level');
        final table = BankTable(built.layout);
        for (final shot in built.plan) {
          table.shoot(shot.angle, shot.power);
          table.settle();
          expect(table.fell, isFalse, reason: 'level $level');
        }
        expect(table.cleared, isTrue, reason: 'level $level');
      }
    });

    test('the first levels bring one rule at a time', () {
      final l1 = buildBankLevel(1).layout;
      expect(l1.walls, isEmpty);
      expect(l1.bumpers, isEmpty);
      expect(l1.targets.every((t) => t.hp == 1), isTrue);
      expect(buildBankLevel(2).layout.walls, isNotEmpty);
      expect(buildBankLevel(2).layout.walls.any((w) => w.angled), isFalse);
      expect(buildBankLevel(3).layout.walls.every((w) => w.angled), isTrue);
      expect(buildBankLevel(4).layout.bumpers, isNotEmpty);
      expect(buildBankLevel(5).layout.targets.any((t) => t.hp == 2), isTrue);
      expect(buildBankLevel(6).layout.portals, isNotNull);
      expect(buildBankLevel(7).layout.sands, isNotEmpty);
      expect(buildBankLevel(8).layout.blocker, isNotNull);
      expect(buildBankLevel(9).layout.pits, isNotEmpty);
      expect(buildBankLevel(5).layout.bumpers, isEmpty);
    });

    test('later levels have more orbs', () {
      int hits(int from) => [
        for (var l = from; l < from + 5; l++) buildBankLevel(l).layout.totalHp,
      ].reduce((a, b) => a + b);
      expect(hits(26), greaterThan(hits(1)));
    });
  });

  group('Game', () {
    test('the plan wins levels 1 to 30 with 3 stars', () {
      for (var level = 1; level <= 30; level++) {
        final game = _game(level);
        expect(game.hasProgress, isFalse);
        _playPlan(game);
        final result = game.result.value;
        expect(result?.won, isTrue, reason: 'level $level');
        expect(result!.stars, 3, reason: 'level $level');
      }
    });

    test('running out of shots loses', () {
      final game = _game(1);
      // Soft shots straight down hit nothing.
      for (var i = 0; i < game.level.shots; i++) {
        game.shoot(pi / 2, minPower);
        game.settle();
      }
      expect(game.result.value?.won, isFalse);
      expect(game.result.value?.reason, 'Out of shots');
      expect(game.shotsLeft, 0);
    });

    test('the ball rests where it stopped and shoots from there', () {
      final game = _game(1);
      game.shoot(-pi / 4, 0.4);
      game.settle();
      expect(game.hasProgress, isTrue);
      final x = game.table.x;
      game.shoot(pi / 2, 0.2);
      expect(game.shotX, x);
    });

    test('a pit costs an extra shot and puts the ball back', () {
      final game = _game(9);
      final pit = game.level.layout.pits.first;
      final angle = atan2(pit.y - game.table.y, pit.x - game.table.x);
      for (final power in [0.3, 0.4, 0.5, 0.6, 0.8, 1.0]) {
        final probe = game.table.copy()..shoot(angle, power);
        probe.settle();
        if (!probe.fell) continue;
        final startX = game.table.x;
        game.shoot(angle, power);
        game.settle();
        expect(game.shotsUsed, 2);
        expect(game.table.x, startX);
        return;
      }
      fail('no shot found that drops into the pit');
    });

    test('aiming sets the guide; a weak pull does not shoot', () {
      final game = _game(1);
      game.aim(-pi / 2, 0.05);
      expect(game.guide, isNull);
      game.shoot(-pi / 2, 0.05);
      expect(game.shotsUsed, 0);
      game.aim(-pi / 2, 0.8);
      expect(game.guide, isNotNull);
    });

    test('plays sounds for shots and pops', () {
      final sounds = _FakeSounds();
      final game = BankShotGame(_setup(1, sounds));
      _playPlan(game);
      expect(sounds.events, contains('whoosh'));
      expect(sounds.events, contains('complete 1'));
    });

    testWithGame<BankShotGame>('renders without errors', () => _game(30), (
      game,
    ) async {
      game.onGameResize(Vector2(400, 800));
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      game.render(canvas);
      game.aim(-pi / 3, 0.7);
      game.aiming = true;
      game.render(canvas);
      game.aiming = false;
      final shot = game.level.plan.first;
      game.shoot(shot.angle, shot.power);
      for (var i = 0; i < 40; i++) {
        game.tick(1 / 60);
        game.render(canvas);
      }
      _playPlan(game);
      game.render(canvas);
      recorder.endRecording();
    });
  });

  testWidgets('pulling back and letting go shoots the ball', (tester) async {
    final game = _game(1);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    final ball = game.toScreen(game.table.x, game.table.y);
    final gesture = await tester.startGesture(ball - const Offset(0, 200));
    await gesture.moveBy(const Offset(0, 40));
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(game.aiming, isTrue);
    expect(game.guide, isNotNull);
    expect(game.aimAngle, closeTo(-pi / 2, 0.01));
    await gesture.up();
    await tester.pump();
    expect(game.shotsUsed, 1);
    expect(game.table.moving, isTrue);
  });

  group('Zen', () {
    test('shots never run out', () {
      final game = BankShotGame(zenSetup(1));
      for (var i = 0; i < game.level.shots + 3; i++) {
        game.shoot(pi / 2, minPower);
        game.settle();
      }
      expect(game.result.value, isNull);
      expect(game.shotsUsed, game.level.shots + 3);
      expect(game.canShoot, isTrue);
      expect(game.status.value, isNot(contains('Par')));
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
