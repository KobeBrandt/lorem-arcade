// Draws README screenshots of the hub and its games into docs/screenshots/, at
// 1080 x 2400 like a phone, headless with no emulator.
//
// Run:
//   flutter run -d flutter-tester --show-test-device \
//     -t tool/make_screenshots_test.dart
//
// Not `flutter test`: it forces a box font on text drawn on the game
// canvas. The flutter-tester device draws that text with a system font;
// widget text gets the real Roboto and Material Icons from the Flutter SDK.
// Files that exist are kept; delete one to draw it again.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_hints.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:lorem_arcade/ui/backgrounds.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:lorem_arcade/ui/hub_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _outDir = 'docs/screenshots';
const _size = Size(1080, 2400);
const _pixelRatio = 2.625;

/// Level shown per game: a little way in, so the board has some variety.
const _level = 4;

/// Time the game runs before the picture, so things settle and move.
const _warmUp = Duration(milliseconds: 1500);

void main() {
  setUpAll(() async {
    await _loadFonts();
    if (_canvasTextIsBoxes()) {
      fail(
        'Canvas text would be boxes. Run with '
        '`flutter run -d flutter-tester --show-test-device '
        '-t tool/make_screenshots_test.dart`.',
      );
    }
  });
  // Under `flutter run` the app keeps running; end it when done.
  tearDownAll(() => exit(0));

  for (final game in ArcadeGame.values) {
    if (game == ArcadeGame.mooMunch || game == ArcadeGame.starStitch) {
      continue;
    }
    testWidgets(game.title, (tester) async {
      // Every "How to play" card counts as seen, so it does not cover
      // the board.
      final prefs = await _prefs({
        'level_${game.id}': _level,
        'hint_seen_${game.id}': true,
        for (final rule in game.hint.rulesUpTo(_level))
          'hint_seen_${game.id}_${rule.id}': true,
      });
      await _shoot(
        tester,
        _fileName(game.id),
        ArcadeLevelScreen(
          game: game,
          progress: Progress(prefs),
          settings: Settings(prefs),
        ),
        prefs,
      );
    });
  }

  testWidgets('Game hub', (tester) async {
    final prefs = await _prefs({
      'level_${ArcadeGame.beadBelt.id}': _level,
      for (var level = 1; level < _level; level++)
        'stars_${ArcadeGame.beadBelt.id}_$level': 3,
    });
    await _shoot(
      tester,
      'hub.png',
      HubScreen(progress: Progress(prefs), settings: Settings(prefs)),
      prefs,
    );
  });

  testWidgets('Color Flow', (tester) async {
    final prefs = await _prefs({'tutorial_seen_${GameMode.levels.name}': true});
    await _shoot(
      tester,
      'color_flow.png',
      GameScreen(
        mode: GameMode.levels,
        progress: Progress(prefs),
        settings: Settings(prefs),
        sounds: const SilentSounds(),
      ),
      prefs,
    );
  });
}

/// `beadBelt` -> `bead_belt.png`.
String _fileName(String id) =>
    '${id.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}')}.png';

Future<SharedPreferences> _prefs(Map<String, Object> values) {
  // A test, only outside test/.
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

Future<void> _shoot(
  WidgetTester tester,
  String name,
  Widget screen,
  SharedPreferences prefs,
) async {
  final file = File('$_outDir/$name');
  if (file.existsSync()) return;
  tester.view.physicalSize = _size;
  tester.view.devicePixelRatio = _pixelRatio;
  addTearDown(tester.view.reset);

  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true)
            .copyWith(scaffoldBackgroundColor: AppColors.bgDeep),
        builder: (context, child) => BackgroundScope(
          settings: Settings(prefs),
          stars: () => 0,
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  for (
    var t = Duration.zero;
    t < _warmUp;
    t += const Duration(milliseconds: 50)
  ) {
    await tester.pump(const Duration(milliseconds: 50));
  }

  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_outDir).createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  // Close the screen so its game stops before the next test.
  await tester.pumpWidget(const SizedBox());
}

/// True when text without a font family uses the square test font, as
/// under `flutter test`: there every glyph is exactly one em wide.
bool _canvasTextIsBoxes() {
  final painter = TextPainter(
    text: const TextSpan(text: 'Skip', style: TextStyle(fontSize: 10)),
    textDirection: TextDirection.ltr,
  )..layout();
  final boxes = painter.width == 40;
  painter.dispose();
  return boxes;
}

/// Loads Roboto and Material Icons from the Flutter SDK for widget text.
Future<void> _loadFonts() async {
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  final fonts = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String file) async =>
      ByteData.sublistView(await File('$fonts/$file').readAsBytes());

  const roboto = [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Black.ttf',
    'Roboto-Light.ttf',
  ];
  final loader = FontLoader('Roboto');
  for (final file in roboto) {
    loader.addFont(read(file));
  }
  await loader.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(read('MaterialIcons-Regular.otf'))).load();
}
