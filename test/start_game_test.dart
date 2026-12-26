import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/hub/hub_game.dart';
import 'package:lorem_arcade/hub/start_game.dart';
import 'package:lorem_arcade/main.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Uri _uri(String query) => Uri.parse('https://example.com/app/$query');

void main() {
  group('startGameFrom', () {
    test('reads every visible game by its id', () async {
      final progress = Progress(await _prefs());
      for (final game in HubGame.values.where((g) => !g.isSecret)) {
        expect(startGameFrom(_uri('?game=${game.id}'), progress), game);
      }
    });

    test('ignores a missing, empty or unknown game', () async {
      final progress = Progress(await _prefs());
      for (final query in ['', '?game=', '?game=nope', '?other=kings']) {
        expect(startGameFrom(_uri(query), progress), isNull, reason: query);
      }
    });

    test('keeps a secret game closed until it is found', () async {
      final uri = _uri('?game=${HubGame.starStitch.id}');
      expect(startGameFrom(uri, Progress(await _prefs())), isNull);
      final found = Progress(await _prefs({'star_stitch_unlocked': true}));
      expect(startGameFrom(uri, found), HubGame.starStitch);
    });
  });

  testWidgets('the app opens the start game on top of the hub', (tester) async {
    final prefs = await _prefs();
    await tester.pumpWidget(
      ColorFlowApp(
        progress: Progress(prefs),
        settings: Settings(prefs),
        sounds: const SilentSounds(),
        startGame: HubGame.beamBend,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final screen = tester.widget<ArcadeLevelScreen>(
      find.byType(ArcadeLevelScreen),
    );
    expect(screen.game, HubGame.beamBend.arcade);
  });
}
