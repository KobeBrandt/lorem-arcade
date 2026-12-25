import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_hints.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/games/dice_forge/dice_forge_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _level = 30;

/// Small phones with system bars, a split screen and a phone on its side.
const _windows = [
  (size: Size(320, 568), bars: 24.0, text: 1.0),
  (size: Size(320, 568), bars: 24.0, text: 2.0),
  (size: Size(412, 420), bars: 0.0, text: 1.0),
  (size: Size(844, 390), bars: 0.0, text: 1.0),
];

Future<ArcadeLevelGame> _open(
  WidgetTester tester,
  ArcadeGame game,
  ({Size size, double bars, double text}) window,
) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = window.size
    ..padding = FakeViewPadding(top: window.bars, bottom: window.bars);
  tester.platformDispatcher.textScaleFactorTestValue = window.text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({
    'level_${game.id}': _level,
    'hint_seen_${game.id}': true,
    for (final rule in game.hint.rulesUpTo(_level))
      'hint_seen_${game.id}_${rule.id}': true,
  });
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    MaterialApp(
      home: ArcadeLevelScreen(
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return tester
      .widget<GameWidget<ArcadeLevelGame>>(
        find.byType(GameWidget<ArcadeLevelGame>),
      )
      .game!;
}

void main() {
  for (final window in _windows) {
    final name =
        '${window.size.width.round()}x${window.size.height.round()} '
        'at text ${window.text}';
    for (final kind in [ArcadeGame.mergeMuster, ArcadeGame.diceForge]) {
      testWidgets('${kind.title} keeps its buttons on screen, $name', (
        tester,
      ) async {
        final game = await _open(tester, kind, window);
        final area = (Offset.zero & Size(game.size.x, game.size.y)).inflate(1);
        for (final node in game.semanticsNodes) {
          if (node.onTap == null) continue;
          expect(
            area.contains(node.rect.topLeft) &&
                area.contains(node.rect.bottomRight),
            isTrue,
            reason: '${node.label} at ${node.rect} in $area',
          );
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('Dice Forge keeps the die slots under the rule', (tester) async {
    const ruleBottom = 45.0;
    for (final size in const [Size(360, 640), Size(320, 568)]) {
      final game = await _open(tester, ArcadeGame.diceForge, (
        size: size,
        bars: 24,
        text: 1,
      )) as DiceForgeGame;
      for (var slot = 0; slot < game.battle.machine.length; slot++) {
        final top = game.wellRect(slot, 0).top - game.slotRect(slot).top;
        expect(top, greaterThanOrEqualTo(ruleBottom));
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}
