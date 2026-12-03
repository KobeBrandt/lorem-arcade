import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/grid_guard/grid_guard_game.dart';
import 'package:lorem_arcade/games/grid_guard/grid_guard_levels.dart';
import 'package:lorem_arcade/games/grid_guard/grid_guard_model.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// An open 5x5 room with [terrain] overrides and a deck of [deck].
GuardLayout _room({
  Map<int, GuardTerrain> terrain = const {},
  List<GuardCard> deck = const [GuardCard.step],
}) => GuardLayout(
  size: 5,
  terrain: [for (var i = 0; i < 25; i++) terrain[i] ?? GuardTerrain.floor],
  deck: deck,
);

GuardMove _find(GuardState s, int hero, int slot, int target) =>
    s.movesFor(hero, slot).firstWhere((m) => m.target == target);

void main() {
  group('Grid Guard rules', () {
    test('step moves and strikes; a strike kills a 1 hp biter', () {
      // Hero at (4,2), biter at (2,2).
      final s = GuardState.start(_room(), [22], [GuardFoe(FoeKind.biter, 12)]);
      expect(s.foes.single.dir, 2); // aims down at the hero
      expect(s.threatCells(s.foes.single), [17]);
      final targets = {for (final m in s.movesFor(0, 0)) m.target};
      expect(targets, {17, 23, 21}); // edge below
      // Step up next to it: the biter bites at the start of the next turn.
      s.play(_find(s, 0, 0, 17));
      expect(s.hpLost, 1);
      expect(s.heroHp.single, guardMaxHp - 1);
      final strike = _find(s, 0, 0, 12);
      expect(strike.strikes, isTrue);
      expect(strike.dest, 17);
      final report = s.play(strike);
      expect(report.kills, 1);
      expect(s.won, isTrue);
    });

    test('shells ignore strikes but die when pushed into a pit', () {
      final layout = _room(terrain: {2: GuardTerrain.pit});
      // Hero (2,2), shell (1,2), pit (0,2).
      final s = GuardState.start(layout, [12], [GuardFoe(FoeKind.shell, 7)]);
      s.play(_find(s, 0, 0, 7));
      expect(s.won, isTrue);

      // Same, but a wall behind: 1 damage from the bump kills it too.
      final w = GuardState.start(
        _room(terrain: {2: GuardTerrain.wall}),
        [12],
        [GuardFoe(FoeKind.shell, 7, hp: 2)],
      );
      w.play(_find(w, 0, 0, 7));
      expect(w.foes.single.hp, 1); // only the wall hurt it
    });

    test('a spitter shoots the first unit in its line, friends too', () {
      // Spitter (0,0) aims down at hero (4,0); a biter at (2,0) is in the way.
      final s = GuardState.start(
        _room(),
        [20],
        [GuardFoe(FoeKind.spitter, 0), GuardFoe(FoeKind.biter, 10)],
      );
      expect(s.foes.first.dir, 2);
      expect(s.threatCells(s.foes.first), [5, 10]);
      s.play(GuardMove.wait);
      expect(s.foes.length, 1); // the biter got shot
      expect(s.hpLost, 0);
    });

    test('a ram charges, strikes and pushes; a pit stops it', () {
      final s = GuardState.start(_room(), [20], [GuardFoe(FoeKind.ram, 0)]);
      s.play(GuardMove.wait);
      // Hit and pushed into the bottom edge: 2 damage.
      expect(s.hpLost, 2);
      final p = GuardState.start(
        _room(terrain: {10: GuardTerrain.pit}),
        [20],
        [GuardFoe(FoeKind.ram, 0)],
      );
      p.play(GuardMove.wait);
      expect(p.won, isTrue);
      expect(p.hpLost, 0);
    });

    test('played cards are replaced from the deck in order', () {
      final layout = _room(
        deck: const [
          GuardCard.step,
          GuardCard.stride,
          GuardCard.slant,
          GuardCard.leap,
        ],
      );
      final s = GuardState.start(layout, [22], [GuardFoe(FoeKind.biter, 0)]);
      expect(s.hand, [GuardCard.step, GuardCard.stride, GuardCard.slant]);
      s.play(s.movesFor(0, 1).first);
      expect(s.hand, [GuardCard.step, GuardCard.leap, GuardCard.slant]);
      s.play(GuardMove.wait);
      expect(s.hand, [GuardCard.step, GuardCard.leap, GuardCard.slant]);
    });

    test('stars come from damage and turns over par', () {
      expect(guardStars(turns: 4, par: 4, hpLost: 0), 3);
      expect(guardStars(turns: 5, par: 4, hpLost: 0), 2);
      expect(guardStars(turns: 4, par: 4, hpLost: 2), 2);
      expect(guardStars(turns: 5, par: 4, hpLost: 2), 1);
    });
  });

  group('Grid Guard levels', () {
    test('cards, foes and room size grow one at a time', () {
      expect(guardCardsForLevel(1), [GuardCard.step]);
      expect(guardCardsForLevel(2).length, 2);
      expect(guardCardsForLevel(9).length, 5);
      expect(guardFoeKindsForLevel(1), [FoeKind.biter]);
      expect(guardFoeKindsForLevel(6).length, 4);
      expect(guardSizeForLevel(1), 5);
      expect(guardSizeForLevel(16), 6);
      expect(guardHeroesForLevel(1), 1);
      expect(guardHeroesForLevel(10), 2);
      expect(guardHeroesForLevel(22), 3);
    });

    test('the same level is always the same room', () {
      for (final level in [1, 9, 23]) {
        final a = generateGuardLevel(level);
        final b = generateGuardLevel(level);
        expect(a.layout.terrain, b.layout.terrain);
        expect(a.layout.deck, b.layout.deck);
        expect(a.heroes, b.heroes);
        expect(
          [for (final f in a.foes) f.pos],
          [for (final f in b.foes) f.pos],
        );
        expect(a.plan.toString(), b.plan.toString());
      }
    });

    test('levels 1-30 are won by their stored plan without damage', () {
      final watch = Stopwatch()..start();
      for (var level = 1; level <= 30; level++) {
        final l = generateGuardLevel(level);
        expect(l.layout.size, guardSizeForLevel(level));
        expect(l.heroes.length, guardHeroesForLevel(level));
        expect(l.par, lessThan(l.turnLimit), reason: 'level $level');
        final s = l.start();
        for (final move in l.plan) {
          expect(s.won, isFalse, reason: 'level $level');
          final legal =
              move.isWait ||
              s.allMoves().any(
                (m) =>
                    m.hero == move.hero &&
                    m.target == move.target &&
                    s.hand[m.slot] == s.hand[move.slot],
              );
          expect(legal, isTrue, reason: 'level $level $move');
          s.play(move);
        }
        expect(s.won, isTrue, reason: 'level $level');
        expect(s.hpLost, 0, reason: 'level $level');
        // Par is the fewest turns: no shorter flawless win exists.
        expect(
          solveGuard(l.start(), maxTurns: l.par - 1, budget: 200000),
          isNull,
          reason: 'level $level',
        );
      }
      // ignore: avoid_print
      print('Grid Guard levels 1-30 in ${watch.elapsedMilliseconds} ms');
    });

    test('later levels need more turns than the first ones', () {
      final early = generateGuardLevel(1).par;
      final late = [for (var l = 26; l <= 30; l++) generateGuardLevel(l).par];
      expect(late.every((p) => p > early), isTrue);
    });
  });

  group('GridGuardGame', () {
    test('status, undo and progress', () {
      final game = GridGuardGame(_setup(1));
      final l = game.level;
      expect(
        game.status.value,
        'Turn 0/${l.turnLimit} · Par ${l.par} · Foes 1',
      );
      expect(game.hasProgress, isFalse);
      expect(game.canUndo, isFalse);
      game.waitTurn();
      expect(game.hasProgress, isTrue);
      expect(game.status.value, startsWith('Turn 1/'));
      game.undo();
      expect(game.state.turn, 0);
      expect(game.hasProgress, isFalse);
    });

    test('running out of turns loses', () {
      final game = GridGuardGame(_setup(1));
      for (var i = 0; i < game.level.turnLimit; i++) {
        game.waitTurn();
      }
      expect(game.result.value?.won, isFalse);
    });

    testWithGame<GridGuardGame>(
      'tapping the stored plan wins with 3 stars',
      () => GridGuardGame(_setup(12)),
      (game) async {
        game.update(0.016);
        expect(game.cell, greaterThan(1));
        for (final move in game.level.plan) {
          if (move.isWait) {
            game.waitTurn();
            continue;
          }
          final s = game.state;
          final slot = s.hand.indexOf(s.hand[move.slot]);
          game.tapCell(s.heroPos[move.hero]); // pick the guard
          game.selectCard(slot);
          expect(game.selectedMoves, isNotEmpty);
          expect(game.tapCell(move.target), isTrue);
        }
        expect(game.result.value?.won, isTrue);
        expect(game.result.value?.stars, 3);
      },
    );
  });
}
