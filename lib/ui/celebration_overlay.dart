import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../celebration.dart';
import 'app_theme.dart';
import 'glass_page.dart' show starColor;

/// How long a celebration plays.
const Duration celebrationDuration = Duration(milliseconds: 2200);

/// Plays [celebration] once over its whole box. Touches pass through.
///
/// Draws nothing for [Celebration.standard]. With reduced motion
/// (MediaQuery.disableAnimations, which MotionScope sets from the Reduce
/// motion setting) it draws nothing too, or one still
/// frame when [stillWhenReduced] is set (for previews).
class CelebrationOverlay extends StatefulWidget {
  const CelebrationOverlay({
    super.key,
    required this.celebration,
    this.stillWhenReduced = false,
  });

  final Celebration celebration;
  final bool stillWhenReduced;

  @override
  State<CelebrationOverlay> createState() => _CelebrationOverlayState();
}

class _CelebrationOverlayState extends State<CelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: celebrationDuration,
  );
  bool _started = false;

  /// Time of the still frame shown with reduced motion.
  static const double _stillTime = 0.35;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      _controller.value = _stillTime;
    } else if (!_started) {
      _started = true;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.celebration == Celebration.standard ||
        (reduced && !widget.stillWhenReduced)) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          key: const ValueKey('celebration-paint'),
          size: Size.infinite,
          painter: _CelebrationPainter(
            widget.celebration,
            _controller,
            _particlesFor(widget.celebration),
          ),
        ),
      ),
    );
  }
}

/// One particle, in box fractions (x, y) and plain random values.
class _Particle {
  _Particle(math.Random r, List<Color> colors)
    : x = r.nextDouble(),
      y = r.nextDouble(),
      speed = r.nextDouble(),
      size = r.nextDouble(),
      phase = r.nextDouble() * 2 * math.pi,
      delay = r.nextDouble(),
      color = colors[r.nextInt(colors.length)];

  final double x;
  final double y;
  final double speed;
  final double size;
  final double phase;
  final double delay;
  final Color color;
}

const List<Color> _gold = [
  Color(0xFFFFD54F),
  Color(0xFFFFC107),
  Color(0xFFFFE9A8),
  Color(0xFFFFB300),
];

const List<Color> _starColors = [
  Color(0xFFFFE082),
  Color(0xFFFFFFFF),
  starColor,
];

const List<Color> _bubbleColors = [
  AppColors.accentMint,
  AppColors.accentLavender,
  Color(0xFFA8D1FF),
];

final Map<Celebration, List<_Particle>> _particleCache = {};

/// The same particles every time, so the effect looks designed.
List<_Particle> _particlesFor(Celebration celebration) =>
    _particleCache.putIfAbsent(celebration, () {
      final random = math.Random(celebration.index + 7);
      final (count, colors) = switch (celebration) {
        Celebration.standard => (0, AppColors.blocks),
        Celebration.confetti => (60, AppColors.blocks),
        Celebration.fireworks => (4 * _sparksPerBurst, AppColors.blocks),
        Celebration.starShower => (30, _starColors),
        Celebration.bubbles => (32, _bubbleColors),
        Celebration.goldenRain => (90, _gold),
      };
      return [for (var i = 0; i < count; i++) _Particle(random, colors)];
    });

const int _sparksPerBurst = 22;

/// Draws one frame of a celebration at the animation's value (0..1).
class _CelebrationPainter extends CustomPainter {
  _CelebrationPainter(this.celebration, this.time, this._particles)
    : super(repaint: time);

  final Celebration celebration;
  final Animation<double> time;
  final List<_Particle> _particles;

  final Paint _paint = Paint();

