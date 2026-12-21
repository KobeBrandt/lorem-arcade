import 'package:flutter/widgets.dart';

import '../../arcade/arcade_level_game.dart';
import '../../ui/app_theme.dart';
import 'ink_ramp_game.dart';

/// Undo, Clear and Go (or Reset once the balls ran) under the board; Go
/// comes first for left-handed players.
class InkRampControls extends StatelessWidget {
  const InkRampControls({super.key, required this.game});

  final InkRampGame game;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: ValueListenableBuilder<InkPhase>(
        valueListenable: game.phase,
        builder: (context, phase, _) {
          final drawing = phase == InkPhase.drawing;
          return Row(
            children: handed([
              Expanded(
                child: GlassButton(
                  label: 'Undo',
                  onPressed: game.undo,
                  singleLine: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  label: 'Clear',
                  onPressed: game.clear,
                  singleLine: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: AccentButton(
                  label: drawing ? 'Go' : 'Reset',
                  onPressed: drawing ? game.go : game.reset,
                  singleLine: true,
                ),
              ),
            ], leftHanded: game.setup.leftHanded),
          );
        },
      ),
    );
  }
}
