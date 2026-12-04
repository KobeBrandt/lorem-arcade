import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

/// Games whose board a screen reader can explore and play node by node.
const Set<ArcadeGame> _withNodes = {
  ArcadeGame.beadBelt,
  ArcadeGame.shikaku,
  ArcadeGame.kings,
  ArcadeGame.loopTurn,
  ArcadeGame.icePush,
  ArcadeGame.railLay,
  ArcadeGame.isleLink,
  ArcadeGame.arrowOut,
  ArcadeGame.diceForge,
  ArcadeGame.gridGuard,
  ArcadeGame.powerClimb,
  ArcadeGame.pinDrop,
  ArcadeGame.beamBend,
  ArcadeGame.tileTray,
  ArcadeGame.boltOut,
};

void main() {
  test('spokenStatus turns a status line into words', () {
    expect(
      spokenStatus('Belt 12/40 · Buckets 2/5'),
      'Belt 12 of 40, Buckets 2 of 5',
    );
    expect(plural(1, 'bridge'), '1 bridge');
    expect(plural(2, 'bridge'), '2 bridges');
    expect(cellName(0, 2), 'Row 1, column 3');
  });

  for (final game in ArcadeGame.values) {
    for (final level in [1, 12]) {
      testWithGame<ArcadeLevelGame>(
        '${game.title} level $level describes itself',
        () => game.create(_setup(level)),
        (g) async {
          final size = Vector2(411, 700);
          g.onGameResize(size);
          expect(g.semanticsSummary, isNotEmpty);
          final nodes = g.semanticsNodes;
          if (!_withNodes.contains(game)) {
            expect(nodes, isEmpty);
            return;
          }
          expect(nodes, isNotEmpty);
          for (final node in nodes) {
            expect(node.label, isNotEmpty);
            expect(node.rect.width, greaterThan(0));
            expect(node.rect.left, greaterThanOrEqualTo(-1));
            expect(node.rect.right, lessThanOrEqualTo(size.x + 1));
          }
          // A screen reader tap acts like a finger tap and never throws.
          // Ice Push nodes are read only: its arrow buttons move.
          for (final node in nodes.where((n) => n.onTap != null).take(1)) {
            node.onTap!();
          }
          expect(g.semanticsSummary, isNotEmpty);
        },
      );
    }
  }
}