  static final Path _star = _starPath();

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    if (t >= 1 || size.isEmpty) return;
    // Everything fades out over the last 15%.
    final fade = 1 - Curves.easeIn.transform(((t - 0.85) / 0.15).clamp(0, 1));
    // Particle size in px: smaller in small boxes like previews.
    final unit = (size.shortestSide / 360).clamp(0.45, 1.0);
    switch (celebration) {
      case Celebration.standard:
        return;
      case Celebration.confetti:
        _confetti(canvas, size, t, fade, unit);
      case Celebration.fireworks:
        _fireworks(canvas, size, t, fade, unit);
      case Celebration.starShower:
        _stars(canvas, size, t, fade, unit);
      case Celebration.bubbles:
        _bubbles(canvas, size, t, fade, unit);
      case Celebration.goldenRain:
        _goldenRain(canvas, size, t, fade, unit);
    }
  }

  void _color(Color color, double alpha) {
    _paint.color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
  }

  void _confetti(Canvas canvas, Size size, double t, double fade, double u) {
    _paint.style = PaintingStyle.fill;
    for (final p in _particles) {
      final y = -0.15 - p.y * 0.4 + (0.7 + p.speed * 0.5) * t + 0.5 * t * t;
      final x = p.x + 0.04 * math.sin(p.phase + t * 9);
      final turn = p.phase + t * (6 + p.speed * 8);
      _color(p.color, fade);
      canvas.save();
      canvas.translate(x * size.width, y * size.height);
      canvas.rotate(turn);
      // Flip: the bit shrinks on one axis as it tumbles.
      canvas.scale(1, math.cos(turn * 1.7));
      final w = (5 + p.size * 4) * u;
      canvas.drawRect(Rect.fromLTWH(-w / 2, -w, w, w * 2), _paint);
      canvas.restore();
    }
  }

  void _fireworks(Canvas canvas, Size size, double t, double fade, double u) {
    _paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final reach = size.shortestSide * 0.28;
    for (var burst = 0; burst < 4; burst++) {
      final local = (t - burst * 0.16) / 0.6;
      if (local <= 0 || local >= 1) continue;
      final first = _particles[burst * _sparksPerBurst];
      final center = Offset(
        (0.15 + first.x * 0.7) * size.width,
        (0.12 + first.y * 0.4) * size.height,
      );
      final spread = 1 - math.pow(1 - local, 3).toDouble();
      final alpha = (1 - local) * fade;
      for (var k = 0; k < _sparksPerBurst; k++) {
        final p = _particles[burst * _sparksPerBurst + k];
        final angle = 2 * math.pi * k / _sparksPerBurst + p.phase * 0.05;
        final distance = reach * (0.7 + p.speed * 0.3) * spread;
        final drop = reach * 0.25 * local * local;
        final direction = Offset(math.cos(angle), math.sin(angle));
        final tip = center + direction * distance + Offset(0, drop);
        final tail = center + direction * distance * 0.75 + Offset(0, drop);
        _color(first.color, alpha);
        _paint.strokeWidth = 2.5 * u;
        canvas.drawLine(tail, tip, _paint);
      }
    }
  }

  void _stars(Canvas canvas, Size size, double t, double fade, double u) {
    _paint.style = PaintingStyle.fill;
    for (final p in _particles) {
      final x = p.x * 1.1 - 0.1 + 0.15 * t;
      final y = -0.1 - p.y * 0.5 + (0.9 + p.speed * 0.5) * t;
      final twinkle = 0.6 + 0.4 * math.sin(p.phase + t * 22);
      _color(p.color, twinkle * fade);
      canvas.save();
      canvas.translate(x * size.width, y * size.height);
      canvas.rotate(p.phase + t * 3);
      final scale = (6 + p.size * 7) * u;
      canvas.scale(scale);
      canvas.drawPath(_star, _paint);
      canvas.restore();
    }
  }

  void _bubbles(Canvas canvas, Size size, double t, double fade, double u) {
    for (final p in _particles) {
      final popAt = 0.55 + p.delay * 0.4;
      final rise = (0.8 + p.speed * 0.5) * Curves.easeOut.transform(t);
      final y = 1.08 + p.y * 0.25 - rise;
      final x = p.x + 0.03 * math.sin(p.phase + t * 10);
      final center = Offset(x * size.width, y * size.height);
      final radius = (8 + p.size * 14) * u;
      if (t < popAt) {
        _paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * u;
        _color(p.color, 0.8 * fade);
        canvas.drawCircle(center, radius, _paint);
        _paint.style = PaintingStyle.fill;
        _color(Colors.white, 0.6 * fade);
        canvas.drawCircle(
          center + Offset(-radius * 0.4, -radius * 0.4),
          radius * 0.18,
          _paint,
        );
      } else {
        // Pop: a ring that grows and fades fast.
        final pop = (t - popAt) / 0.08;
        if (pop >= 1) continue;
        _paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * u;
        _color(p.color, (1 - pop) * fade);
        canvas.drawCircle(center, radius * (1 + pop * 0.6), _paint);
      }
    }
  }

  void _goldenRain(Canvas canvas, Size size, double t, double fade, double u) {
    _paint.strokeCap = StrokeCap.round;
    final streaks = _particles.length * 2 ~/ 3;
    for (var i = 0; i < _particles.length; i++) {
      final p = _particles[i];
      if (i < streaks) {
        final y = -0.1 - p.y * 0.8 + (1.2 + p.speed * 0.8) * t;
        final length = (18 + p.size * 26) * u;
        final head = Offset(p.x * size.width, y * size.height);
        _paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1.5 + p.size) * u;
        _color(p.color, 0.85 * fade);
        canvas.drawLine(head - Offset(0, length), head, _paint);
      } else {
        // Glitter: a small cross that flashes once.
        final flash = (t - p.delay * 0.7) / 0.2;
        if (flash <= 0 || flash >= 1) continue;
        final arm = (3 + p.size * 5) * u * math.sin(math.pi * flash);
        final c = Offset(p.x * size.width, p.y * size.height);
        _paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * u;
        _color(Colors.white, fade);
        canvas.drawLine(c - Offset(arm, 0), c + Offset(arm, 0), _paint);
        canvas.drawLine(c - Offset(0, arm), c + Offset(0, arm), _paint);
      }
    }
  }

  static Path _starPath() {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final radius = i.isEven ? 1.0 : 0.45;
      final angle = -math.pi / 2 + i * math.pi / 5;
      final point = Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_CelebrationPainter oldDelegate) =>
      oldDelegate.celebration != celebration || oldDelegate.time != time;
}
