import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/power_climb/power_climb_game.dart';
import 'package:lorem_arcade/games/power_climb/power_climb_levels.dart';
import 'package:lorem_arcade/games/power_climb/power_climb_model.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level, [GameSounds sounds = const SilentSounds()]) =>
    ArcadeSetup(
      level: level,
      style: const BlockStyle(palette: AppColors.blocks),
      sounds: sounds,
      haptics: false,
    );

/// One tower of three floors: a foe 3, a potion +4 and the boss 10.
ClimbLevel _tiny({int boss = 10}) => ClimbLevel(
  towers: 1,
  floors: 3,
  rooms: [
    const ClimbRoom(RoomKind.foe, 3),
    const ClimbRoom(RoomKind.potion, 4),
    ClimbRoom(RoomKind.boss, boss),
  ],
  bridges: const [],
  startPower: 5,
);

/// A plain depth-first search over the order of rooms, apart from
/// [solveClimb]: true when some order beats the boss. Sets of cleared
/// rooms already seen with at least as much power are skipped.
bool _dfsWins(ClimbLevel level) {
  final seen = <int, int>{};
  final boss = level.rooms[level.boss];
  bool go(ClimbRun run, int mask) {
    if (run.reachable(level.boss) && run.power > boss.value) return true;
    final before = seen[mask];
    if (before != null && before >= run.power) return false;
    seen[mask] = run.power;
    for (var r = 0; r < level.size; r++) {
      if (r == level.boss || !run.canEnter(r)) continue;
      if (level.rooms[r].apply(run.power) == null) continue;
      final next = ClimbRun(level)
        ..power = run.power
        ..keys = run.keys;
      for (var i = 0; i < level.size; i++) {
        next.cleared[i] = run.cleared[i];
      }
      next.enter(r);
      if (go(next, mask | (1 << r))) return true;
    }
    return false;
  }

  return go(ClimbRun(level), 0);
}

/// Whether [room] of [game] can be entered and survived now.
bool _survives(PowerClimbGame game, ClimbRoom room) =>
    game.run.canEnter(game.level.rooms.indexOf(room)) &&
    room.apply(game.run.power) != null;

Set<RoomKind> _kinds(ClimbLevel level) =>
    level.rooms.map((r) => r.kind).toSet();

