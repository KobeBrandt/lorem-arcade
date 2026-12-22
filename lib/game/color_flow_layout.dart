part of 'color_flow_game.dart';

/// Shape and glyph color on a block: dark on light blocks, light on
/// dark blocks.
Color _markColor(Color block) => block.computeLuminance() > 0.35
    ? const Color(0x52000000)
    : const Color(0x66FFFFFF);

/// Layout and geometry of the loop and the tubes.
extension _ColorFlowLayout on ColorFlowGame {
  void _relayout() {
    if (_board == null || size.x <= 0) return;
    _placeBoard();
    _computeLayout();
  }

  /// Splits the screen in the panel and the board, and zooms the board.
  void _placeBoard() {
    final screen = size.toSize();
    // The inset arrives a frame after a resize.
    final panel = isWideWindow(screen) ? _panelInset : null;
    final rest = panel?.deflateSize(screen) ?? screen;
    _zoom = panel == null ? 1 : boardScale(rest, ColorFlowGame._wideBoard);
    _origin = panel?.topLeft ?? Offset.zero;
    _area = rest / _zoom;
  }

  Offset _toBoard(Offset onScreen) => (onScreen - _origin) / _zoom;

  Rect _toScreen(Rect r) => _origin + r.topLeft * _zoom & r.size * _zoom;

  void _computeLayout() {
    final w = _area.width;
    final h = _area.height;
    const cardMargin = 8.0;
    const pathInset = cardMargin + 6 + _channelWidth / 2;
    const bottomRadius = 20.0;
    const rowGap = 28.0;
    // Space above and below a tube that still counts as a tap on it.
    const tapReach = 24.0;

    final n = board.tubeCount;
    final rows = n > 6 ? 2 : 1;
    // Wide screens: loop on the left half, tubes on the right half.
    final landscape = w > h;

    // The Flutter HUD sits below the status bar. Keep the board card
    // (which starts above the loop path) 12 dp below the HUD's loop bar.
    final loopTop = _topInset / _zoom + _hudHeight + 12 + _channelWidth / 2 + 8;
    final cardTop = loopTop - _channelWidth / 2 - 8;
    final tubesBottom = h - max(24.0, _bottomInset / _zoom + 16);
    if (landscape) {
      _loopRect = Rect.fromLTRB(
        pathInset,
        loopTop,
        w / 2 - 4 - 6 - _channelWidth / 2,
        max(loopTop + 120, tubesBottom + 20 - 8 - _channelWidth / 2),
      );
    } else {
      _loopRect = Rect.fromLTRB(
        pathInset,
        loopTop,
        w - pathInset,
        rows == 1 ? max(loopTop + 180, h * 0.44) : max(loopTop + 160, h * 0.38),
      );
    }
    final l = _loopRect;
    final topRadius = min(48.0, l.height / 3);

    // Clockwise on screen, starting on the bottom edge at the right corner.
    // The bottom corners are tight so the straight bottom edge is wide:
    // every tube needs its drop point on that straight edge.
    final straightLeft = l.left + bottomRadius;
    final straightRight = l.right - bottomRadius;
    // Path length up to the top center: bottom edge, bottom-left corner,
    // left edge, top-left corner, half the top edge.
    _spawnDistance =
        (straightRight - straightLeft) +
        pi / 2 * bottomRadius +
        (l.bottom - bottomRadius - l.top - topRadius) +
        pi / 2 * topRadius +
        (l.width / 2 - topRadius);
    _loopPath = ui.Path()
      ..moveTo(straightRight, l.bottom)
      ..lineTo(straightLeft, l.bottom)
      ..arcToPoint(
        Offset(l.left, l.bottom - bottomRadius),
        radius: const Radius.circular(bottomRadius),
      )
      ..lineTo(l.left, l.top + topRadius)
      ..arcToPoint(
        Offset(l.left + topRadius, l.top),
        radius: Radius.circular(topRadius),
      )
      ..lineTo(l.right - topRadius, l.top)
      ..arcToPoint(
        Offset(l.right, l.top + topRadius),
        radius: Radius.circular(topRadius),
      )
      ..lineTo(l.right, l.bottom - bottomRadius)
      ..arcToPoint(
        Offset(straightRight, l.bottom),
        radius: const Radius.circular(bottomRadius),
      )
      ..close();
    _metric = _loopPath.computeMetrics().first;

    // Drop points: one per tube along the straight bottom edge, tube 0 on
    // the left, so blocks pass the tubes in the order the rules expect.
    // Tube x order must equal tube index order (and so drop order).
    final span = straightRight - straightLeft - 8;
    final dropStep = min(76.0, span / (n - 1));
    final dropStart =
        (straightLeft + straightRight) / 2 - dropStep * (n - 1) / 2;
    _dropDistance = [
      for (var i = 0; i < n; i++) straightRight - (dropStart + dropStep * i),
    ];

    // Tube area: below the loop, or the right half on a wide screen.
    // Tubes are interleaved: tube i sits in row i % 2, one half step to
    // the right of tube i - 1, so x grows with the tube index. Tubes in
    // one row are [spacing] apart, and each tap column is that wide.
    final double tubeTop;
    final double step;
    final double firstX;
    Rect? tubeCard;
    if (landscape) {
      tubeCard = Rect.fromLTRB(
        w / 2 + 4,
        cardTop,
        w - cardMargin,
        tubesBottom + 20,
      );
      tubeTop = cardTop + 12 + tapReach;
      // The outermost tap columns reach half a row spacing past the
      // first and last tube.
      step = min(76.0, (tubeCard.width - 16) / (n - 1 + rows));
      _tubeAreaCenter = tubeCard.center.dx;
      firstX = _tubeAreaCenter - step * (n - 1) / 2;
    } else {
      // Every tube sits right under its drop point.
      tubeTop = l.bottom + 52;
      step = dropStep;
      _tubeAreaCenter = (straightLeft + straightRight) / 2;
      firstX = dropStart;
    }
    final spacing = step * rows;
    final tubeWidth = min(spacing * 0.74, 60.0);
    final available = tubesBottom - tubeTop - rowGap * (rows - 1);
    _slotHeight = max(
      4.0,
      min((available - _tubePad * 2 * rows) / (config.tubeSize * rows), 64.0),
    );
    final tubeHeight = _slotHeight * config.tubeSize + _tubePad * 2;

    _tubeRects = [];
    _tapRects = [];
    for (var i = 0; i < n; i++) {
      final row = i % rows;
      final cx = firstX + step * i;
      final top = tubeTop + row * (tubeHeight + rowGap);
      final rect = Rect.fromLTWH(
        cx - tubeWidth / 2,
        top,
        tubeWidth,
        tubeHeight,
      );
      _tubeRects.add(rect);
      // Two rows split the gap between them.
      final tapTop = row == 0 ? top - tapReach : top - rowGap / 2;
      final tapBottom = row == rows - 1
          ? rect.bottom + tapReach
          : rect.bottom + rowGap / 2;
      // Neighbors in a row share the exact same edge value.
      _tapRects.add(
        Rect.fromLTRB(
          firstX + step * (i - rows / 2),
          tapTop,
          firstX + step * (i + rows / 2),
          tapBottom,
        ),
      );
    }
    final lastBottom = _tubeRects.map((r) => r.bottom).reduce(max);
    _cardRects = landscape
        ? [
            Rect.fromLTRB(
              cardMargin,
              cardTop,
              w / 2 - 4,
              l.bottom + _channelWidth / 2 + 8,
            ),
            Rect.fromLTRB(
              tubeCard!.left,
              tubeCard.top,
              tubeCard.right,
              max(lastBottom + 20, l.bottom + _channelWidth / 2 + 8),
            ),
          ]
        : [Rect.fromLTRB(cardMargin, cardTop, w - cardMargin, lastBottom + 20)];
    _cardFills = [
      for (final card in _cardRects)
        Paint()
          ..shader = ui.Gradient.linear(card.topCenter, card.bottomCenter, [
            AppColors.glassFill,
            AppColors.glassFillLow,
          ]),
    ];
    final glyphSize = min(tubeWidth - _tubePad * 2, _slotHeight) * 0.5;
    _questionPainter = _glyph('?', glyphSize, null, _markColor(_hiddenColor));
    _lockPainter = _glyph(
      String.fromCharCode(Icons.lock_rounded.codePoint),
      glyphSize,
      Icons.lock_rounded,
      _markColor(_lockedColor),
    );
    _layoutReady = true;
    _bumpVersion();
    if (_loopPending) _spawnLoop();
  }

