import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import '../../ui/color_symbol.dart';
import 'beam_bend_board.dart';
import 'beam_bend_game.dart';

/// Color of beam tint [color]: white light, or a theme color for tints
/// 1 to 3.
Color beamColor(List<Color> palette, int color) => color == beamWhite
    ? const Color(0xFFFFF4D6)
    : palette[beamPaletteIndex(color) % palette.length];

/// Palette index of beam tint [color] (1 to 3), which is also the id of
/// its shape.
int beamPaletteIndex(int color) => const [0, 2, 3][(color - 1) % 3];

/// Draws Beam Bend: a glass panel with dark cell wells, walls as raised
/// glass blocks, emitters, targets, the glowing beams and the pieces,
/// then the tray under the grid and the piece being dragged.
class BeamBendPainter {
  final Map<String, TextPainter> _texts = {};

  /// Whether tints also show their shape, from the style of the game.
  bool _showShapes = false;

  /// The shape of tint [color] at [at], for players who cannot tell the
  /// colors apart. White light has none.
  void _symbol(Canvas canvas, int color, Offset at, double size, Color ink) {
    if (!_showShapes || color <= beamWhite) return;
    _fill.color = ink;
    drawColorSymbol(canvas, beamPaletteIndex(color), at, size, _fill);
  }

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _wellFill = Paint()..color = AppColors.well;
  final Paint _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = AppColors.glassBorder;
  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _glow = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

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

  void render(Canvas canvas, BeamBendGame game) {
    final grid = game.gridRect;
    final cell = game.cell;
    final board = game.board;
    final puzzle = game.puzzle;
    final palette = game.setup.style.palette;
    _showShapes = game.setup.style.showShapes;

    final panel = RRect.fromRectAndRadius(
      grid.inflate(8),
      Radius.circular(cell * 0.3 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);

    final wellRadius = Radius.circular(cell * 0.16);
    for (var i = 0; i < puzzle.cellCount; i++) {
      final r = game.cellRect(i).deflate(1.5);
      if (puzzle.walls.contains(i)) {
        _drawWall(canvas, r, wellRadius);
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(r, wellRadius), _wellFill);
      }
    }

    _drawBeams(canvas, game, palette);

    final trace = board.trace;
    for (final t in puzzle.targets.entries) {
      _drawTarget(
        canvas,
        game,
        game.cellRect(t.key),
        t.value,
        trace.hits[t.key],
        trace.satisfied(t.key, t.value),
        palette,
      );
    }
    for (final e in puzzle.emitters) {
      _drawEmitter(canvas, game.cellRect(e.index), e, palette);
    }
    for (var i = 0; i < puzzle.cellCount; i++) {
      if (i == game.dragCell) continue;
      final piece = board.pieceAt(i);
      if (piece == null) continue;
      final fixed = puzzle.fixed[i];
      final r = game.cellRect(i);
      if (fixed != null) _drawFixedMark(canvas, r, fixed.rotatable);
      _drawPiece(canvas, r, piece, palette);
    }

    _drawTray(canvas, game, palette);

    final at = game.dragAt;
    final dragged = game.dragCell != null
        ? board.placed[game.dragCell!]
        : game.dragSlot;
    if (at != null && dragged != null) {
      final r = Rect.fromCenter(center: at, width: cell, height: cell);
      _fill.color = AppColors.glassStrong;
      canvas.drawRRect(RRect.fromRectAndRadius(r, wellRadius), _fill);
      _drawPiece(canvas, r, dragged, palette);
    }
  }

  void _drawWall(Canvas canvas, Rect r, Radius radius) {
    final rr = RRect.fromRectAndRadius(r, radius);
    _fill.color = AppColors.glassStrong;
    canvas.drawRRect(rr, _fill);
    canvas.drawRRect(rr, _border);
    _stroke
      ..color = AppColors.glassBorder
      ..strokeWidth = max(1.0, r.width * 0.04);
    canvas.drawLine(
      r.topLeft + Offset(r.width * 0.25, r.height * 0.5),
      r.topLeft + Offset(r.width * 0.75, r.height * 0.5),
      _stroke,
    );
  }

