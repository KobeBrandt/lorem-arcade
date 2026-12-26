import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps the two fingers of a pinch away from [child].
///
/// A game plays on the first touch, so [child] gets a touch only when it
/// can no longer be the start of a pinch: when the finger goes up, or,
/// with [dragsToo], when it moves on or stays down. A second finger takes
/// back a touch that [child] already got.
class PinchGate extends SingleChildRenderObjectWidget {
  const PinchGate({
    super.key,
    required this.enabled,
    required this.dragsToo,
    required this.onPinchStart,
    required this.onPinch,
    required Widget super.child,
  });

  /// Off, every touch goes straight to [child].
  final bool enabled;

  /// Whether [child] reads drags and long presses, not only taps.
  final bool dragsToo;

  /// Called with the two fingers, here and in [onPinch] in the space of
  /// this widget.
  final void Function(Offset a, Offset b) onPinchStart;
  final void Function(Offset a, Offset b) onPinch;

  /// A pinch puts its fingers down within this time.
  static const Duration holdTime = Duration(milliseconds: 80);

  /// A finger that stays down this long plays a long press.
  static const Duration pressTime = Duration(milliseconds: 400);

  /// How far a finger moves before it counts as a drag.
  static const double dragSlop = 8;

  @override
  RenderPinchGate createRenderObject(BuildContext context) =>
      RenderPinchGate(this);

  @override
  void updateRenderObject(BuildContext context, RenderPinchGate renderObject) =>
      renderObject.gate = this;
}

/// One finger on the board.
class _Touch {
  _Touch(PointerDownEvent down) : at = down.position, start = down.position {
    held.add(down);
  }

  final Offset start;
  Offset at;

  /// What the child has not seen yet.
  final List<PointerEvent> held = [];

  /// What the child has under the finger, once it got the touch.
  HitTestResult? target;
  Timer? timer;

  /// True after [PinchGate.holdTime].
  bool late = false;

  bool get moved => (at - start).distance > PinchGate.dragSlop;
}

class RenderPinchGate extends RenderProxyBox {
  RenderPinchGate(this.gate);

  PinchGate gate;

  /// The fingers in the order they came down.
  final Map<int, _Touch> _touches = {};

  /// From the second finger until all fingers are up.
  bool _pinching = false;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!gate.enabled && _touches.isEmpty) {
      return hitTestChildren(result, position: position);
    }
    if (!size.contains(position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {
    switch (event) {
      case final PointerDownEvent down:
        _down(down);
      case final PointerMoveEvent move:
        _move(move);
      case PointerUpEvent() || PointerCancelEvent():
        _end(event);
    }
  }

  void _down(PointerDownEvent event) {
    final touch = _touches[event.pointer] = _Touch(event);
    if (event.kind != PointerDeviceKind.touch) return _release(touch);
    if (_touches.length > 1) return _pinch();
    if (!gate.dragsToo) return;
    touch.timer = Timer(PinchGate.holdTime, () {
      touch.late = true;
      if (touch.moved) return _release(touch);
      touch.timer = Timer(
        PinchGate.pressTime - PinchGate.holdTime,
        () => _release(touch),
      );
    });
  }

  void _pinch() {
    if (_pinching) return;
    _pinching = true;
    for (final MapEntry(key: pointer, value: touch) in _touches.entries) {
      touch.timer?.cancel();
      _takeBack(pointer, touch);
    }
    _report(gate.onPinchStart);
  }

  /// Tells the child that the finger it saw never was a tap or a drag.
  void _takeBack(int pointer, _Touch touch) {
    if (touch.target == null) return;
    final cancel = PointerCancelEvent(pointer: pointer, position: touch.at);
    _send(cancel, touch);
    GestureBinding.instance.pointerRouter.route(cancel);
    touch.target = null;
  }

  void _report(void Function(Offset a, Offset b) report) {
    final [a, b, ...] = _touches.values.toList();
    report(globalToLocal(a.at), globalToLocal(b.at));
  }

  void _move(PointerMoveEvent event) {
    final touch = _touches[event.pointer];
    if (touch == null) return;
    touch.at = event.position;
    if (_pinching) {
      if (_touches.length > 1) _report(gate.onPinch);
    } else if (touch.target != null) {
      _send(event, touch);
    } else {
      touch.held.add(event);
      if (touch.late && touch.moved) _release(touch);
    }
  }

  void _end(PointerEvent event) {
    final touch = _touches[event.pointer];
    if (touch == null) return;
    touch.timer?.cancel();
    if (!_pinching) {
      if (event is PointerUpEvent) _release(touch);
      _send(event, touch);
    } else if (_touches.length > 2) {
      // The others go on from where they are now.
      _touches.remove(event.pointer);
      return _report(gate.onPinchStart);
    }
    _touches.remove(event.pointer);
    if (_touches.isEmpty) _pinching = false;
  }

  /// Gives the child [touch] with all that happened to it so far.
  void _release(_Touch touch) {
    if (touch.target != null || !attached) return;
    touch.timer?.cancel();
    final target = touch.target = _childAt(touch.start);
    final [down, ...moves] = touch.held;
    for (final entry in target.path) {
      entry.target.handleEvent(down.transformed(entry.transform), entry);
    }
    final binding = GestureBinding.instance;
    // The binding closed the arena on the real touch, before the child
    // took part in it.
    binding.gestureArena.close(down.pointer);
    for (final move in moves) {
      _send(move, touch);
      binding.pointerRouter.route(move);
    }
    touch.held.clear();
  }

  HitTestResult _childAt(Offset global) {
    final result = BoxHitTestResult();
    result.addWithPaintTransform(
      transform: getTransformTo(null),
      position: global,
      hitTest: (result, position) =>
          hitTestChildren(result, position: position),
    );
    return result;
  }

  void _send(PointerEvent event, _Touch touch) {
    for (final entry in touch.target?.path ?? const <HitTestEntry>[]) {
      entry.target.handleEvent(event.transformed(entry.transform), entry);
    }
  }

  @override
  void detach() {
    for (final touch in _touches.values) {
      touch.timer?.cancel();
    }
    _touches.clear();
    _pinching = false;
    super.detach();
  }
}
