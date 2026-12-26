import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/arcade/arcade_catalog.dart';
import 'package:lorem_arcade/arcade/arcade_level_game.dart';
import 'package:lorem_arcade/arcade/arcade_level_screen.dart';
import 'package:lorem_arcade/celebration.dart';
import 'package:lorem_arcade/game/color_flow_game.dart';
import 'package:lorem_arcade/game/game_feedback.dart';
import 'package:lorem_arcade/game/game_mode.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_game.dart';
import 'package:lorem_arcade/ui/app_theme.dart';
import 'package:lorem_arcade/games/ice_push/ice_push_controls.dart';
import 'package:lorem_arcade/games/totter_tower/totter_controls.dart';
import 'package:lorem_arcade/progress.dart';
import 'package:lorem_arcade/settings.dart';
import 'package:lorem_arcade/ui/celebration_overlay.dart';
import 'package:lorem_arcade/ui/game_screen.dart';
import 'package:lorem_arcade/ui/motion_scope.dart';
import 'package:lorem_arcade/ui/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// [child] under a phone that asks for reduced motion when [system].
Widget _phone(Settings settings, Widget child, {bool system = false}) =>
    MediaQuery(
      data: MediaQueryData(disableAnimations: system),
      child: MotionScope(
        settings: settings,
        child: MaterialApp(home: child),
      ),
    );

/// Left edge of the button labelled [label].
double _leftOf(WidgetTester tester, String label) => tester
    .getTopLeft(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == label,
      ),
    )
    .dx;