  TextPainter _glyph(
    String text,
    double fontSize,
    IconData? icon,
    Color color,
  ) => TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        fontFamily: icon?.fontFamily,
        package: icon?.fontPackage,
        color: color,
      ),
    ),
  )..layout();

  /// How far below its place a tube is during the slide-in.
  double _slideOffset(int tube) {
    final t = ((_slideTime - tube * _slideDelay) / _slideDuration).clamp(
      0.0,
      1.0,
    );
    if (t >= 1) return 0;
    final distance = _area.height - _tubeRects[tube].top + 24;
    return distance * (1 - Curves.easeOutCubic.transform(t));
  }

  double _shakeOffset(int tube) {
    final t = _shake[tube];
    if (t <= 0) return 0;
    final progress = t / _shakeDuration;
    final swing = reduceMotion ? _reducedShakeSwing : _shakeSwing;
    return sin((1 - progress) * pi * 8) * swing * progress;
  }

  Rect _tubeRect(int tube) =>
      _tubeRects[tube].shift(Offset(_shakeOffset(tube), _slideOffset(tube)));

  Rect _slotRect(int tube, int slot) {
    final t = _tubeRect(tube);
    final bottom = t.bottom - _tubePad - slot * _slotHeight;
    return Rect.fromLTRB(
      t.left + _tubePad,
      bottom - _slotHeight + 2,
      t.right - _tubePad,
      bottom - 2,
    );
  }

  Offset _pointOnLoop(double distance, double lateral) {
    final len = _metric.length;
    final d = distance % len;
    final tangent = _metric.getTangentForOffset(d < 0 ? d + len : d)!;
    final normal = Offset(-tangent.vector.dy, tangent.vector.dx);
    return tangent.position + normal * lateral;
  }
}
