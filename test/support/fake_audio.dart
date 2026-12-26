import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCache extends AudioCache {
  _FakeCache() : super(prefix: 'assets/audio/');

  @override
  Future<Uri> load(String fileName) async => Uri.file('/fake/$fileName');

  @override
  Future<String> loadPath(String fileName) async => '/fake/$fileName';
}

class _FakeGlobal extends GlobalAudioplayersPlatformInterface {
  @override
  Future<void> init() async {}

  @override
  Future<void> setGlobalAudioContext(AudioContext ctx) async {}

  @override
  Future<void> emitGlobalLog(String message) async {}

  @override
  Future<void> emitGlobalError(String code, String message) async {}

  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();
}

/// The phone's side of the audio plugin: notes what would sound.
class FakeAudio {
  FakeAudio(WidgetTester tester)
    : _messenger = tester.binding.defaultBinaryMessenger {
    _messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      _onCall,
    );
    FlameAudio.audioCache = _FakeCache();
    // A new one starts again; the old one waits on the clock of an earlier
    // test.
    GlobalAudioplayersPlatformInterface.instance = _FakeGlobal();
  }

  static const String _folder = '/fake/';

  final TestDefaultBinaryMessenger _messenger;

  /// Ids of all players made, and of those that were freed.
  final Set<String> created = {};
  final Set<String> released = {};

  /// How often a player was asked for its position.
  int positionCalls = 0;

  /// Every sound file that played, with its volume.
  final List<(String file, double volume)> played = [];

  /// Makes every call of the plugin fail.
  bool broken = false;

  final Map<String, MockStreamHandlerEventSink> _events = {};
  final Map<String, String> _files = {};
  final Map<String, double> _volumes = {};

  Future<Object?> _onCall(MethodCall call) async {
    if (broken) throw PlatformException(code: 'no audio');
    final arguments = call.arguments as Map;
    final id = arguments['playerId'] as String;
    switch (call.method) {
      case 'create':
        _create(id);
      case 'setSourceUrl':
        final url = arguments['url'] as String;
        _files[id] = url.substring(url.indexOf(_folder) + _folder.length);
        _events[id]!.success({'event': 'audio.onPrepared', 'value': true});
      case 'setVolume':
        _volumes[id] = arguments['volume'] as double;
      case 'resume':
        final file = _files[id];
        if (file != null) played.add((file, _volumes[id] ?? 1));
        // As on a phone; a player asks for its position until then.
        _events[id]!.success({'event': 'audio.onComplete'});
      case 'release':
        released.add(id);
      case 'getCurrentPosition':
        positionCalls++;
    }
    return null;
  }

  void _create(String id) {
    created.add(id);
    _messenger.setMockStreamHandler(
      EventChannel('xyz.luan/audioplayers/events/$id'),
      MockStreamHandler.inline(
        onListen: (_, sink) {
          _events[id] = sink;
        },
      ),
    );
  }
}

/// Pumps until [future] is done and returns what it gave.
Future<T> pumpUntil<T>(WidgetTester tester, Future<T> future) async {
  T? value;
  var done = false;
  final watched = future.then((result) {
    value = result;
    done = true;
  });
  for (var i = 0; i < 100 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
  expect(done, isTrue);
  await watched;
  return value as T;
}