void main() {
  group('Accessibility settings', () {
    test('follow the system and right-handed by default', () async {
      final settings = Settings(await _prefs());
      expect(settings.motion, MotionSetting.system);
      expect(settings.reduceMotion(system: true), isTrue);
      expect(settings.reduceMotion(system: false), isFalse);
      expect(settings.leftHanded, isFalse);
    });

    test('an explicit choice overrides the system', () async {
      final settings = Settings(await _prefs());
      await settings.setMotion(MotionSetting.reduce);
      expect(settings.reduceMotion(system: false), isTrue);
      await settings.setMotion(MotionSetting.full);
      expect(settings.reduceMotion(system: true), isFalse);
    });

    test('choices are saved', () async {
      final prefs = await _prefs();
      final settings = Settings(prefs);
      await settings.setMotion(MotionSetting.reduce);
      await settings.setLeftHanded(true);
      final reloaded = Settings(prefs);
      expect(reloaded.motion, MotionSetting.reduce);
      expect(reloaded.leftHanded, isTrue);
    });

    test('an unknown saved motion falls back to System', () async {
      final settings = Settings(await _prefs({'setting_motion': 'wobbly'}));
      expect(settings.motion, MotionSetting.system);
    });
  });

  group('MotionScope', () {
    Future<bool> disabledBelow(
      WidgetTester tester,
      Settings settings, {
      required bool system,
    }) async {
      late bool disabled;
      await tester.pumpWidget(
        _phone(
          settings,
          Builder(
            builder: (context) {
              disabled = MediaQuery.disableAnimationsOf(context);
              return const SizedBox();
            },
          ),
          system: system,
        ),
      );
      return disabled;
    }

    testWidgets('passes the system value on while set to System', (
      tester,
    ) async {
      final settings = Settings(await _prefs());
      expect(await disabledBelow(tester, settings, system: true), isTrue);
      expect(await disabledBelow(tester, settings, system: false), isFalse);
    });

    testWidgets('applies an explicit choice and follows changes', (
      tester,
    ) async {
      final settings = Settings(await _prefs());
      expect(await disabledBelow(tester, settings, system: true), isTrue);
      await settings.setMotion(MotionSetting.full);
      expect(await disabledBelow(tester, settings, system: true), isFalse);
      await settings.setMotion(MotionSetting.reduce);
      expect(await disabledBelow(tester, settings, system: false), isTrue);
    });

    testWidgets('a win celebration draws nothing with Reduce motion on', (
      tester,
    ) async {
      final settings = Settings(await _prefs());
      await settings.setMotion(MotionSetting.reduce);
      await tester.pumpWidget(
        _phone(
          settings,
          const CelebrationOverlay(celebration: Celebration.confetti),
        ),
      );
      expect(find.byKey(const ValueKey('celebration-paint')), findsNothing);
    });
  });

  group('Games get the flags', () {
    Future<ArcadeLevelGame> pumpTotter(
      WidgetTester tester,
      Settings settings, {
      bool system = false,
    }) async {
      final progress = Progress(settings.prefs);
      await tester.pumpWidget(
        _phone(
          settings,
          ArcadeLevelScreen(
            game: ArcadeGame.totterTower,
            progress: progress,
            settings: settings,
          ),
          system: system,
        ),
      );
      await tester.pump();
      return tester
          .widget<GameWidget<ArcadeLevelGame>>(
            find.byType(GameWidget<ArcadeLevelGame>),
          )
          .game!;
    }

    testWidgets('a hub game follows the phone by default', (tester) async {
      final settings = Settings(await _prefs());
      final game = await pumpTotter(tester, settings, system: true);
      expect(game.setup.reduceMotion, isTrue);
      expect(game.setup.leftHanded, isFalse);
    });

    testWidgets('a hub game gets the explicit choices', (tester) async {
      final settings = Settings(await _prefs());
      await settings.setMotion(MotionSetting.full);
      await settings.setLeftHanded(true);
      final game = await pumpTotter(tester, settings, system: true);
      expect(game.setup.reduceMotion, isFalse);
      expect(game.setup.leftHanded, isTrue);
      // The shell shows the game's controls mirrored: Drop on the left.
      expect(_leftOf(tester, 'Drop'), lessThan(_leftOf(tester, 'Turn')));
    });

    testWidgets('Color Flow gets Reduce motion', (tester) async {
      final settings = Settings(await _prefs());
      await settings.setMotion(MotionSetting.reduce);
      await tester.pumpWidget(
        _phone(
          settings,
          GameScreen(
            mode: GameMode.levels,
            progress: Progress(settings.prefs),
            settings: settings,
            sounds: const SilentSounds(),
          ),
        ),
      );
      final game = tester
          .widget<GameWidget<ColorFlowGame>>(
            find.byType(GameWidget<ColorFlowGame>),
          )
          .game!;
      expect(game.reduceMotion, isTrue);
    });
  });

  group('Left-handed control rows', () {
    test('handed keeps or mirrors the order', () {
      const a = SizedBox(key: ValueKey('a'));
      const b = SizedBox(key: ValueKey('b'));
      expect(handed(const [a, b], leftHanded: false), [a, b]);
      expect(handed(const [a, b], leftHanded: true), [b, a]);
    });

    Future<void> pumpRow(WidgetTester tester, Widget row) =>
        tester.pumpWidget(MaterialApp(home: Scaffold(body: row)));

    testWidgets('Totter Tower puts Drop on the thumb side', (tester) async {
      await pumpRow(tester, TotterControls(onRotate: () {}, onDrop: () {}));
      expect(_leftOf(tester, 'Drop'), greaterThan(_leftOf(tester, 'Turn')));
      await pumpRow(
        tester,
        TotterControls(onRotate: () {}, onDrop: () {}, leftHanded: true),
      );
      expect(_leftOf(tester, 'Drop'), lessThan(_leftOf(tester, 'Turn')));
    });

    testWidgets('Ice Push moves Undo but keeps the arrows', (tester) async {
      final game = IcePushGame(
        const ArcadeSetup(
          level: 1,
          style: BlockStyle(palette: AppColors.blocks),
          leftHanded: true,
        ),
      );
      await pumpRow(tester, IcePushControls(game: game, onHint: () {}));
      expect(
        _leftOf(tester, 'Hint, max 2 stars'),
        lessThan(_leftOf(tester, 'Left')),
      );
      expect(_leftOf(tester, 'Undo'), greaterThan(_leftOf(tester, 'Right')));
      expect(_leftOf(tester, 'Left'), lessThan(_leftOf(tester, 'Right')));
    });
  });

  testWidgets('Settings shows both and saves a change', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final settings = Settings(await _prefs());
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(settings: settings)),
    );
    await tester.tap(find.text('On'));
    await tester.pump();
    expect(settings.motion, MotionSetting.reduce);
    await tester.tap(find.text('Left-handed controls'));
    await tester.pump();
    expect(settings.leftHanded, isTrue);
  });
}
