import 'dart:math';
import 'dart:ui' show Canvas, PictureRecorder;

import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/dig_flow/dig_flow_game.dart';
import 'package:lorem_arcade/games/dig_flow/dig_flow_levels.dart';
import 'package:lorem_arcade/games/dig_flow/dig_flow_model.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import '../support/zen.dart';

DigFlowGame _game(int level, {GameSounds sounds = const SilentSounds()}) =>
    DigFlowGame(
      ArcadeSetup(
        level: level,
        style: const BlockStyle(palette: AppColors.blocks),
        sounds: sounds,
        haptics: false,
      ),
    );

/// Digs the level's known path through the game, opens the valve and
/// steps until the level ends.
void _playKnown(DigFlowGame game) {
  for (final path in game.level.paths) {
    for (var i = 1; i < path.length; i++) {
      game.digStroke(path[i - 1], path[i]);
    }
  }
  for (var i = 0; i < 30; i++) {
    game.tick();
  }
  game.openValve();
  for (var i = 0; i < 6000 && game.result.value == null; i++) {
    game.tick();
  }
}

FlowGrid _empty() {
  final g = FlowGrid(1);
  return g;
}

class _Sounds implements GameSounds {
  final List<String> played = [];
  @override
  void tap() => played.add('tap');
  @override
  void whoosh() => played.add('whoosh');
  @override
  void blocked() => played.add('blocked');
  @override
  void complete(int combo) => played.add('complete');
  @override
  void win() => played.add('win');
  @override
  void fail() => played.add('fail');
}

