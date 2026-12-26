import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../arcade/arcade_level_game.dart';
import '../../arcade/tool_button.dart';
import '../../ui/app_theme.dart';
import 'ink_ramp_game.dart';

/// Undo, Clear and Go (or Reset once the balls ran) under the board; Go
/// comes first for left-handed players.
class InkRampControls extends StatelessWidget {
  const InkRampControls({super.key, required this.game});

  final InkRampGame game;

  static const double _gap = 20;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: toolRowPadding,
      child: ValueListenableBuilder<InkPhase>(
        valueListenable: game.phase,
        builder: (context, phase, _) {
          final drawing = phase == InkPhase.drawing;
          return Row(
            children: handed([
              ToolButton.undo(onPressed: game.undo),
              const SizedBox(width: _gap),
              ToolButton(
                icon: Icons.delete_outline_rounded,
                label: context.l10n.clearButton,
                onPressed: game.clear,
              ),
              const SizedBox(width: _gap),
              Expanded(
                child: AccentButton(
                  label: drawing
                      ? context.l10n.goButton
                      : context.l10n.resetButton,
                  onPressed: drawing ? game.go : game.tapReset,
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
