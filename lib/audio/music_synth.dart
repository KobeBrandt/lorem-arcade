/// Pure Dart synthesis of the background music loops as 16-bit mono WAV.
///
/// The app renders a track when the player picks it, so the music adds no
/// asset files. Every note is written into a circular buffer: a note that
/// rings past the end of the loop goes on at its start, so the loop joins
/// without a gap or a click.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'music_track.dart';
import 'wav_synth.dart' show encodeWav;

/// Sample rate of the music: low, since the loops are soft and dark.
const int musicSampleRate = 22050;

/// Loudest sample of a loop (about -9 dBFS), well below the effects.
const double musicPeak = 0.35;

const int _beatsPerBar = 4;
const int _midiA4 = 69;
const double _hzA4 = 440;
const int _semitonesPerOctave = 12;

/// [track] as a WAV file, ready to loop.
Uint8List buildMusicWav(MusicTrack track) =>
    encodeWav(synthMusic(track), rate: musicSampleRate);

/// The samples (range -1..1) of one loop of [track]. The same track always
/// gives the same samples.
Float64List synthMusic(MusicTrack track) {
  final score = _scoreFor(track);
  final out = Float64List(score.sampleCount);
  for (final layer in score.layers) {
    for (final note in layer.notes) {
      _renderNote(out, layer, note, score.secondsPerBeat);
    }
  }
  _circularLowPass(out, score.cutoff);
  _normalize(out, musicPeak);
  return out;
}

/// Length of one loop of [track].
Duration musicLoopLength(MusicTrack track) {
  final score = _scoreFor(track);
  return Duration(
    microseconds:
        (score.sampleCount / musicSampleRate * Duration.microsecondsPerSecond)
            .round(),
  );
}

/// One note of a score, placed in beats.
class _Note {
  const _Note(this.beat, this.beats, this.midi);

  final double beat;
  final double beats;
  final int midi;
}

/// How a note swells and fades, in seconds; [decay] is a rate per second.
class _Shape {
  const _Shape({required this.attack, required this.decay, this.release = 0});

  final double attack;
  final double decay;
  final double release;
}

/// One sample of a voice: [t] seconds into a note of [frequency] Hz.
typedef _Timbre = double Function(double frequency, double t);

/// One instrument and the notes it plays.
class _Layer {
  const _Layer(this.timbre, this.shape, this.gain, this.notes);

  final _Timbre timbre;
  final _Shape shape;
  final double gain;
  final List<_Note> notes;
}

class _Score {
  const _Score({
    required this.bpm,
    required this.bars,
    required this.cutoff,
    required this.layers,
  });

  final int bpm;
  final int bars;

  /// Low-pass cutoff in Hz over the whole mix.
  final double cutoff;
  final List<_Layer> layers;

  double get secondsPerBeat => 60 / bpm;

  int get sampleCount =>
      (bars * _beatsPerBar * secondsPerBeat * musicSampleRate).round();
}

void _renderNote(
  Float64List out,
  _Layer layer,
  _Note note,
  double secondsPerBeat,
) {
  final length = note.beats * secondsPerBeat;
  final count = ((length + layer.shape.release) * musicSampleRate).round();
  assert(count < out.length, 'A note must be shorter than the loop.');
  final start = (note.beat * secondsPerBeat * musicSampleRate).round();
  final frequency = _midiHz(note.midi);
  for (var i = 0; i < count; i++) {
    final t = i / musicSampleRate;
    out[(start + i) % out.length] +=
        layer.gain *
        _envelope(layer.shape, t, length) *
        layer.timbre(frequency, t);
  }
}

/// Linear attack, exponential decay, and a linear release after [length].
double _envelope(_Shape shape, double t, double length) {
  final attack = shape.attack <= 0 ? 1.0 : math.min(1.0, t / shape.attack);
  final decay = math.exp(-t * shape.decay);
  if (t < length) return attack * decay;
  if (shape.release <= 0) return 0;
  final release = math.max(0.0, 1 - (t - length) / shape.release);
  return attack * decay * release;
}

/// One-pole low-pass that treats [samples] as a ring: a first pass settles
/// the filter on the loop's own end, so the start joins it smoothly.
void _circularLowPass(Float64List samples, double cutoff) {
  final alpha = 1 - math.exp(-2 * math.pi * cutoff / musicSampleRate);
  var state = 0.0;
  for (final sample in samples) {
    state += alpha * (sample - state);
  }
  for (var i = 0; i < samples.length; i++) {
    state += alpha * (samples[i] - state);
    samples[i] = state;
  }
}

