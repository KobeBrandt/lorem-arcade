import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import '../../ui/seat_style.dart';
import 'spoke_model.dart';
import 'spoke_spin_game.dart';

/// Draws Spoke Spin: the glass arena, the moon orbit, the spinning core
/// with its armor, sparks and spokes, the moons, the spoke in the air,
/// the launcher with the quiver and lives, tumbling debris and flashes.
/// Paints and texts are cached.
class SpokePainter {
  /// Rings drawn inside the core, so its turning shows.
  static const int coreRings = 3;

  /// Radial marks drawn inside the core.
  static const int coreMarks = 6;

  /// World radius of the bead at the end of a spoke.
  static const double beadRadius = 0.07;

  /// World size of a spark diamond.
  static const double sparkSize = 0.12;

  /// World width of an armor band.
  static const double armorWidth = 0.14;

  /// Font size of the "Player 1, your shot" line of a duel.
  static const double duelHintSize = 20;

  /// Gap between the lives dots, in logical pixels.
  static const double lifeGap = 14;

  /// Theme color index of the sparks and of the moons.
  static const int sparkColor = 1;
  static const int moonColor = 2;

  final Map<String, TextPainter> _texts = {};

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = AppColors.glassBorder;
  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

  TextPainter _text(String value, double size, Color color) {
    final key = '$value|$size|${color.toARGB32()}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 60) _texts.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return _texts[key] = painter;
  }

  void _centerText(Canvas canvas, TextPainter text, Offset center) {
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
  }

  void render(Canvas canvas, SpokeSpinGame game) {
    final panel = RRect.fromRectAndRadius(
      game.viewRect,
      const Radius.circular(AppRadii.tube),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);
    canvas.save();
    canvas.clipRRect(panel);
    _renderOrbit(canvas, game);
    _renderCore(canvas, game);
    _renderMoons(canvas, game);
    _renderFlight(canvas, game);
    _renderLauncher(canvas, game);
    _renderDebris(canvas, game);
    canvas.restore();
    _renderTexts(canvas, game);
  }

  /// The faint path of the moons.
  void _renderOrbit(Canvas canvas, SpokeSpinGame game) {
    if (game.play.core.moons.isEmpty) return;
    _stroke
      ..strokeWidth = 1
      ..color = AppColors.glassBorder;
    canvas.drawCircle(game.center, moonOrbit * game.scale, _stroke);
  }

  void _renderCore(Canvas canvas, SpokeSpinGame game) {
    final play = game.play;
    final turn = play.rotation;
    final radius = coreRadius * game.scale;
    _renderCoreBody(canvas, game, turn, radius);
    _renderArmor(canvas, game, turn, radius);
    for (final spark in play.sparks) {
      _renderSpark(canvas, game, spark + turn);
    }
    for (var i = 0; i < play.spokes.length; i++) {
      final pinned = i < play.pinnedCount;
      final last = i == play.spokes.length - 1 && !pinned;
      _renderStuck(canvas, game, play.spokes[i] + turn, pinned, last);
    }
  }

  void _renderCoreBody(
    Canvas canvas,
    SpokeSpinGame game,
    double turn,
    double radius,
  ) {
    final glow = 0.25 + 0.5 * game.clearFlash;
    _glow.color = Color.lerp(
      AppColors.accentLavender,
      AppColors.accentMint,
      game.clearFlash,
    )!.withValues(alpha: glow);
    canvas.drawCircle(game.center, radius * 1.08, _glow);
    _fill.shader = Gradient.radial(game.center, radius, const [
      AppColors.bgGlow,
      AppColors.well,
    ]);
    canvas.drawCircle(game.center, radius, _fill);
    _fill.shader = null;
    _stroke
      ..strokeWidth = 1.5
      ..color = AppColors.glassStrong;
    for (var r = 1; r <= coreRings; r++) {
      canvas.drawCircle(game.center, radius * r / (coreRings + 1), _stroke);
    }
    for (var m = 0; m < coreMarks; m++) {
      final a = turn + m * fullTurn / coreMarks;
      canvas.drawLine(
        game.polar(a, coreRadius * 0.3),
        game.polar(a, coreRadius * 0.7),
        _stroke,
      );
    }
    _stroke
      ..strokeWidth = 2
      ..color = AppColors.accentLavender.withValues(alpha: 0.7);
    canvas.drawCircle(game.center, radius, _stroke);
    if (game.missFlash > 0) {
      _stroke
        ..strokeWidth = 4
        ..color = AppColors.danger.withValues(alpha: game.missFlash * 0.8);
      canvas.drawCircle(game.center, radius * 1.04, _stroke);
    }
  }

