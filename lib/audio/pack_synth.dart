part of 'wav_synth.dart';

/// Sample rate of the sound pack files: lower than the classic sounds to
/// keep the extra assets small.
const int packSampleRate = 16000;

/// The sounds of [pack] by file name (the same names as [buildAllSounds]).
Map<String, Uint8List> buildPackSounds(SoundPack pack) {
  final voice = switch (pack) {
    SoundPack.classic => null,
    SoundPack.chiptune => _ChiptuneVoice(),
    SoundPack.bells => _BellsVoice(),
    SoundPack.synth => _SynthVoice(),
  };
  if (voice == null) return buildAllSounds();
  Uint8List wav(Float64List samples) =>
      encodeWav(samples, rate: packSampleRate);
  return {
    'tap.wav': wav(voice.tap()),
    'whoosh.wav': wav(voice.whoosh()),
    'blocked.wav': wav(voice.blocked()),
    for (var level = 1; level <= completeLevels; level++)
      'complete_$level.wav': wav(voice.complete(level)),
    'win.wav': wav(voice.win()),
    'fail.wav': wav(voice.fail()),
  };
}

/// One pack's take on every sound. Lengths and loudness match the classic
/// sounds so the game feels the same, only the timbre changes.
abstract class _PackVoice {
  Float64List tap();
  Float64List whoosh();
  Float64List blocked();
  Float64List complete(int level);
  Float64List win();
  Float64List fail();

  /// Root, major third, fifth and octave of combo [level].
  List<double> chord(int level) {
    final root = completeRoot(level);
    return [root, _note(root, 4), _note(root, 7), root * 2];
  }
}

const List<double> _winNotes = [523.25, 659.25, 783.99, 1046.5];
const List<double> _failNotes = [392.0, 311.13];

class _ChiptuneVoice extends _PackVoice {
  double _lead(double phase, double f) => _pulse(phase, f, 0.25);

  @override
  Float64List tap() {
    final out = _packBuffer(0.04);
    _render(
      out,
      frequency: (t) => t < 0.015 ? 1320 : 1760,
      osc: _lead,
      envelope: (t) => math.exp(-t * 60),
    );
    return _packFinish(
      out,
      loudness: Loudness.tap,
      fadeIn: 0.001,
      fadeOut: 0.008,
    );
  }

  @override
  Float64List whoosh() {
    // Sample-and-hold noise, like a console noise channel, whose hold
    // gets shorter then longer: a rising then falling hiss.
    final out = _packBuffer(0.25);
    final random = math.Random(3);
    var value = 0.0;
    var held = 0;
    for (var i = 0; i < out.length; i++) {
      final progress = i / out.length;
      final hold = (12 - 10 * math.sin(math.pi * progress)).round();
      if (held-- <= 0) {
        value = random.nextBool() ? 1.0 : -1.0;
        held = hold;
      }
      out[i] = value * math.sin(math.pi * progress);
    }
    return _packFinish(
      out,
      loudness: Loudness.whoosh,
      fadeIn: 0.01,
      fadeOut: 0.02,
    );
  }

  @override
  Float64List blocked() {
    final out = _packBuffer(0.12);
    _render(
      out,
      frequency: (t) => 110 + 110 * math.exp(-t * 25),
      osc: _square,
      envelope: (t) => math.exp(-t * 20),
    );
    return _packFinish(
      out,
      loudness: Loudness.blocked,
      fadeIn: 0.003,
      fadeOut: 0.02,
    );
  }

  @override
  Float64List complete(int level) {
    final out = _packBuffer(0.45);
    final notes = chord(level);
    const step = 0.045;
    for (var n = 0; n < notes.length; n++) {
      final last = n == notes.length - 1;
      _render(
        out,
        start: n * step,
        length: last ? null : step,
        frequency: (_) => notes[n],
        osc: _lead,
        envelope: (t) => last ? math.exp(-t * 6) : 1,
      );
    }
    return _packFinish(
      out,
      loudness: Loudness.complete,
      fadeIn: 0.002,
      fadeOut: 0.04,
    );
  }

