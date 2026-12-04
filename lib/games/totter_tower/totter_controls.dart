import 'package:material_ui/material_ui.dart';

import '../../ui/app_theme.dart';

/// The turn and drop buttons under the tower. Tapping the field turns
/// and letting go of a drag drops as well; the buttons are for players
/// who prefer to tap and for screen readers.
class TotterControls extends StatelessWidget {
  const TotterControls({
    super.key,
    required this.onRotate,
    required this.onDrop,
  });

  final VoidCallback onRotate;
  final VoidCallback onDrop;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          RoundIconButton(
            icon: Icons.rotate_right_rounded,
            tooltip: 'Turn',
            onPressed: onRotate,
          ),
          const SizedBox(width: 56),
          RoundIconButton(
            icon: Icons.arrow_downward_rounded,
            tooltip: 'Drop',
            onPressed: onDrop,
          ),
        ],
      ),
    );
  }
}