void _normalize(Float64List samples, double peak) {
  var loudest = 0.0;
  for (final sample in samples) {
    loudest = math.max(loudest, sample.abs());
  }
  if (loudest == 0) return;
  final gain = peak / loudest;
  for (var i = 0; i < samples.length; i++) {
    samples[i] *= gain;
  }
}

double _midiHz(int midi) =>
    _hzA4 * math.pow(2, (midi - _midiA4) / _semitonesPerOctave).toDouble();

double _sine(double frequency, double t) =>
    math.sin(2 * math.pi * frequency * t);

// Timbres.

/// Two slightly detuned sines: a slow, warm shimmer.
double _padTimbre(double f, double t) =>
    _sine(f, t) + 0.5 * _sine(f * 1.004, t) + 0.12 * _sine(f * 2, t);

/// A sine with a faint octave, for soft lines and bass.
double _softTimbre(double f, double t) => _sine(f, t) + 0.2 * _sine(f * 2, t);

/// Plucked string: upper harmonics die away faster than the root.
double _pluckTimbre(double f, double t) =>
    _sine(f, t) +
    0.45 * math.exp(-t * 6) * _sine(f * 2, t) +
    0.2 * math.exp(-t * 10) * _sine(f * 3, t);

/// Square wave from its first four odd harmonics: 8-bit, but not harsh.
double _squareTimbre(double f, double t) =>
    _sine(f, t) +
    _sine(f * 3, t) / 3 +
    _sine(f * 5, t) / 5 +
    _sine(f * 7, t) / 7;

/// Triangle wave from its first three odd harmonics.
double _triangleTimbre(double f, double t) =>
    _sine(f, t) - _sine(f * 3, t) / 9 + _sine(f * 5, t) / 25;

/// Music box tine: inharmonic partials that fade quickly.
double _bellTimbre(double f, double t) =>
    _sine(f, t) +
    0.35 * math.exp(-t * 6) * _sine(f * 2.76, t) +
    0.15 * math.exp(-t * 10) * _sine(f * 5.4, t);

/// Soft kick: a sine that drops quickly in pitch; [f] is where it ends.
double _kickTimbre(double f, double t) {
  const drop = 40.0;
  const speed = 30.0;
  final phase = f * t + drop / speed * (1 - math.exp(-t * speed));
  return math.sin(2 * math.pi * phase);
}

// Note helpers.

/// Every note of each chord in [chords], held for [beats] beats, one
/// chord after another.
List<_Note> _chords(List<List<int>> chords, double beats) => [
  for (final (i, chord) in chords.indexed)
    for (final midi in chord) _Note(i * beats, beats, midi),
];

/// Notes given as (beat, beats, midi).
List<_Note> _line(List<(double, double, int)> notes) => [
  for (final (beat, beats, midi) in notes) _Note(beat, beats, midi),
];

/// Eighth notes over [chords] (one per bar), picking chord notes in
/// [pattern] order, [octaves] octaves up.
List<_Note> _arpeggio(List<List<int>> chords, List<int> pattern, int octaves) {
  const eighth = 0.5;
  return [
    for (final (bar, chord) in chords.indexed)
      for (final (step, index) in pattern.indexed)
        _Note(
          bar * _beatsPerBar + step * eighth,
          eighth,
          chord[index] + octaves * _semitonesPerOctave,
        ),
  ];
}

/// The same [midi] note on [beats] of every one of [bars] bars.
List<_Note> _everyBar(
  int bars,
  List<double> beats,
  int midi,
  double length,
) => [
  for (var bar = 0; bar < bars; bar++)
    for (final beat in beats) _Note(bar * _beatsPerBar + beat, length, midi),
];

// Scores.

_Score _scoreFor(MusicTrack track) => switch (track) {
  MusicTrack.softPad => _softPad(),
  MusicTrack.lofiPluck => _lofiPluck(),
  MusicTrack.gentleChip => _gentleChip(),
  MusicTrack.nightBells => _nightBells(),
};

