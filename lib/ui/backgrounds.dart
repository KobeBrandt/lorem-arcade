import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:material_ui/material_ui.dart';

import '../settings.dart';
import 'app_theme.dart';

/// Gives every [GlowBackground] below it the player's chosen
/// [BackgroundTheme]. Without a scope, backgrounds draw the default glow.
class BackgroundScope extends InheritedNotifier<Settings> {
  const BackgroundScope({
    super.key,
    required Settings settings,
    required this.stars,
    required super.child,
  }) : super(notifier: settings);

  /// Current total stars (read when a background builds).
  final int Function() stars;

  /// The background to draw below [context], registering for changes.
  static BackgroundTheme of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<BackgroundScope>();
    final settings = scope?.notifier;
    if (scope == null || settings == null) return BackgroundTheme.standard;
    return settings.background(scope.stars());
  }
}

/// Draws [theme] full screen. Animated themes move only when [animate] is
/// on and reduced motion is off (MediaQuery.disableAnimations, which
/// MotionScope sets from the Reduce motion setting).
class AppBackground extends StatefulWidget {
  const AppBackground({super.key, required this.theme, this.animate = true});

  final BackgroundTheme theme;
  final bool animate;

  @override
  State<AppBackground> createState() => _AppBackgroundState();
}

class _AppBackgroundState extends State<AppBackground>
    with SingleTickerProviderStateMixin {
  /// One loop of the slowest drift.
  static const Duration _loop = Duration(seconds: 90);

  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: _loop,
  );
  _ParticlePainter? _particles;
  BackgroundTheme? _particlesFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncClock();
  }

  @override
  void didUpdateWidget(AppBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncClock();
  }

  bool get _moves {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return widget.animate && !reduce && _particleSpec(widget.theme) != null;
  }

  void _syncClock() {
    if (_moves) {
      if (!_clock.isAnimating) _clock.repeat();
    } else if (_clock.isAnimating) {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// The particle painter for the current theme, made once per theme so
  /// frames reuse its buffers.
  _ParticlePainter? _painterFor(BackgroundTheme theme) {
    if (_particlesFor != theme) {
      final spec = _particleSpec(theme);
      _particles = spec == null ? null : _ParticlePainter(spec, _clock);
      _particlesFor = theme;
    }
    return _particles;
  }

  @override
  Widget build(BuildContext context) {
    final particles = _painterFor(widget.theme);
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        alignment: Alignment.topLeft,
        children: [
          DecoratedBox(decoration: _baseDecoration(widget.theme)),
          ..._overlays(widget.theme),
          if (particles != null) CustomPaint(painter: particles),
        ],
      ),
    );
  }
}

BoxDecoration _baseDecoration(BackgroundTheme theme) => switch (theme) {
  BackgroundTheme.standard => const BoxDecoration(
    gradient: RadialGradient(
      center: Alignment(0, 1.2),
      radius: 1.3,
      colors: [AppColors.bgGlow, AppColors.bgMid, AppColors.bgDeep],
      stops: [0, 0.55, 1],
    ),
  ),
  BackgroundTheme.aurora => const BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF0B2A2A), Color(0xFF0B0F1E), AppColors.bgDeep],
      stops: [0, 0.5, 1],
    ),
  ),
  BackgroundTheme.starfield => const BoxDecoration(
    gradient: RadialGradient(
      center: Alignment(0, -0.4),
      radius: 1.4,
      colors: [Color(0xFF141A3A), Color(0xFF0A0C1C), AppColors.bgDeep],
      stops: [0, 0.6, 1],
    ),
  ),
  BackgroundTheme.deepSea => const BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF0E3A55), Color(0xFF061B2E), Color(0xFF02060D)],
      stops: [0, 0.45, 1],
    ),
  ),
  BackgroundTheme.ember => const BoxDecoration(
    gradient: RadialGradient(
      center: Alignment(0, 1.25),
      radius: 1.35,
      colors: [Color(0xFF5C1E0C), Color(0xFF1F0B0A), AppColors.bgDeep],
      stops: [0, 0.55, 1],
    ),
  ),
  BackgroundTheme.grid => const BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [AppColors.bgDeep, Color(0xFF140E2A), Color(0xFF2A1640)],
      stops: [0, 0.55, 1],
    ),
  ),
};

