import 'package:flame/events.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/app_theme.dart';
import 'arcade_level_game.dart';
import 'pinch_gate.dart';

/// The board of [game]. Two fingers zoom and move it in a turn-based
/// game, one finger plays, and a button shows the whole board again. A
/// new [game] starts with the whole board.
class ZoomBoard extends StatefulWidget {
  const ZoomBoard({super.key, required this.game, required this.child});

  final ArcadeLevelGame game;
  final Widget child;

  static const double maxZoom = 2.5;

  /// Room above a zoomed board, so the button can be moved off its cells.
  static const double buttonRoom = 64;

  @override
  State<ZoomBoard> createState() => _ZoomBoardState();
}

class _ZoomBoardState extends State<ZoomBoard> {
  double _zoom = 1;
  Offset _origin = Offset.zero;
  Size _area = Size.zero;

  /// The zoom, the distance between the fingers and the board point
  /// between them when the pinch began.
  double _startZoom = 1;
  double _startSpan = 1;
  Offset _held = Offset.zero;

  @override
  void didUpdateWidget(ZoomBoard old) {
    super.didUpdateWidget(old);
    if (!identical(old.game, widget.game)) _reset();
  }

  void _reset() {
    _zoom = 1;
    _origin = Offset.zero;
  }

  void _start(Offset a, Offset b) {
    _startZoom = _zoom;
    _startSpan = (a - b).distance.clamp(1, double.infinity);
    _held = ((a + b) / 2 - _origin) / _zoom;
  }

  void _pinch(Offset a, Offset b) => setState(() {
    final wanted = _startZoom * (a - b).distance / _startSpan;
    _zoom = wanted.clamp(1, ZoomBoard.maxZoom);
    _origin = _inside((a + b) / 2 - _held * _zoom);
  });

  /// [origin], moved so that the board still fills its area.
  Offset _inside(Offset origin) {
    if (_zoom == 1) return Offset.zero;
    return Offset(
      origin.dx.clamp(_area.width * (1 - _zoom), 0),
      origin.dy.clamp(_area.height * (1 - _zoom), ZoomBoard.buttonRoom),
    );
  }

  Matrix4 get _transform => Matrix4.identity()
    ..translateByDouble(_origin.dx, _origin.dy, 0, 1)
    ..scaleByDouble(_zoom, _zoom, 1, 1);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.biggest != _area) {
        _area = constraints.biggest;
        _origin = _inside(_origin);
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            clipBehavior: _zoom > 1 ? Clip.hardEdge : Clip.none,
            child: _board(),
          ),
          if (_zoom > 1)
            Positioned(
              top: 8,
              right: 8,
              child: RoundIconButton(
                icon: Icons.zoom_out_map_rounded,
                tooltip: context.l10n.wholeBoard,
                onPressed: () => setState(_reset),
              ),
            ),
        ],
      );
    },
  );

  Widget _board() => PinchGate(
    enabled: !widget.game.isRealTime,
    dragsToo: widget.game is DragCallbacks,
    onPinchStart: _start,
    onPinch: _pinch,
    child: Transform(transform: _transform, child: widget.child),
  );
}
