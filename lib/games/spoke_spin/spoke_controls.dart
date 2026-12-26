import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../ui/app_theme.dart';

/// The fire button under the core. A tap anywhere on the game fires as
/// well; the button is for players who prefer it and for screen readers.
class SpokeControls extends StatelessWidget {
  const SpokeControls({super.key, required this.onFire});

  final VoidCallback onFire;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Center(
        child: RoundIconButton(
          icon: Icons.arrow_upward_rounded,
          tooltip: context.l10n.keyFire,
          onPressed: onFire,
        ),
      ),
    );
  }
}