/// Static extra layers drawn over the base gradient.
List<Widget> _overlays(BackgroundTheme theme) => switch (theme) {
  BackgroundTheme.aurora => const [
    DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-0.7, -0.9),
          radius: 0.9,
          colors: [Color(0x553FE0A0), Color(0x003FE0A0)],
        ),
      ),
    ),
    DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.8, -0.5),
          radius: 0.8,
          colors: [Color(0x447A4BFF), Color(0x007A4BFF)],
        ),
      ),
    ),
  ],
  BackgroundTheme.deepSea => const [
    DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.3, -1.3),
          radius: 1.1,
          colors: [Color(0x3380E0FF), Color(0x0080E0FF)],
        ),
      ),
    ),
  ],
  BackgroundTheme.grid => const [CustomPaint(painter: _GridPainter())],
  _ => const [],
};

/// How a theme's moving dots look and move.
class _ParticleSpec {
  const _ParticleSpec({
    required this.count,
    required this.color,
    required this.seed,
    required this.dx,
    required this.dy,
  });

  final int count;
  final Color color;
  final int seed;

  /// Screen widths / heights moved per loop by the slowest layer (whole
  /// numbers so the loop is seamless).
  final int dx;
  final int dy;
}

_ParticleSpec? _particleSpec(BackgroundTheme theme) => switch (theme) {
  BackgroundTheme.starfield => const _ParticleSpec(
    count: 70,
    color: Color(0xCCFFFFFF),
    seed: 7,
    dx: -1,
    dy: 0,
  ),
  BackgroundTheme.deepSea => const _ParticleSpec(
    count: 26,
    color: Color(0x5599E6FF),
    seed: 11,
    dx: 0,
    dy: -2,
  ),
  BackgroundTheme.ember => const _ParticleSpec(
    count: 36,
    color: Color(0xAAFF9A4A),
    seed: 3,
    dx: 0,
    dy: -4,
  ),
  _ => null,
};

/// Dots in three size layers; nearer (bigger) layers move faster. Point
/// buffers are made once and refilled every frame.
class _ParticlePainter extends CustomPainter {
  _ParticlePainter(this.spec, this.clock) : super(repaint: clock) {
    final random = Random(spec.seed);
    for (var i = 0; i < spec.count; i++) {
      _x[i] = random.nextDouble();
      _y[i] = random.nextDouble();
    }
    for (var layer = 0; layer < _layers; layer++) {
      _points.add(Float32List(2 * _layerCount(layer)));
      _paints.add(
        Paint()
          ..color = spec.color.withValues(
            alpha: spec.color.a * (0.45 + 0.25 * layer),
          )
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.5 + 1.5 * layer,
      );
    }
  }

  static const int _layers = 3;

  final _ParticleSpec spec;
  final Animation<double> clock;
  late final Float32List _x = Float32List(spec.count);
  late final Float32List _y = Float32List(spec.count);
  final List<Float32List> _points = [];
  final List<Paint> _paints = [];

  int _layerCount(int layer) => (spec.count - layer + _layers - 1) ~/ _layers;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    for (var i = 0; i < spec.count; i++) {
      final layer = i % _layers;
      final speed = layer + 1;
      final x = (_x[i] + t * spec.dx * speed) % 1;
      final y = (_y[i] + t * spec.dy * speed) % 1;
      final buffer = _points[layer];
      final at = 2 * (i ~/ _layers);
      buffer[at] = x * size.width;
      buffer[at + 1] = y * size.height;
    }
    for (var layer = 0; layer < _layers; layer++) {
      canvas.drawRawPoints(PointMode.points, _points[layer], _paints[layer]);
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter oldDelegate) => oldDelegate.spec != spec;
}

/// A synthwave floor grid fading toward a horizon.
class _GridPainter extends CustomPainter {
  const _GridPainter();

  static const int _rows = 12;
  static const int _columns = 14;

  @override
  void paint(Canvas canvas, Size size) {
    final horizon = size.height * 0.55;
    final floor = size.height - horizon;
    final mid = size.width / 2;
    final paint = Paint()..strokeWidth = 1;
    for (var i = 1; i <= _rows; i++) {
      final f = i / _rows;
      final y = horizon + floor * f * f;
      paint.color = Color.fromRGBO(201, 184, 255, 0.05 + 0.2 * f);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    paint.color = const Color(0x2EC9B8FF);
    for (var i = -_columns; i <= _columns; i++) {
      final bottomX = mid + i * size.width / _columns * 1.6;
      final topX = mid + i * size.width / _columns * 0.18;
      canvas.drawLine(
        Offset(topX, horizon),
        Offset(bottomX, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) => false;
}
