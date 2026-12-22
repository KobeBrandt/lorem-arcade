import 'dart:math';

import 'package:flutter/widgets.dart';

import '../ui/app_theme.dart';

/// Largest text size the canvas of a game follows: boards have a fixed
/// size, so text grows less there than in the menus.
const double maxCanvasTextScale = 1.3;

/// The text size of [context] for a game canvas. Safe in initState.
TextScaler canvasTextScaler(BuildContext context) {
  final media = context.getInheritedWidgetOfExactType<MediaQuery>();
  final scaler = media?.data.textScaler ?? TextScaler.noScaling;
  return scaler.clamp(minScaleFactor: 1, maxScaleFactor: maxCanvasTextScale);
}

/// Counts the fonts that arrive while the app runs. In a browser a font
/// for a rare character, such as an arrow, loads only once it is drawn.
abstract final class CanvasFonts {
  static int _arrived = 0;

  /// Starts counting. Call it once, when the app starts.
  static void watch() =>
      PaintingBinding.instance.systemFonts.addListener(() => _arrived++);
}

/// Laid out text for the canvas of a game, in the app's style and in the
/// player's text size. Keeps the last texts, so a frame lays out little.
class CanvasTexts {
  static const int maxEntries = 200;
  static const double _minSize = 7;

  /// The player's text size. The painter sets it before it draws.
  TextScaler scaler = TextScaler.noScaling;

  final Map<Object, TextPainter> _cache = {};
  int _fonts = CanvasFonts._arrived;

  int get length => _cache.length;

  /// [value] in a font of [size] before scaling. With [maxWidth] or
  /// [maxHeight] it wraps up to [maxLines] and then shrinks until it fits.
  TextPainter get(
    String value,
    double size,
    Color color, {
    double maxWidth = double.infinity,
    double maxHeight = double.infinity,
    int maxLines = 1,
    FontWeight weight = FontWeight.w700,
  }) {
    _dropOldFonts();
    final key = (value, size, color, maxWidth, maxHeight, maxLines, weight);
    final cached = _cache[(key, scaler)];
    if (cached != null) return cached;
    if (_cache.length >= maxEntries) _cache.clear();
    final painter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
    );
    var fontSize = scaler.scale(size);
    while (true) {
      painter
        ..text = TextSpan(
          text: value,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: weight,
            color: color,
          ),
        )
        ..layout(maxWidth: max(0, maxWidth));
      final fits = !painter.didExceedMaxLines && painter.height <= maxHeight;
      if (fits || fontSize <= _minSize) break;
      fontSize = max(_minSize, fontSize * 0.94);
    }
    return _cache[(key, scaler)] = painter;
  }

  /// Text laid out before its font arrived shows an empty box.
  void _dropOldFonts() {
    final fonts = CanvasFonts._arrived;
    if (fonts == _fonts) return;
    _fonts = fonts;
    _cache.clear();
  }
}

/// Paints [text] with its middle on [center].
void paintCentered(Canvas canvas, TextPainter text, Offset center) =>
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));

/// A tip for the player, such as what a new part does: small text on a
/// dark pill, the same in every game.
void paintTip(
  Canvas canvas,
  CanvasTexts texts,
  String tip,
  Offset center,
  double maxWidth, {
  Color color = AppColors.text,
}) {
  if (tip.isEmpty) return;
  final text = texts.get(
    tip,
    _tipSize,
    color,
    maxWidth: maxWidth - _tipPadding.horizontal,
    maxLines: 2,
    weight: FontWeight.w600,
  );
  final box = Rect.fromCenter(
    center: center,
    width: text.width + _tipPadding.horizontal,
    height: text.height + _tipPadding.vertical,
  );
  final pill = RRect.fromRectAndRadius(box, const Radius.circular(_tipRadius));
  canvas
    ..drawRRect(pill, _tipFill)
    ..drawRRect(pill, _tipBorder);
  paintCentered(canvas, text, center);
}

const double _tipSize = 14;
const double _tipRadius = 18;
const EdgeInsets _tipPadding = EdgeInsets.symmetric(
  horizontal: 14,
  vertical: 8,
);
final Paint _tipFill = Paint()..color = AppColors.well.withValues(alpha: 0.8);
final Paint _tipBorder = Paint()
  ..style = PaintingStyle.stroke
  ..color = AppColors.glassBorder;

/// Size of one heart and the space from one to the next.
const double heartSize = 20;
const double heartStep = 24;

/// Paints [total] hearts in a row around [center], [left] of them full.
void paintHearts(Canvas canvas, Offset center, int left, int total) {
  final first = center.dx - (total - 1) * heartStep / 2;
  for (var i = 0; i < total; i++) {
    _heartFill.color = i < left ? AppColors.danger : AppColors.glassStrong;
    canvas.drawPath(
      _heart.shift(Offset(first + i * heartStep, center.dy)),
      _heartFill,
    );
  }
}

final Paint _heartFill = Paint();
final Path _heart = Path()
  ..moveTo(0, heartSize * 0.42)
  ..cubicTo(
    -heartSize * 0.72,
    -heartSize * 0.05,
    -heartSize * 0.38,
    -heartSize * 0.62,
    0,
    -heartSize * 0.22,
  )
  ..cubicTo(
    heartSize * 0.38,
    -heartSize * 0.62,
    heartSize * 0.72,
    -heartSize * 0.05,
    0,
    heartSize * 0.42,
  )
  ..close();

/// Paints a button in the look of the Flutter ones: the accent gradient
/// for the [main] action, glass for the others, dimmed when not [enabled].
void paintButton(
  Canvas canvas,
  CanvasTexts texts,
  Rect rect,
  String label, {
  bool main = false,
  bool enabled = true,
}) {
  final pill = RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));
  final accent = main && enabled;
  _buttonFill
    ..color = accent ? AppColors.text : AppColors.glassStrong
    ..shader = accent ? AppColors.accentGradient.createShader(rect) : null;
  canvas.drawRRect(pill, _buttonFill);
  if (!accent) canvas.drawRRect(pill, _tipBorder);
  paintCentered(
    canvas,
    texts.get(
      label,
      _buttonText,
      accent
          ? AppColors.textOnAccent
          : enabled
          ? AppColors.text
          : AppColors.textMuted,
      maxWidth: rect.width - rect.height * 0.5,
    ),
    rect.center,
  );
}

const double _buttonText = 17;
final Paint _buttonFill = Paint();
