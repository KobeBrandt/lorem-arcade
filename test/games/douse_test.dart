import 'dart:ui' show Canvas, Offset, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/douse/douse_game.dart';
import 'package:lorem_arcade/games/douse/douse_levels.dart';
import 'package:lorem_arcade/games/douse/douse_model.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import '../support/zen.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// A level game. The rules run in track units and need no screen size.
DouseGame _game(int level) => DouseGame(_setup(level));

enum _Plan { best, worst }

/// Runs [game] at 60 frames per second until it ends or [seconds] pass,
/// steering into the best or the worst gate of the next gate row.
void _play(DouseGame game, _Plan plan, {double seconds = 120}) {
  game.start();
  for (var t = 0.0; t < seconds && game.result.value == null; t += 1 / 60) {
    final row = game.currentRow;
    if (row != null && !row.isFight) {
      var lane = row.bestLane(game.squad);
      if (plan == _Plan.worst) {
        for (var i = 0; i < row.gates.length; i++) {
          if (row.gates[i].apply(game.squad) <
              row.gates[lane].apply(game.squad)) {
            lane = i;
          }
        }
      }
      game.steerTo(row.laneCenter(lane));
    }
    game.tick(1 / 60);
  }
}

void main() {
  group('Gates', () {
    test('apply the op and stay in range', () {
      expect(const RushGate(GateOp.add, 5).apply(3), 8);
      expect(const RushGate(GateOp.subtract, 5).apply(3), 0);
      expect(const RushGate(GateOp.multiply, 3).apply(4), 12);
      expect(const RushGate(GateOp.divide, 2).apply(5), 2);
      expect(const RushGate(GateOp.multiply, 3).apply(500), maxSquad);
      expect(const RushGate(GateOp.divide, 3).label, '/3');
    });

    test('lanes split the track evenly', () {
      const row = RushRow.gates(0, [
        RushGate(GateOp.add, 1),
        RushGate(GateOp.add, 2),
        RushGate(GateOp.add, 3),
      ]);
      expect(row.laneAt(0), 0);
      expect(row.laneAt(50), 1);
      expect(row.laneAt(trackWidth), 2);
      expect(row.laneAt(row.laneCenter(2)), 2);
      expect(row.bestLane(4), 2);
    });

    test('a plus or a times wins depending on the squad', () {
      const row = RushRow.gates(0, [
        RushGate(GateOp.add, 10),
        RushGate(GateOp.multiply, 2),
      ]);
      expect(row.bestLane(5), 0);
      expect(row.bestLane(20), 1);
    });

    test('stars by survivors against the best plan', () {
      expect(douseStars(10, 10), 3);
      expect(douseStars(7, 10), 3);
      expect(douseStars(4, 10), 2);
      expect(douseStars(1, 10), 1);
    });
  });

  group('Levels', () {
    test('the same level gives the same track', () {
      final a = buildDouseLevel(6);
      final b = buildDouseLevel(6);
      expect(a.squad, b.squad);
      String describe(RushRow r) =>
          '${r.at} ${r.foes} ${r.gates.map((g) => g.label).join(' ')}';
      expect(a.rows.map(describe), b.rows.map(describe));
    });

    test('every level can be won and ends at the fort', () {
      for (var level = 1; level <= 40; level++) {
        final track = buildDouseLevel(level);
        expect(track.rows.last.kind, RowKind.fort, reason: 'level $level');
        expect(track.best, greaterThan(0), reason: 'level $level');
        for (var i = 1; i < track.rows.length; i++) {
          expect(track.rows[i].at, greaterThan(track.rows[i - 1].at));
        }
      }
    });

    test('enemy groups and three lanes come with the levels', () {
      bool has(int level, bool Function(RushRow) test) =>
          buildDouseLevel(level).rows.any(test);
      expect(has(1, (r) => r.kind == RowKind.enemies), isFalse);
      expect(has(4, (r) => r.kind == RowKind.enemies), isTrue);
      expect(has(1, (r) => r.gates.length == 3), isFalse);
      expect([
        for (var l = 6; l <= 12; l++) has(l, (r) => r.gates.length == 3),
      ], contains(true));
    });

    test('endless waves can always be beaten', () {
      for (var wave = 1; wave <= 30; wave++) {
        final rows = buildDouseWave(wave, 40, 3, 100);
        expect(rows.last.kind, RowKind.enemies);
        expect(rows.first.at, 100);
        expect(bestSurvivors(40, rows), greaterThan(0), reason: 'wave $wave');
      }
    });
  });

  group('Game', () {
    test('waits for the first drag', () {
      final game = _game(1);
      game.tick(1);
      expect(game.distance, 0);
      expect(game.hasProgress, isFalse);
      game.start();
      game.tick(0.5);
      expect(game.distance, greaterThan(0));
      expect(game.hasProgress, isTrue);
    });

    test('the best plan wins every early level with 3 stars', () {
      for (var level = 1; level <= 12; level++) {
        final game = _game(level);
        _play(game, _Plan.best);
        final result = game.result.value;
        expect(result?.won, isTrue, reason: 'level $level: ${result?.reason}');
        expect(result!.stars, 3, reason: 'level $level');
        expect(game.squad, game.best, reason: 'level $level');
      }
    });

    test('the worst plan loses', () {
      var lost = 0;
      for (var level = 1; level <= 12; level++) {
        final game = _game(level);
        _play(game, _Plan.worst);
        if (game.result.value?.won == false) lost++;
      }
      expect(lost, greaterThanOrEqualTo(10));
    });

    test('running through a gate changes the squad', () {
      final game = _game(1);
      final row = game.rows.first;
      final lane = row.bestLane(game.squad);
      final expected = row.gates[lane].apply(game.squad);
      game
        ..start()
        ..steerTo(row.laneCenter(lane));
      while (game.nextRow == 0) {
        game.tick(1 / 60);
      }
      expect(game.squad, expected);
      expect(game.chosen[0], lane);
    });

    test('the water stays on the track at the edges', () {
      final game = _game(8)..start();
      for (var t = 0; t < 60 * 20 && game.result.value == null; t++) {
        game.steerTo(t.isEven ? -50 : trackWidth + 50);
        game.tick(1 / 60);
        final half = game.waterWidth / 2;
        expect(game.squadX - half, greaterThanOrEqualTo(0));
        expect(game.squadX + half, lessThanOrEqualTo(trackWidth));
      }
    });

    test('a fight takes soldiers from both sides', () {
      final game = _game(2)..start();
      final index = game.rows.indexWhere((r) => r.kind == RowKind.enemies);
      while (game.nextRow < index) {
        final row = game.currentRow!;
        game.steerTo(row.laneCenter(row.bestLane(game.squad)));
        game.tick(1 / 60);
      }
      final before = game.squad;
      final foes = game.rows[index].foes;
      while (game.nextRow == index && game.result.value == null) {
        game.tick(1 / 60);
      }
      expect(game.squad, before - foes);
    });

    test('endless clears waves and scores them', () {
      final game = DouseGame.endless(_setup(1), runSeed: 5);
      _play(game, _Plan.best, seconds: 60);
      expect(game.wavesCleared, greaterThan(2));
      expect(game.status.value, startsWith('Wave '));
      final lost = DouseGame.endless(_setup(1), runSeed: 5);
      _play(lost, _Plan.worst);
      expect(lost.result.value?.reason, isNotEmpty);
      expect(lost.result.value?.score, lost.wavesCleared);
    });

    testWithGame<DouseGame>('renders without errors', () => _game(8), (
      game,
    ) async {
      game.onGameResize(Vector2(400, 800));
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      game.render(canvas);
      _play(game, _Plan.best, seconds: 4);
      game.render(canvas);
      _play(game, _Plan.best);
      game.render(canvas);
      recorder.endRecording();
    });

    test('plays sounds for gates and fights', () {
      final sounds = _FakeSounds();
      final game = DouseGame(
        ArcadeSetup(
          level: 3,
          style: const BlockStyle(palette: AppColors.blocks),
          sounds: sounds,
          haptics: false,
        ),
      );
      _play(game, _Plan.best);
      expect(sounds.events, contains('tap'));
      expect(sounds.events, contains('whoosh'));
      expect(sounds.events.where((e) => e.startsWith('complete')), isNotEmpty);
    });
  });

  testWidgets('a drag starts the run and steers the squad', (tester) async {
    final game = _game(1);
    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();
    await tester.pump();
    expect(game.started, isFalse);
    final start = Offset(game.toScreenX(trackWidth / 2), game.squadY);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(-80, 0));
    await tester.pump();
    expect(game.started, isTrue);
    expect(game.steerX, lessThan(trackWidth / 2));
    await gesture.up();
    await tester.pump();
  });

  group('Zen', () {
    test('the worst plan never loses and still reaches the fort', () {
      for (var level = 1; level <= 12; level++) {
        final game = DouseGame(zenSetup(level));
        _play(game, _Plan.worst, seconds: 600);
        expect(game.result.value?.won, isTrue, reason: 'level $level');
      }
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
