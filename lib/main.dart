import 'dart:async';
import 'dart:ui' show FlutterView;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'achievements/achievement_book.dart';
import 'arcade/canvas_kit.dart';
import 'arcade/level_cache.dart';
import 'audio/music_player.dart';
import 'audio/sound_player.dart';
import 'game/game_feedback.dart';
import 'hub/hub_game.dart';
import 'hub/start_game.dart';
import 'progress.dart';
import 'safe_prefs.dart';
import 'settings.dart';
import 'ui/app_theme.dart';
import 'ui/backgrounds.dart';
import 'ui/focus_ring.dart';
import 'ui/hub_screen.dart';
import 'ui/motion_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  CanvasFonts.watch();
  LevelCache.background = true;
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  final prefs = SafePrefs.of(await SharedPreferences.getInstance());
  final settings = Settings(prefs);
  final progress = Progress(prefs);
  // Achievements unlocked before they existed start as seen; old Daily 3
  // data is dropped.
  await AchievementBook(progress).migrate();
  final sounds = await SoundPlayer.load();
  sounds.enabled = settings.sound;
  unawaited(sounds.setPack(settings.soundPackFor(progress.totalStars)));
  // Keep the player in step with the sound toggle and sound pack.
  settings.addListener(() {
    sounds.enabled = settings.sound;
    unawaited(sounds.setPack(settings.soundPackFor(progress.totalStars)));
  });
  _startMusic(settings, progress, sounds);
  // Phones play in portrait only; tablets may turn. Lock before the
  // first frame when the screen size is already known.
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final sizeKnown = !view.physicalSize.isEmpty;
  if (sizeKnown) {
    await SystemChrome.setPreferredOrientations(_orientationsFor(view));
  }
  runApp(
    ColorFlowApp(
      progress: progress,
      settings: settings,
      sounds: sounds,
      startGame: kIsWeb ? startGameFrom(Uri.base, progress) : null,
    ),
  );
  if (!sizeKnown) {
    // Fallback: the screen size is known for sure once the first frame
    // is drawn.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final view = WidgetsBinding.instance.platformDispatcher.views.first;
      SystemChrome.setPreferredOrientations(_orientationsFor(view));
    });
  }
}

/// Plays the chosen background music, keeps it in step with the music
/// settings and lowers it under longer sound effects.
void _startMusic(Settings settings, Progress progress, SoundPlayer sounds) {
  final music = MusicPlayer()..attach();
  void apply() => unawaited(
    music.apply(settings.musicFor(progress.totalStars), settings.musicVolume),
  );
  apply();
  settings.addListener(apply);
  sounds.onLongSound = music.duck;
}

List<DeviceOrientation> _orientationsFor(FlutterView view) {
  final size = view.physicalSize / view.devicePixelRatio;
  return orientationsFor(size.shortestSide);
}

/// Smallest side (dp) from which a device counts as a tablet.
const double tabletShortestSide = 600;

/// Allowed orientations: portrait up on phones, all on tablets.
List<DeviceOrientation> orientationsFor(double shortestSide) =>
    shortestSide < tabletShortestSide
    ? const [DeviceOrientation.portraitUp]
    : DeviceOrientation.values;

/// Shown once when progress can not be saved.
const String saveFailedMessage =
    'Could not save your progress. Is your storage full?';

class ColorFlowApp extends StatefulWidget {
  const ColorFlowApp({
    super.key,
    required this.progress,
    required this.settings,
    required this.sounds,
    this.startGame,
  });

  final Progress progress;
  final Settings settings;
  final GameSounds sounds;

  /// Game to open on top of the hub right away, or null for just the hub.
  final HubGame? startGame;

  @override
  State<ColorFlowApp> createState() => _ColorFlowAppState();
}

class _ColorFlowAppState extends State<ColorFlowApp> {
  static const Duration _messageTime = Duration(seconds: 8);

  final GlobalKey<ScaffoldMessengerState> _messenger = GlobalKey();

  @override
  void initState() {
    super.initState();
    widget.progress.saveFailed.addListener(_showSaveFailed);
    if (widget.progress.saveFailed.value) _showSaveFailed();
  }

  @override
  void dispose() {
    widget.progress.saveFailed.removeListener(_showSaveFailed);
    super.dispose();
  }

  void _showSaveFailed() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _messenger.currentState?.showSnackBar(
          const SnackBar(
            content: Text(saveFailedMessage),
            duration: _messageTime,
          ),
        );
      })
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final progress = widget.progress;
    return MaterialApp(
      scaffoldMessengerKey: _messenger,
      title: 'Lorem Arcade',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true)
          .copyWith(scaffoldBackgroundColor: AppColors.bgDeep),
      builder: (context, child) => MotionScope(
        settings: settings,
        child: BackgroundScope(
          settings: settings,
          stars: () => progress.totalStars,
          child: FocusRing(child: child!),
        ),
      ),
      home: HubScreen(
        progress: progress,
        settings: settings,
        sounds: widget.sounds,
        startGame: widget.startGame,
      ),
    );
  }
}
