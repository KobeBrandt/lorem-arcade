import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

import '../game/game_feedback.dart';
import 'sound_pack.dart';
import 'wav_synth.dart' show completeLevels;

/// Plays the game's sound effects from `assets/audio/` with flame_audio.
///
/// Every call is fire-and-forget: errors are caught and ignored so a sound
/// problem never breaks the game.
class SoundPlayer implements GameSounds {
  SoundPlayer._(this._tapPool, this._whooshPool, this._blockedPool);

  /// When false, every method does nothing.
  bool enabled = true;

  /// Volume of every sound, 0..1.
  double volume = 1;

  /// Called when a longer sound (a completion, win or fail) starts, so the
  /// background music can make room for it.
  VoidCallback? onLongSound;

  AudioPool? _tapPool;
  AudioPool? _whooshPool;
  AudioPool? _blockedPool;

  /// The sound pack every sound is played from.
  SoundPack get pack => _pack;
  SoundPack _pack = SoundPack.classic;

  /// Counts pack changes, so a slow load never overrides a newer pack.
  int _packChanges = 0;

  static const Duration _tapGap = Duration(milliseconds: 40);
  static const Duration _whooshGap = Duration(milliseconds: 80);
  static const Duration _blockedGap = Duration(milliseconds: 60);

  final Stopwatch _clock = Stopwatch()..start();
  Duration? _lastTap;
  Duration? _lastWhoosh;
  Duration? _lastBlocked;

  static const String _tapFile = 'tap.wav';
  static const String _whooshFile = 'whoosh.wav';
  static const String _blockedFile = 'blocked.wav';
  static const String _winFile = 'win.wav';
  static const String _failFile = 'fail.wav';

  static String _completeFile(int level) => 'complete_$level.wav';

  /// Audio context for every player: game sounds mix with other audio
  /// (such as the user's music) and never take audio focus from it.
  ///
  /// FlameAudio.createPool sets its own default context on each player it
  /// makes, so this context is passed there as well as set as the global
  /// context.
  static AudioContext gameAudioContext() =>
      AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
          .build()
          .copy(
            android: const AudioContextAndroid(
              usageType: AndroidUsageType.game,
              contentType: AndroidContentType.sonification,
              audioFocus: AndroidAudioFocus.none,
            ),
          );

  /// Every sound file of [pack], relative to `assets/audio/`.
  static List<String> filesFor(SoundPack pack) => [
    for (final name in [
      _tapFile,
      _whooshFile,
      _blockedFile,
      for (var level = 1; level <= completeLevels; level++)
        _completeFile(level),
      _winFile,
      _failFile,
    ])
      pack.file(name),
  ];

  /// Switches every sound to [pack]: one-shot sounds at once, the pooled
  /// ones (tap, whoosh, blocked) once their new pools are ready. Never
  /// throws.
  Future<void> setPack(SoundPack pack) async {
    if (pack == _pack) return;
    _pack = pack;
    final change = ++_packChanges;
    try {
      await FlameAudio.audioCache.loadAll(filesFor(pack));
    } catch (error) {
      debugPrint('SoundPlayer: preload of ${pack.name} failed: $error');
    }
    final pools = await _createPools(pack);
    if (change != _packChanges) {
      for (final pool in pools) {
        _disposePool(pool);
      }
      return;
    }
    final old = [_tapPool, _whooshPool, _blockedPool];
    _tapPool = pools[0];
    _whooshPool = pools[1];
    _blockedPool = pools[2];
    for (final pool in old) {
      _disposePool(pool);
    }
  }

  static Future<List<AudioPool?>> _createPools(SoundPack pack) => Future.wait([
    _createPool(pack.file(_tapFile), maxPlayers: 4),
    _createPool(pack.file(_whooshFile), maxPlayers: 3),
    _createPool(pack.file(_blockedFile), maxPlayers: 2),
  ]);

  void _disposePool(AudioPool? pool) {
    if (pool == null) return;
    _guard(pool.dispose);
  }

  /// Preloads every sound. Never throws; a sound that fails to load is
  /// simply silent.
  static Future<SoundPlayer> load() async {
    try {
      await AudioPlayer.global.setAudioContext(gameAudioContext());
    } catch (error) {
      debugPrint('SoundPlayer: audio context failed: $error');
    }
    try {
      await FlameAudio.audioCache.loadAll(filesFor(SoundPack.classic));
    } catch (error) {
      debugPrint('SoundPlayer: preload failed: $error');
    }
    final pools = await _createPools(SoundPack.classic);
    return SoundPlayer._(pools[0], pools[1], pools[2]);
  }

  static Future<AudioPool?> _createPool(
    String file, {
    required int maxPlayers,
  }) async {
    try {
      return await FlameAudio.createPool(
        file,
        maxPlayers: maxPlayers,
        audioContext: gameAudioContext(),
      );
    } catch (error) {
      debugPrint('SoundPlayer: pool for $file failed: $error');
      return null;
    }
  }

  @override
  void tap() {
    if (!enabled || !_ready(_lastTap, _tapGap)) return;
    _lastTap = _clock.elapsed;
    _startPool(_tapPool, volume: 0.8);
  }

  @override
  void whoosh() {
    if (!enabled || !_ready(_lastWhoosh, _whooshGap)) return;
    _lastWhoosh = _clock.elapsed;
    _startPool(_whooshPool, volume: 0.7);
  }

  @override
  void blocked() {
    if (!enabled || !_ready(_lastBlocked, _blockedGap)) return;
    _lastBlocked = _clock.elapsed;
    _startPool(_blockedPool);
  }

  @override
  void complete(int combo) {
    if (!enabled) return;
    onLongSound?.call();
    _play(_pack.file(_completeFile(combo.clamp(1, completeLevels))));
  }

  @override
  void win() {
    if (!enabled) return;
    onLongSound?.call();
    _play(_pack.file(_winFile));
  }

  @override
  void fail() {
    if (!enabled) return;
    onLongSound?.call();
    _play(_pack.file(_failFile));
  }

  bool _ready(Duration? last, Duration gap) =>
      last == null || _clock.elapsed - last >= gap;

  void _startPool(AudioPool? pool, {double volume = 1.0}) {
    if (pool == null) return;
    _guard(() => pool.start(volume: volume * this.volume));
  }

  void _play(String file) {
    _guard(() async {
      // Not FlameAudio.play: its player asks for the position on every
      // frame, and an answer that comes after the end throws.
      final player = AudioPlayer()
        ..positionUpdater = null
        ..audioCache = FlameAudio.audioCache;
      // Android never says when a low-latency sound ends.
      Timer(_oneShotLife, () => _guard(player.dispose));
      await player.setAudioContext(gameAudioContext());
      await player.play(
        AssetSource(file),
        volume: volume,
        mode: PlayerMode.lowLatency,
      );
      return null;
    });
  }

  /// How long a one-shot player is kept; longer than every sound file.
  static const Duration _oneShotLife = Duration(seconds: 2);

  /// Runs [action] and swallows both sync and async errors.
  void _guard(Future<Object?> Function() action) {
    try {
      unawaited(
        action().then<void>(
          (_) {},
          onError: (Object error) {
            debugPrint('SoundPlayer: play failed: $error');
          },
        ),
      );
    } catch (error) {
      debugPrint('SoundPlayer: play failed: $error');
    }
  }
}
