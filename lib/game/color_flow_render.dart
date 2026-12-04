part of 'color_flow_game.dart';

/// Canvas drawing of the card, loop, tubes and effects.
extension _ColorFlowRender on ColorFlowGame {
  /// 'Combo xN' above the tubes, fading out at the end.
  void _renderCombo(Canvas canvas) {
    if (_comboPainter == null || _comboPainterValue != _combo) {
      _comboPainterValue = _combo;
      _comboPainter = TextPainter(
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.linear(_textScale),
        text: TextSpan(
          text: 'Combo x$_combo',
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.accentMint,
            shadows: [Shadow(blurRadius: 12, color: Color(0x99000000))],
          ),
        ),
      )..layout();
    }
    final painter = _comboPainter!;
    final alpha = (_comboLabelTime / 0.3).clamp(0.0, 1.0);
    final at = Offset(
      _tubeAreaCenter - painter.width / 2,
      _tubeRects.first.top - painter.height - 14,
    );
    canvas.saveLayer(
      at & painter.size,
      Paint()..color = Color.fromRGBO(255, 255, 255, alpha),
    );
    painter.paint(canvas, at);
    canvas.restore();
  }

  // Frosted glass card behind the board.
  void _renderCard(Canvas canvas) {
    for (var i = 0; i < _cardRects.length; i++) {
      final card = RRect.fromRectAndRadius(
        _cardRects[i],
        const Radius.circular(AppRadii.card),
      );
      canvas.drawRRect(card, _cardFills[i]);
      canvas.drawRRect(card, _cardBorder);
    }
  }

  void _renderLoop(Canvas canvas) {
    canvas.drawPath(_loopPath, _loopBorder);
    canvas.drawPath(_loopPath, _loopWell);

    // Chevrons that slowly move with the flow, so the direction is clear.
    final len = _metric.length;
    final shift = (_time * 24) % _arrowSpacing;
    for (var d = shift; d < len; d += _arrowSpacing) {
      final tangent = _metric.getTangentForOffset(d)!;
      final dir = tangent.vector;
      final normal = Offset(-dir.dy, dir.dx);
      final tip = tangent.position + dir * 4;
      final back = tangent.position - dir * 4;
      canvas.drawPath(
        ui.Path()
          ..moveTo(back.dx + normal.dx * 5, back.dy + normal.dy * 5)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(back.dx - normal.dx * 5, back.dy - normal.dy * 5),
        _arrowPaint,
      );
    }
  }

  /// Inside the loop: the level 1 hint, or the loop counter.
  void _renderCenter(Canvas canvas) {
    final content = _hintVisible
        ? 'hint'
        : 'count:$_loopCount/${config.loopCapacity}';
    // The loop size is part of the key: the text must fit inside it.
    final key = '$content@${_loopRect.size}';
    if (key != _centerKey) {
      _centerKey = key;
      final TextSpan span;
      if (_hintVisible) {
        span = const TextSpan(
          style: TextStyle(fontSize: 16, height: 1.5, color: AppColors.text),
          children: [
            TextSpan(text: 'Tap a tube to send its top color into the loop.\n'),
            TextSpan(
              text: 'Blocks drop into the best matching tube.',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ],
        );
      } else {
        span = TextSpan(
          children: [
            TextSpan(
              text: '$_loopCount/${config.loopCapacity}\n',
              style: const TextStyle(
                fontSize: 44,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const TextSpan(text: 'in loop', style: AppText.caption),
          ],
        );
      }
      // System text scale, shrunk when needed so the text fits the loop.
      final maxWidth = max(1.0, _loopRect.width - _channelWidth * 2 - 32);
      final maxHeight = max(1.0, _loopRect.height - _channelWidth * 2 - 8);
      var scale = _textScale;
      while (true) {
        final painter = TextPainter(
          text: span,
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale),
        );
        if (_hintVisible) {
          painter.layout(maxWidth: maxWidth);
        } else {
          // The counter must not wrap.
          painter.layout();
        }
        _centerPainter = painter;
        final fits = painter.height <= maxHeight && painter.width <= maxWidth;
        if (fits || scale <= 0.3) break;
        scale *= 0.9;
      }
    }
    final painter = _centerPainter!;
    painter.paint(
      canvas,
      _loopRect.center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  void _renderTubes(Canvas canvas) {
    for (var i = 0; i < _tubeRects.length; i++) {
      final rect = RRect.fromRectAndRadius(
        _tubeRect(i),
        const Radius.circular(AppRadii.tube),
      );

      if (_pulse[i] > 0) {
        final t = _pulse[i] / _pulseDuration;
        final strength = min(_pulseCombo[i], 4);
        _glowPaint
          ..color = AppColors.accentMint.withValues(alpha: 0.8 * t)
          ..strokeWidth = 6.0 + 3 * (strength - 1);
        canvas.drawRRect(
          rect.inflate((4 + 3 * strength) * (1 - t)),
          _glowPaint,
        );
      }

      canvas.drawRRect(rect, _tubeFill);
      _tubeOutline.color = board.isComplete(i)
          ? AppColors.accentMint
          : AppColors.glassBorder;
      canvas.drawRRect(rect, _tubeOutline);

      // Rush: the blocks of a burst tube fade out.
      final fading = _clearTimers[i] > 0;
      if (fading) {
        canvas.saveLayer(
          rect.outerRect,
          Paint()
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              _clearTimers[i] / _clearDelay,
            ),
        );
      }
      final tube = board.tubes[i];
      for (var s = 0; s < tube.length; s++) {
        final slot = _slotRect(i, s);
        final r = RRect.fromRectAndRadius(
          slot,
          const Radius.circular(AppRadii.block),
        );
        final color = tube[s];
        final isLocked = board.isLocked(i, s);
        final isHidden = board.isHidden(i, s);
        if (isLocked) {
          _blockPaint.color = _lockedColor;
        } else if (isHidden) {
          _blockPaint.color = _hiddenColor;
        } else if (color == Board.rainbow) {
          _blockPaint
            ..color = const Color(0xFFFFFFFF)
            ..shader = ui.Gradient.sweep(
              slot.center,
              _rainbowColors,
              _rainbowStops,
            );
        } else {
          _blockPaint.color = style.palette[color];
        }
        canvas.drawRRect(r, _blockPaint);
        _blockPaint.shader = null;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(r.left + 3, r.top + 3, r.width - 6, 4),
            const Radius.circular(2),
          ),
          _shinePaint,
        );
        if (isLocked || isHidden) {
          final glyph = isLocked ? _lockPainter : _questionPainter;
          glyph.paint(
            canvas,
            slot.center - Offset(glyph.width / 2, glyph.height / 2 - 1),
          );
        } else if (color != Board.rainbow && style.showShapes) {
          _symbolPaint.color = _markColor(style.palette[color]);
          _drawSymbol(
            canvas,
            color,
            slot.center + const Offset(0, 2),
            min(slot.width, slot.height) * 0.36,
          );
        }
      }
      if (fading) canvas.restore();
    }
  }

  /// One shape per color, so colors can be told apart without color vision.
  void _drawSymbol(Canvas canvas, int colorId, Offset c, double size) {
    final h = size / 2;
    switch (colorId) {
      case 0: // circle
        canvas.drawCircle(c, h, _symbolPaint);
      case 1: // triangle
        canvas.drawPath(
          ui.Path()
            ..moveTo(c.dx, c.dy - h)
            ..lineTo(c.dx + h, c.dy + h * 0.8)
            ..lineTo(c.dx - h, c.dy + h * 0.8)
            ..close(),
          _symbolPaint,
        );
      case 2: // square
        canvas.drawRect(
          Rect.fromCenter(center: c, width: size * 0.85, height: size * 0.85),
          _symbolPaint,
        );
      case 3: // diamond
        canvas.drawPath(
          ui.Path()
            ..moveTo(c.dx, c.dy - h)
            ..lineTo(c.dx + h, c.dy)
            ..lineTo(c.dx, c.dy + h)
            ..lineTo(c.dx - h, c.dy)
            ..close(),
          _symbolPaint,
        );
      case 4: // star
        final path = ui.Path();
        for (var k = 0; k < 10; k++) {
          final radius = k.isEven ? h : h * 0.45;
          final a = -pi / 2 + k * pi / 5;
          final p = c + Offset(cos(a), sin(a)) * radius;
          k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path..close(), _symbolPaint);
      default: // plus
        final bar = size * 0.3;
        canvas.drawRect(
          Rect.fromCenter(center: c, width: size, height: bar),
          _symbolPaint,
        );
        canvas.drawRect(
          Rect.fromCenter(center: c, width: bar, height: size),
          _symbolPaint,
        );
    }
  }

  void _renderParticles(Canvas canvas) {
    final sprite = _sprite;
    if (sprite == null) return;
    var count = 0;
    for (final b in _flying) {
      count += b.particles.length;
    }
    if (count == 0) return;
    if (_colors.length < count) {
      _transforms = Float32List(count * 4);
      _rects = Float32List(count * 4);
      _colors = Int32List(count);
    }

    const scale = _particleSize / _spriteSize;
    const anchor = _spriteSize / 2;
    var n = 0;
    for (final b in _flying) {
      for (final p in b.particles) {
        final pos = _particlePosition(b, p);
        final c = cos(p.rotation) * scale;
        final s = sin(p.rotation) * scale;
        final i4 = n * 4;
        _transforms[i4] = c;
        _transforms[i4 + 1] = s;
        _transforms[i4 + 2] = pos.dx - c * anchor + s * anchor;
        _transforms[i4 + 3] = pos.dy - s * anchor - c * anchor;
        _rects[i4] = 0;
        _rects[i4 + 1] = 0;
        _rects[i4 + 2] = _spriteSize;
        _rects[i4 + 3] = _spriteSize;
        _colors[n] = p.color;
        n++;
      }
    }

    canvas.drawRawAtlas(
      sprite,
      Float32List.sublistView(_transforms, 0, n * 4),
      Float32List.sublistView(_rects, 0, n * 4),
      Int32List.sublistView(_colors, 0, n),
      BlendMode.modulate,
      null,
      _atlasPaint,
    );
  }

  /// Marks on blocks riding the loop: a lock glyph on locked blocks (rush),
  /// and the color's shape on the others, so they are not color-only.
  void _renderBeltLocks(Canvas canvas) {
    for (final b in _flying) {
      if (b.phase != _Phase.looping) continue;
      final at = _pointOnLoop(b.distance - _blockLength / 2, 0);
      if (!b.locked) {
        if (b.color != Board.rainbow && style.showShapes) {
          _symbolPaint.color = _markColor(style.palette[b.color]);
          _drawSymbol(canvas, b.color, at, _channelWidth * 0.5);
        }
        continue;
      }
      _lockPainter.paint(
        canvas,
        at - Offset(_lockPainter.width / 2, _lockPainter.height / 2),
      );
    }
  }

  void _renderSparkles(Canvas canvas) {
    for (final s in _sparkles) {
      _sparklePaint.color = s.color.withValues(alpha: s.life.clamp(0.0, 1.0));
      canvas.drawCircle(s.position, 2.5, _sparklePaint);
    }
  }

  void _renderFinger(Canvas canvas) {
    final rect = _tubeRects[_hintTube];
    final bob = sin(_time * 4) * 6;
    final at = Offset(
      rect.center.dx - _fingerPainter.width / 2 + 8,
      rect.top + 24 + bob,
    );
    _fingerPainter.paint(canvas, at);
  }

  Offset _particlePosition(_FlyingBlock b, _Particle p) {
    switch (b.phase) {
      case _Phase.rising:
        final target = _pointOnLoop(b.distance - p.along, p.lateral);
        final t = ((b.phaseTime - b.phaseDelay - p.delay) / _riseDuration)
            .clamp(0.0, 1.0);
        return Offset.lerp(p.from, target, Curves.easeOutCubic.transform(t))!;
      case _Phase.looping:
        // Small wobble so the stream looks loose, not rigid.
        final wobble = sin(b.distance * 0.05 + p.rotation * 6) * 1.5;
        return _pointOnLoop(b.distance - p.along, p.lateral + wobble);
      case _Phase.falling:
        final t = ((b.phaseTime - p.delay) / _fallDuration).clamp(0.0, 1.0);
        // Ease-in on y looks like gravity; linear x keeps the stream narrow.
        final x = p.from.dx + (p.to.dx - p.from.dx) * t;
        final y =
            p.from.dy + (p.to.dy - p.from.dy) * Curves.easeInQuad.transform(t);
        return Offset(x, y);
    }
  }

  Future<ui.Image> _buildSprite() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, _spriteSize, _spriteSize),
        const Radius.circular(4),
      ),
      Paint()..color = Colors.white,
    );
    final picture = recorder.endRecording();
    return picture.toImage(_spriteSize.toInt(), _spriteSize.toInt());
  }
}