  @override
  Float64List win() {
    final out = _packBuffer(0.8);
    const step = 0.08;
    for (var n = 0; n < _winNotes.length; n++) {
      _render(
        out,
        start: n * step,
        length: step,
        frequency: (_) => _winNotes[n],
        osc: _lead,
        envelope: (_) => 1,
      );
    }
    // Held top note with a little vibrato.
    _render(
      out,
      start: _winNotes.length * step,
      frequency: (t) => 1046.5 * (1 + 0.01 * math.sin(2 * math.pi * 7 * t)),
      osc: _lead,
      envelope: (t) => math.exp(-t * 4),
    );
    return _packFinish(
      out,
      loudness: Loudness.win,
      fadeIn: 0.002,
      fadeOut: 0.06,
    );
  }

  @override
  Float64List fail() {
    final out = _packBuffer(0.5);
    _render(
      out,
      length: 0.25,
      frequency: (_) => _failNotes[0],
      osc: _square,
      envelope: (t) => math.exp(-t * 3),
    );
    _render(
      out,
      start: 0.25,
      frequency: (t) => _failNotes[1] * (1 - 0.25 * t),
      osc: _square,
      envelope: (t) => math.exp(-t * 4),
    );
    return _packFinish(
      out,
      loudness: Loudness.fail,
      fadeIn: 0.002,
      fadeOut: 0.04,
    );
  }
}

class _BellsVoice extends _PackVoice {
  @override
  Float64List tap() {
    final out = _packBuffer(0.04);
    _addBell(out, 0, 2093, decay: 60);
    return _packFinish(
      out,
      loudness: Loudness.tap,
      fadeIn: 0.001,
      fadeOut: 0.008,
    );
  }

  @override
  Float64List whoosh() {
    // A short brush over wind chimes.
    final out = _packBuffer(0.25);
    const chimes = [1567.98, 1760.0, 2093.0, 2349.32, 2637.02];
    for (var n = 0; n < chimes.length; n++) {
      _addBell(out, n * 0.035, chimes[n], decay: 18, gain: 1 - n * 0.12);
    }
    return _packFinish(
      out,
      loudness: Loudness.whoosh,
      fadeIn: 0.01,
      fadeOut: 0.02,
    );
  }

  @override
  Float64List blocked() {
    // Wood block: two inharmonic partials that die quickly.
    final out = _packBuffer(0.12);
    for (var i = 0; i < out.length; i++) {
      final t = i / packSampleRate;
      out[i] =
          math.sin(2 * math.pi * 320 * t) * math.exp(-t * 40) +
          0.5 * math.sin(2 * math.pi * 320 * 2.3 * t) * math.exp(-t * 70);
    }
    return _packFinish(
      out,
      loudness: Loudness.blocked,
      fadeIn: 0.003,
      fadeOut: 0.02,
    );
  }

  @override
  Float64List complete(int level) {
    final out = _packBuffer(0.45);
    final notes = chord(level);
    for (var n = 0; n < notes.length; n++) {
      _addBell(out, n * 0.03, notes[n], decay: 6, gain: n == 3 ? 0.4 : 1);
    }
    return _packFinish(
      out,
      loudness: Loudness.complete,
      fadeIn: 0.002,
      fadeOut: 0.04,
    );
  }

  @override
  Float64List win() {
    final out = _packBuffer(0.8);
    for (var n = 0; n < _winNotes.length; n++) {
      _addBell(out, n * 0.1, _winNotes[n], decay: n == 3 ? 3.5 : 6);
    }
    _addBell(out, 0.3, 1318.51, decay: 4, gain: 0.5);
    return _packFinish(
      out,
      loudness: Loudness.win,
      fadeIn: 0.002,
      fadeOut: 0.06,
    );
  }

