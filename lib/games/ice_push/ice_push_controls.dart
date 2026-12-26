import 'package:material_ui/material_ui.dart';

import 'ice_push_game.dart';
import '../../arcade/puzzle_tools.dart';
import '../../arcade/arcade_level_game.dart';
import '../../arcade/tool_button.dart';
import '../../ui/app_theme.dart';
import 'ice_push_board.dart';

/// Undo and Hint around four arrow buttons in a cross. Swiping on the ice does
/// the same as the arrows; the buttons are for players who prefer to tap
/// and for screen readers.
class IcePushControls extends StatelessWidget {
  const IcePushControls({super.key, required this.game, required this.onHint});

  final IcePushGame game;
  final VoidCallback onHint;

  /// Width of Undo and of Hint, the same so the cross stays centred.
  static const double _sideWidth = 76;
  static const double _sideGap = 14;

  Widget _arrow(Slide slide, IconData icon, String tooltip) => RoundIconButton(
    icon: icon,
    tooltip: tooltip,
    onPressed: () => game.slide(slide),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: toolRowPadding,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: handed([
            SizedBox(
              width: _sideWidth,
              child: ToolButton.undo(onPressed: game.undo),
            ),
            const SizedBox(width: _sideGap),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _arrow(Slide.up, Icons.keyboard_arrow_up_rounded, 'Up'),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _arrow(
                      Slide.left,
                      Icons.keyboard_arrow_left_rounded,
                      'Left',
                    ),
                    const SizedBox(width: 56),
                    _arrow(
                      Slide.right,
                      Icons.keyboard_arrow_right_rounded,
                      'Right',
                    ),
                  ],
                ),
                _arrow(Slide.down, Icons.keyboard_arrow_down_rounded, 'Down'),
              ],
            ),
            const SizedBox(width: _sideGap),
            SizedBox(
              width: _sideWidth,
              // Every move and hint changes the status.
              child: ValueListenableBuilder(
                valueListenable: game.status,
                builder: (_, _, _) =>
                    HintButton(used: game.hintsUsed, onPressed: onHint),
              ),
            ),
            // Undo swaps with Hint for the left hand, the arrows never do.
          ], leftHanded: game.setup.leftHanded),
        ),
      ),
    );
  }
}
