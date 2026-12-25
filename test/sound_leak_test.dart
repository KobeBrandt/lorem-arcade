import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/audio/sound_player.dart';

class _FakeCache extends AudioCache {
  _FakeCache() : super(prefix: 'assets/audio/');

  @override
  Future<Uri> load(String fileName) async => Uri.file('/fake/$fileName');

  @override
  Future<String> loadPath(String fileName) async => '/fake/$fileName';
}

void main() {
  testWidgets('one-shot sounds free their player', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final created = <String>{};
    final released = <String>{};
    var positionCalls = 0;
    final events = <String, MockStreamHandlerEventSink>{};
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async {
        final id = (call.arguments as Map)['playerId'] as String;
        if (call.method == 'create') {
          created.add(id);
          messenger.setMockStreamHandler(
            EventChannel('xyz.luan/audioplayers/events/$id'),
            MockStreamHandler.inline(
              onListen: (_, sink) {
                events[id] = sink;
              },
            ),
          );
        }
        if (call.method == 'setSourceUrl') {
          events[id]!.success({'event': 'audio.onPrepared', 'value': true});
        }
        if (call.method == 'release') released.add(id);
        if (call.method == 'getCurrentPosition') positionCalls++;
        return null;
      },
    );
    FlameAudio.audioCache = _FakeCache();
    late SoundPlayer sounds;
    var loaded = false;
    SoundPlayer.load().then((player) {
      sounds = player;
      loaded = true;
    });
    for (var i = 0; i < 100 && !loaded; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(loaded, isTrue);
    final pooled = created.length;
    positionCalls = 0;
    for (var i = 0; i < 10; i++) {
      sounds.complete(1);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(created.length - pooled, 10);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    expect(released, hasLength(10));
    expect(positionCalls, 0);
  });
}
