import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'music_synth.dart';
import 'music_track.dart';

/// Where the music goes: an audio player in the app, a fake in tests.
abstract class MusicOutput {
  /// Starts looping [wav] at [volume].
  Future<void> play(Uint8List wav, double volume);

  Future<void> pause();

  Future<void> resume();

  Future<void> stop();

  Future<void> setVolume(double volume);
}

/// Plays music with one looping audioplayers player, straight from the
/// synthesized bytes, so no file is written.
class AudioPlayerMusicOutput implements MusicOutput {
  // Nothing reads the position, so do not ask for it every frame.
  final AudioPlayer _player = AudioPlayer(playerId: 'music')
    ..positionUpdater = null;

  /// Music mixes with other audio and never takes audio focus, like the
  /// sound effects.
  static AudioContext musicAudioContext() =>
      AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
          .build()
          .copy(
            android: const AudioContextAndroid(
              usageType: AndroidUsageType.game,
              contentType: AndroidContentType.music,
              audioFocus: AndroidAudioFocus.none,
            ),
          );

  @override
  Future<void> play(Uint8List wav, double volume) async {
    await _player.setAudioContext(musicAudioContext());
    await _player.setReleaseMode(ReleaseMode.loop);
    await _player.play(BytesSource(wav, mimeType: 'audio/wav'), volume: volume);
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);
}

/// Renders a track off the main isolate.
Future<Uint8List> _renderInBackground(MusicTrack track) =>
    compute(buildMusicWav, track);

/// Background music: one looping track at a time, paused while the app is
/// in the background and a little quieter while a longer sound effect
/// plays.
///
/// Every call is fire-and-forget safe: errors are caught and ignored so a
/// music problem never breaks the game.
class MusicPlayer with WidgetsBindingObserver {
  MusicPlayer({
    MusicOutput? output,
    Future<Uint8List> Function(MusicTrack track)? render,
    this._waitsForGesture = kIsWeb,
  }) : _output = output ?? AudioPlayerMusicOutput(),
       _render = render ?? _renderInBackground;

  /// Browsers refuse sound before the first tap or key of the visit. While
  /// this is true the music waits for it.
  bool _waitsForGesture;

  final MusicOutput _output;
  final Future<Uint8List> Function(MusicTrack track) _render;

  /// Music volume while a sound effect plays, as a share of the volume.
  static const double duckLevel = 0.5;

  /// How long the music stays lower after a sound effect.
  static const Duration duckTime = Duration(milliseconds: 900);

  final Map<MusicTrack, Uint8List> _rendered = {};
  MusicTrack? _track;
  MusicTrack? _loaded;
  double _volume = 0;
  bool _foreground = true;
  bool _paused = false;
  Timer? _duckTimer;

  /// Counts changes, so a slow render never overrides a newer choice.
  int _changes = 0;

  /// The track that should play, or null when music is off.
  MusicTrack? get track => _track;

  /// The track the output holds, or null when it holds none.
  MusicTrack? get loaded => _loaded;

  /// Whether the music is lowered under a sound effect.
  bool get ducked => _duckTimer?.isActive ?? false;

  double get _effectiveVolume => ducked ? _volume * duckLevel : _volume;

  /// Starts listening to the app going to the background and back, and to
  /// the first tap or key when the music has to wait for one.
  void attach() {
    WidgetsBinding.instance.addObserver(this);
    if (!_waitsForGesture) return;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerUpEvent) _onGesture();
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _onGesture();
    return false;
  }

  void _onGesture() {
    if (!_waitsForGesture) return;
    _waitsForGesture = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
    unawaited(_sync());
  }

  /// Plays [track] at [volume] (0..1), or stops the music when [track] is
  /// null. Never throws.
  Future<void> apply(MusicTrack? track, double volume) async {
    final volumeChanged = volume != _volume;
    _volume = volume;
    if (track != _track) {
      _track = track;
      await _sync();
    } else if (volumeChanged && _loaded != null) {
      await _guard(() => _output.setVolume(_effectiveVolume));
    }
  }

  /// Lowers the music for [duckTime], so a sound effect stands out.
  void duck() {
    if (_loaded == null) return;
    final wasDucked = ducked;
    _duckTimer?.cancel();
    _duckTimer = Timer(duckTime, _unduck);
    if (wasDucked) return;
    unawaited(_guard(() => _output.setVolume(_effectiveVolume)));
  }

  void _unduck() {
    if (_loaded == null) return;
    unawaited(_guard(() => _output.setVolume(_effectiveVolume)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    if (!foreground && _loaded != null && !_paused) {
      _paused = true;
      unawaited(_guard(_output.pause));
    } else if (foreground) {
      unawaited(_sync());
    }
  }

  /// Brings the output in line with [_track] and the app state.
  Future<void> _sync() async {
    final change = ++_changes;
    final track = _track;
    if (track == null) return _stop();
    if (!_foreground || _waitsForGesture) return;
    if (track == _loaded) return _resume();
    final wav = await _wavFor(track);
    if (wav == null || change != _changes || !_foreground) return;
    _loaded = track;
    _paused = false;
    await _guard(() => _output.play(wav, _effectiveVolume));
    // A pause or stop during the slow start came too early to work.
    if (_loaded == null) {
      await _guard(_output.stop);
    } else if (!_foreground) {
      _paused = true;
      await _guard(_output.pause);
    }
  }

  Future<void> _stop() async {
    if (_loaded == null) return;
    _loaded = null;
    _paused = false;
    await _guard(_output.stop);
  }

  Future<void> _resume() async {
    if (!_paused) return;
    _paused = false;
    await _guard(_output.resume);
  }

  Future<Uint8List?> _wavFor(MusicTrack track) async {
    final cached = _rendered[track];
    if (cached != null) return cached;
    try {
      return _rendered[track] = await _render(track);
    } catch (error) {
      debugPrint('MusicPlayer: render of ${track.name} failed: $error');
      return null;
    }
  }

  /// Runs [action] and swallows its errors.
  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      debugPrint('MusicPlayer: $error');
    }
  }
}
