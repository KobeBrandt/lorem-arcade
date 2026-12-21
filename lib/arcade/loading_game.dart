import 'dart:ui';

import 'arcade_level_game.dart';

/// Stands in for a game while its level is built in the background. The
/// shell swaps the real game in when the level is ready.
class LoadingGame extends ArcadeLevelGame {
  LoadingGame(super.setup) {
    status.value = 'Building level';
  }

  @override
  bool get hasProgress => false;

  @override
  Color backgroundColor() => const Color(0x00000000);
}
