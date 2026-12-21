import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/cog_clash/cog_battle.dart';
import 'package:lorem_arcade/games/cog_clash/cog_clash_game.dart';
import 'package:lorem_arcade/games/cog_clash/cog_model.dart';
import 'package:lorem_arcade/games/douse/douse_levels.dart';
import 'package:lorem_arcade/games/glyph_glow/glyph_glow_game.dart';
import 'package:lorem_arcade/games/glyph_glow/glyph_glow_model.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_game.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_solver.dart';
import 'package:lorem_arcade/games/moo_munch/moo_munch_board.dart';
import 'package:lorem_arcade/games/moo_munch/moo_munch_level.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

import '../support/zen.dart';

final Vector2 _phone = Vector2(411, 700);

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

void main() {
  test('Douse: the best plan survives every endless wave', () {
    for (var squad = 1; squad <= 4; squad++) {
      for (var seed = 0; seed < 1500; seed++) {
        for (final wave in [1, 4, 12]) {
          var best = squad;
          for (final row in buildDouseWave(wave, squad, seed, 0)) {
            best = row.best(best);
          }
          expect(best, greaterThan(0), reason: '$squad, $seed, $wave');
        }
      }
    }
  });

  test('Moo Munch: every carrot cell has a way in and a way out', () {
    for (var level = 3; level <= 40; level++) {
      final rocks = buildMooMunchLevel(level).rocks;
      for (var seed = 0; seed < 100; seed++) {
        final carrot = MooMunchBoard(
          cols: mooCols,
          rows: mooRows,
          rocks: rocks,
          seed: seed,
        ).carrot!;
        final open = Heading.values
            .map((h) => (x: carrot.x + h.dx, y: carrot.y + h.dy))
            .where((c) => c.x >= 0 && c.x < mooCols && c.y >= 0)
            .where((c) => c.y < mooRows && !rocks.contains(c));
        expect(open.length, greaterThan(1), reason: 'level $level');
      }
    }
  });

  test('Cog Clash: a hit that covers the front enemy always fells it', () {
    for (var level = 1; level <= 25; level++) {
      final config = CogLevel.forLevel(level);
      for (var damage = 1; damage <= 40; damage++) {
        final battle = CogBattle(config, [damage, 0]);
        final wave = battle.wave;
        if (wave.hitOf(damage) < wave.hp / wave.enemyCount) continue;
        var hits = 0;
        while (battle.waveHp > 0) {
          battle.waveHp -= battle.damageOf(damage, burst: false);
          hits++;
        }
        expect(hits, lessThanOrEqualTo(wave.enemyCount));
      }
    }
  });

  test('Cog Clash Zen: a broke player without power can buy again', () {
    final game = CogClashGame(zenSetup(1))..onGameResize(_phone);
    game.shop.coins = 0;
    for (var i = 0; i < 60 * 300 && game.battle.revives == 0; i++) {
      game.update(1 / 60);
    }
    expect(game.battle.revives, 1);
    final offers = List.generate(CogShop.offerCount, game.shop.canAfford);
    expect(offers, contains(true));
  });

  test('Ice Push: undo during the winning slide keeps the win', () {
    final game = IcePushGame(_setup(1))..onGameResize(_phone);
    for (final move in solveIcePush(game.board.puzzle)!) {
      while (game.animating != null) {
        game.update(1 / 60);
      }
      game.slide(move);
    }
    game.undo();
    expect(game.result.value?.won, isTrue);
    expect(game.board.won, isTrue);
  });

  test('Glyph Glow: a slip on the first cell ends the drag', () {
    final game = GlyphGlowGame(_setup(4))..onGameResize(_phone);
    final puzzle = game.puzzle;
    for (var row = 0; row < puzzle.rows; row++) {
      for (var col = 0; col < puzzle.cols; col++) {
        final lit = puzzle.solution[puzzle.index(row, col)] != glyphBlank;
        if (lit) continue;
        expect(game.beginStroke(game.cellRect(row, col).center), isFalse);
        expect(game.board.slips, 1);
        game.moveStroke(Offset(game.size.x / 2, game.size.y / 2));
        expect(game.board.slips, 1);
        return;
      }
    }
  });
}