void main() {
  group('Cells', () {
    test('water falls, then spreads on a floor', () {
      final g = _empty();
      for (var x = 0; x < flowCols; x++) {
        g.set(x, 10, Tile.rock);
      }
      g.set(5, 2, Tile.water);
      g.set(5, 3, Tile.water);
      for (var i = 0; i < 20; i++) {
        g.step();
      }
      expect(g.at(5, 2), Tile.empty);
      expect(g.count(Tile.water), 2);
      for (var x = 0; x < flowCols; x++) {
        if (g.at(x, 9) == Tile.water) continue;
        expect(g.at(x, 8), isNot(Tile.water));
      }
    });

    test('packed sand stays, loose sand falls and sinks through water', () {
      final g = _empty();
      g.set(3, 2, Tile.sand);
      g.set(8, 2, Tile.loose);
      g.set(8, flowRows - 1, Tile.water);
      for (var i = 0; i < 80; i++) {
        g.step();
      }
      expect(g.at(3, 2), Tile.sand);
      // The sand sank to the bottom; the water rose and soaked into it.
      expect(g.at(8, flowRows - 1), anyOf(Tile.loose, Tile.wet));
      expect(g.count(Tile.water) + g.soakedAway, 1);
    });

    test('water and lava make stone, sponges drink', () {
      final g = _empty();
      for (var x = 0; x < flowCols; x++) {
        g.set(x, flowRows - 1, Tile.rock);
      }
      g.set(4, flowRows - 2, Tile.lava);
      g.set(4, flowRows - 3, Tile.water);
      g.set(10, flowRows - 2, Tile.sponge);
      g.set(11, flowRows - 2, Tile.water);
      g.set(12, flowRows - 2, Tile.rock);
      g.step();
      expect(g.at(4, flowRows - 2), Tile.stone);
      expect(g.at(10, flowRows - 2), Tile.soaked);
      expect(g.count(Tile.water), 0);
      expect(g.soakedAway, 2);
    });

    test('water on dry sand soaks in once', () {
      final g = _empty();
      for (var x = 0; x < flowCols; x++) {
        g.set(x, 20, Tile.sand);
      }
      g.set(1, 19, Tile.water);
      g.set(0, 19, Tile.rock);
      g.set(2, 19, Tile.rock);
      for (var i = 0; i < 500; i++) {
        g.step();
      }
      expect(g.at(1, 19), Tile.empty);
      expect(g.at(1, 20), Tile.wet);
    });

    test('the brush digs sand but not rock, within the limit', () {
      final g = _empty();
      g.cells.fillRange(0, g.cells.length, Tile.sand);
      g.set(10, 10, Tile.rock);
      final out = g.dig(10.5, 10.5);
      expect(out.hitHard, isTrue);
      expect(g.at(10, 10), Tile.rock);
      expect(g.at(11, 10), Tile.empty);
      expect(out.dug, greaterThan(4));
      final limited = g.dig(20.5, 20.5, limit: 2);
      expect(limited.dug, 2);
    });

    test('a cup counts water, lava in a cup is flagged', () {
      final g = _empty();
      g.goals[30 * flowCols + 5] = 0;
      g.goals[30 * flowCols + 9] = 0;
      g.set(5, 29, Tile.water);
      g.set(9, 30, Tile.lava);
      g.step();
      expect(g.goalTotals[0], 1);
      expect(g.lavaInGoal, isTrue);
    });
  });

  group('Levels', () {
    test('the same level gives the same field', () {
      final a = buildDigFlowLevel(9);
      final b = buildDigFlowLevel(9);
      expect(a.grid.cells, b.grid.cells);
      expect(a.budget, b.budget);
      expect(a.paths.length, b.paths.length);
    });

    test('rules come in one at a time', () {
      int count(int level, int tile) =>
          buildDigFlowLevel(level).grid.count(tile);
      expect(buildDigFlowLevel(1).newRule, FlowRule.dig);
      for (final tile in [Tile.loose, Tile.lava, Tile.sponge]) {
        expect(count(1, tile), 0);
        expect(count(2, tile), 0);
      }
      expect(count(3, Tile.rock), greaterThan(4));
      expect(count(3, Tile.loose), 0);
      expect(count(5, Tile.loose), greaterThan(0));
      expect(count(5, Tile.lava), 0);
      expect(count(8, Tile.lava), greaterThan(0));
      expect(count(8, Tile.sponge), 0);
      expect(count(11, Tile.sponge), greaterThan(0));
      expect(count(11, Tile.lava), 0);
      expect(buildDigFlowLevel(13).cups.length, 1);
      expect(buildDigFlowLevel(14).cups.length, 2);
    });

    test('the known path wins levels 1 to 30 with 3 stars', () {
      for (var level = 1; level <= 30; level++) {
        final game = _game(level);
        _playKnown(game);
        final result = game.result.value;
        expect(result?.won, isTrue, reason: 'level $level: ${result?.reason}');
        expect(result?.stars, 3, reason: 'level $level');
        expect(game.dug, lessThanOrEqualTo(game.level.budget));
      }
    });

    test('later levels give less slack', () {
      final early = buildDigFlowLevel(1);
      final late = buildDigFlowLevel(30);
      expect(late.budget / late.par, lessThan(early.budget / early.par));
      expect(
        late.needTotal / late.great,
        greaterThan(early.needTotal / early.great),
      );
    });

    test('stars count digging and water', () {
      expect(digFlowStars(dug: 10, par: 10, collected: 50, great: 50), 3);
      expect(digFlowStars(dug: 11, par: 10, collected: 50, great: 50), 2);
      expect(digFlowStars(dug: 11, par: 10, collected: 49, great: 50), 1);
    });
  });

  group('Game', () {
    test('nothing flows before the valve opens', () {
      final game = _game(1);
      expect(game.hasProgress, isFalse);
      final water = game.grid.count(Tile.water);
      final path = game.level.paths.first;
      game.digStroke(path.first, path.last);
      expect(game.hasProgress, isTrue);
      expect(game.status.value, contains('Tap the tank'));
      for (var i = 0; i < 300; i++) {
        game.tick();
      }
      expect(game.grid.count(Tile.water), water);
      expect(game.result.value, isNull);
    });

    test('an open valve with no tunnel loses', () {
      final game = _game(1);
      game.openValve();
      for (var i = 0; i < 2000 && game.result.value == null; i++) {
        game.tick();
      }
      expect(game.result.value?.won, isFalse);
    });

    test('the dig meter runs out', () {
      final game = _game(2);
      for (var y = 10.0; y < 44; y += 1) {
        game.digStroke(Point(1.5, y), Point(26.5, y));
      }
      expect(game.dug, game.level.budget);
      expect(game.digLeft, 0);
    });

    test('lava in the cup loses', () {
      final game = _game(1);
      final cup = game.level.cups.first;
      game.grid.set(cup.x, cup.top, Tile.lava);
      game.tick();
      expect(game.result.value?.reason, contains('Lava'));
    });

    test('plays sounds for digging, the valve and the cup', () {
      final sounds = _Sounds();
      final game = _game(1, sounds: sounds);
      _playKnown(game);
      expect(sounds.played, containsAll(['tap', 'whoosh', 'complete']));
    });

    test('taps on the tank open it', () {
      final game = _game(1);
      final l = game.level;
      expect(game.onTank(Point(l.tankLeft + 2.0, 3)), isTrue);
      expect(game.onTank(Point(l.tankLeft + 2.0, 30)), isFalse);
    });

    testWithGame<DigFlowGame>('renders without errors', () => _game(16), (
      game,
    ) async {
      game.onGameResize(Vector2(411, 780));
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      game.render(canvas);
      final path = game.level.paths.first;
      game.digStroke(path[0], path[1]);
      game.render(canvas);
      _playKnown(game);
      game.render(canvas);
      recorder.endRecording();
    });
  });

  group('Digging by taps', () {
    Point<double> spotOf(Point<double> p) => DigFlowGame.spotCenter(
      p.y ~/ (flowRows / DigFlowGame.spotRows),
      p.x ~/ (flowCols / DigFlowGame.spotCols),
    );

    test('taps on spots win a level', () {
      final game = _game(1)..onGameResize(Vector2(411, 780));
      for (final path in game.level.paths) {
        game.moveDigger(spotOf(path.first));
        for (var i = 1; i < path.length; i++) {
          final steps = max(1, path[i - 1].distanceTo(path[i]).ceil());
          for (var k = 0; k <= steps; k++) {
            final at = path[i - 1] + (path[i] - path[i - 1]) * (k / steps);
            if (spotOf(at) != game.digger) game.digTo(spotOf(at));
          }
        }
      }
      expect(game.dug, greaterThan(0));
      game.openValve();
      for (var i = 0; i < 6000 && game.result.value == null; i++) {
        game.tick();
      }
      expect(game.result.value?.won, isTrue);
    });

    test('nodes say what is there and dig on a tap', () {
      final game = _game(1)..onGameResize(Vector2(411, 780));
      final spots = game.semanticsNodes
          .where((n) => n.label.contains(', sand'))
          .toList();
      expect(spots, isNotEmpty);
      spots.first.onLongPress!();
      expect(game.dug, 0);
      expect(
        game.semanticsNodes.where((n) => n.label.contains('digger here')),
        hasLength(1),
      );
      spots[1].onTap!();
      expect(game.dug, greaterThan(0));
    });
  });

  group('Zen', () {
    test('an open valve with no tunnel puts the field back', () {
      final game = DigFlowGame(zenSetup(1));
      game.openValve();
      for (var i = 0; i < 2000 && game.zenResets == 0; i++) {
        game.tick();
      }
      expect(game.result.value, isNull);
      expect(game.zenResets, 1);
      expect(game.opened, isFalse);
      expect(game.dug, 0);
    });

    test('lava in the cup puts the field back', () {
      final game = DigFlowGame(zenSetup(1));
      final cup = game.level.cups.first;
      game.grid.set(cup.x, cup.top, Tile.lava);
      game.tick();
      expect(game.result.value, isNull);
      expect(game.grid.lavaInGoal, isFalse);
    });
  });
}
