import 'dart:math';
import 'dart:ui';

import '../../ui/app_theme.dart';
import 'tile_tray_game.dart';
import 'tile_tray_model.dart';

/// Draws Tile Tray: the pile of tiles (covered ones darker), the side
/// piles with only the top symbol showing, ice on frozen tiles, the shelf
/// and the tray.
class TileTrayPainter {
  static const Color _face = Color(0xFF2C2842);
  static const Color _faceEdge = Color(0xFF17142A);
  static const Color _rim = Color(0x40FFFFFF);
  static const Color _shade = Color(0x99000000);
  static const Color _ice = Color(0xAA9FD8FF);
  static const Color _iceLine = Color(0xFFE6F6FF);

  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void render(Canvas canvas, TileTrayGame game) {
    final board = game.board;
    final cell = game.cell;
    final palette = game.setup.style.palette;

    if (board.level.sendBack) {
      final r = game.halfRect(0, board.level.shelfY, board.level.width, 2);
      _stroke
        ..color = AppColors.glassBorder
        ..strokeWidth = 1.5;
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.inflate(4), Radius.circular(cell * 0.2)),
        _stroke,
      );
    }

    // Main pile and shelf, bottom layer first.
    final order = [
      for (var i = 0; i < board.tiles.length; i++)
        if (board.spotOf(i) == TileSpot.board && board.tiles[i].pile < 0) i,
    ]..sort((a, b) => board.zOf(a).compareTo(board.zOf(b)));
    for (final i in order) {
      final (x, y) = board.posOf(i);
      final r = game.halfRect(x, y, 2, 2);
      final frozen = board.frozenFor(i);
      _drawTile(
        canvas,
        r,
        board.tiles[i].kind,
        palette,
        shaded: !board.free(i) && frozen == 0,
      );
      if (frozen > 0) _drawIce(canvas, r, frozen, game);
    }

    // Side piles: slabs for the tiles under the top one.
    final piles = <int, List<int>>{};
    for (var i = 0; i < board.tiles.length; i++) {
      final p = board.tiles[i].pile;
      if (p >= 0 && board.spotOf(i) == TileSpot.board) {
        (piles[p] ??= []).add(i);
      }
    }
    for (final stack in piles.values) {
      stack.sort((a, b) => board.zOf(a).compareTo(board.zOf(b)));
      final top = stack.last;
      final base = game.halfRect(board.tiles[top].x, board.tiles[top].y, 2, 2);
      final step = cell * 0.07;
      for (var k = stack.length - 1; k >= 1; k--) {
        final r = base.translate(k * step, k * step);
        _drawBack(canvas, r);
      }
      _drawTile(canvas, base, board.tiles[top].kind, palette, shaded: false);
      _badge(canvas, game, base, '${stack.length}');
    }

    _drawTray(canvas, game, palette);
  }

  void _drawTray(Canvas canvas, TileTrayGame game, List<Color> palette) {
    final board = game.board;
    final tray = game.trayRect;
    final danger = board.stuck && !board.won;
    final panel = RRect.fromRectAndRadius(
      tray,
      Radius.circular(game.slot * 0.3),
    );
    _fill.color = AppColors.glassFill;
    canvas.drawRRect(panel, _fill);
    final pulse = 0.5 + 0.5 * sin(game.clock * 6);
    _stroke
      ..color = danger
          ? AppColors.danger.withValues(alpha: 0.5 + 0.5 * pulse)
          : AppColors.glassBorder
      ..strokeWidth = danger ? 2.5 : 1;
    canvas.drawRRect(panel, _stroke);
    for (var s = 0; s < trayCapacity; s++) {
      final r = game.slotRect(s);
      _fill.color = AppColors.well;
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.18)),
        _fill,
      );
      if (s < board.tray.length) {
        _drawTile(
          canvas,
          r.deflate(1),
          board.tiles[board.tray[s]].kind,
          palette,
          shaded: false,
        );
      }
    }
  }

  void _drawTile(
    Canvas canvas,
    Rect r,
    int kind,
    List<Color> palette, {
    required bool shaded,
  }) {
    final radius = Radius.circular(r.width * 0.18);
    final inner = r.deflate(r.width * 0.03);
    final body = RRect.fromRectAndRadius(inner, radius);
    _fill.color = _faceEdge;
    canvas.drawRRect(body.shift(Offset(0, r.width * 0.05)), _fill);
    _fill.color = _face;
    canvas.drawRRect(body, _fill);
    _stroke
      ..color = _rim
      ..strokeWidth = max(1.0, r.width * 0.025);
    canvas.drawRRect(body, _stroke);
    drawTileSymbol(
      canvas,
      inner.deflate(inner.width * 0.2),
      kind,
      palette[kind % palette.length],
      _fill,
      _stroke,
    );
    if (shaded) {
      _fill.color = _shade;
      canvas.drawRRect(body, _fill);
    }
  }

  void _drawBack(Canvas canvas, Rect r) {
    final body = RRect.fromRectAndRadius(
      r.deflate(r.width * 0.03),
      Radius.circular(r.width * 0.18),
    );
    _fill.color = _faceEdge;
    canvas.drawRRect(body, _fill);
    _stroke
      ..color = _rim
      ..strokeWidth = 1;
    canvas.drawRRect(body, _stroke);
  }

  void _drawIce(Canvas canvas, Rect r, int left, TileTrayGame game) {
    final body = RRect.fromRectAndRadius(
      r.deflate(r.width * 0.03),
      Radius.circular(r.width * 0.18),
    );
    _fill.color = _ice;
    canvas.drawRRect(body, _fill);
    _stroke
      ..color = _iceLine
      ..strokeWidth = max(1.0, r.width * 0.03);
    final c = r.center;
    final d = r.width * 0.28;
    // A snowflake: three crossing strokes.
    for (var k = 0; k < 3; k++) {
      final a = k * pi / 3;
      final v = Offset(cos(a) * d, sin(a) * d);
      canvas.drawLine(c - v, c + v, _stroke);
    }
    _badge(canvas, game, r, '$left');
  }

  void _badge(Canvas canvas, TileTrayGame game, Rect r, String text) {
    final size = r.width * 0.34;
    final center = Offset(r.right - size * 0.35, r.top + size * 0.35);
    _fill.color = AppColors.bgMid;
    canvas.drawCircle(center, size / 2, _fill);
    _stroke
      ..color = AppColors.text
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, size / 2, _stroke);
    final builder =
        ParagraphBuilder(
            ParagraphStyle(textAlign: TextAlign.center, fontSize: size * 0.6),
          )
          ..pushStyle(
            TextStyle(color: AppColors.text, fontWeight: FontWeight.w700),
          )
          ..addText(text);
    final paragraph = builder.build()
      ..layout(ParagraphConstraints(width: size));
    canvas.drawParagraph(
      paragraph,
      Offset(center.dx - size / 2, center.dy - paragraph.height / 2),
    );
  }
}

