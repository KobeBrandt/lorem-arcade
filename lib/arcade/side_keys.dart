import 'package:flutter/services.dart';

import 'arcade_level_game.dart';

/// The left and right arrow keys, held down to steer.
mixin SideKeys on ArcadeLevelGame {
  bool _left = false;
  bool _right = false;

  /// -1 while steering left, 1 while steering right, else 0.
  int get sideways => (_right ? 1 : 0) - (_left ? 1 : 0);

  @override
  bool handleKey(LogicalKeyboardKey key, {required bool down}) {
    switch (key) {
      case LogicalKeyboardKey.arrowLeft:
        _left = down;
      case LogicalKeyboardKey.arrowRight:
        _right = down;
      default:
        return super.handleKey(key, down: down);
    }
    return true;
  }

  /// A key let go behind the Paused card never arrives here.
  @override
  void pauseEngine() {
    super.pauseEngine();
    _left = false;
    _right = false;
  }
}
