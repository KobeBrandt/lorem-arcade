import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/games/bank_shot/bank_shot_game.dart';
import 'package:lorem_arcade/games/cog_clash/cog_clash_game.dart';
import 'package:lorem_arcade/games/dig_flow/dig_flow_game.dart';
import 'package:lorem_arcade/games/douse/douse_game.dart';
import 'package:lorem_arcade/games/gate_drop/gate_drop_game.dart';
import 'package:lorem_arcade/games/merge_muster/merge_muster_game.dart';
import 'package:lorem_arcade/games/totter_tower/totter_tower_game.dart';
import 'package:lorem_arcade/ui/app_theme.dart';

ArcadeSetup _setup(int level) => ArcadeSetup(
  level: level,
  style: const BlockStyle(palette: AppColors.blocks),
  haptics: false,
);

final Vector2 _size = Vector2(411, 700);

/// The game of [game] at [level], laid out on a phone sized canvas.
T _game<T extends ArcadeLevelGame>(ArcadeGame game, int level) {
  final g = game.create(_setup(level)) as T;
  g.onGameResize(_size);
  return g;
}

/// The node whose label contains every part of [parts].
ArcadeSemanticsNode _node(ArcadeLevelGame g, List<String> parts) =>
    g.semanticsNodes.firstWhere((n) => parts.every(n.label.contains));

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

  // Every game gives a screen reader something to find on the canvas.
  for (final game in ArcadeGame.values) {
    for (final level in [1, 12]) {
      testWithGame<ArcadeLevelGame>(
        '${game.title} level $level describes itself',
        () => game.create(_setup(level)),
        (g) async {
          g.onGameResize(_size);
          expect(g.semanticsSummary, isNotEmpty);
          final nodes = g.semanticsNodes;
          expect(nodes, isNotEmpty);
          for (final node in nodes) {
            expect(node.label, isNotEmpty);
            expect(node.rect.width, greaterThan(0));
            expect(node.rect.left, greaterThanOrEqualTo(-1));
            expect(node.rect.right, lessThanOrEqualTo(_size.x + 1));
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

  group('screen reader play', () {
    test('Cog Clash: pick an offer, then place it in a socket', () {
      final g = _game<CogClashGame>(ArcadeGame.cogClash, 1);
      expect(g.board.hasGears, isFalse);
      expect(_node(g, ['Row 2, column 1', 'weapon']).onTap, isNull);
      _node(g, ['Offer', 'tap to pick']).onTap!();
      expect(g.selectedOffer, isNotNull);
      expect(g.semanticsSummary, contains('picked'));
      _node(g, ['empty', 'links to power', 'tap to place']).onTap!();
      expect(g.board.hasGears, isTrue);
      expect(g.selectedOffer, isNull);
      // The placed gear now sells on a tap.
      expect(
        g.semanticsNodes.where((n) => n.label.contains('tap to sell')),
        hasLength(1),
      );
      expect(g.semanticsSummary, contains('fighter HP'));
      expect(_node(g, ['Reroll']).onTap, isNotNull);
      expect(_node(g, ['Lock offer 1']).onTap, isNotNull);
    });

    test('Merge Muster: buy two units, then merge them by taps', () {
      final g = _game<MergeMusterGame>(ArcadeGame.mergeMuster, 12);
      final buy = _node(g, ['Buy brawler']);
      buy.onTap!();
      _node(g, ['Buy brawler']).onTap!();
      expect(g.run.grid.unitCount, 2);
      expect(g.semanticsSummary, contains('brawler tier 1 times 2'));
      expect(g.semanticsSummary, contains('Enemy army'));
      _node(g, ['Your', 'brawler tier 1']).onTap!();
      expect(g.pickedCell, isNotNull);
      _node(g, ['Your', 'brawler tier 1', 'tap to merge']).onTap!();
      expect(g.run.grid.unitCount, 1);
      expect(_node(g, ['Your', 'brawler tier 2']), isNotNull);
      expect(_node(g, ['Fight with 1 unit']).onTap, isNotNull);
    });

    test('Gate Drop: a lane tap pours, a second tap stops', () {
      final g = _game<GateDropGame>(ArcadeGame.gateDrop, 3);
      final lane = _node(g, ['Lane 1', 'tap to pour here']);
      expect(lane.label, contains('gates'));
      lane.onTap!();
      expect(g.pouring, isTrue);
      _node(g, ['Lane 1', 'pouring']).onTap!();
      expect(g.pouring, isFalse);
    });

    test('Douse: a lane tap starts the run and steers', () {
      final g = _game<DouseGame>(ArcadeGame.douse, 2);
      expect(g.started, isFalse);
      g.semanticsNodes.firstWhere((n) => n.onTap != null).onTap!();
      expect(g.started, isTrue);
      expect(g.semanticsSummary, contains('water'));
    });

    test('Totter Tower: move and turn the hanging block', () {
      final g = _game<TotterTowerGame>(ArcadeGame.totterTower, 2);
      final x = g.play.hangX;
      _node(g, ['Move block right']).onTap!();
      expect(g.play.hangX, greaterThan(x));
      final turns = g.play.turns;
      _node(g, ['Hanging', 'tap to turn']).onTap!();
      expect(g.play.turns, isNot(turns));
      expect(g.semanticsSummary, contains('next plank'));
    });

    test('Dig Flow: the tank node opens the valve', () {
      final g = _game<DigFlowGame>(ArcadeGame.digFlow, 1);
      expect(_node(g, ['Cup']).label, contains('water 0 of'));
      _node(g, ['Tank', 'tap to open']).onTap!();
      expect(g.opened, isTrue);
    });

    test('Bank Shot: aim at an orb and shoot', () {
      final g = _game<BankShotGame>(ArcadeGame.bankShot, 1);
      _node(g, ['Orb', 'tap to aim']).onTap!();
      expect(g.semanticsSummary, contains('degrees from up'));
      _node(g, ['Shoot']).onTap!();
      expect(g.shotsUsed, 1);
    });

    test('Ink Ramp and Moo Munch name their parts', () {
      final ink = _game(ArcadeGame.inkRamp, 1);
      expect(_node(ink, ['Spout']).label, contains('ball'));
      expect(_node(ink, ['Cup']).label, contains('of'));
      final moo = _game(ArcadeGame.mooMunch, 1);
      expect(_node(moo, ['Cow']).label, contains('free ahead'));
      expect(moo.semanticsSummary, contains('carrot'));
    });
  });
}