  @override
  Float64List fail() {
    final out = _packBuffer(0.5);
    _addBell(out, 0, _failNotes[0], decay: 6);
    _addBell(out, 0.25, _failNotes[1], decay: 6);
    return _packFinish(
      out,
      loudness: Loudness.fail,
      fadeIn: 0.002,
      fadeOut: 0.04,
    );
  }

  /// Adds a struck bell at [start] seconds: a few inharmonic partials,
  /// the higher ones fading faster.
  void _addBell(
    Float64List out,
    double start,
    double frequency, {
    required double decay,
    double gain = 1,
  }) {
    const ratios = [1.0, 2.76, 5.4];
    const weights = [1.0, 0.35, 0.12];
    const decays = [1.0, 1.8, 3.0];
    final from = (start * packSampleRate).round();
    for (var i = from; i < out.length; i++) {
      final t = (i - from) / packSampleRate;
      final attack = math.min(1.0, t / 0.002);
      var sum = 0.0;
      for (var k = 0; k < ratios.length; k++) {
        if (frequency * ratios[k] >= packSampleRate / 2) continue;
        sum +=
            weights[k] *
            math.sin(2 * math.pi * frequency * ratios[k] * t) *
            math.exp(-t * decay * decays[k]);
      }
      out[i] += gain * attack * sum;
    }
  }
}

class _SynthVoice extends _PackVoice {
  /// Two saws detuned by a few cents for a wide arcade lead.
  double _wide(double phase, double f) =>
      _saw(phase, f) + _saw(phase * 1.006 + 1.3, f * 1.006);

  @override
  Float64List tap() {
    final out = _packBuffer(0.04);
    _render(
      out,
      frequency: (t) => 440 + 1100 * math.exp(-t * 90),
      osc: _saw,
      envelope: (t) => math.exp(-t * 70),
    );
    _lowpass(out, (t) => 4000);
    return _packFinish(
      out,
      loudness: Loudness.tap,
      fadeIn: 0.001,
      fadeOut: 0.008,
    );
  }

  @override
  Float64List whoosh() {
    // Noise through a resonant band-pass sweeping up and down.
    final out = _packBuffer(0.25);
    final random = math.Random(4);
    var low = 0.0;
    var band = 0.0;
    const damping = 0.25;
    for (var i = 0; i < out.length; i++) {
      final progress = i / out.length;
      final cutoff = 400 + 2600 * math.sin(math.pi * progress);
      final f = 2 * math.sin(math.pi * cutoff / packSampleRate);
      final noise = random.nextDouble() * 2 - 1;
      low += f * band;
      final high = noise - low - damping * band;
      band += f * high;
      out[i] = band * math.sin(math.pi * progress);
    }
    return _packFinish(
      out,
      loudness: Loudness.whoosh,
      fadeIn: 0.01,
      fadeOut: 0.02,
    );
  }

  @override
  Float64List blocked() {
    final out = _packBuffer(0.12);
    _render(
      out,
      frequency: (t) => 190 + 60 * math.exp(-t * 30),
      osc: _wide,
      envelope: (t) => math.exp(-t * 25),
    );
    _lowpass(out, (t) => 1500 + 1500 * math.exp(-t * 40));
    return _packFinish(
      out,
      loudness: Loudness.blocked,
      fadeIn: 0.003,
      fadeOut: 0.02,
    );
  }

  @override
  Float64List complete(int level) {
    final out = _packBuffer(0.45);
    final notes = chord(level);
    for (var n = 0; n < 3; n++) {
      _render(
        out,
        frequency: (_) => notes[n],
        osc: _wide,
        envelope: (t) => math.min(1.0, t / 0.01) * math.exp(-t * 6),
      );
    }
    // Filter envelope: a bright pluck that mellows out.
    _lowpass(out, (t) => 700 + 4500 * math.exp(-t * 12));
    return _packFinish(
      out,
      loudness: Loudness.complete,
      fadeIn: 0.002,
      fadeOut: 0.04,
    );
  }