void main() {
  group('Rooms', () {
    test('apply their rule', () {
      expect(const ClimbRoom(RoomKind.foe, 4).apply(5), 9);
      expect(const ClimbRoom(RoomKind.foe, 5).apply(5), isNull);
      expect(const ClimbRoom(RoomKind.potion, 3).apply(5), 8);
      expect(const ClimbRoom(RoomKind.scroll, 3).apply(5), 15);
      expect(const ClimbRoom(RoomKind.trap, 4).apply(5), 1);
      expect(const ClimbRoom(RoomKind.trap, 5).apply(5), isNull);
      expect(const ClimbRoom(RoomKind.curse, 2).apply(9), 4);
      expect(const ClimbRoom(RoomKind.curse, 2).apply(1), 1);
      expect(const ClimbRoom(RoomKind.key, 0).apply(7), 7);
      expect(const ClimbRoom(RoomKind.curse, 2).label, '÷2');
      expect(const ClimbRoom(RoomKind.scroll, 2).label, '×2');
    });

    test('a room is in reach from the ground or a cleared neighbor', () {
      final run = ClimbRun(_tiny());
      expect(run.reachable(0), isTrue);
      expect(run.reachable(1), isFalse);
      expect(run.enter(1), ClimbOutcome.ignored);
      expect(run.enter(0), ClimbOutcome.beat);
      expect(run.power, 8);
      expect(run.reachable(0), isFalse);
      expect(run.enter(1), ClimbOutcome.gained);
      expect(run.enter(2), ClimbOutcome.won);
      expect(run.powerAtBoss, 12);
      expect(run.won, isTrue);
    });

    test('a door needs a key and uses it up', () {
      final level = ClimbLevel(
        towers: 2,
        floors: 2,
        rooms: const [
          ClimbRoom(RoomKind.door, 0),
          ClimbRoom(RoomKind.foe, 1),
          ClimbRoom(RoomKind.key, 0),
          ClimbRoom(RoomKind.boss, 50),
        ],
        bridges: const [
          [1],
        ],
        startPower: 5,
      );
      final run = ClimbRun(level);
      expect(run.enter(0), ClimbOutcome.locked);
      expect(run.enter(2), ClimbOutcome.key);
      expect(run.keys, 1);
      expect(run.enter(0), ClimbOutcome.opened);
      expect(run.keys, 0);
      expect(run.reachable(1), isTrue);
    });

    test('the solver finds the best order', () {
      expect(solveClimb(_tiny()).power, 12);
      // Scroll last beats scroll first: (5+3)*2 = 16 > 5*2+3 = 13.
      final level = ClimbLevel(
        towers: 2,
        floors: 2,
        rooms: const [
          ClimbRoom(RoomKind.scroll, 2),
          ClimbRoom(RoomKind.foe, 1),
          ClimbRoom(RoomKind.potion, 3),
          ClimbRoom(RoomKind.boss, 15),
        ],
        bridges: const [],
        startPower: 5,
      );
      final best = solveClimb(level);
      expect(best.power, 17); // +3, x2, then the foe 1.
      expect(best.order, [2, 0, 1]);
      expect(greedyClimbPower(level, GreedyPlan.smallest), lessThan(17));
    });

    test('stars come from the spare power over the boss', () {
      expect(climbStars(20, 10, 20), 3);
      expect(climbStars(19, 10, 20), 3);
      expect(climbStars(16, 10, 20), 2);
      expect(climbStars(12, 10, 20), 1);
    });
  });

  group('Levels', () {
    test('the same level always gives the same towers', () {
      for (final level in [1, 9, 23]) {
        final a = buildClimbLevel(level);
        final b = buildClimbLevel(level);
        expect(a.rooms.map((r) => r.label), b.rooms.map((r) => r.label));
        expect(a.rooms.map((r) => r.kind), b.rooms.map((r) => r.kind));
        expect(a.startPower, b.startPower);
      }
    });

    test('levels grow and bring in one rule at a time', () {
      expect(_kinds(buildClimbLevel(1)), {RoomKind.foe, RoomKind.boss});
      expect(_kinds(buildClimbLevel(2)), contains(RoomKind.potion));
      final allowed = <RoomKind>{RoomKind.foe, RoomKind.boss};
      final news = [
        (potionsFromLevel, [RoomKind.potion]),
        (scrollsFromLevel, [RoomKind.scroll]),
        (trapsFromLevel, [RoomKind.trap]),
        (doorsFromLevel, [RoomKind.key, RoomKind.door]),
        (cursesFromLevel, [RoomKind.curse]),
      ];
      for (final (from, kinds) in news) {
        expect(
          _kinds(buildClimbLevel(from - 1)).intersection(kinds.toSet()),
          isEmpty,
        );
        allowed.addAll(kinds);
        final level = buildClimbLevel(from);
        expect(_kinds(level).difference(allowed), isEmpty);
        expect(_kinds(level), containsAll(kinds), reason: 'level $from');
      }
      for (var level = 1; level < 40; level++) {
        expect(
          buildClimbLevel(level + 1).size,
          greaterThanOrEqualTo(buildClimbLevel(level).size),
        );
      }
      expect(bossShare(1), lessThan(bossShare(20)));
    });

    test('levels 1-30 can be won, checked by two solvers', () {
      final watch = Stopwatch()..start();
      for (var l = 1; l <= 30; l++) {
        final level = buildClimbLevel(l);
        final boss = level.rooms[level.boss];
        expect(boss.kind, RoomKind.boss);
        final best = solveClimb(level);
        expect(best.power, greaterThan(boss.value), reason: 'level $l');
        expect(_dfsWins(level), isTrue, reason: 'level $l');
        // Replaying the best order wins with 3 stars.
        final run = ClimbRun(level);
        for (final room in best.order) {
          expect(run.enter(room), isNot(ClimbOutcome.lost));
        }
        expect(run.power, best.power);
        expect(run.enter(level.boss), ClimbOutcome.won, reason: 'level $l');
        expect(climbStars(run.powerAtBoss, boss.value, best.power), 3);
      }
      // ignore: avoid_print
      print('Built and solved levels 1-30 in ${watch.elapsedMilliseconds} ms');
    });

    test('greedy players lose the mid and late levels', () {
      var smallestWins = 0;
      var itemsWins = 0;
      for (var l = 7; l <= 30; l++) {
        final level = buildClimbLevel(l);
        final boss = level.rooms[level.boss].value;
        if (greedyClimbPower(level, GreedyPlan.smallest) > boss) {
          smallestWins++;
        }
        if (greedyClimbPower(level, GreedyPlan.itemsFirst) > boss) {
          itemsWins++;
        }
      }
      expect(smallestWins, lessThanOrEqualTo(2));
      expect(itemsWins, lessThanOrEqualTo(2));
    });
  });

  group('Dead ends', () {
    test('a run can not go on when every room in reach is too strong', () {
      final run = ClimbRun(_tiny(boss: 40));
      expect(run.canGoOn, isTrue);
      run.enter(0);
      expect(run.canGoOn, isTrue);
      run.enter(1);
      expect(run.canGoOn, isFalse);
    });

    test('the best order of levels 1-60 never meets one', () {
      for (var number = 1; number <= 60; number++) {
        final run = ClimbRun(buildClimbLevel(number));
        for (final room in solveClimb(run.level).order) {
          run.enter(room);
          expect(run.canGoOn, isTrue, reason: 'level $number, room $room');
        }
      }
    });

    test('the game ends there with a reason', () {
      final game = PowerClimbGame(_setup(15))..onGameResize(Vector2(400, 700));
      // The highest rooms first: the wrong order.
      for (var steps = 0; steps < 200 && game.run.canGoOn; steps++) {
        final room = game.level.rooms.lastIndexWhere(
          (r) => r.kind != RoomKind.boss && _survives(game, r),
        );
        if (room < 0) break;
        game.tapRoom(room);
      }
      expect(game.run.canGoOn, isFalse);
      for (var i = 0; i < 100; i++) {
        game.update(0.05);
      }
      expect(game.result.value?.won, isFalse);
      expect(game.result.value?.reason, 'No room left you can beat');
    });

    test('a tap out of reach wiggles the room and changes nothing', () {
      final game = PowerClimbGame(_setup(1))..onGameResize(Vector2(400, 700));
      final power = game.run.power;
      expect(game.tapRoom(game.level.boss), ClimbOutcome.ignored);
      expect(game.wiggleRoom, game.level.boss);
      expect(game.wiggle, 1);
      expect(game.moves, isEmpty);
      expect(game.run.power, power);
    });
  });

  group('Game', () {
    test('status, unreachable taps and a loss', () {
      final game = PowerClimbGame(_setup(1));
      final level = game.level;
      final boss = level.rooms[level.boss].value;
      expect(game.status.value, 'Power ${level.startPower} · Boss $boss');
      expect(game.hasProgress, isFalse);
      expect(game.tapRoom(1), ClimbOutcome.ignored);
      expect(game.tapRoom(level.boss), ClimbOutcome.ignored);
      expect(game.hasProgress, isFalse);
      expect(game.hints, isTrue);
      // Walk up to the boss with the weakest start: skip nothing.
      for (var f = 0; f < level.floors - 1; f++) {
        expect(game.tapRoom(f), ClimbOutcome.beat);
      }
      expect(game.hasProgress, isTrue);
    });

    test('the best order wins with 3 stars after the animation', () {
      final game = PowerClimbGame(_setup(8));
      expect(game.hints, isFalse);
      for (final room in solveClimb(game.level).order) {
        game.tapRoom(room);
        game.update(0.05);
      }
      expect(game.tapRoom(game.level.boss), ClimbOutcome.won);
      expect(game.result.value, isNull); // still animating
      for (var k = 0; k < 20; k++) {
        game.update(0.1);
      }
      expect(game.result.value?.won, isTrue);
      expect(game.result.value?.stars, 3);
      expect(game.shownPower, game.run.power);
    });

    test('a foe as strong as you wins and ends the level', () {
      PowerClimbGame? game;
      int? strong;
      for (var l = 3; l <= 30 && strong == null; l++) {
        game = PowerClimbGame(_setup(l));
        for (var r = 0; r < game.level.size; r++) {
          final room = game.level.rooms[r];
          if (game.run.reachable(r) &&
              room.kind == RoomKind.foe &&
              room.apply(game.run.power) == null) {
            strong = r;
            break;
          }
        }
      }
      expect(strong, isNotNull);
      expect(game!.tapRoom(strong!), ClimbOutcome.lost);
      expect(game.tapRoom(0), ClimbOutcome.ignored);
      for (var k = 0; k < 20; k++) {
        game.update(0.1);
      }
      expect(game.result.value?.won, isFalse);
      expect(game.result.value?.reason, 'That foe was too strong');
    });

    test('plays sounds', () {
      final sounds = _FakeSounds();
      final game = PowerClimbGame(_setup(5, sounds));
      for (final room in solveClimb(game.level).order) {
        game.tapRoom(room);
        game.update(0.4);
      }
      expect(sounds.events, contains('whoosh'));
      expect(sounds.events.where((e) => e.startsWith('complete')), isNotEmpty);
    });

    testWithGame<PowerClimbGame>(
      'lays out big rooms, taps by position and renders',
      () => PowerClimbGame(_setup(25)),
      (game) async {
        game.onGameResize(Vector2(411, 840));
        expect(game.roomW, greaterThanOrEqualTo(48));
        expect(game.roomH, greaterThanOrEqualTo(48));
        final first = game.roomRect(0);
        expect(game.roomAt(first.center), 0);
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        game.render(canvas);
        for (final room in solveClimb(game.level).order.take(6)) {
          game.tapRoom(room);
          game.update(0.15);
          game.render(canvas);
          game.update(0.3);
          game.render(canvas);
        }
        recorder.endRecording();
        expect(game.heroRoom, isNotNull);
      },
    );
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
