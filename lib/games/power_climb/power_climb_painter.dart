import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show FontWeight, TextDirection, TextPainter, TextSpan, TextStyle;

import '../../ui/app_theme.dart';
import 'power_climb_game.dart';
import 'power_climb_model.dart';

/// Draws Power Climb: glass towers of rooms on a ground strip, bridges
/// between them, little foes, items and the boss, and the hero with its
/// power over its head.
class PowerClimbPainter {
  static const Color gold = Color(0xFFFFD36E);
  static const Color _hero = AppColors.accentMint;
  static const Color _band = AppColors.accentLavender;
  static const Color _plank = Color(0x55C9B8FF);
  static const Color _good = Color(0xFF6FE3B4);
  static const Color _eye = Color(0xFF14121F);

  /// Color of a foe: a theme color picked by its power. Bosses are red.
  static Color foeColor(List<Color> palette, ClimbRoom room) =>
      room.kind == RoomKind.boss
      ? AppColors.danger
      : palette[(room.value * 7 + 3) % min(6, palette.length)];

  final Map<String, TextPainter> _texts = {};
  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
  final Paint _layer = Paint();

  TextPainter _text(String value, double size, Color color) {
    final key = '$value|${size.toStringAsFixed(1)}|${color.toARGB32()}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 120) _texts.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return _texts[key] = painter;
  }

  void _center(Canvas canvas, TextPainter text, Offset at) {
    text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
  }

  void render(Canvas canvas, PowerClimbGame game) {
    _renderGround(canvas, game);
    _renderTowers(canvas, game);
    _renderBridges(canvas, game);
    for (var i = 0; i < game.level.size; i++) {
      _renderRoom(canvas, game, i);
    }
    _renderAbsorb(canvas, game);
    _renderHero(canvas, game);
    _renderSparks(canvas, game);
    _renderPops(canvas, game);
  }

  void _renderGround(Canvas canvas, PowerClimbGame game) {
    final level = game.level;
    final first = game.roomRect(level.indexOf(0, 0));
    final last = game.roomRect(level.indexOf(level.towers - 1, 0));
    final strip = Rect.fromLTRB(
      min(first.left, game.startSpot.dx - 40) - 12,
      game.groundY + 2,
      max(last.right, game.startSpot.dx + 40) + 12,
      game.groundY + 14,
    );
    _fill.color = AppColors.glassStrong;
    canvas.drawRRect(
      RRect.fromRectAndRadius(strip, const Radius.circular(AppRadii.pill)),
      _fill,
    );
  }

  void _renderTowers(Canvas canvas, PowerClimbGame game) {
    final level = game.level;
    for (var t = 0; t < level.towers; t++) {
      final bottom = game.roomRect(level.indexOf(t, 0));
      final top = game.roomRect(level.indexOf(t, level.floors - 1));
      final body = Rect.fromLTRB(
        bottom.left,
        top.top,
        bottom.right,
        bottom.bottom,
      ).inflate(3);
      final panel = RRect.fromRectAndRadius(body, const Radius.circular(14));
      _fill.color = AppColors.glassFill;
      canvas.drawRRect(panel, _fill);
      _stroke
        ..color = AppColors.glassBorder
        ..strokeWidth = 1;
      canvas.drawRRect(panel, _stroke);
      // A pointed roof; the boss tower gets a red one.
      final boss = t == level.towers - 1;
      final roofH = min(26.0, game.roomH * 0.35);
      final roof = Path()
        ..moveTo(body.left + 6, body.top)
        ..lineTo(body.center.dx, body.top - roofH)
        ..lineTo(body.right - 6, body.top)
        ..close();
      _fill.color = (boss ? AppColors.danger : AppColors.accentLavender)
          .withValues(alpha: 0.35);
      canvas.drawPath(roof, _fill);
    }
  }

  void _renderBridges(Canvas canvas, PowerClimbGame game) {
    final level = game.level;
    for (var t = 0; t < level.bridges.length; t++) {
      for (final f in level.bridges[t]) {
        final a = game.roomRect(level.indexOf(t, f));
        final b = game.roomRect(level.indexOf(t + 1, f));
        final y = a.top + a.height * 0.8;
        final plank = Rect.fromLTRB(a.right - 4, y, b.left + 4, y + 6);
        _fill.color = _plank;
        canvas.drawRRect(
          RRect.fromRectAndRadius(plank, const Radius.circular(3)),
          _fill,
        );
        _stroke
          ..color = _plank
          ..strokeWidth = 1.5;
        canvas.drawLine(
          Offset(plank.left, y - a.height * 0.25),
          Offset(plank.right, y - a.height * 0.25),
          _stroke,
        );
        for (var k = 0; k <= 2; k++) {
          final x = plank.left + plank.width * k / 2;
          canvas.drawLine(
            Offset(x, y),
            Offset(x, y - a.height * 0.25),
            _stroke,
          );
        }
      }
    }
  }

