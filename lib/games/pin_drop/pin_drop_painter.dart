import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight, TextAlign;

import '../../ui/app_theme.dart';
import 'pin_drop_game.dart';
import 'pin_drop_levels.dart';
import 'pin_drop_model.dart';

/// Draws Pin Drop: the rock vault, cracked floors, the cart, the pins with
/// their knobs, the grains (glinting coins, glowing lava, water, sand,
/// stone, bombs) and the puffs. Paths and texts are cached.
class PinDropPainter {
  static const Color gold = Color(0xFFFFD36E);
  static const Color goldDeep = Color(0xFFC8902E);
  static const Color lavaMid = Color(0xFFFF6A2A);
  static const Color lavaCore = Color(0xFFFFC14D);
  static const Color waterMid = Color(0xFF3FA9F5);
  static const Color waterLight = Color(0xFF9EE6FF);
  static const Color steam = Color(0xFFE8F1F8);
  static const Color sand = Color(0xFFE3C58E);
  static const Color stone = Color(0xFF7D7694);
  static const Color bomb = Color(0xFF2B2638);
  static const Color rock = Color(0xFF231E35);
  static const Color rockEdge = Color(0xFF3A3256);

  /// Seconds a pulled pin takes to slide out.
  static const double slideTime = 0.35;

  final Map<String, TextPainter> _texts = {};
  Path? _walls;
  double _wallsCell = 0;
  Offset _wallsOrigin = Offset.zero;

  final Paint _fill = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

  TextPainter _text(String value, double size, Color color) {
    final key = '$value|${size.toStringAsFixed(1)}|${color.toARGB32()}';
    final cached = _texts[key];
    if (cached != null) return cached;
    if (_texts.length > 40) _texts.clear();
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    return _texts[key] = painter;
  }

  void render(Canvas canvas, PinDropGame game) {
    final panel = RRect.fromRectAndRadius(
      game.board.inflate(4),
      const Radius.circular(AppRadii.tube),
    );
    canvas.drawRRect(panel, _fill..color = AppColors.glassFill);
    canvas.save();
    canvas.clipRRect(panel);
    _renderWalls(canvas, game);
    _renderCart(canvas, game);
    _renderGrains(canvas, game);
    _renderPins(canvas, game);
    _renderPuffs(canvas, game);
    _renderHint(canvas, game);
    canvas.restore();
    canvas.drawRRect(
      panel,
      _stroke
        ..strokeWidth = 1
        ..color = AppColors.glassBorder,
    );
  }

  Path _wallPath(PinDropGame game) {
    final v = game.vault;
    final path = Path();
    for (var y = 0; y < v.rows; y++) {
      for (var x = 0; x < v.cols; x++) {
        if (v.tileAt(x, y) != Tile.wall) continue;
        path.addRect(
          Rect.fromLTWH(
            game.board.left + x * game.cell,
            game.board.top + y * game.cell,
            game.cell + 0.5,
            game.cell + 0.5,
          ),
        );
      }
    }
    return path;
  }

  void _renderWalls(Canvas canvas, PinDropGame game) {
    if (_walls == null ||
        _wallsCell != game.cell ||
        _wallsOrigin != game.board.topLeft) {
      _walls = _wallPath(game);
      _wallsCell = game.cell;
      _wallsOrigin = game.board.topLeft;
    }
    canvas.drawPath(_walls!, _fill..color = rock);
    canvas.drawPath(
      _walls!,
      _stroke
        ..strokeWidth = 1
        ..color = rockEdge,
    );
    final v = game.vault;
    final c = game.cell;
    for (var y = 0; y < v.rows; y++) {
      for (var x = 0; x < v.cols; x++) {
        if (v.tileAt(x, y) != Tile.crack) continue;
        final r = Rect.fromLTWH(
          game.board.left + x * c,
          game.board.top + y * c,
          c,
          c,
        );
        canvas.drawRect(r.deflate(0.5), _fill..color = rockEdge);
        final path = Path()
          ..moveTo(r.left, r.top + c * 0.3)
          ..lineTo(r.left + c * 0.35, r.top + c * 0.6)
          ..lineTo(r.left + c * 0.6, r.top + c * 0.25)
          ..lineTo(r.right, r.top + c * 0.7);
        canvas.drawPath(
          path,
          _stroke
            ..strokeWidth = max(1.0, c * 0.08)
            ..color = const Color(0xFF0E0B18),
        );
      }
    }
  }

