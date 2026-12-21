import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/games/dice_forge/forge_levels.dart';
import 'package:lorem_arcade/games/dice_forge/forge_model.dart';
import 'package:lorem_arcade/games/glow_town/town_levels.dart';
import 'package:lorem_arcade/games/grid_guard/grid_guard_levels.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

/// Level numbers have no end, and a share code opens any of them.
const _highLevels = [60, 120, 160, 400, 9999];

void main() {
  for (final game in ArcadeGame.values) {
    test('${game.title} builds very high levels', () {
      for (final level in _highLevels) {
        final built = game.create(
          ArcadeSetup(
            level: level,
            style: const BlockStyle(palette: AppColors.blocks),
            haptics: false,
          ),
        );
        expect(built.result.value, isNull, reason: 'level $level');
      }
    });
  }

  test('Glow Town keeps a real tray and reachable goals', () {
    for (final level in _highLevels) {
      final town = generateTownLevel(level);
      expect(town.tray.every((count) => count >= 0), isTrue);
      final state = town.start();
      for (final move in town.best) {
        state.place(move.piece, move.cell);
      }
      expect(state.done, isTrue, reason: 'level $level');
      expect(state.score, town.goals.last, reason: 'level $level');
    }
  });

  test('Grid Guard still finds real rooms', () {
    for (final level in _highLevels) {
      expect(generateGuardLevel(level).heroes, hasLength(3));
    }
  });

  test('Dice Forge foes stop growing with your health', () {
    int toughest(int level) =>
        buildForgeLevel(level).foes
            .map((ForgeFoe foe) => foe.hp)
            .reduce((a, b) => a > b ? a : b);
    // Foe health has a random part of at most 5.
    expect(toughest(9999), closeTo(toughest(toughestFoeLevel), 5));
  });
}
