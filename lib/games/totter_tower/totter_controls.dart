import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../arcade/arcade_level_game.dart';
import '../../ui/app_theme.dart';

/// The turn and drop buttons under the tower. Tapping the field turns
/// and a swipe down drops as well; the buttons are for players who
/// prefer to tap and for screen readers. Drop sits on the right, or on
/// the left when [leftHanded].
class TotterControls extends StatelessWidget {
  const TotterControls({
    super.key,
    required this.onRotate,
    required this.onDrop,
    this.leftHanded = false,
  });

  final VoidCallback onRotate;
  final VoidCallback onDrop;
  final bool leftHanded;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: handed([
          RoundIconButton(
            icon: Icons.rotate_right_rounded,
            tooltip: context.l10n.keyTurn,
            onPressed: onRotate,
          ),
          const SizedBox(width: 56),
          RoundIconButton(
            icon: Icons.arrow_downward_rounded,
            tooltip: context.l10n.keyDrop,
            onPressed: onDrop,
          ),
        ], leftHanded: leftHanded),
      ),
    );
  }
}