  void _renderCart(Canvas canvas, PinDropGame game) {
    final c = game.cell;
    final mirrored = game.level.mirrored;
    final left = mirrored ? game.vault.cols - 1 - cartRight : cartLeft;
    final top = vaultShaftBottom + 10.6;
    final body = Rect.fromLTRB(
      game.board.left + left * c + c * 0.05,
      game.board.top + top * c,
      game.board.left + (left + 3) * c - c * 0.05,
      game.board.bottom - c * 0.35,
    );
    if (game.cartGlow > 0) {
      canvas.drawRect(
        body.inflate(c * 0.3),
        _glow..color = gold.withValues(alpha: 0.5 * game.cartGlow),
      );
    }
    final shape = Path()
      ..moveTo(body.left, body.top)
      ..lineTo(body.right, body.top)
      ..lineTo(body.right - c * 0.25, body.bottom)
      ..lineTo(body.left + c * 0.25, body.bottom)
      ..close();
    canvas.drawPath(shape, _fill..color = const Color(0xFF4A3F6E));
    final share = game.vault.totalGold == 0
        ? 0.0
        : game.vault.collected / game.vault.totalGold;
    if (share > 0) {
      canvas.save();
      canvas.clipPath(shape);
      final fillTop = body.bottom - body.height * share;
      canvas.drawRect(
        Rect.fromLTRB(body.left, fillTop, body.right, body.bottom),
        _fill..color = gold,
      );
      canvas.restore();
    }
    canvas.drawPath(
      shape,
      _stroke
        ..strokeWidth = max(1.5, c * 0.1)
        ..color = AppColors.accentLavender,
    );
    for (final wx in [body.left + c * 0.6, body.right - c * 0.6]) {
      final wheel = Offset(wx, body.bottom + c * 0.12);
      canvas.drawCircle(
        wheel,
        c * 0.22,
        _fill..color = const Color(0xFF14121F),
      );
      canvas.drawCircle(
        wheel,
        c * 0.22,
        _stroke
          ..strokeWidth = max(1.0, c * 0.06)
          ..color = AppColors.accentLavender,
      );
    }
    final label = _text('${game.vault.collected}', c * 0.7, AppColors.text);
    label.paint(
      canvas,
      body.center - Offset(label.width / 2, label.height / 2),
    );
    if (game.vault.burned || game.vault.blown) {
      for (var k = 0; k < 5; k++) {
        final flick = sin(game.clock * 13 + k * 2.1) * 0.5 + 0.5;
        final x = body.left + body.width * (k + 0.5) / 5;
        canvas.drawCircle(
          Offset(x, body.top - c * (0.3 + flick * 0.5)),
          c * (0.3 + flick * 0.2),
          _glow..color = lavaMid.withValues(alpha: 0.8),
        );
      }
    }
  }

