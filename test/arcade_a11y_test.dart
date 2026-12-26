import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_hints.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/games/bead_belt/bead_belt_game.dart';
import 'package:lorem_arcade/games/kings/kings_game.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/english.dart';
import 'support/finders.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Future<ArcadeLevelGame> _pump(
  WidgetTester tester,
  SharedPreferences prefs, {
  ArcadeGame game = ArcadeGame.beadBelt,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    WidgetsApp(
      color: const Color(0xFF000000),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: ArcadeLevelScreen(
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
      ),
    ),
  );
  await tester.pump();
  return tester
      .widget<GameWidget<ArcadeLevelGame>>(
        find.byType(GameWidget<ArcadeLevelGame>),
      )
      .game!;
}

void main() {
  group('level screen semantics', () {
    testWidgets('buttons, title and status have labels', (tester) async {
      final handle = tester.ensureSemantics();
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      await _pump(tester, prefs);
      expect(find.bySemanticsLabel('Home'), findsOneWidget);
      expect(find.bySemanticsLabel('Pause'), findsOneWidget);
      expect(find.bySemanticsLabel('Restart level'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Bead Belt, level 1')),
        isSemantics(
          isHeader: true,
          isButton: true,
          hasTapAction: true,
          hint: 'Choose a level',
        ),
      );
      expect(
        tester.getSemantics(
          find.bySemanticsLabel(RegExp(r'^\d+ of \d+ beads on the belt')),
        ),
        isSemantics(isLiveRegion: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Home')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      // Touch targets stay at least 48 by 48.
      for (final label in [
        'Home',
        'Pause',
        'Restart level',
        'Bead Belt, level 1',
      ]) {
        final size = tester.getSize(find.bySemanticsLabel(label));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      handle.dispose();
    });

    testWidgets('the result card says the stars', (tester) async {
      final handle = tester.ensureSemantics();
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      final game = await _pump(tester, prefs);
      game.result.value = const ArcadeResult.won(2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.bySemanticsLabel('Level 1 complete. 2 stars of 3.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('2 of 3 stars'), findsOneWidget);
      expect(find.bySemanticsLabel('Next level'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a lost level says why', (tester) async {
      final handle = tester.ensureSemantics();
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      final game = await _pump(tester, prefs);
      game.result.value = const ArcadeResult.lost('The belt jammed');
      await tester.pump();
      await tester.pump(ArcadeLevelScreen.lossTime);
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.bySemanticsLabel('Level 1 failed. The belt jammed.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Retry'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Kings cells are labeled and tappable', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();
      final prefs = await _prefs({'hint_seen_kings': true});
      final game =
          await _pump(tester, prefs, game: ArcadeGame.kings) as KingsGame;
      await tester.pump(ArcadeLevelScreen.semanticsInterval);
      final first = find.bySemanticsLabel(RegExp(r'^Row 1, column 1, region'));
      expect(first, findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^0 of \d kings, 0 mistakes$')),
        findsWidgets,
      );
      tester.semantics.tap(
        find.semantics.byLabel(RegExp(r"^Row 1, column 1, region")),
      );
      await tester.pump();
      expect(game.board.kingCount, 1);
      expect(
        find.bySemanticsLabel(RegExp(r'^Row 1, column 1, region \d+, king$')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('how to play', () {
    testWidgets('shows on the first open only and pauses the game', (
      tester,
    ) async {
      final prefs = await _prefs();
      final game = await _pump(tester, prefs);
      expect(find.text('How to play'), findsOneWidget);
      expect(
        find.text(ArcadeGame.beadBelt.hint.text(englishTexts)),
        findsOneWidget,
      );
      expect(game.paused, isTrue);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      expect(find.text('Got it'), findsNothing);
      expect(game.paused, isFalse);
      expect(Progress(prefs).hintSeen('beadBelt'), isTrue);

      await tester.pumpWidget(const SizedBox());
      await _pump(tester, prefs);
      expect(find.text('Got it'), findsNothing);
    });

    testWidgets('the ? button opens it again', (tester) async {
      final prefs = await _prefs({'hint_seen_kings': true});
      final game = await _pump(tester, prefs, game: ArcadeGame.kings);
      expect(find.text('Got it'), findsNothing);
      await tester.tap(byTooltip('How to play'));
      await tester.pump();
      expect(find.text('Got it'), findsOneWidget);
      expect(game.paused, isTrue);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      expect(find.text('Got it'), findsNothing);
      expect(game.paused, isFalse);
    });

    testWidgets('a level with a new rule shows that rule once', (tester) async {
      final prefs = await _prefs({
        'hint_seen_loopTurn': true,
        'level_loopTurn': 6,
      });
      await _pump(tester, prefs, game: ArcadeGame.loopTurn);
      expect(find.text('Locked tiles'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      expect(Progress(prefs).hintSeen('loopTurn_locked'), isTrue);

      await tester.pumpWidget(const SizedBox());
      await _pump(tester, prefs, game: ArcadeGame.loopTurn);
      expect(find.text('Got it'), findsNothing);
    });

    testWidgets('large text fits the top bar and the card', (tester) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final prefs = await _prefs();
      await _pump(tester, prefs, game: ArcadeGame.isleLink, textScale: 2);
      expect(find.text('Got it'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final size = tester.getSize(byTooltip('How to play'));
      expect(size.width, greaterThanOrEqualTo(48));
    });

    test('a player far into a game gets one card, not every rule', () async {
      final progress = Progress(await _prefs());
      const book = ArcadeHintBook.new;
      final hints = book(progress, ArcadeGame.loopTurn);
      expect(hints.due(20)!.rule, isNull);
      await hints.markSeen(20);
      expect(hints.due(20), isNull);
      expect(progress.hintSeen('loopTurn_pairs'), isTrue);
    });

    test('every hub game has 1 to 4 short sentences', () {
      for (final game in ArcadeGame.values) {
        final sentences = '.'.allMatches(game.hint.text(englishTexts)).length;
        expect(sentences, inInclusiveRange(1, 4), reason: game.title);
        for (final rule in game.hint.rules) {
          expect(rule.fromLevel, greaterThan(1), reason: rule.id);
        }
      }
      expect(
        '.'.allMatches(ArcadeGame.mooMunch.hint.text(englishTexts)).length,
        1,
      );
    });
  });

  group('pause button', () {
    testWidgets('real-time games get it, turn-based puzzles do not', (
      tester,
    ) async {
      final prefs = await _prefs({
        'hint_seen_beadBelt': true,
        'hint_seen_kings': true,
      });
      final belt = await _pump(tester, prefs);
      expect(belt.isRealTime, isTrue);
      expect(byTooltip('Pause'), findsOneWidget);
      expect(byTooltip('How to play'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      final kings = await _pump(tester, prefs, game: ArcadeGame.kings);
      expect(kings.isRealTime, isFalse);
      expect(byTooltip('Pause'), findsNothing);
      expect(byTooltip('How to play'), findsOneWidget);
    });

    testWidgets('pausing stops the belt and resume runs it again', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      final game = await _pump(tester, prefs) as BeadBeltGame;
      await tester.pump(const Duration(milliseconds: 300));
      final running = game.model.phase;
      await tester.pump(const Duration(milliseconds: 300));
      expect(game.model.phase, isNot(running));

      await tester.tap(byTooltip('Pause'));
      await tester.pump();
      expect(game.paused, isTrue);
      expect(find.text('Paused'), findsOneWidget);
      expect(find.bySemanticsLabel('Paused'), findsWidgets);
      final stopped = game.model.phase;
      await tester.pump(const Duration(seconds: 1));
      expect(game.model.phase, stopped);

      await tester.tap(find.text('Resume'));
      await tester.pump();
      expect(game.paused, isFalse);
      expect(find.text('Paused'), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      expect(game.model.phase, isNot(stopped));
      handle.dispose();
    });

    testWidgets('how to play from the paused card keeps it paused', (
      tester,
    ) async {
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      final game = await _pump(tester, prefs);
      await tester.tap(byTooltip('Pause'));
      await tester.pump();
      await tester.tap(find.text('How to play'));
      await tester.pump();
      expect(find.text('Got it'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      // Closing the hint does not resume behind the Paused card.
      expect(find.text('Paused'), findsOneWidget);
      expect(game.paused, isTrue);
      await tester.tap(find.text('Resume'));
      await tester.pump();
      expect(game.paused, isFalse);
    });

    testWidgets('the paused card blocks taps on the game and top bar', (
      tester,
    ) async {
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      final game = await _pump(tester, prefs);
      await tester.tap(byTooltip('Pause'));
      await tester.pump();
      await tester.tap(byTooltip('Pause'), warnIfMissed: false);
      await tester.pump();
      expect(game.paused, isTrue);
      expect(find.text('Paused'), findsOneWidget);
    });

    testWidgets('a pause while a confirm is open is not undone by Stay', (
      tester,
    ) async {
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      // The confirm dialog needs Material localizations.
      await tester.pumpWidget(
        MaterialApp(
          home: ArcadeLevelScreen(
            game: ArcadeGame.beadBelt,
            progress: Progress(prefs),
            settings: Settings(prefs),
          ),
        ),
      );
      await tester.pump();
      final game =
          tester
                  .widget<GameWidget<ArcadeLevelGame>>(
                    find.byType(GameWidget<ArcadeLevelGame>),
                  )
                  .game!
              as BeadBeltGame;
      expect(game.tapLane(0), isTrue);
      expect(game.hasProgress, isTrue);
      await tester.tap(byTooltip('Restart level'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.tap(find.text('Stay'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Paused'), findsOneWidget);
      expect(game.paused, isTrue);
    });

    testWidgets('360 dp wide at 2x text: no overflow, 48 dp buttons', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final prefs = await _prefs({
        'hint_seen_mergeMuster': true,
        'level_mergeMuster': 12,
      });
      await _pump(tester, prefs, game: ArcadeGame.mergeMuster, textScale: 2);
      expect(tester.takeException(), isNull);
      for (final tip in ['Home', 'Pause', 'Restart level']) {
        final size = tester.getSize(byTooltip(tip));
        expect(size.width, greaterThanOrEqualTo(48), reason: tip);
        expect(size.height, greaterThanOrEqualTo(48), reason: tip);
      }
      await tester.tap(byTooltip('Pause'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Resume'), findsOneWidget);
    });
  });

  group('remix levels', () {
    test('the remix twist is in play only on remix levels', () {
      final kings = ArcadeGame.kings.hint;
      expect(kings.remixOn(9), isNull);
      expect(kings.remixOn(10)?.title(englishTexts), 'Checked kings');
      expect(kings.remixOn(11), isNull);
      expect(kings.remixOn(40), isNotNull);
      expect(kings.rulesUpTo(11), isEmpty);
      expect(ArcadeGame.icePush.hint.remixOn(10), isNull);
      expect(
        ArcadeGame.icePush.hint.remixOn(20)?.title(englishTexts),
        'Key ring',
      );
      expect(ArcadeGame.icePush.hint.rulesUpTo(21).any((r) => r.remix), false);
      for (final game in [ArcadeGame.kings, ArcadeGame.icePush]) {
        expect(
          game.hint.remixOn(100)!.text(englishTexts),
          startsWith('Borrowed from '),
        );
      }
    });

    test('the remix card shows on the first remix level played', () async {
      final progress = Progress(await _prefs({'hint_seen_kings': true}));
      final hints = ArcadeHintBook(progress, ArcadeGame.kings);
      expect(hints.due(15), isNull);
      await hints.markSeen(15);
      expect(hints.due(20)!.rule!.id, 'remix');
      await hints.markSeen(20);
      expect(hints.due(30), isNull);
    });

    testWidgets('a remix level shows a Remix pill and its card', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final prefs = await _prefs({'hint_seen_kings': true, 'level_kings': 10});
      final game = await _pump(tester, prefs, game: ArcadeGame.kings);
      expect((game as KingsGame).board.checked, isTrue);
      expect(find.text('Checked kings'), findsOneWidget);
      expect(find.text('Remix'), findsNWidgets(2)); // card and top bar
      expect(find.bySemanticsLabel('Remix level'), findsWidgets);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      expect(find.text('Remix'), findsOneWidget);
      expect(find.textContaining('Slips 0'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      final plain = await _prefs({'hint_seen_kings': true, 'level_kings': 11});
      await _pump(tester, plain, game: ArcadeGame.kings);
      expect(find.text('Remix'), findsNothing);
      handle.dispose();
    });
  });
}
