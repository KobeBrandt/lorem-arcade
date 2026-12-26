import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../game/game_mode.dart';
import 'app_theme.dart';

/// Short explanation shown the first time a mode is opened.
String tutorialText(AppLocalizations l10n, GameMode mode) => switch (mode) {
  GameMode.levels => l10n.tutorialLevels,
  GameMode.moves => l10n.tutorialMoves,
  GameMode.timed => l10n.tutorialTimed,
  GameMode.daily => l10n.tutorialDaily,
  GameMode.endless => l10n.tutorialEndless,
  GameMode.beltFull => l10n.tutorialBeltFull,
  GameMode.rush => l10n.tutorialRush,
};

/// Glass card over a dimmed game with the tutorial text and 'Got it'.
class TutorialCard extends StatelessWidget {
  const TutorialCard({super.key, required this.mode, required this.onDone});

  final GameMode mode;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.bgDeep.withValues(alpha: 0.6),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: GlassCard(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassPill(text: context.l10n.howToPlay),
                  const SizedBox(height: 16),
                  Text(
                    context.l10n.modeTitle(mode),
                    style: AppText.display,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tutorialText(context.l10n, mode),
                    style: AppText.body,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  AccentButton(label: context.l10n.gotIt, onPressed: onDone),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
