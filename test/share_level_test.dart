import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/arcade/share_code.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:lorem_arcade/ui/play_code_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/finders.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// Texts sent to the fake share sheet.
final List<String> _shared = [];

Future<void> _fakeShare(ShareParams params) async => _shared.add(params.text!);

Future<ArcadeLevelGame> _pump(
  WidgetTester tester,
  SharedPreferences prefs, {
  ArcadeGame game = ArcadeGame.beadBelt,
  bool endless = false,
  int? sharedLevel,
  int? runSeed,
  CodeSharer share = _fakeShare,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ArcadeLevelScreen(
        game: game,
        progress: Progress(prefs),
        settings: Settings(prefs),
        endless: endless,
        sharedLevel: sharedLevel,
        runSeed: runSeed,
        share: share,
      ),
    ),
  );
  await tester.pump();
  return _game(tester);
}

ArcadeLevelGame _game(WidgetTester tester) => tester
    .widget<GameWidget<ArcadeLevelGame>>(
      find.byType(GameWidget<ArcadeLevelGame>),
    )
    .game!;

Future<void> _end(WidgetTester tester, ArcadeResult result) async {
  _game(tester).result.value = result;
  await tester.pump();
  await tester.pump(ArcadeLevelScreen.lossTime);
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(_shared.clear);

  group('a shared level', () {
    testWidgets('is a one-off: no level progress, no picker, no next level', (
      tester,
    ) async {
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      final game = await _pump(tester, prefs, sharedLevel: 7);
      expect(game.setup.level, 7);
      expect(find.text('Shared level 7'), findsOneWidget);
      expect(find.byKey(const ValueKey('levelPicker')), findsNothing);

      await _end(tester, const ArcadeResult.won(2));
      final progress = Progress(prefs);
      expect(progress.gameLevel('beadBelt'), 1);
      // Level 7 is not reached yet, so its stars do not count.
      expect(progress.gameLevelStars('beadBelt', 7), 0);
      expect(find.textContaining('Stars count once you reach'), findsOneWidget);
      expect(find.text('Next level'), findsNothing);
      expect(find.text('Play again'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('counts its stars when the level was already reached', (
      tester,
    ) async {
      final prefs = await _prefs({
        'hint_seen_beadBelt': true,
        'level_beadBelt': 5,
      });
      await _pump(tester, prefs, sharedLevel: 3);
      await _end(tester, const ArcadeResult.won(3));
      final progress = Progress(prefs);
      expect(progress.gameLevelStars('beadBelt', 3), 3);
      expect(progress.gameLevel('beadBelt'), 5);
      expect(find.textContaining('Stars count once'), findsNothing);
    });

    testWidgets('offers no skip after many losses', (tester) async {
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      await _pump(tester, prefs, sharedLevel: 4);
      for (var i = 0; i < 5; i++) {
        await _end(tester, const ArcadeResult.lost('Belt full'));
        expect(find.text('Skip level'), findsNothing);
        await tester.tap(find.text('Retry'));
        await tester.pump();
      }
    });
  });

  group('share level', () {
    testWidgets('the win card shares the level code', (tester) async {
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      await _pump(tester, prefs);
      await _end(tester, const ArcadeResult.won(2));
      await tester.tap(find.text('Share level'));
      await tester.pump();
      expect(_shared, hasLength(1));
      expect(_shared.single, contains('level 1 of Bead Belt'));
      expect(_shared.single, contains('LA-BEAD-1-'));
    });

    testWidgets('the paused card shares the level code', (tester) async {
      final prefs = await _prefs({
        'hint_seen_beadBelt': true,
        'level_beadBelt': 4,
      });
      await _pump(tester, prefs);
      await tester.tap(byTooltip('Pause'));
      await tester.pump();
      await tester.tap(find.text('Share level'));
      await tester.pump();
      expect(_shared.single, contains('LA-BEAD-4-'));
    });

    testWidgets('copies the code when the share sheet fails', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final prefs = await _prefs({'hint_seen_beadBelt': true});
      await _pump(
        tester,
        prefs,
        share: (_) async => throw PlatformException(code: 'no sheet'),
      );
      await _end(tester, const ArcadeResult.won(1));
      await tester.tap(find.text('Share level'));
      await tester.pump();
      expect(copied.single, startsWith('LA-BEAD-1-'));
      expect(find.text('Could not share. The code is copied.'), findsOneWidget);
    });

    testWidgets('a shared run plays its seed and shares it again', (
      tester,
    ) async {
      final prefs = await _prefs();
      final game = await _pump(
        tester,
        prefs,
        game: ArcadeGame.gateDrop,
        endless: true,
        runSeed: 777,
      );
      expect(game.runSeed, 777);
      await _end(tester, const ArcadeResult.ended(12, 'The horde got in'));
      await tester.tap(find.text('Share run'));
      await tester.pump();
      expect(_shared.single, contains('LA-GATE-RUN-777-'));
      // Play again replays the same run.
      await tester.tap(find.text('Play again'));
      await tester.pump();
      expect(_game(tester).runSeed, 777);
    });

    testWidgets('a Cog Clash run can be shared', (tester) async {
      final prefs = await _prefs();
      await _pump(tester, prefs, game: ArcadeGame.cogClash, endless: true);
      await _end(tester, const ArcadeResult.ended(3, 'The wall fell'));
      expect(find.text('Share run'), findsOneWidget);
    });

    testWidgets('a run without a seed has no share', (tester) async {
      final prefs = await _prefs();
      await _pump(tester, prefs, game: ArcadeGame.mooMunch, endless: true);
      await _end(tester, const ArcadeResult.ended(3, 'Out of time'));
      expect(find.text('Share run'), findsNothing);
    });
  });

  group('play a code from the hub', () {
    Future<void> openDialog(
      WidgetTester tester,
      SharedPreferences prefs,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: HubScreen(progress: Progress(prefs), settings: Settings(prefs)),
        ),
      );
      await tester.tap(byTooltip('View and order'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Play a code'));
      await tester.pumpAndSettle();
      expect(find.byType(PlayCodeDialog), findsOneWidget);
    }

    Future<void> enter(WidgetTester tester, String code) async {
      Finder inDialog(Finder f) =>
          find.descendant(of: find.byType(PlayCodeDialog), matching: f);
      await tester.enterText(inDialog(find.byType(TextField)), code);
      await tester.tap(inDialog(find.text('Play')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('plays that level of a hidden game, as a one-off', (
      tester,
    ) async {
      final prefs = await _prefs({
        'hub_hidden': ['glyphGlow'],
      });
      await openDialog(tester, prefs);
      await enter(tester, 'la glyph 42 18');
      expect(find.byType(ArcadeLevelScreen), findsOneWidget);
      expect(_game(tester).setup.level, 42);
      expect(find.text('Shared level 42'), findsOneWidget);
    });

    testWidgets('a typo stays in the dialog with a message', (tester) async {
      final prefs = await _prefs();
      await openDialog(tester, prefs);
      await enter(tester, 'LA-GLYPH-42-19');
      expect(find.byType(ArcadeLevelScreen), findsNothing);
      expect(find.textContaining('typo'), findsOneWidget);
    });

    testWidgets('Moo Munch codes wait until it is found', (tester) async {
      final locked = await _prefs();
      await openDialog(tester, locked);
      await enter(
        tester,
        encodeShareCode(const ShareCode.level(ArcadeGame.mooMunch, 2)),
      );
      expect(find.byType(ArcadeLevelScreen), findsNothing);
      expect(find.textContaining('secret game'), findsOneWidget);
    });
  });
}
