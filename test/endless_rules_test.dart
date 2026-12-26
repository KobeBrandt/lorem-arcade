import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_hints.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/new_rule_banner.dart';
import 'package:lorem_arcade/games/cog_clash/cog_model.dart';
import 'package:lorem_arcade/games/gate_drop/gate_drop_game.dart';
import 'package:lorem_arcade/games/kings/kings_generator.dart';
import 'package:lorem_arcade/games/spoke_spin/spoke_levels.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/finders.dart';

Future<Progress> _progress([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  return Progress(await SharedPreferences.getInstance());
}

Future<void> _pump(
  WidgetTester tester,
  Progress progress,
  ArcadeGame game, {
  bool endless = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ArcadeLevelScreen(
        game: game,
        progress: progress,
        settings: Settings(progress.prefs),
        endless: endless,
      ),
    ),
  );
  await tester.pump();
}

ArcadeLevelGame _game(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

void main() {
  RuleHint rule(ArcadeGame game, String id) =>
      game.hint.rules.firstWhere((r) => r.id == id);

  test('endless lists no boss, bonus or remix rule', () {
    for (final game in ArcadeGame.values.where((g) => g.hasEndless)) {
      final ids = game.hint.endlessRules.map((r) => r.id);
      expect(ids, isNot(contains('boss')));
      expect(ids, isNot(contains('bonus')));
      expect(game.hint.endlessRules.any((r) => r.remix), isFalse);
    }
    expect(ArcadeGame.gateDrop.hint.endlessRules, hasLength(5));
  });

  test('Cog Clash explains a trait in the wave that brings it', () {
    final config = CogLevel.endless();
    for (final (id, trait) in [
      ('swarm', CogTrait.swarm),
      ('runners', CogTrait.runners),
      ('armored', CogTrait.armored),
    ]) {
      var wave = 1;
      while (config.traitOf(wave - 1) != trait) {
        wave++;
      }
      final from = rule(ArcadeGame.cogClash, id).fromLevel;
      expect(ArcadeGame.cogClash.endlessLevel(wave), from);
    }
  });

  test('Spoke Spin explains armor in the core that brings it', () {
    var core = 1;
    while (buildSpokeRound(core, 5).armor.isEmpty) {
      core++;
    }
    final from = rule(ArcadeGame.spokeSpin, 'armor').fromLevel;
    expect(ArcadeGame.spokeSpin.endlessLevel(core), greaterThanOrEqualTo(from));
    expect(ArcadeGame.spokeSpin.endlessLevel(core - 1), lessThan(from));
  });

  test('a rule is new once, and levels still explain it', () async {
    final progress = await _progress({'hint_seen_gateDrop': true});
    final book = ArcadeHintBook(progress, ArcadeGame.gateDrop);
    expect(book.newInWave(2), isNull);
    expect(book.newInWave(3)?.id, 'lock');
    await book.markWaveSeen(3);
    expect(book.newInWave(3), isNull);
    expect(book.newInWave(4)?.id, 'trap');
    expect(book.due(3)?.rule?.id, 'lock');
  });

  testWidgets('a new rule shows for a moment while the run goes on', (
    tester,
  ) async {
    final progress = await _progress({'hint_seen_gateDrop': true});
    await _pump(tester, progress, ArcadeGame.gateDrop, endless: true);
    final game = _game(tester) as GateDropGame;
    game.wavesCleared = 2;
    game.status.value = 'Wave 3';
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Locks: '), findsOneWidget);
    expect(game.paused, isFalse);
    await tester.pump(NewRuleBanner.showTime);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Locks: '), findsNothing);
  });

  group('start levels', () {
    test('are where the board grows', () {
      for (final level in ArcadeGame.kings.startLevels) {
        expect(
          kingsSizeForLevel(level),
          greaterThan(kingsSizeForLevel(level - 1)),
        );
      }
    });

    testWidgets('a jump gives no stars and keeps the levels before it', (
      tester,
    ) async {
      final progress = await _progress({'hint_seen_kings': true});
      await _pump(tester, progress, ArcadeGame.kings);
      await tester.tap(find.byKey(const ValueKey('levelPicker')));
      await tester.pumpAndSettle();
      expect(find.text('Too easy? Start at level'), findsOneWidget);
      await tester.tap(find.text('16'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start at level 16').last);
      await tester.pumpAndSettle();
      expect(progress.gameLevel('kings'), 16);
      expect(progress.gameStars('kings'), 0);
      expect(_game(tester).setup.level, 16);
      expect(byTooltip('Home'), findsOneWidget);
    }, semanticsEnabled: false);

    testWidgets('a game that can be lost offers none', (tester) async {
      final progress = await _progress({'hint_seen_arrowOut': true});
      await _pump(tester, progress, ArcadeGame.arrowOut);
      await tester.tap(find.byKey(const ValueKey('levelPicker')));
      await tester.pumpAndSettle();
      expect(find.text('Too easy? Start at level'), findsNothing);
    }, semanticsEnabled: false);
  });
}
