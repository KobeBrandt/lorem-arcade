import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/l10n.dart';
import 'achievements/achievement_book.dart';
import 'app_info.dart';
import 'arcade/canvas_kit.dart';
import 'arcade/level_cache.dart';
import 'audio/music_player.dart';
import 'audio/sound_player.dart';
import 'game/game_feedback.dart';
import 'hub/hub_game.dart';
import 'hub/start_game.dart';
import 'orientation_lock.dart';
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
  registerLicences();
  LevelCache.background = true;
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  final prefs = SafePrefs.of(await SharedPreferences.getInstance());
  final settings = Settings(prefs);
  final progress = Progress(prefs);
  // Achievements unlocked before they existed start as seen; old Daily 3
  // data is dropped.
  await AchievementBook(progress).migrate();
  final sounds = await SoundPlayer.load();
  sounds
    ..enabled = settings.sound
    ..volume = settings.soundVolume;
  unawaited(sounds.setPack(settings.soundPackFor(progress.totalStars)));
  // Keep the player in step with the sound toggle and sound pack.
  settings.addListener(() {
    sounds
      ..enabled = settings.sound
      ..volume = settings.soundVolume;
    unawaited(sounds.setPack(settings.soundPackFor(progress.totalStars)));
  });
  _startMusic(settings, progress, sounds);
  // Phones play in portrait only; tablets may turn. Lock before the
  // first frame when the screen size is already known.
  await OrientationLock(WidgetsBinding.instance.platformDispatcher.views.first)
      .attach();
  runApp(
    ColorFlowApp(
      progress: progress,
      settings: settings,
      sounds: sounds,
      startGame: kIsWeb ? startGameFrom(Uri.base, progress) : null,
    ),
  );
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
        final messenger = _messenger.currentState;
        messenger?.showSnackBar(
          SnackBar(
            content: Text(messenger.context.l10n.saveFailed),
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
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        scaffoldMessengerKey: _messenger,
        title: 'Lorem Arcade',
        locale: localeOf(settings.language),
        localizationsDelegates: textDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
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
      ),
    );
  }
}
