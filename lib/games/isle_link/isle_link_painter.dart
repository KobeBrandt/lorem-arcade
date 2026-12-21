import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight;

import '../../ui/app_theme.dart';
import 'isle_link_board.dart';
import 'isle_link_game.dart';

/// How an island looks right now.
enum IsleLinkIslandState { open, satisfied, over }

/// The state of [island] on [board].
IsleLinkIslandState isleLinkIslandState(IsleLinkBoard board, int island) {
  if (board.isOver(island)) return IsleLinkIslandState.over;
  if (board.isSatisfied(island)) return IsleLinkIslandState.satisfied;
  return IsleLinkIslandState.open;
}

/// Draws Isle Link: a glass panel of open water with a faint dot per
/// cell, bridges as one or two planks, and round islands with their
/// number. Open islands wear a ring in the theme's blue, satisfied ones
/// turn mint and islands with too many bridges turn red. When every
/// number is met but the islands are split, the islands outside the
/// biggest group pulse.
class IsleLinkPainter {
  final Map<String, TextPainter> _texts = {};

  final Paint _panelFill = Paint()..color = AppColors.glassFill;
  final Paint _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = AppColors.glassBorder;
  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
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

  void render(Canvas canvas, IsleLinkGame game) {
    final grid = game.gridRect;
    final cell = game.cell;
    final board = game.board;
    final puzzle = game.puzzle;
    final palette = game.setup.style.palette;
    final ring = palette[2 % palette.length];

    final panel = RRect.fromRectAndRadius(
      grid.inflate(8),
      Radius.circular(cell * 0.3 + 8),
    );
    canvas.drawRRect(panel, _panelFill);
    canvas.drawRRect(panel, _border);

    _fill.color = AppColors.textMuted.withValues(alpha: 0.18);
    for (var row = 0; row < puzzle.size; row++) {
      for (var col = 0; col < puzzle.size; col++) {
        canvas.drawCircle(game.cellCenter(row, col), cell * 0.05, _fill);
      }
    }

    // Edge the drag points at: a wide soft lane.
    if (game.dragEdge >= 0) {
      _lane(canvas, game, game.dragEdge, AppColors.accentMint, 0.28);
    }
    if (game.flash > 0 && game.flashEdge >= 0) {
      _lane(canvas, game, game.flashEdge, AppColors.danger, 0.6 * game.flash);
    }

    for (var e = 0; e < puzzle.edges.length; e++) {
      final count = board.bridgesOn(e);
      if (count > 0) _bridge(canvas, game, e, count);
    }

    final radius = cell * 0.38;
    final groupIds = board.groupIds;
    final apart = board.allSatisfied && board.groups > 1
        ? _outsideBiggest(groupIds)
        : const <int>{};
    final pulse = 0.5 + 0.5 * sin(game.clock * 5);
    final numberSize = max(10.0, cell * 0.4);
    for (var i = 0; i < puzzle.islands.length; i++) {
      final center = game.islandCenter(i);
      final state = isleLinkIslandState(board, i);
      final (fill, edge, text) = switch (state) {
        IsleLinkIslandState.open => (AppColors.well, ring, AppColors.text),
        IsleLinkIslandState.satisfied => (
          AppColors.accentMint,
          AppColors.accentMint,
          AppColors.textOnAccent,
        ),
        IsleLinkIslandState.over => (
          AppColors.danger,
          AppColors.text,
          AppColors.textOnAccent,
        ),
      };
      if (apart.contains(i) || game.dragIsland == i) {
        final glow = apart.contains(i) ? pulse : 1.0;
        canvas.drawCircle(
          center,
          radius + cell * 0.08,
          _fill
            ..color = AppColors.accentLavender.withValues(
              alpha: 0.25 + 0.35 * glow,
            ),
        );
      }
      canvas.drawCircle(center, radius, _fill..color = fill);
      canvas.drawCircle(
        center,
        radius,
        _stroke
          ..color = edge
          ..strokeWidth = max(1.5, cell * 0.06),
      );
      final label = _text('${puzzle.islands[i].need}', numberSize, text);
      label.paint(canvas, center - Offset(label.width / 2, label.height / 2));
    }
  }

  /// Islands that are not in the biggest group.
  Set<int> _outsideBiggest(List<int> groupIds) {
    final sizes = <int, int>{};
    for (final id in groupIds) {
      sizes[id] = (sizes[id] ?? 0) + 1;
    }
    var biggest = groupIds.first;
    sizes.forEach((id, size) {
      if (size > sizes[biggest]!) biggest = id;
    });
    return {
      for (var i = 0; i < groupIds.length; i++)
        if (groupIds[i] != biggest) i,
    };
  }

  (Offset, Offset) _ends(IsleLinkGame game, int e) {
    final edge = game.puzzle.edges[e];
    return (game.islandCenter(edge.a), game.islandCenter(edge.b));
  }

  void _lane(Canvas canvas, IsleLinkGame game, int e, Color color, double a) {
    final (from, to) = _ends(game, e);
    canvas.drawLine(
      from,
      to,
      _stroke
        ..color = color.withValues(alpha: a)
        ..strokeWidth = game.cell * 0.4,
    );
  }

  void _bridge(Canvas canvas, IsleLinkGame game, int e, int count) {
    final (from, to) = _ends(game, e);
    final cell = game.cell;
    final horizontal = game.puzzle.edges[e].horizontal;
    final normal = horizontal ? const Offset(0, 1) : const Offset(1, 0);
    _stroke
      ..color = AppColors.text.withValues(alpha: 0.85)
      ..strokeWidth = max(2.0, cell * 0.07);
    if (count == 1) {
      canvas.drawLine(from, to, _stroke);
      return;
    }
    final gap = normal * (cell * 0.1);
    canvas.drawLine(from + gap, to + gap, _stroke);
    canvas.drawLine(from - gap, to - gap, _stroke);
  }
}