  @override
  Float64List win() {
    final out = _packBuffer(0.8);
    const notes = [..._winNotes, 1318.51, 1567.98];
    const step = 0.065;
    for (var n = 0; n < notes.length; n++) {
      final last = n == notes.length - 1;
      _render(
        out,
        start: n * step,
        length: last ? null : step * 1.5,
        frequency: (_) => notes[n],
        osc: _wide,
        envelope: (t) => math.exp(-t * (last ? 4 : 14)),
      );
    }
    _lowpass(out, (t) => 3500);
    return _packFinish(
      out,
      loudness: Loudness.win,
      fadeIn: 0.002,
      fadeOut: 0.06,
    );
  }

  @override
  Float64List fail() {
    final out = _packBuffer(0.5);
    _render(
      out,
      frequency: (t) =>
          (392 - 196 * t / 0.5) * (1 + 0.02 * math.sin(2 * math.pi * 6 * t)),
      osc: _wide,
      envelope: (t) => math.min(1.0, t / 0.02) * math.exp(-t * 3),
    );
    _lowpass(out, (t) => 1600 - 1000 * t);
    return _packFinish(
      out,
      loudness: Loudness.fail,
      fadeIn: 0.002,
      fadeOut: 0.04,
    );
  }
}

typedef _Oscillator = double Function(double phase, double frequency);

Float64List _packBuffer(double seconds) =>
    Float64List((seconds * packSampleRate).round());

/// [_finish] for pack sounds.
Float64List _packFinish(
  Float64List samples, {
  required double loudness,
  required double fadeIn,
  required double fadeOut,
}) => _finish(
  samples,
  loudness: loudness,
  fadeIn: fadeIn,
  fadeOut: fadeOut,
  rate: packSampleRate,
);

/// Adds one note to [out] from [start] seconds, for [length] seconds (to
/// the end when null), with a short release so a cut note never clicks.
void _render(
  Float64List out, {
  double start = 0,
  double? length,
  required double Function(double t) frequency,
  required _Oscillator osc,
  required double Function(double t) envelope,
}) {
  final from = (start * packSampleRate).round();
  final to = length == null
      ? out.length
      : math.min(out.length, from + (length * packSampleRate).round());
  var phase = 0.0;
  for (var i = from; i < to; i++) {
    final t = (i - from) / packSampleRate;
    final f = frequency(t);
    final release = math.min(1.0, (to - i) / (0.004 * packSampleRate));
    final attack = math.min(1.0, t / 0.002);
    out[i] += osc(phase, f) * envelope(t) * attack * release;
    phase += 2 * math.pi * f / packSampleRate;
  }
}

/// Highest harmonic of [f] that stays clear of the Nyquist limit.
int _harmonics(double f, int most) =>
    math.max(1, math.min(most, (packSampleRate * 0.45 / f).floor()));

/// Band-limited pulse wave with [duty] (0..1).
double _pulse(double phase, double f, double duty) {
  var sum = 0.0;
  for (var k = 1; k <= _harmonics(f, 24); k++) {
    sum += math.sin(math.pi * k * duty) / k * math.cos(k * phase);
  }
  return sum;
}

/// Band-limited square wave.
double _square(double phase, double f) {
  var sum = 0.0;
  for (var k = 1; k <= _harmonics(f, 31); k += 2) {
    sum += math.sin(k * phase) / k;
  }
  return sum;
}

/// Band-limited sawtooth wave.
double _saw(double phase, double f) {
  var sum = 0.0;
  for (var k = 1; k <= _harmonics(f, 24); k++) {
    sum += math.sin(k * phase) / k;
  }
  return sum;
}

/// Two-pole low-pass over all of [samples], with a cutoff (Hz) that may
/// change over time.
void _lowpass(Float64List samples, double Function(double t) cutoff) {
  var low = 0.0;
  var lower = 0.0;
  for (var i = 0; i < samples.length; i++) {
    final t = i / packSampleRate;
    final alpha = 1 - math.exp(-2 * math.pi * cutoff(t) / packSampleRate);
    low += alpha * (samples[i] - low);
    lower += alpha * (low - lower);
    samples[i] = lower;
  }
}
