part of 'color_flow_game.dart';

enum _Phase { rising, looping, falling }

class _Particle {
  _Particle({
    required this.along,
    required this.lateral,
    required this.delay,
    required this.rotation,
    required this.color,
  });

  /// Offset behind the block head, along the path.
  final double along;

  /// Offset to the side of the path.
  final double lateral;

  /// Start delay for rise and fall, in seconds.
  final double delay;
  final double rotation;
  final int color;

  /// Start point of the current rise or fall.
  Offset from = Offset.zero;

  /// End point of a fall, inside the target slot.
  Offset to = Offset.zero;
}

class _FlyingBlock {
  _FlyingBlock({
    required this.color,
    required this.source,
    required this.distance,
    required this.checkOffset,
    required this.particles,
    required this.phaseDelay,
  });

  final int color;
  final int source;

  /// Head position along the loop path (unwrapped, grows forever).
  double distance;

  /// Added to [distance] for drop checks, so every block of one run checks
  /// tubes in the same order as the solver, starting at the source.
  final double checkOffset;
  final List<_Particle> particles;
  final double phaseDelay;

  _Phase phase = _Phase.rising;
  double phaseTime = 0;

  /// The first block of a tap: plays the whoosh when it reaches the loop.
  bool whooshOnLoop = false;

  /// Rush: a new block. It drops into the first tube with room.
  bool spawned = false;

  /// Rush: a locked new block. Its color stays hidden.
  bool locked = false;
  int target = -1;

  /// Checkpoint value at the last board change. Used for stuck detection.
  double lapMark = 0;

  double get checkpoint => distance + checkOffset;
}

class _Sparkle {
  _Sparkle(this.position, this.velocity, this.color);

  Offset position;
  Offset velocity;
  final Color color;
  double life = 1;
}

/// The board at a moment when no blocks were moving, for [saveState].
class _Snapshot {
  _Snapshot({
    required this.board,
    required this.loop,
    required this.taps,
    required this.movesLeft,
  });

  final Board board;

  /// Blocks still to put on the loop (belt-full start only).
  final List<int> loop;
  final int taps;
  final int movesLeft;
}

const double _slideDelay = 0.06;
const double _slideDuration = 0.35;
const double _comboWindow = 2;
const double _comboLabelDuration = 1;
const Color _hiddenColor = Color(0xFF3A3F4B);
const Color _lockedColor = Color(0xFF7D8494);
const List<Color> _rainbowColors = [
  Color(0xFFFF5A5F),
  Color(0xFFFFB347),
  Color(0xFFFFE066),
  Color(0xFF5BE38C),
  Color(0xFF4DA8FF),
  Color(0xFFB57BFF),
  Color(0xFFFF5A5F),
];
const List<double> _rainbowStops = [0, 1 / 6, 2 / 6, 3 / 6, 4 / 6, 5 / 6, 1];
const double _blockLength = 46;
const double _blockGap = 10;
const double _channelWidth = 26;
const double _riseDuration = 0.35;
const double _fallDuration = 0.45;
const int _particlesPerBlock = 40;
const double _particleSize = 6;
const double _spriteSize = 16;
const double _shakeDuration = 0.35;

/// Widest sideways swing of a shaking tube, in px; smaller with reduced
/// motion.
const double _shakeSwing = 7;
const double _reducedShakeSwing = 2;
const double _pulseDuration = 0.8;
const double _arrowSpacing = 64;
const double _tubePad = 6;

/// Rush: seconds between a tube bursting and its blocks vanishing.
const double _clearDelay = 0.5;
