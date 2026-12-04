import 'dart:math';

import 'package:flutter/painting.dart';

import '../../ui/app_theme.dart';
import '../cog_clash/cog_painter.dart' show TextCache;
import 'muster_model.dart';

/// Draws the round musterlings of both sides. Player units are mint,
/// enemy units coral; the mark on the body tells the kind and a badge
/// the tier.
class MusterPainter {
  MusterPainter(this.text);

  final TextCache text;

  static const Color playerColor = AppColors.accentMint;
  static const Color enemyColor = Color(0xFFFF8A96);

  final Paint _fillPaint = Paint();
  final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  Paint fill(Color color) => _fillPaint..color = color;

  Paint stroke(Color color, [double width = 1]) => _strokePaint
    ..color = color
    ..strokeWidth = width;

  /// Draws [unit] centered on [c] with body radius [r].
  void unit(
    Canvas canvas,
    Offset c,
    double r,
    Unit unit, {
    required bool player,
    double alpha = 1,
    double flash = 0,
  }) {
    var body = player ? playerColor : enemyColor;
    if (flash > 0) body = Color.lerp(body, const Color(0xFFFFFFFF), flash)!;
    body = body.withValues(alpha: alpha);
    final mark = AppColors.well.withValues(alpha: alpha);
    if (unit.kind == UnitKind.shield) {
      final rect = Rect.fromCircle(center: c, radius: r * 0.95);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(r * 0.35)),
        fill(body),
      );
    } else {
      canvas.drawCircle(c, r, fill(body));
    }
    final w = max(2.0, r * 0.16);
    switch (unit.kind) {
      case UnitKind.brawler:
        // Two crossed clubs.
        canvas.drawLine(
          c + Offset(-r * 0.42, -r * 0.42),
          c + Offset(r * 0.42, r * 0.42),
          stroke(mark, w),
        );
        canvas.drawLine(
          c + Offset(r * 0.42, -r * 0.42),
          c + Offset(-r * 0.42, r * 0.42),
          stroke(mark, w),
        );
      case UnitKind.archer:
        // A bow and its string, pointing at the other side.
        final up = player ? -1.0 : 1.0;
        final bow = Rect.fromCircle(
          center: c + Offset(0, r * 0.2 * up),
          radius: r * 0.5,
        );
        canvas.drawArc(
          bow,
          player ? pi + 0.35 : 0.35,
          pi - 0.7,
          false,
          stroke(mark, w),
        );
        canvas.drawLine(
          c + Offset(0, r * 0.45 * -up),
          c + Offset(0, r * 0.6 * up),
          stroke(mark, w * 0.7),
        );
      case UnitKind.shield:
        // A small crest.
        final path = Path()
          ..moveTo(c.dx - r * 0.4, c.dy - r * 0.4)
          ..lineTo(c.dx + r * 0.4, c.dy - r * 0.4)
          ..lineTo(c.dx + r * 0.4, c.dy + r * 0.05)
          ..quadraticBezierTo(c.dx, c.dy + r * 0.6, c.dx - r * 0.4, c.dy)
          ..close();
        canvas.drawPath(path, stroke(mark, w * 0.8));
      case UnitKind.healer:
        canvas.drawLine(
          c + Offset(0, -r * 0.45),
          c + Offset(0, r * 0.45),
          stroke(mark, w * 1.2),
        );
        canvas.drawLine(
          c + Offset(-r * 0.45, 0),
          c + Offset(r * 0.45, 0),
          stroke(mark, w * 1.2),
        );
    }
    if (unit.tier > 1) {
      final b = c + Offset(r * 0.78, -r * 0.78);
      final br = max(8.0, r * 0.36);
      canvas.drawCircle(b, br, fill(AppColors.well.withValues(alpha: alpha)));
      canvas.drawCircle(b, br, stroke(body, 1.5));
      text.paintCentered(
        canvas,
        '${unit.tier}',
        b,
        size: br * 1.15,
        color: AppColors.text.withValues(alpha: alpha),
        weight: FontWeight.w800,
      );
    }
  }

  /// A thin health bar.
  void bar(Canvas canvas, Rect rect, double fraction, Color color) {
    final r = Radius.circular(rect.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, r), fill(AppColors.well));
    final f = fraction.clamp(0.0, 1.0);
    if (f <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left, rect.top, rect.width * f, rect.height),
        r,
      ),
      fill(color),
    );
  }
}
