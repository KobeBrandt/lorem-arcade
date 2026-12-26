import 'package:flutter_test/flutter_test.dart';
import 'package:lorem_arcade/audio/sound_player.dart';

import 'support/fake_audio.dart';

void main() {
  testWidgets('one-shot sounds free their player', (tester) async {
    final audio = FakeAudio(tester);
    final sounds = await pumpUntil(tester, SoundPlayer.load());
    final pooled = audio.created.length;
    audio.positionCalls = 0;
    for (var i = 0; i < 10; i++) {
      sounds.complete(1);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(audio.created.length - pooled, 10);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    expect(audio.released, hasLength(10));
    expect(audio.positionCalls, 0);
  });
}
