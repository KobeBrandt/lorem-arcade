import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import 'douse_game.dart';
import 'douse_model.dart';

/// Draws Douse: the glass track with its moving stripes, the gate
/// rows, the enemy fires, the burning fort, the squad as a drop of water,
/// pop-up texts, steam and the banner. Paints and texts are cached.
class DousePainter {
  static const Color waterLight = Color(0xFF9EE6FF);
  static const Color waterMid = Color(0xFF3FA9F5);
  static const Color fireMid = Color(0xFFFF8A2A);
  static const Color fireCore = Color(0xFFFFE07A);

  /// Puffs where water meets fire.
  static const Color steam = Color(0xFFE8F1F8);

  static const Color _gold = Color(0xFFFFD36E);

  final Map<String, TextPainter> _texts = {};

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = AppColors.glassBorder;
  final Paint _fill = Paint();
  final Paint _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

  TextPainter _text(String value, double size, Color color) {
    final key = '$value|$size|${color.toARGB32()}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 80) _texts.clear();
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

  Color _gateColor(RushGate gate) => switch (gate.op) {
    GateOp.add => AppColors.accentMint,
    GateOp.multiply when gate.value >= 3 => _gold,
    GateOp.multiply => AppColors.accentLavender,
    GateOp.subtract || GateOp.divide => AppColors.danger,
  };

  void render(Canvas canvas, DouseGame game) {
    final track = game.trackRect;
    final panel = RRect.fromRectAndRadius(
      track,
      const Radius.circular(AppRadii.tube),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);
    canvas.save();
    canvas.clipRRect(panel);
    _renderStripes(canvas, game);
    _renderRows(canvas, game);
    _renderSquad(canvas, game);
    _renderSparks(canvas, game);
    _renderPops(canvas, game);
    canvas.restore();
    _renderBanner(canvas, game);
  }

  /// Short stripes along both edges that slide by as the squad runs.
  void _renderStripes(Canvas canvas, DouseGame game) {
    final track = game.trackRect;
    final gap = 24 * game.scale;
    final offset = (game.distance * game.scale) % gap;
    _fill.color = AppColors.glassStrong;
    for (var y = track.top - gap + offset; y < track.bottom; y += gap) {
      for (final x in [track.left + 6, track.right - 9]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, 3, gap * 0.45),
            const Radius.circular(2),
          ),
          _fill,
        );
      }
    }
  }

  void _renderRows(Canvas canvas, DouseGame game) {
    final track = game.trackRect;
    for (var i = game.rows.length - 1; i >= 0; i--) {
      final row = game.rows[i];
      final y = game.toScreenY(row.at);
      if (y > track.bottom + 60 || y < track.top - 80) continue;
      switch (row.kind) {
        case RowKind.gates:
          _renderGates(canvas, game, i, row, y);
        case RowKind.enemies:
          if (i < game.nextRow) continue;
          final count = i == game.nextRow && game.fighting
              ? game.foesLeft
              : row.foes;
          _renderFire(
            canvas,
            game,
            Offset(game.toScreenX(trackWidth / 2), y),
            count,
          );
        case RowKind.fort:
          final hp = i == game.nextRow && game.fighting
              ? game.foesLeft
              : (i < game.nextRow ? 0 : row.foes);
          _renderFort(canvas, game, y, hp, row.foes);
      }
    }
  }

  void _renderGates(
    Canvas canvas,
    DouseGame game,
    int index,
    RushRow row,
    double y,
  ) {
    final lanes = row.gates.length;
    final laneWidth = trackWidth / lanes * game.scale;
    final height = 11 * game.scale;
    final passed = index < game.nextRow;
    final pick = game.chosen[index];
    for (var lane = 0; lane < lanes; lane++) {
      final gate = row.gates[lane];
      final color = _gateColor(gate);
      final rect = Rect.fromLTWH(
        game.trackRect.left + lane * laneWidth + 3,
        y - height / 2,
        laneWidth - 6,
        height,
      );
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));
      final dim = passed && pick != lane;
      // The gate the water will take lights up; the others in its row
      // step back a little.
      final next = index == game.nextRow && game.result.value == null;
      final aimed = next && lane == game.aimLane;
      if (aimed) {
        _glow.color = color.withValues(alpha: 0.45);
        canvas.drawRRect(rrect, _glow);
      }
      if (passed && pick == lane && game.flashRow == index) {
        _glow.color = color.withValues(alpha: 0.6 * game.passFlash);
        canvas.drawRRect(rrect, _glow);
      }
      _fill.color = color.withValues(
        alpha: dim ? 0.05 : (aimed ? 0.32 : (next ? 0.1 : 0.18)),
      );
      canvas.drawRRect(rrect, _fill);
      _stroke
        ..color = color.withValues(
          alpha: dim ? 0.2 : (next && !aimed ? 0.5 : 0.85),
        )
        ..strokeWidth = aimed ? 3 : 1.5;
      canvas.drawRRect(rrect, _stroke);
      _stroke.strokeWidth = 1.5;
      final label = _text(
        gate.label,
        min(26.0, 7 * game.scale),
        dim ? AppColors.textMuted : color,
      );
      _centerText(canvas, label, rect.center);
    }
  }

  void _renderFort(Canvas canvas, DouseGame game, double y, int hp, int full) {
    final s = game.scale;
    final center = game.toScreenX(trackWidth / 2);
    final body = Rect.fromCenter(
      center: Offset(center, y - 10 * s),
      width: 64 * s,
      height: 24 * s,
    );
    _fill.color = hp > 0 ? const Color(0xFF2A1A1C) : AppColors.glassFillLow;
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, const Radius.circular(6)),
      _fill,
    );
    // Battlements.
    final tooth = body.width / 9;
    for (var k = 0; k < 9; k += 2) {
      canvas.drawRect(
        Rect.fromLTWH(body.left + k * tooth, body.top - 5 * s, tooth, 5 * s),
        _fill,
      );
    }
    // The fort burns on its walls until it falls; the fire shrinks with
    // its hit points.
    if (hp > 0) {
      final radius = 6 + 8 * hp / max(1, full);
      _renderFire(
        canvas,
        game,
        Offset(center, body.top - 4 * s - radius * s * 0.6),
        max(4, hp),
        radius: radius,
        label: false,
      );
    }
    _stroke.color = hp > 0 ? fireMid : AppColors.glassBorder;
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, const Radius.circular(6)),
      _stroke,
    );
    // Gate of the fort.
    _fill.color = AppColors.well;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromCenter(
          center: Offset(center, body.bottom - 5 * s),
          width: 12 * s,
          height: 10 * s,
        ),
        topLeft: const Radius.circular(8),
        topRight: const Radius.circular(8),
      ),
      _fill,
    );
    // Hit point bar under the fort, facing the squad.
    final bar = Rect.fromLTWH(
      body.left,
      body.bottom + 3 * s,
      body.width,
      4 * s,
    );
    _fill.color = AppColors.glassStrong;
    canvas.drawRRect(
      RRect.fromRectAndRadius(bar, const Radius.circular(4)),
      _fill,
    );
    if (hp > 0 && full > 0) {
      _fill.color = fireMid;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bar.left, bar.top, bar.width * hp / full, bar.height),
          const Radius.circular(4),
        ),
        _fill,
      );
    }
    _centerText(
      canvas,
      _text('$hp', min(22.0, 6 * s), AppColors.text),
      Offset(center, body.center.dy - 2 * s),
    );
  }

  /// Radius in track units of a blob or fire of [count].
  static double sizeFor(int count) => min(18.0, 4 + 1.4 * sqrt(count));

  /// The water: a lane-wide wave that rolls up the track, with a light
  /// crest at the front and a soft wavy back.
  void _renderWater(Canvas canvas, DouseGame game, Offset center) {
    final count = game.squad;
    if (count <= 0) return;
    final s = game.scale;
    final lanes = game.nextGates?.gates.length ?? 2;
    final width = (trackWidth / lanes - 8) * s;
    final height = min(16.0, 5 + 1.1 * sqrt(count)) * s;
    final phase = game.clock * 7;
    final left = center.dx - width / 2;
    final right = center.dx + width / 2;
    final top = center.dy - height / 2;
    final bottom = center.dy + height / 2;
    final amp = max(2.0, height * 0.12);
    // The crest color fills the whole wave, then the body covers all but
    // a wavy band at the front.
    _fill.color = waterLight;
    final pinch = center.dy;
    canvas.drawPath(_water(left, right, top, bottom, amp, phase, pinch), _fill);
    _fill.color = waterMid;
    canvas.drawPath(
      _water(left, right, top + height * 0.3, bottom, amp, phase + 1.3, pinch),
      _fill,
    );
    _renderLabel(canvas, game, center, height / 2 + amp, count, waterLight);
  }

  /// A band of water from [left] to [right] whose front edge (near [top])
  /// and back edge (near [bottom]) both ripple, moving with [phase]. At
  /// the ends both edges bend to [pinch], so the band tapers into round
  /// points; layers with the same [pinch] end in the same points.
  Path _water(
    double left,
    double right,
    double top,
    double bottom,
    double amp,
    double phase,
    double pinch,
  ) {
    const steps = 18;
    final width = right - left;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final u = i / steps;
      final wave = top + amp + amp * sin(u * pi * 3 + phase);
      final y = wave + (pinch - wave) * pow(2 * u - 1, 6);
      if (i == 0) {
        path.moveTo(left, y);
      } else {
        path.lineTo(left + width * u, y);
      }
    }
    for (var i = steps; i >= 0; i--) {
      final u = i / steps;
      final wave = bottom - amp * 0.5 * sin(u * pi * 2 - phase * 0.8);
      final y = wave + (pinch - wave) * pow(2 * u - 1, 6);
      path.lineTo(left + width * u, y);
    }
    return path..close();
  }

  /// A fire of [count] around [center]: one to four flat flames side by
  /// side, each flickering on its own, with the number above.
  void _renderFire(
    Canvas canvas,
    DouseGame game,
    Offset center,
    int count, {
    double? radius,
    bool label = true,
  }) {
    if (count <= 0) return;
    final r = (radius ?? sizeFor(count) * 0.8) * game.scale;
    final flames = (1 + count ~/ 10).clamp(1, 4);
    final base = center.dy + r * 0.6;
    final mid = (flames - 1) / 2;
    // Side flames first, so the middle ones are in front.
    final order = List<int>.generate(flames, (i) => i)
      ..sort((a, b) => (b - mid).abs().compareTo((a - mid).abs()));
    for (final i in order) {
      final size = r * (1 - 0.18 * (i - mid).abs());
      final x = center.dx + (i - mid) * r * 0.95;
      final flicker = 1 + 0.08 * sin(game.clock * 9 + i * 1.9);
      _flame(canvas, x, base, size * 1.6, size * 2.2 * flicker, fireMid);
      _flame(canvas, x, base, size * 0.8, size * 1.1 * flicker, fireCore);
    }
    if (label) _renderLabel(canvas, game, center, r * 1.7, count, fireMid);
  }

  /// One flame: a round bottom at [base] and a tip [h] above it.
  void _flame(
    Canvas canvas,
    double x,
    double base,
    double w,
    double h,
    Color color,
  ) {
    final half = w / 2;
    final path = Path()
      ..moveTo(x, base - h)
      ..cubicTo(
        x + half * 0.3,
        base - h * 0.6,
        x + half,
        base - h * 0.45,
        x + half,
        base - half,
      )
      ..arcToPoint(Offset(x - half, base - half), radius: Radius.circular(half))
      ..cubicTo(
        x - half,
        base - h * 0.45,
        x - half * 0.3,
        base - h * 0.6,
        x,
        base - h,
      )
      ..close();
    _fill.color = color;
    canvas.drawPath(path, _fill);
  }

  /// The number pill above a blob or fire of radius [r].
  void _renderLabel(
    Canvas canvas,
    DouseGame game,
    Offset center,
    double r,
    int count,
    Color color,
  ) {
    final label = _text(
      '$count',
      min(22.0, 6.5 * game.scale),
      AppColors.textOnAccent,
    );
    final pill = Rect.fromCenter(
      center: Offset(center.dx, center.dy - r - label.height / 2 - 6),
      width: label.width + 14,
      height: label.height + 4,
    );
    _fill.color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(AppRadii.pill)),
      _fill,
    );
    _centerText(canvas, label, pill.center);
  }

  void _renderSquad(Canvas canvas, DouseGame game) {
    final center = Offset(game.toScreenX(game.squadX), game.squadY);
    _renderWater(canvas, game, center);
    if (!game.started && game.result.value == null) {
      final hint = _text(
        'Drag to steer',
        15,
        AppColors.textMuted.withValues(
          alpha: ((0.5 + 0.4 * sin(game.clock * 4).abs()) * 10).round() / 10,
        ),
      );
      _centerText(canvas, hint, center + const Offset(0, 46));
    }
  }

  /// Sparks are puffs: steam grows as it fades, the rest shrinks.
  void _renderSparks(Canvas canvas, DouseGame game) {
    for (final spark in game.sparks) {
      final t = spark.age / DouseGame.sparkLife;
      final puff = spark.color == steam;
      _fill.color = spark.color.withValues(
        alpha: (puff ? 0.55 : 1.0) * (1 - t),
      );
      final size = puff ? (0.8 + t * 2.2) : (1 - t) * 0.9;
      canvas.drawCircle(
        Offset(game.toScreenX(spark.x), game.toScreenY(spark.at)),
        size * game.scale + 1,
        _fill,
      );
    }
  }

  void _renderPops(Canvas canvas, DouseGame game) {
    for (final pop in game.pops) {
      final t = pop.age / DouseGame.popLife;
      final alpha = (1 - t).clamp(0.0, 1.0);
      final text = _text(
        pop.text,
        pop.size,
        pop.color.withValues(alpha: (alpha * 10).round() / 10),
      );
      _centerText(
        canvas,
        text,
        Offset(game.toScreenX(pop.x), game.toScreenY(pop.at) - t * 30),
      );
    }
  }

  void _renderBanner(Canvas canvas, DouseGame game) {
    if (game.bannerLeft <= 0) return;
    final t = game.bannerLeft / DouseGame.bannerTime;
    final alpha = min(1.0, t * 3);
    final text = _text(
      game.banner,
      28,
      AppColors.text.withValues(alpha: (alpha * 10).round() / 10),
    );
    _centerText(
      canvas,
      text,
      Offset(game.trackRect.center.dx, game.trackRect.top + 90),
    );
  }
}
