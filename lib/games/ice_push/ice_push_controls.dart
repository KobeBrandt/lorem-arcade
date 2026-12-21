import 'package:material_ui/material_ui.dart';

import '../../arcade/arcade_level_game.dart';
import '../../ui/app_theme.dart';
import 'ice_push_board.dart';

/// Undo next to four arrow buttons in a cross. Swiping on the ice does
/// the same as the arrows; the buttons are for players who prefer to tap
/// and for screen readers.
class IcePushControls extends StatelessWidget {
  const IcePushControls({
    super.key,
    required this.onSlide,
    required this.onUndo,
    this.leftHanded = false,
  });

  final ValueChanged<Slide> onSlide;
  final VoidCallback onUndo;

  /// Puts Undo on the right of the cross instead of the left. The arrows
  /// themselves never swap.
  final bool leftHanded;

  Widget _arrow(Slide slide, IconData icon, String tooltip) => RoundIconButton(
    icon: icon,
    tooltip: tooltip,
    onPressed: () => onSlide(slide),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: handed([
            RoundIconButton(
              icon: Icons.undo_rounded,
              tooltip: 'Undo',
              onPressed: onUndo,
            ),
            const SizedBox(width: 28),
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
            // Balances the undo button so the cross stays centred.
            const SizedBox(width: 76),
          ], leftHanded: leftHanded),
        ),
      ),
    );
  }
}
