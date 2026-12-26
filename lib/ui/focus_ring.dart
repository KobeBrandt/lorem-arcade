import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Draws a ring around whatever has the keyboard focus in [child], so
/// every button, card, chip and switch of the app has the same clear mark.
/// It only shows while the player uses a keyboard, not after a touch.
class FocusRing extends StatefulWidget {
  const FocusRing({super.key, required this.child});

  final Widget child;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  /// The focused control in the coordinates of this widget, or null.
  final ValueNotifier<Rect?> _target = ValueNotifier(null);
  bool _following = false;

  FocusManager get _focus => FocusManager.instance;

  @override
  void initState() {
    super.initState();
    _focus
      ..addListener(_look)
      ..addHighlightModeListener(_onMode);
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_look)
      ..removeHighlightModeListener(_onMode);
    _target.dispose();
    super.dispose();
  }

  void _onMode(FocusHighlightMode _) => _look();

  void _look() {
    _follow();
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// Looks where the focus is after this frame, and after every next one
  /// while a ring shows: the page may scroll. Asks for no frames itself.
  void _follow() {
    if (_following) return;
    _following = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _following = false;
      if (!mounted) return;
      _target.value = _find();
      if (_target.value != null) _follow();
    });
  }

  Rect? _find() {
    if (_focus.highlightMode != FocusHighlightMode.traditional) return null;
    final node = _focus.primaryFocus;
    // The page itself has the focus, not a control.
    if (node == null || node is FocusScopeNode || node.skipTraversal) {
      return null;
    }
    final box = node.context?.findRenderObject();
    final self = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(self),
      Offset.zero & box.size,
    );
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: FocusRingPainter(_target),
    child: widget.child,
  );
}

/// The ring: mint between two dark lines, so it stands out on the dark
/// page and on the mint buttons alike.
class FocusRingPainter extends CustomPainter {
  FocusRingPainter(this.target) : _gap = 3, super(repaint: target);

  /// The ring just inside the target, for spots that lie close together.
  FocusRingPainter.inside(this.target) : _gap = -2, super(repaint: target);

  final ValueNotifier<Rect?> target;

  /// Room between the target and the ring.
  final double _gap;

  static const double _width = 3;
  static const double _darkWidth = 7;
  static const Color _color = AppColors.accentMint;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = target.value;
    if (rect == null) return;
    final corner = _gap > 0 ? AppRadii.card : AppRadii.block;
    final radius = (rect.shortestSide / 2).clamp(0.0, corner) + _gap;
    final ring = RRect.fromRectAndRadius(
      rect.inflate(_gap),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _darkWidth
      ..color = AppColors.bgDeep;
    canvas.drawRRect(ring, paint);
    paint
      ..strokeWidth = _width
      ..color = _color;
    canvas.drawRRect(ring, paint);
  }

  @override
  bool shouldRepaint(FocusRingPainter old) => old.target != target;
}