  /// Every beam run as a soft wide glow under a bright thin core.
  void _drawBeams(Canvas canvas, BeamBendGame game, List<Color> palette) {
    final cell = game.cell;
    final grid = game.gridRect;
    final shimmer = 0.85 + 0.15 * sin(game.clock * 4);
    Offset at(double x, double y) =>
        Offset(grid.left + x * cell, grid.top + y * cell);
    _glow
      ..strokeWidth = cell * 0.34
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.12);
    for (final run in game.board.trace.runs) {
      _glow.color = beamColor(
        palette,
        run.color,
      ).withValues(alpha: 0.45 * shimmer);
      canvas.drawLine(at(run.x0, run.y0), at(run.x1, run.y1), _glow);
    }
    _stroke.strokeWidth = max(2.0, cell * 0.08);
    for (final run in game.board.trace.runs) {
      final color = beamColor(palette, run.color);
      _stroke.color = Color.lerp(color, AppColors.text, 0.45)!;
      canvas.drawLine(at(run.x0, run.y0), at(run.x1, run.y1), _stroke);
    }
  }

  void _drawTarget(
    Canvas canvas,
    BeamBendGame game,
    Rect r,
    int need,
    Set<int>? hits,
    bool ok,
    List<Color> palette,
  ) {
    final c = r.center;
    final radius = r.width * 0.3;
    final lit = hits != null && hits.isNotEmpty;
    if (need == targetDark) {
      _fill.color = lit ? AppColors.danger : AppColors.bgDeep;
      canvas.drawCircle(c, radius, _fill);
      _stroke
        ..color = lit ? AppColors.text : AppColors.textMuted
        ..strokeWidth = max(1.5, r.width * 0.05);
      // A ring of short dashes: keep me dark.
      for (var i = 0; i < 8; i++) {
        final a = i * pi / 4;
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: radius),
          a,
          pi / 8,
          false,
          _stroke,
        );
      }
      return;
    }
    final color = need == targetAny
        ? AppColors.accentMint
        : beamColor(palette, need);
    if (ok) {
      final pulse = 1 + 0.3 * game.litGlow;
      _glow
        ..color = color.withValues(alpha: 0.6)
        ..strokeWidth = r.width * 0.2
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r.width * 0.1);
      canvas.drawCircle(c, radius * pulse, _glow);
    }
    _fill.color = ok
        ? color
        : (lit ? AppColors.danger : color.withValues(alpha: 0.18));
    canvas.drawCircle(c, radius, _fill);
    _stroke
      ..color = color
      ..strokeWidth = max(1.5, r.width * 0.06);
    canvas.drawCircle(c, radius, _stroke);
    if (_showShapes && need > targetAny) {
      final ink = ok || lit ? AppColors.textOnAccent : AppColors.text;
      _symbol(canvas, need, c, radius, ink);
      return;
    }
    _fill.color = ok ? AppColors.text : AppColors.well;
    canvas.drawCircle(c, radius * 0.35, _fill);
  }

  void _drawEmitter(Canvas canvas, Rect r, BeamEmitter e, List<Color> palette) {
    final color = beamColor(palette, e.color);
    final body = RRect.fromRectAndRadius(
      r.deflate(r.width * 0.14),
      Radius.circular(r.width * 0.18),
    );
    _fill.color = AppColors.bgMid;
    canvas.drawRRect(body, _fill);
    _stroke
      ..color = color
      ..strokeWidth = max(1.5, r.width * 0.06);
    canvas.drawRRect(body, _stroke);
    // A wedge pointing where the light goes.
    final c = r.center;
    final d = Offset(beamDCol[e.dir].toDouble(), beamDRow[e.dir].toDouble());
    final side = Offset(-d.dy, d.dx);
    final s = r.width;
    _symbol(canvas, e.color, c - d * s * 0.2, s * 0.18, color);
    final tip = c + d * s * 0.3;
    final wedge = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(
        (c - d * s * 0.12 + side * s * 0.18).dx,
        (c - d * s * 0.12 + side * s * 0.18).dy,
      )
      ..lineTo(
        (c - d * s * 0.12 - side * s * 0.18).dx,
        (c - d * s * 0.12 - side * s * 0.18).dy,
      )
      ..close();
    _fill.color = color;
    canvas.drawPath(wedge, _fill);
  }

  /// Under a fixed piece: a ring with two arrow heads when it rotates, a
  /// small lock square when it does not.
  void _drawFixedMark(Canvas canvas, Rect r, bool rotatable) {
    final c = r.center;
    _stroke
      ..color = rotatable ? AppColors.accentLavender : AppColors.textMuted
      ..strokeWidth = max(1.0, r.width * 0.035);
    if (rotatable) {
      final ring = Rect.fromCircle(center: c, radius: r.width * 0.4);
      canvas.drawArc(ring, -pi * 0.1, pi * 0.7, false, _stroke);
      canvas.drawArc(ring, pi * 0.9, pi * 0.7, false, _stroke);
    } else {
      final s = r.width * 0.12;
      _fill.color = AppColors.textMuted;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(r.right - s * 2, r.top + s, s, s),
          Radius.circular(s * 0.25),
        ),
        _fill,
      );
    }
  }

  void _drawPiece(Canvas canvas, Rect r, BeamPiece piece, List<Color> pal) {
    final c = r.center;
    final h = r.width * 0.34;
    switch (piece.kind) {
      case BeamPieceKind.mirror:
      case BeamPieceKind.splitter:
        final a = piece.slash ? c + Offset(-h, h) : c + Offset(-h, -h);
        final b = piece.slash ? c + Offset(h, -h) : c + Offset(h, h);
        final splitter = piece.kind == BeamPieceKind.splitter;
        _stroke
          ..color = splitter ? AppColors.accentLavender : AppColors.text
          ..strokeWidth = max(3.0, r.width * (splitter ? 0.09 : 0.12));
        canvas.drawLine(a, b, _stroke);
        if (splitter) {
          // A gap in the middle: light gets through.
          _fill.color = AppColors.well;
          canvas.drawCircle(c, r.width * 0.07, _fill);
          _stroke
            ..color = AppColors.accentLavender
            ..strokeWidth = max(1.0, r.width * 0.03);
          canvas.drawCircle(c, r.width * 0.07, _stroke);
        } else {
          _stroke
            ..color = AppColors.accentMint.withValues(alpha: 0.7)
            ..strokeWidth = max(1.0, r.width * 0.03);
          canvas.drawLine(a, b, _stroke);
        }
      case BeamPieceKind.filter:
        final color = beamColor(pal, piece.color);
        final rr = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: c,
            width: r.width * 0.56,
            height: r.width * 0.56,
          ),
          Radius.circular(r.width * 0.12),
        );
        _fill.color = color.withValues(alpha: 0.45);
        canvas.drawRRect(rr, _fill);
        _stroke
          ..color = color
          ..strokeWidth = max(1.5, r.width * 0.05);
        canvas.drawRRect(rr, _stroke);
        _symbol(canvas, piece.color, c, r.width * 0.26, AppColors.text);
    }
  }

  void _drawTray(Canvas canvas, BeamBendGame game, List<Color> palette) {
    for (var i = 0; i < game.slots.length; i++) {
      final slot = game.slots[i];
      final r = game.slotRects[i];
      final left = game.board.left(slot);
      final rr = RRect.fromRectAndRadius(
        r,
        const Radius.circular(AppRadii.block * 2),
      );
      _fill.color = AppColors.glassFill;
      canvas.drawRRect(rr, _fill);
      final chosen = slot == game.selected && left > 0;
      _stroke
        ..color = chosen ? AppColors.accentMint : AppColors.glassBorder
        ..strokeWidth = chosen ? 2.5 : 1;
      canvas.drawRRect(rr, _stroke);
      if (left > 0) {
        _drawPiece(canvas, r.deflate(r.width * 0.12), slot, palette);
      }
      final text = _text(
        '×$left',
        max(12.0, r.width * 0.2),
        left > 0 ? AppColors.text : AppColors.textMuted,
      );
      text.paint(
        canvas,
        Offset(r.right - text.width - 6, r.bottom - text.height - 2),
      );
    }
  }
}