  /// Outline color of a room in reach.
  Color _reachColor(PowerClimbGame game, int i) {
    final room = game.level.rooms[i];
    if (room.kind == RoomKind.door && game.run.keys == 0) {
      return AppColors.textMuted;
    }
    if (!game.hints) return AppColors.accentLavender;
    final safe = room.apply(game.run.power) != null;
    if (room.isFoe || room.kind == RoomKind.trap) {
      return safe ? _good : AppColors.danger;
    }
    return AppColors.accentLavender;
  }

  void _renderRoom(Canvas canvas, PowerClimbGame game, int i) {
    final run = game.run;
    var rect = game.roomRect(i).deflate(4);
    if (game.wiggleRoom == i && game.wiggle > 0) {
      rect = rect.shift(Offset(sin(game.clock * 60) * 4 * game.wiggle, 0));
    }
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(10));
    final cleared = run.cleared[i];
    final reach = !run.over && run.reachable(i);
    _fill.color = cleared ? AppColors.glassFillLow : AppColors.well;
    canvas.drawRRect(rrect, _fill);
    if (reach) {
      final color = _reachColor(game, i);
      final beat = 0.5 + 0.5 * sin(game.clock * 4);
      _glow.color = color.withValues(alpha: 0.18 + 0.12 * beat);
      canvas.drawRRect(rrect, _glow);
      _stroke
        ..color = color.withValues(alpha: 0.75 + 0.25 * beat)
        ..strokeWidth = 2.5;
      canvas.drawRRect(rrect, _stroke);
    }
    if (cleared) return;
    final dim = !reach;
    if (dim) {
      canvas.saveLayer(
        rect.inflate(4),
        _layer..color = const Color(0x73000000),
      );
    }
    _renderContent(canvas, game, game.level.rooms[i], rect, 1, rect.center);
    if (dim) canvas.restore();
  }

  /// Draws what a room holds, [scale]d around [at].
  void _renderContent(
    Canvas canvas,
    PowerClimbGame game,
    ClimbRoom room,
    Rect rect,
    double scale,
    Offset at,
  ) {
    final unit = min(rect.width, rect.height);
    final iconAt = at + Offset(0, -rect.height * 0.12 * scale);
    final labelAt = at + Offset(0, rect.height * 0.28 * scale);
    final s = unit * 0.2 * scale;
    switch (room.kind) {
      case RoomKind.foe:
        _renderFoe(canvas, iconAt, s, foeColor(game.setup.style.palette, room));
      case RoomKind.boss:
        _renderBoss(canvas, iconAt, s * 1.2);
      case RoomKind.potion:
        _renderPotion(canvas, iconAt, s);
      case RoomKind.scroll:
        _renderScroll(canvas, iconAt, s);
      case RoomKind.trap:
        _renderSpikes(canvas, iconAt, s);
      case RoomKind.curse:
        _renderMoon(canvas, iconAt, s);
      case RoomKind.key:
        _renderKey(canvas, at, s * 1.3);
      case RoomKind.door:
        _renderLock(canvas, at, s * 1.3, open: game.run.keys > 0);
    }
    final label = room.label;
    if (label.isEmpty) return;
    final color = switch (room.kind) {
      RoomKind.potion => _good,
      RoomKind.scroll => gold,
      RoomKind.trap || RoomKind.boss => AppColors.danger,
      RoomKind.curse => AppColors.accentLavender,
      _ => AppColors.text,
    };
    var size = unit * 0.27 * scale;
    var text = _text(label, size, color);
    if (text.width > rect.width * 0.9) {
      size *= rect.width * 0.9 / text.width;
      text = _text(label, size, color);
    }
    _center(canvas, text, labelAt);
  }

  /// A round flask with a short neck.
  void _renderPotion(Canvas canvas, Offset at, double r) {
    if (r < 0.5) return;
    _fill.color = _good;
    canvas.drawCircle(at + Offset(0, r * 0.25), r * 0.8, _fill);
    canvas.drawRect(
      Rect.fromCenter(
        center: at - Offset(0, r * 0.6),
        width: r * 0.55,
        height: r * 0.7,
      ),
      _fill,
    );
    _fill.color = AppColors.text.withValues(alpha: 0.6);
    canvas.drawCircle(at + Offset(-r * 0.25, r * 0.05), r * 0.18, _fill);
  }

  /// A rolled scroll.
  void _renderScroll(Canvas canvas, Offset at, double r) {
    if (r < 0.5) return;
    _fill.color = gold;
    canvas.drawRect(
      Rect.fromCenter(center: at, width: r * 1.6, height: r * 1.5),
      _fill,
    );
    for (final side in [-1.0, 1.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: at + Offset(0, side * r * 0.8),
            width: r * 2.1,
            height: r * 0.4,
          ),
          Radius.circular(r * 0.2),
        ),
        _fill,
      );
    }
    _stroke
      ..color = _eye.withValues(alpha: 0.5)
      ..strokeWidth = max(1, r * 0.12);
    for (final y in [-0.25, 0.15]) {
      canvas.drawLine(
        at + Offset(-r * 0.5, r * y),
        at + Offset(r * 0.5, r * y),
        _stroke,
      );
    }
  }

  /// A crescent moon: the curse.
  void _renderMoon(Canvas canvas, Offset at, double r) {
    if (r < 0.5) return;
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: at, radius: r)),
      Path()..addOval(
        Rect.fromCircle(center: at + Offset(r * 0.5, -r * 0.3), radius: r),
      ),
    );
    _fill.color = AppColors.accentLavender;
    canvas.drawPath(moon, _fill);
  }

  /// A key lying on its side.
  void _renderKey(Canvas canvas, Offset at, double r) {
    if (r < 0.5) return;
    _stroke
      ..color = gold
      ..strokeWidth = max(2, r * 0.3);
    canvas.drawCircle(at - Offset(r * 0.6, 0), r * 0.45, _stroke);
    canvas.drawLine(at - Offset(r * 0.15, 0), at + Offset(r * 1.1, 0), _stroke);
    canvas.drawLine(
      at + Offset(r * 0.8, 0),
      at + Offset(r * 0.8, r * 0.45),
      _stroke,
    );
  }

  /// A padlock, open once a key is held.
  void _renderLock(Canvas canvas, Offset at, double r, {required bool open}) {
    if (r < 0.5) return;
    _stroke
      ..color = gold
      ..strokeWidth = max(2, r * 0.25);
    final lift = open ? r * 0.35 : 0.0;
    canvas.drawArc(
      Rect.fromCircle(center: at - Offset(0, r * 0.3 + lift), radius: r * 0.5),
      pi,
      pi,
      false,
      _stroke,
    );
    _fill.color = gold;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: at + Offset(0, r * 0.3),
          width: r * 1.5,
          height: r * 1.1,
        ),
        Radius.circular(r * 0.2),
      ),
      _fill,
    );
    _fill.color = _eye;
    canvas.drawCircle(at + Offset(0, r * 0.25), r * 0.17, _fill);
  }

  /// A round little foe with two eyes and a frown.
  void _renderFoe(Canvas canvas, Offset at, double r, Color color) {
    if (r < 0.5) return;
    _fill.color = color;
    canvas.drawCircle(at + Offset(-r * 0.6, -r * 0.75), r * 0.32, _fill);
    canvas.drawCircle(at + Offset(r * 0.6, -r * 0.75), r * 0.32, _fill);
    canvas.drawOval(
      Rect.fromCenter(center: at, width: r * 2.2, height: r * 1.9),
      _fill,
    );
    _eyes(canvas, at, r, angry: true);
  }

  /// The boss: a bigger foe with horns and a crown.
  void _renderBoss(Canvas canvas, Offset at, double r) {
    if (r < 0.5) return;
    _fill.color = AppColors.danger;
    for (final side in [-1.0, 1.0]) {
      final horn = Path()
        ..moveTo(at.dx + side * r * 0.5, at.dy - r * 0.6)
        ..lineTo(at.dx + side * r * 1.15, at.dy - r * 1.35)
        ..lineTo(at.dx + side * r * 0.95, at.dy - r * 0.3)
        ..close();
      canvas.drawPath(horn, _fill);
    }
    canvas.drawOval(
      Rect.fromCenter(center: at, width: r * 2.3, height: r * 2),
      _fill,
    );
    _fill.color = gold;
    final crown = Path()
      ..moveTo(at.dx - r * 0.5, at.dy - r * 0.85)
      ..lineTo(at.dx - r * 0.55, at.dy - r * 1.35)
      ..lineTo(at.dx - r * 0.2, at.dy - r * 1.05)
      ..lineTo(at.dx, at.dy - r * 1.45)
      ..lineTo(at.dx + r * 0.2, at.dy - r * 1.05)
      ..lineTo(at.dx + r * 0.55, at.dy - r * 1.35)
      ..lineTo(at.dx + r * 0.5, at.dy - r * 0.85)
      ..close();
    canvas.drawPath(crown, _fill);
    _eyes(canvas, at, r, angry: true);
  }

  void _eyes(Canvas canvas, Offset at, double r, {required bool angry}) {
    for (final side in [-1.0, 1.0]) {
      final eye = at + Offset(side * r * 0.4, -r * 0.1);
      _fill.color = AppColors.text;
      canvas.drawCircle(eye, r * 0.28, _fill);
      _fill.color = _eye;
      canvas.drawCircle(eye + Offset(0, r * 0.06), r * 0.14, _fill);
      if (angry) {
        _stroke
          ..color = _eye
          ..strokeWidth = max(1, r * 0.14);
        canvas.drawLine(
          eye + Offset(-side * r * 0.3, -r * 0.42),
          eye + Offset(side * r * 0.25, -r * 0.25),
          _stroke,
        );
      }
    }
  }

  void _renderSpikes(Canvas canvas, Offset at, double r) {
    if (r < 0.5) return;
    _fill.color = AppColors.danger;
    final path = Path();
    for (var k = -1; k <= 1; k++) {
      final x = at.dx + k * r * 0.8;
      path
        ..moveTo(x - r * 0.45, at.dy + r * 0.7)
        ..lineTo(x, at.dy - r * (k == 0 ? 0.9 : 0.5))
        ..lineTo(x + r * 0.45, at.dy + r * 0.7)
        ..close();
    }
    canvas.drawPath(path, _fill);
  }

  /// The beaten foe or item shrinks and flies into the hero.
  void _renderAbsorb(Canvas canvas, PowerClimbGame game) {
    final room = game.absorbRoom;
    if (room == null || game.absorb >= 1) return;
    final t = game.absorb;
    final rect = game.roomRect(room).deflate(4);
    final at = Offset.lerp(rect.center, game.heroAt, t * t)!;
    _renderContent(canvas, game, game.level.rooms[room], rect, 1 - t, at);
  }

  void _renderHero(Canvas canvas, PowerClimbGame game) {
    final at = game.heroAt;
    final r = min(18.0, game.roomH * 0.19) * (1 + 0.3 * sin(game.pulse * pi));
    final body = Color.lerp(_hero, AppColors.danger, game.hurt)!;
    _glow.color = body.withValues(alpha: 0.35 + 0.4 * game.pulse);
    canvas.drawCircle(at, r * 1.3, _glow);
    _fill.color = body;
    canvas.drawCircle(at, r, _fill);
    // Headband with a little tail that flaps on a hop.
    _stroke
      ..color = _band
      ..strokeWidth = max(2, r * 0.28);
    canvas.drawArc(
      Rect.fromCircle(center: at, radius: r * 0.9),
      pi * 1.12,
      pi * 0.76,
      false,
      _stroke,
    );
    final flap = sin(game.clock * 10) * r * 0.2;
    canvas.drawLine(
      at + Offset(-r * 0.8, -r * 0.45),
      at + Offset(-r * 1.4, -r * 0.2 + flap),
      _stroke,
    );
    _eyes(canvas, at + Offset(r * 0.1, r * 0.15), r * 0.8, angry: false);

    final label = '${game.shownPower}';
    final size = 15 + 6 * game.pulse;
    final text = _text(label, size, AppColors.textOnAccent);
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: at - Offset(0, r + 16),
        width: text.width + 14,
        height: text.height + 2,
      ),
      const Radius.circular(AppRadii.pill),
    );
    _fill.color = Color.lerp(_hero, AppColors.danger, game.hurt)!;
    canvas.drawRRect(pill, _fill);
    _center(canvas, text, pill.center);
  }

  void _renderSparks(Canvas canvas, PowerClimbGame game) {
    for (final spark in game.sparks) {
      final life = 1 - spark.age / PowerClimbGame.sparkLife;
      _fill.color = spark.color.withValues(alpha: life.clamp(0.0, 1.0));
      canvas.drawCircle(spark.at, 2 + 2 * life, _fill);
    }
  }

  void _renderPops(Canvas canvas, PowerClimbGame game) {
    for (final pop in game.pops) {
      final t = pop.age / PowerClimbGame.popLife;
      final alpha = (1 - t).clamp(0.0, 1.0);
      final grow = t < 0.15 ? 0.7 + 2 * t : 1.0;
      final text = _text(
        pop.text,
        (20 * grow).roundToDouble(),
        pop.color.withValues(alpha: alpha),
      );
      _center(canvas, text, pop.at - Offset(0, 40 * t));
    }
  }
}