/// Draws symbol [kind] (0 until [tileKindCount]) inside [r].
void drawTileSymbol(
  Canvas canvas,
  Rect r,
  int kind,
  Color color,
  Paint fill,
  Paint stroke,
) {
  final s = r.width;
  final c = r.center;
  Offset at(double x, double y) => Offset(r.left + s * x, r.top + s * y);
  fill.color = color;
  stroke
    ..color = color
    ..strokeWidth = max(1.5, s * 0.1);
  switch (kind % tileKindCount) {
    case 0: // apple with a leaf
      canvas.drawCircle(at(0.36, 0.58), s * 0.3, fill);
      canvas.drawCircle(at(0.64, 0.58), s * 0.3, fill);
      canvas.drawLine(at(0.5, 0.3), at(0.56, 0.08), stroke);
      canvas.drawOval(
        Rect.fromCenter(
          center: at(0.72, 0.16),
          width: s * 0.28,
          height: s * 0.14,
        ),
        fill,
      );
    case 1: // two cherries
      canvas.drawCircle(at(0.27, 0.74), s * 0.2, fill);
      canvas.drawCircle(at(0.73, 0.74), s * 0.2, fill);
      final stems = Path()
        ..moveTo(at(0.27, 0.6).dx, at(0.27, 0.6).dy)
        ..quadraticBezierTo(
          at(0.4, 0.2).dx,
          at(0.4, 0.2).dy,
          at(0.6, 0.06).dx,
          at(0.6, 0.06).dy,
        )
        ..moveTo(at(0.73, 0.6).dx, at(0.73, 0.6).dy)
        ..quadraticBezierTo(
          at(0.66, 0.3).dx,
          at(0.66, 0.3).dy,
          at(0.6, 0.06).dx,
          at(0.6, 0.06).dy,
        );
      canvas.drawPath(stems, stroke..style = PaintingStyle.stroke);
    case 2: // five-point star
      canvas.drawPath(_star(c, s * 0.5, s * 0.22, 5), fill);
    case 3: // heart
      final heart = Path()
        ..moveTo(at(0.5, 0.92).dx, at(0.5, 0.92).dy)
        ..cubicTo(
          at(-0.15, 0.45).dx,
          at(-0.15, 0.45).dy,
          at(0.15, -0.05).dx,
          at(0.15, -0.05).dy,
          at(0.5, 0.28).dx,
          at(0.5, 0.28).dy,
        )
        ..cubicTo(
          at(0.85, -0.05).dx,
          at(0.85, -0.05).dy,
          at(1.15, 0.45).dx,
          at(1.15, 0.45).dy,
          at(0.5, 0.92).dx,
          at(0.5, 0.92).dy,
        )
        ..close();
      canvas.drawPath(heart, fill);
    case 4: // cut gem
      final gem = Path()
        ..moveTo(at(0.2, 0.12).dx, at(0.2, 0.12).dy)
        ..lineTo(at(0.8, 0.12).dx, at(0.8, 0.12).dy)
        ..lineTo(at(1.0, 0.38).dx, at(1.0, 0.38).dy)
        ..lineTo(at(0.5, 0.95).dx, at(0.5, 0.95).dy)
        ..lineTo(at(0.0, 0.38).dx, at(0.0, 0.38).dy)
        ..close();
      canvas.drawPath(gem, fill);
      stroke
        ..color = const Color(0x66000000)
        ..strokeWidth = max(1.0, s * 0.04);
      canvas.drawLine(at(0.0, 0.38), at(1.0, 0.38), stroke);
      canvas.drawLine(at(0.35, 0.38), at(0.5, 0.95), stroke);
      canvas.drawLine(at(0.65, 0.38), at(0.5, 0.95), stroke);
    case 5: // crescent moon
      final moon = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: c, radius: s * 0.46)),
        Path()
          ..addOval(Rect.fromCircle(center: at(0.72, 0.36), radius: s * 0.38)),
      );
      canvas.drawPath(moon, fill);
    case 6: // water drop
      final drop = Path()
        ..moveTo(at(0.5, 0.02).dx, at(0.5, 0.02).dy)
        ..cubicTo(
          at(0.62, 0.3).dx,
          at(0.62, 0.3).dy,
          at(0.88, 0.5).dx,
          at(0.88, 0.5).dy,
          at(0.88, 0.66).dx,
          at(0.88, 0.66).dy,
        )
        ..arcToPoint(at(0.12, 0.66), radius: Radius.circular(s * 0.38))
        ..cubicTo(
          at(0.12, 0.5).dx,
          at(0.12, 0.5).dy,
          at(0.38, 0.3).dx,
          at(0.38, 0.3).dy,
          at(0.5, 0.02).dx,
          at(0.5, 0.02).dy,
        )
        ..close();
      canvas.drawPath(drop, fill);
    case 7: // flower: five petals round a dark heart
      for (var k = 0; k < 5; k++) {
        final a = -pi / 2 + k * 2 * pi / 5;
        canvas.drawCircle(c + Offset(cos(a), sin(a)) * s * 0.27, s * 0.2, fill);
      }
      fill.color = const Color(0xFF2C2842);
      canvas.drawCircle(c, s * 0.13, fill);
    case 8: // leaf with a vein
      final leaf = Path()
        ..moveTo(at(0.1, 0.9).dx, at(0.1, 0.9).dy)
        ..quadraticBezierTo(
          at(0.0, 0.1).dx,
          at(0.0, 0.1).dy,
          at(0.9, 0.1).dx,
          at(0.9, 0.1).dy,
        )
        ..quadraticBezierTo(
          at(0.9, 0.9).dx,
          at(0.9, 0.9).dy,
          at(0.1, 0.9).dx,
          at(0.1, 0.9).dy,
        )
        ..close();
      canvas.drawPath(leaf, fill);
      stroke
        ..color = const Color(0x77000000)
        ..strokeWidth = max(1.0, s * 0.05);
      canvas.drawLine(at(0.16, 0.84), at(0.7, 0.3), stroke);
    case 9: // triangle
      final tri = Path()
        ..moveTo(at(0.5, 0.05).dx, at(0.5, 0.05).dy)
        ..lineTo(at(0.98, 0.9).dx, at(0.98, 0.9).dy)
        ..lineTo(at(0.02, 0.9).dx, at(0.02, 0.9).dy)
        ..close();
      canvas.drawPath(tri, fill);
    case 10: // ring
      stroke.strokeWidth = s * 0.17;
      canvas.drawCircle(c, s * 0.34, stroke);
    default: // clover of four rounded squares
      final q = s * 0.21;
      for (final d in const [
        Offset(-1, -1),
        Offset(1, -1),
        Offset(-1, 1),
        Offset(1, 1),
      ]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: c + d * q * 1.08,
              width: q * 1.9,
              height: q * 1.9,
            ),
            Radius.circular(q * 0.5),
          ),
          fill,
        );
      }
  }
  stroke.style = PaintingStyle.stroke;
}

Path _star(Offset c, double outer, double inner, int points) {
  final path = Path();
  for (var k = 0; k < points * 2; k++) {
    final a = -pi / 2 + k * pi / points;
    final r = k.isEven ? outer : inner;
    final p = c + Offset(cos(a), sin(a)) * r;
    if (k == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  return path..close();
}