  void _renderGrains(Canvas canvas, PinDropGame game) {
    final c = game.cell;
    final grains = game.vault.particles;
    for (final p in grains) {
      if (p.kind != Grain.lava) continue;
      final pulse = 0.75 + 0.25 * sin(game.clock * 4 + p.id);
      canvas.drawCircle(
        game.toScreen(p.px + 0.5, p.py + 0.5),
        c * 0.85,
        _glow..color = lavaMid.withValues(alpha: 0.45 * pulse),
      );
    }
    for (final p in grains) {
      final at = game.toScreen(p.px + 0.5, p.py + 0.5);
      switch (p.kind) {
        case Grain.water:
          canvas.drawCircle(at, c * 0.6, _fill..color = waterMid);
          canvas.drawCircle(
            at - Offset(c * 0.15, c * 0.18),
            c * 0.18,
            _fill..color = waterLight.withValues(alpha: 0.7),
          );
        case Grain.lava:
          final pulse = 0.5 + 0.5 * sin(game.clock * 5 + p.id * 1.3);
          canvas.drawCircle(at, c * 0.58, _fill..color = lavaMid);
          canvas.drawCircle(
            at,
            c * (0.22 + 0.1 * pulse),
            _fill..color = lavaCore,
          );
        case Grain.gold:
          _coin(canvas, game, p, at);
        case Grain.sand:
          canvas.drawCircle(at, c * 0.47, _fill..color = sand);
          canvas.drawCircle(
            at + Offset(c * 0.12, c * 0.1),
            c * 0.07,
            _fill..color = const Color(0xFFB89A62),
          );
        case Grain.stone:
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: at, width: c * 0.92, height: c * 0.88),
              Radius.circular(c * 0.25),
            ),
            _fill..color = stone,
          );
        case Grain.bomb:
          _bomb(canvas, game, at);
      }
    }
  }

  void _coin(Canvas canvas, PinDropGame game, Particle p, Offset at) {
    final c = game.cell;
    canvas.drawCircle(at, c * 0.44, _fill..color = goldDeep);
    canvas.drawCircle(at, c * 0.36, _fill..color = gold);
    canvas.drawCircle(
      at - Offset(c * 0.1, c * 0.1),
      c * 0.12,
      _fill..color = const Color(0xFFFFF4C8),
    );
    final glint = sin(game.clock * 2.3 + p.id * 1.7);
    if (glint > 0.92) {
      final s = c * 0.5 * (glint - 0.92) / 0.08;
      final g = at + Offset(c * 0.18, -c * 0.18);
      _stroke
        ..strokeWidth = max(1.0, c * 0.06)
        ..color = AppColors.text;
      canvas.drawLine(g - Offset(s, 0), g + Offset(s, 0), _stroke);
      canvas.drawLine(g - Offset(0, s), g + Offset(0, s), _stroke);
    }
  }

  void _bomb(Canvas canvas, PinDropGame game, Offset at) {
    final c = game.cell;
    canvas.drawCircle(at, c * 0.46, _fill..color = bomb);
    canvas.drawCircle(
      at,
      c * 0.46,
      _stroke
        ..strokeWidth = max(1.0, c * 0.07)
        ..color = AppColors.danger,
    );
    final fuse = at + Offset(c * 0.25, -c * 0.45);
    final flick = 0.5 + 0.5 * sin(game.clock * 17);
    canvas.drawCircle(fuse, c * (0.12 + 0.08 * flick), _fill..color = lavaCore);
  }

  void _renderPins(Canvas canvas, PinDropGame game) {
    final c = game.cell;
    for (final pin in game.vault.pins) {
      var t = 0.0;
      if (pin.pulled) {
        t = (game.clock - pin.pulledAt) / slideTime;
        if (t >= 1) continue;
      }
      final side = pin.handleRight ? 1.0 : -1.0;
      final shift = t * t * (pin.right - pin.left + 2) * c * side;
      final alpha = 1 - t;
      final y = game.board.top + (pin.row + 0.5) * c;
      final barLeft = game.board.left + pin.left * c - c * 0.1 + shift;
      final barRight = game.board.left + (pin.right + 1) * c + c * 0.1 + shift;
      final bar = RRect.fromRectAndRadius(
        Rect.fromLTRB(barLeft, y - c * 0.2, barRight, y + c * 0.2),
        Radius.circular(c * 0.2),
      );
      canvas.drawRRect(
        bar,
        _fill..color = const Color(0xFFD9D4EA).withValues(alpha: alpha),
      );
      canvas.drawRRect(
        bar.deflate(c * 0.08),
        _fill..color = const Color(0xFFA79FC4).withValues(alpha: alpha),
      );
      final knob = Offset(
        pin.handleRight ? barRight + c * 0.35 : barLeft - c * 0.35,
        y,
      );
      canvas.drawCircle(
        knob,
        c * 0.46,
        _fill..color = AppColors.accentMint.withValues(alpha: alpha),
      );
      canvas.drawCircle(
        knob,
        c * 0.22,
        _fill..color = AppColors.textOnAccent.withValues(alpha: alpha),
      );
    }
  }

  void _renderPuffs(Canvas canvas, PinDropGame game) {
    final c = game.cell;
    for (final p in game.puffs) {
      final k = p.age / p.life;
      final grow = p.color == steam ? 1 + k * 2 : 1 - k * 0.5;
      canvas.drawCircle(
        game.toScreen(p.x, p.y),
        c * p.size * grow,
        _fill..color = p.color.withValues(alpha: (1 - k) * 0.85),
      );
    }
  }

  void _renderHint(Canvas canvas, PinDropGame game) {
    final hint = game.level.hint;
    if (hint.isEmpty) return;
    final c = game.cell;
    final color = game.hasProgress ? AppColors.textMuted : AppColors.text;
    final width = game.board.width - c * 2;
    final key = '$hint|$width|${color.toARGB32()}';
    if (_hintKey != key) {
      _hintKey = key;
      _hint = TextPainter(
        text: TextSpan(
          text: hint,
          style: TextStyle(
            fontSize: max(13.0, c * 0.6),
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);
    }
    final text = _hint!;
    text.paint(
      canvas,
      Offset(game.board.center.dx - text.width / 2, game.board.top + c * 0.8),
    );
  }

  String _hintKey = '';
  TextPainter? _hint;
}
