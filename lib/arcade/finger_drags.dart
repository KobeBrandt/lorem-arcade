import 'package:flame/events.dart';
import 'package:flame/extensions.dart';
import 'package:flutter/foundation.dart';

import 'arcade_level_game.dart';

/// Knows where each finger is during a drag.
///
/// A [DragUpdateEvent] cannot be asked: its start is where the finger is
/// now, its end one movement further. Only the first event after the touch
/// slop has it the other way round. So this adds the movements up.
mixin FingerDrags on ArcadeLevelGame, DragCallbacks {
  final Map<int, Offset> _fingers = {};

  /// Where the finger of [event] is, in game coordinates.
  @protected
  Offset fingerOf(DragUpdateEvent event) => _fingers[event.pointerId]!;

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    _fingers[event.pointerId] = event.canvasPosition.toOffset();
  }

  @override
  @mustCallSuper
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    _fingers[event.pointerId] =
        _fingers[event.pointerId]! + event.canvasDelta.toOffset();
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    _fingers.remove(event.pointerId);
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    _fingers.remove(event.pointerId);
  }
}