/// C major 7, A minor 7, F major 7, G6: one slow chord per bar.
_Score _softPad() => _Score(
  bpm: 60,
  bars: 4,
  cutoff: 1800,
  layers: [
    _Layer(
      _padTimbre,
      const _Shape(attack: 1.2, decay: 0, release: 2),
      0.22,
      _chords([
        [48, 55, 59, 64],
        [45, 52, 55, 60],
        [41, 48, 52, 57],
        [43, 50, 55, 59],
      ], 4),
    ),
    _Layer(
      _softTimbre,
      const _Shape(attack: 0.6, decay: 0, release: 1.5),
      0.3,
      _chords([
        [36],
        [33],
        [29],
        [31],
      ], 4),
    ),
    _Layer(
      _softTimbre,
      const _Shape(attack: 0.4, decay: 0.3, release: 1.5),
      0.16,
      _line([(1, 2.5, 76), (5, 2.5, 72), (9, 2.5, 69), (13, 2.5, 71)]),
    ),
  ],
);

/// D minor 7, G7, C major 7, A minor 7 as plucked eighths, a round bass
/// and a soft kick.
_Score _lofiPluck() {
  const chords = [
    [50, 53, 57, 60],
    [43, 47, 50, 53],
    [48, 52, 55, 59],
    [45, 48, 52, 55],
  ];
  return _Score(
    bpm: 72,
    bars: 4,
    cutoff: 2200,
    layers: [
      _Layer(
        _pluckTimbre,
        const _Shape(attack: 0.004, decay: 3.5, release: 0.25),
        0.3,
        _arpeggio(chords, const [0, 1, 2, 3, 2, 1, 2, 1], 1),
      ),
      _Layer(
        _softTimbre,
        const _Shape(attack: 0.01, decay: 1.2, release: 0.2),
        0.45,
        [
          for (final (bar, chord) in chords.indexed) ...[
            _Note(bar * 4.0, 1.5, chord.first - 12),
            _Note(bar * 4.0 + 2.5, 1, chord.first - 12),
          ],
        ],
      ),
      _Layer(
        _kickTimbre,
        const _Shape(attack: 0.002, decay: 9, release: 0.1),
        0.35,
        _everyBar(4, const [0, 2], 0, 0.3),
      ),
    ],
  );
}

/// A minor pentatonic tune on a soft square, over a triangle bass.
_Score _gentleChip() {
  const roots = [45, 41, 48, 43]; // A, F, C, G
  const bassSteps = [0, 7, 12, 7];
  return _Score(
    bpm: 84,
    bars: 4,
    cutoff: 3000,
    layers: [
      _Layer(
        _squareTimbre,
        const _Shape(attack: 0.01, decay: 1.2, release: 0.08),
        0.16,
        _line([
          (0, 1, 69), (1, 0.5, 72), (1.5, 0.5, 74), (2, 1.5, 76), //
          (4, 1, 74), (5, 1, 72), (6, 2, 69), //
          (8, 1, 67), (9, 0.5, 69), (9.5, 0.5, 72), (10, 1.5, 74), //
          (12, 1, 72), (13, 1, 69), (14, 1.5, 64),
        ]),
      ),
      _Layer(
        _triangleTimbre,
        const _Shape(attack: 0.01, decay: 1.5, release: 0.06),
        0.3,
        [
          for (final (bar, root) in roots.indexed)
            for (final (beat, step) in bassSteps.indexed)
              _Note(bar * 4.0 + beat, 0.9, root + step),
        ],
      ),
    ],
  );
}

/// An F major pentatonic music box over a quiet pad.
_Score _nightBells() => _Score(
  bpm: 66,
  bars: 4,
  cutoff: 3500,
  layers: [
    _Layer(
      _bellTimbre,
      const _Shape(attack: 0.003, decay: 1.6, release: 0.4),
      0.25,
      _line([
        (0, 1, 77), (1, 1, 81), (2, 2, 84), //
        (4, 1, 81), (5, 1, 79), (6, 2, 77), //
        (8, 1, 74), (9, 1, 77), (10, 2, 79), //
        (12, 1, 77), (13, 1, 74), (14, 2, 72),
      ]),
    ),
    _Layer(
      _padTimbre,
      const _Shape(attack: 1.5, decay: 0, release: 2),
      0.12,
      _chords([
        [53, 57, 60],
        [50, 53, 57],
        [46, 50, 53],
        [48, 52, 55],
      ], 4),
    ),
  ],
);