  void _renderArmor(
    Canvas canvas,
    SpokeSpinGame game,
    double turn,
    double radius,
  ) {
    final rect = Rect.fromCircle(center: game.center, radius: radius);
    for (final arc in game.play.core.armor) {
      _stroke
        ..strokeWidth = armorWidth * game.scale
        ..color = AppColors.danger.withValues(alpha: 0.35);
      canvas.drawArc(
        rect.inflate(3),
        arc.start + turn,
        arc.width,
        false,
        _stroke,
      );
      _stroke
        ..strokeWidth = armorWidth * game.scale * 0.45
        ..color = AppColors.danger;
      canvas.drawArc(rect, arc.start + turn, arc.width, false, _stroke);
    }
  }

  void _renderSpark(Canvas canvas, SpokeSpinGame game, double angle) {
    final pulse = 1 + 0.15 * sin(game.clock * 5);
    final size = sparkSize * game.scale * pulse;
    final at = game.polar(angle, coreRadius + sparkSize);
    final color = game.setup.style.palette[sparkColor];
    final path = Path()
      ..moveTo(at.dx, at.dy - size)
      ..lineTo(at.dx + size * 0.7, at.dy)
      ..lineTo(at.dx, at.dy + size)
      ..lineTo(at.dx - size * 0.7, at.dy)
      ..close();
    _glow.color = color.withValues(alpha: 0.6);
    canvas.drawCircle(at, size, _glow);
    _fill.color = color;
    canvas.drawPath(path, _fill);
  }

  void _renderStuck(
    Canvas canvas,
    SpokeSpinGame game,
    double angle,
    bool pinned,
    bool last,
  ) {
    final color = pinned ? AppColors.accentLavender : AppColors.accentMint;
    final inner = game.polar(angle, coreRadius);
    final outer = game.polar(angle, coreRadius + spokeLength);
    _renderSpoke(canvas, game, inner, outer, color, pinned ? 0.75 : 1);
    if (last && game.stickFlash > 0) {
      _glow.color = AppColors.accentMint.withValues(
        alpha: game.stickFlash * 0.8,
      );
      canvas.drawCircle(inner, 10, _glow);
    }
  }

  /// A spoke from [tip] (in the rim) to [end] (with the bead).
  void _renderSpoke(
    Canvas canvas,
    SpokeSpinGame game,
    Offset tip,
    Offset end,
    Color color,
    double alpha,
  ) {
    _stroke
      ..strokeWidth = max(2, spokeHalfWidth * game.scale)
      ..color = color.withValues(alpha: alpha);
    canvas.drawLine(tip, end, _stroke);
    _glow.color = color.withValues(alpha: 0.35 * alpha);
    canvas.drawCircle(end, beadRadius * game.scale * 1.6, _glow);
    _fill.color = color.withValues(alpha: alpha);
    canvas.drawCircle(end, beadRadius * game.scale, _fill);
  }

  void _renderMoons(Canvas canvas, SpokeSpinGame game) {
    final color = game.setup.style.palette[moonColor];
    for (final moon in game.play.core.moons) {
      final at = game.polar(moon.angleAt(game.play.time), moonOrbit);
      final r = moonRadius * game.scale;
      _glow.color = color.withValues(alpha: 0.5);
      canvas.drawCircle(at, r * 1.2, _glow);
      _fill.color = color;
      canvas.drawCircle(at, r, _fill);
      _fill.color = AppColors.well.withValues(alpha: 0.35);
      canvas.drawCircle(at + Offset(r * 0.3, -r * 0.25), r * 0.3, _fill);
    }
  }

  void _renderFlight(Canvas canvas, SpokeSpinGame game) {
    final flight = game.play.flight;
    if (flight == null) return;
    final tip = flight.tipAt(game.play.time);
    _renderSpoke(
      canvas,
      game,
      game.toScreen(0, tip),
      game.toScreen(0, tip + spokeLength),
      AppColors.accentMint,
      1,
    );
  }

  /// The glass pod at the bottom, the loaded spoke, the quiver count on
  /// the right and the lives on the left.
  void _renderLauncher(Canvas canvas, SpokeSpinGame game) {
    final play = game.play;
    final base = game.toScreen(0, launchY + spokeLength);
    final pod = RRect.fromRectAndRadius(
      Rect.fromCenter(center: base, width: 44, height: 18),
      const Radius.circular(AppRadii.pill),
    );
    canvas.drawRRect(pod, _panelFill);
    canvas.drawRRect(pod, _border);
    if (play.quiver > 0 && play.flight == null) {
      _renderSpoke(
        canvas,
        game,
        game.toScreen(0, launchY),
        game.toScreen(0, launchY + spokeLength),
        _loadedColor(game),
        play.canFire ? 1 : 0.4,
      );
    }
    // A duel has no quiver to count and a single life.
    if (game.duelStarter != null) return;
    _centerText(
      canvas,
      _text('×${play.quiver}', 18, AppColors.text),
      base + const Offset(56, -14),
    );
    if (!play.zen) {
      _renderLives(canvas, base + const Offset(-56, -14), play.lives);
    }
  }

  /// The loaded spoke: mint, or in a duel the color of the player whose
  /// shot it is.
  Color _loadedColor(SpokeSpinGame game) {
    final turn = game.shooter;
    return turn == null ? AppColors.accentMint : seatColor(turn);
  }

  void _renderLives(Canvas canvas, Offset center, int lives) {
    for (var i = 0; i < startLives; i++) {
      final at = center + Offset((i - 1) * lifeGap, 0);
      if (i < lives) {
        _fill.color = AppColors.danger;
        canvas.drawCircle(at, 4.5, _fill);
      } else {
        _stroke
          ..strokeWidth = 1.5
          ..color = AppColors.glassBorder;
        canvas.drawCircle(at, 4.5, _stroke);
      }
    }
  }

  void _renderDebris(Canvas canvas, SpokeSpinGame game) {
    for (final d in game.debris) {
      final half = Offset(sin(d.angle), cos(d.angle)) * (spokeLength / 2);
      final a = d.position - half;
      final b = d.position + half;
      _renderSpoke(
        canvas,
        game,
        game.toScreen(a.dx, a.dy),
        game.toScreen(b.dx, b.dy),
        AppColors.danger,
        d.life.clamp(0.0, 1.0),
      );
    }
  }

  void _renderTexts(Canvas canvas, SpokeSpinGame game) {
    final top = game.viewRect.top + 22;
    final hint = game.hint;
    if (hint.isNotEmpty) {
      final turn = game.shooter;
      _centerText(
        canvas,
        turn == null
            ? _text(hint, 15, AppColors.textMuted)
            : _text(hint, duelHintSize, seatColor(turn)),
        Offset(game.viewRect.center.dx, top),
      );
    }
    if (game.endless && game.play.pause > 0) {
      _centerText(
        canvas,
        _text('Core ${game.play.score} cleared', 26, AppColors.text),
        Offset(game.viewRect.center.dx, top + 36),
      );
    }
  }
}
